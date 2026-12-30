package org.commonplace.android

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import uniffi.psc_ffi.ConflictInfo
import uniffi.psc_ffi.CredentialLookup
import uniffi.psc_ffi.GitHubCredential
import uniffi.psc_ffi.PlatformServices
import uniffi.psc_ffi.PscException
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * The sync controller against PSC's folder route: two "devices" share a
 * temporary folder. No network is used, and no GitHub behaviour is proven here.
 */
@RunWith(AndroidJUnit4::class)
class SyncTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val root = testPaths().root
    private val shared = File(root, "shared").also { it.mkdirs() }
    private val devices = mutableListOf<Device>()

    @After
    fun closeAll() {
        devices.forEach { onMain { it.sync.close() } }
        root.deleteRecursively()
    }

    private fun controller(
        paths: AppPaths,
        session: NotesSession,
        services: PlatformServices?,
        budgetMillis: ULong = AppConfig.SYNC_BUDGET_MILLIS,
    ) = SyncController(paths, session, services, budgetMillis) { id, values ->
        context.getString(id, *values)
    }

    private inner class Device(name: String, services: PlatformServices? = null) {
        val paths = AppPaths(File(root, name))
        val session = NotesSession(paths, testSharedFolders = listOf(shared)).start()
        val sync = onMain { controller(paths, session, services) }

        fun file(name: String) = paths.note(name)

        fun write(name: String, text: String) = file(name).writeBytes(text.toByteArray(Charsets.UTF_8))

        fun read(name: String) = file(name).bytesAsText()

        fun names() = paths.library.listFiles().orEmpty().map { it.name }.sorted()

        fun syncNow(): SyncResult = main { sync.syncNow() }

        fun syncOk(): SyncResult = syncNow().also { assertEquals(it.message, SyncStatus.Done, it.status) }

        /**
         * PSC asks before removing more than a quarter of the files, which small
         * test libraries do at once. This approves, as the user would.
         */
        fun syncApproving() {
            var result = syncNow()
            result.deletions?.let { batch -> result = main { sync.confirmNow(batch) } }
            assertEquals(result.message, SyncStatus.Done, result.status)
        }

        fun connect(label: String, createNew: Boolean) {
            val result = main { sync.connectNow(folder(label), createNew) }
            assertEquals(result.message, SyncStatus.Done, result.status)
        }
    }

    private fun <T> main(block: suspend () -> T): T = runBlocking {
        withTimeout(60_000) { withContext(Dispatchers.Main) { block() } }
    }

    private fun device(name: String, services: PlatformServices? = null) =
        Device(name, services).also { devices.add(it) }

    private fun folder(label: String) = SyncSettings(deviceLabel = label, sharedFolder = shared.path)

    private fun pair(): Pair<Device, Device> {
        val a = device("a")
        val b = device("b")
        a.connect("Windows PC", createNew = true)
        b.connect("Pixel 7", createNew = false)
        return a to b
    }

    private fun sharedFiles() = shared.walkTopDown().filter { it.isFile }.toList()

    private fun hash(file: File) =
        MessageDigest.getInstance("SHA-256").digest(file.readBytes()).joinToString("") { "%02x".format(it) }

    @Test
    fun theAppCoordinatesExactlyTheLibraryAndPscData() {
        val paths = AppPaths(File(root, "plain"))
        NoteStore(paths).use {
            assertEquals(listOf(paths.library, paths.pscData), it.managedDirectories)
        }
    }

    @Test
    fun everyWriteIsRefusedWhileTheLeaseIsHeldAndNothingChanges() {
        val paths = AppPaths(File(root, "locked"))
        NoteStore(paths).use { store ->
            val note = store.create()
            val deleted = store.create().let { store.delete(it.meta.id) }
            val before = hash(paths.note("Untitled.md"))

            val lease = store.files.acquire(listOf(paths.library.path))
            assertNotNull(lease)
            assertThrows(LibraryBusyException::class.java) { store.create() }
            assertThrows(LibraryBusyException::class.java) { store.save(note.meta.id, "other", note.hash) }
            assertThrows(LibraryBusyException::class.java) { store.rename(note.meta.id, "Renamed") }
            assertThrows(LibraryBusyException::class.java) { store.delete(note.meta.id) }
            assertThrows(LibraryBusyException::class.java) { store.restore(deleted.deletionId) }
            assertThrows(LibraryBusyException::class.java) { store.purge(deleted.deletionId) }
            assertThrows(LibraryBusyException::class.java) { NoteStore(paths).close() }
            store.files.release(lease!!)

            assertEquals(before, hash(paths.note("Untitled.md")))
            assertEquals(1, paths.library.listFiles()!!.size)
            assertEquals(1, store.listDeleted().size)
        }
    }

    @Test
    fun typingDuringASyncIsKeptAndSavedAfterwards() {
        val a = device("a")
        await { a.session.newNote() }
        val before = a.file("Untitled.md").readBytes()
        assertTrue(main { a.session.holdWrites() })
        a.session.type("typed during sync")
        assertArrayEquals("nothing is written while held", before, a.file("Untitled.md").readBytes())
        assertEquals(SaveState.Waiting, onMain { a.session.saveState })
        assertNull(onMain { a.session.save() })

        await { a.session.newNote() }
        assertEquals(Task.Create, (onMain { a.session.notice } as Notice.Failed).task)
        await { a.session.closeNote() }
        assertNotNull("moving on would drop the text", onMain { a.session.open })
        await { a.session.delete(a.session.open!!.id) }
        assertEquals(listOf("Untitled.md"), a.names())

        await { a.session.releaseWrites() }
        assertArrayEquals(before + "typed during sync".toByteArray(), a.file("Untitled.md").readBytes())
        assertEquals(SaveState.Saved, onMain { a.session.saveState })
    }

    @Test
    fun textTypedDuringASyncThatChangedTheFileBecomesACopy() {
        val a = device("a")
        await { a.session.newNote() }
        assertTrue(main { a.session.holdWrites() })
        a.session.type("typed here")
        a.write("Untitled.md", "arrived from the other device\n")

        await { a.session.releaseWrites() }

        assertEquals("arrived from the other device\n", a.read("Untitled.md"))
        assertEquals(2, a.names().size)
        assertTrue(onMain { a.session.editor.text }.endsWith("typed here"))
    }

    @Test
    fun joiningAnEmptySharedCopyAsksForTheFirstDeviceToBeSetUpFirst() {
        val b = device("b")
        val result = main { b.sync.connectNow(folder("Pixel 7"), createNew = false) }
        assertEquals(result.message, SyncStatus.Problem, result.status)
        assertEquals(context.getString(R.string.sync_nothing_to_join), result.message)
        assertTrue(sharedFiles().isEmpty())

        // Once the first device has set it up, the same join works.
        device("a").connect("Windows PC", createNew = true)
        b.connect("Pixel 7", createNew = false)
    }

    @Test
    fun connectSendsNothingAndSyncCarriesExactBytes() {
        val a = device("a")
        a.write(
            "Windows.md",
            "﻿---\r\nid: 11111111-1111-1111-1111-111111111111\r\nextra: yes\r\n---\r\ncrlf\r\n",
        )
        a.write("Unix.md", "lf\nlines\n")
        a.write(".cp-tmp-leftover.md", "half written")
        a.write("picture.png", "not a note")
        a.connect("Windows PC", createNew = true)
        assertFalse("connect uploads nothing", sharedFiles().any { it.name == "Unix.md" })

        a.syncOk()
        val b = device("b")
        b.connect("Pixel 7", createNew = false)
        b.syncOk()

        assertEquals(listOf("Unix.md", "Windows.md"), b.names())
        b.names().forEach { assertEquals(it, hash(a.file(it)), hash(b.file(it))) }
        assertFalse(sharedFiles().any { it.name.startsWith(".cp-tmp-") || it.name.endsWith(".png") })

        listOf(a, b).forEach {
            val again = it.syncOk().report!!
            assertEquals(0uL, again.uploaded + again.downloaded + again.deleted)
        }
    }

    @Test
    fun anEditComesBackAndTheOpenNoteReloads() {
        val (a, b) = pair()
        a.write("Trip.md", "pack\n")
        await { a.session.refresh() }
        a.session.openTitled("Trip")
        a.syncOk()
        b.syncOk()

        b.session.openTitled("Trip")
        b.session.type("passport\n")
        b.syncOk() // Saves first.
        a.syncOk()

        assertTrue(onMain { a.session.editor.text }.endsWith("passport\n"))
        assertEquals(hash(b.file("Trip.md")), hash(a.file("Trip.md")))
    }

    @Test
    fun deleteTravelsAndARestoreIsNotRemovedAgain() {
        val (a, b) = pair()
        a.write("Old.md", "keep me\n")
        a.write("Stay.md", "stay\n")
        a.syncOk()
        b.syncOk()

        await { a.session.refresh() }
        await { a.session.delete(a.session.notes.single { it.title == "Old" }.id) }
        a.syncApproving()
        b.syncApproving()
        assertEquals(listOf("Stay.md"), b.names())

        await { a.session.showDeleted() }
        await { a.session.restore(a.session.deleted.single().deletionId) }
        val bytes = a.file("Old.md").readBytes()
        a.syncApproving()
        b.syncApproving()
        a.syncApproving()

        assertEquals(listOf("Old.md", "Stay.md"), a.names())
        assertEquals(listOf("Old.md", "Stay.md"), b.names())
        assertArrayEquals(bytes, b.file("Old.md").readBytes())
    }

    @Test
    fun anEditBeatsADelete() {
        val (a, b) = pair()
        a.write("Plan.md", "first\n")
        a.syncOk()
        b.syncOk()

        assertTrue(a.file("Plan.md").delete())
        b.write("Plan.md", "first\nsecond\n")
        a.syncApproving()
        b.syncApproving()
        a.syncApproving()

        assertEquals("first\nsecond\n", a.read("Plan.md"))
        assertEquals("first\nsecond\n", b.read("Plan.md"))
    }

    @Test
    fun renamesLoseNothing() {
        val (a, b) = pair()
        a.write("One.md", "body\n")
        a.write("Two.md", "other\n")
        a.syncOk()
        b.syncOk()

        // Rename on one side, edit on the other.
        assertTrue(a.file("One.md").renameTo(a.file("One renamed.md")))
        b.write("One.md", "body edited\n")
        // Two different new names for the same note.
        assertTrue(a.file("Two.md").renameTo(a.file("Two on A.md")))
        assertTrue(b.file("Two.md").renameTo(b.file("Two on B.md")))
        a.syncApproving()
        b.syncApproving()
        a.syncApproving()

        assertEquals(a.names(), b.names())
        val texts = a.names().map { a.read(it) }
        assertTrue("body\n" in texts && "body edited\n" in texts)
        assertTrue("Two on A.md" in a.names() && "Two on B.md" in a.names())
    }

    @Test
    fun aDeletedRestoredAndRenamedNoteStaysDeletedWhenDeletedAgain() {
        // The sequence behind the owner's "returning note" report: delete, restore
        // unchanged, rename on the other device, delete the new name.
        val (a, b) = pair()
        a.write("First.md", "keep me\n")
        a.fill() // Removing one note is then not "many deletions".
        a.syncOk()
        b.syncOk()

        assertTrue(b.file("First.md").delete())
        b.syncApproving()
        a.syncApproving()
        b.write("First.md", "keep me\n")
        b.syncApproving()
        a.syncApproving()

        assertTrue(a.file("First.md").renameTo(a.file("Second.md")))
        a.syncApproving()
        b.syncApproving()
        assertTrue("Second.md" in b.names() && "First.md" !in b.names())

        assertTrue(b.file("Second.md").delete())
        b.syncApproving()
        a.syncApproving()
        b.syncApproving()

        for (device in listOf(a, b)) {
            assertTrue("Second.md" !in device.names() && "First.md" !in device.names())
        }
    }

    @Test
    fun aConflictKeepsBothUntilTheUserDecides() {
        ConflictChoice.entries.forEach { choice ->
            shared.deleteRecursively()
            shared.mkdirs()
            val a = device("a-$choice")
            val b = device("b-$choice")
            a.connect("Windows PC", createNew = true)
            b.connect("Pixel 7", createNew = false)
            val head = "---\r\nid: 22222222-2222-2222-2222-222222222222\r\n---\r\n"
            a.write("Idea.md", head + "start\r\n")
            a.fill() // Removing one copy is then not "many deletions".
            a.syncOk()
            b.syncOk()

            a.write("Idea.md", head + "from Windows\r\n")
            b.write("Idea.md", head + "from the Pixel\r\n")
            a.syncOk()
            assertEquals(1, b.syncOk().report!!.conflicts.size)

            val conflict = main { b.sync.findConflicts() }!!.single()
            assertTrue(conflict.copyPath, conflict.copyPath.startsWith("Idea (conflict Pixel 7 "))
            main { b.sync.review(conflict).join() }
            val pair = onMain { b.sync.reviewing }!!
            assertEquals(head + "from Windows\r\n", pair.original.text)
            assertEquals(head + "from the Pixel\r\n", pair.copy.text)

            assertEquals(Resolution.Done, main { b.sync.resolveNow(choice) })

            assertEquals(0, main { b.sync.findConflicts() }!!.size)
            val expected =
                if (choice == ConflictChoice.KeepThisDevice) "from the Pixel\r\n" else "from Windows\r\n"
            assertEquals(head + expected, b.read("Idea.md"))
            val count = (if (choice == ConflictChoice.KeepBoth) 2 else 1) + FILLER
            assertEquals(count, b.names().size)

            b.syncOk()
            a.syncOk()
            assertSame(a, b)
            assertEquals(head + expected, a.read("Idea.md"))
            assertEquals(count, a.names().size)
        }
    }

    private fun Device.fill() = repeat(FILLER) { write("Filler $it.md", "$it\n") }

    private fun assertSame(a: Device, b: Device) {
        assertEquals(a.names(), b.names())
        a.names().forEach { assertEquals(it, hash(a.file(it)), hash(b.file(it))) }
    }

    private fun Device.idOf(name: String): String {
        await { session.refresh() }
        return session.notes.single { it.path == name }.id
    }

    /**
     * A conflict whose extra sync could not run, so the copy is still held on
     * the second device: offline takes the shared folder away, otherwise Stop.
     */
    private fun heldConflict(offline: Boolean): Triple<Device, Device, Conflict> {
        val a = device("a-$offline")
        val b = device("b-$offline")
        a.connect("Windows PC", createNew = true)
        b.connect("Pixel 7", createNew = false)
        a.write("Idea.md", "start\n")
        a.fill()
        a.syncOk()
        b.syncOk()
        a.write("Idea.md", "from Windows\n")
        b.write("Idea.md", "from the Pixel\n")
        a.syncOk()
        val away = File(shared.path + "-away")
        b.sync.beforeSecondPass = {
            if (offline) assertTrue(shared.renameTo(away)) else b.sync.cancelSync()
        }

        val result = b.syncOk()

        assertTrue(result.message, result.message.endsWith(context.getString(R.string.sync_copy_held)))
        b.sync.beforeSecondPass = null
        if (offline) assertTrue(away.renameTo(shared))
        return Triple(a, b, main { b.sync.findConflicts() }!!.single())
    }

    @Test
    fun choicesDeleteAndRenameAreHeldUntilTheCopyHasBeenSyncedAgain() {
        for (offline in listOf(true, false)) {
            shared.deleteRecursively()
            shared.mkdirs()
            val (a, b, conflict) = heldConflict(offline)
            main { b.sync.review(conflict).join() }
            assertTrue(onMain { b.sync.reviewing }!!.held)
            val before = b.names()

            ConflictChoice.entries.forEach {
                assertEquals(Resolution.Held, main { b.sync.resolveNow(it) })
            }
            val copy = b.idOf(conflict.copyPath)
            await { b.session.delete(copy) }
            assertTrue(onMain { (b.session.notice as Notice.Failed).error } is CopyHeldException)
            await { b.session.rename(copy, "Another name") }
            assertEquals(before, b.names())
            assertEquals("from Windows\n", b.read("Idea.md"))

            // Only that copy is held.
            val filler = b.idOf("Filler 0.md")
            await { b.session.rename(filler, "Filler renamed") }
            assertTrue(b.file("Filler renamed.md").exists())

            b.syncOk()
            main { b.sync.review(conflict).join() }
            assertFalse(onMain { b.sync.reviewing }!!.held)
            val freed = b.idOf(conflict.copyPath)
            await { b.session.delete(freed) }
            assertFalse(b.file(conflict.copyPath).exists())
            b.syncOk()
            a.syncOk()
            assertSame(a, b)
            onMain { b.sync.decideLater() }
        }
    }

    /** The live failure: deciding straight after the sync that made the copy. */
    @Test
    fun decidingRightAfterTheSyncReachesTheOtherDevice() {
        for (choice in listOf(ConflictChoice.KeepThisDevice, ConflictChoice.KeepOther)) {
            shared.deleteRecursively()
            shared.mkdirs()
            val a = device("a-$choice")
            val b = device("b-$choice")
            a.connect("Windows PC", createNew = true)
            b.connect("Pixel 7", createNew = false)
            a.write("Idea.md", "start\n")
            a.fill()
            a.syncOk()
            b.syncOk()
            a.write("Idea.md", "from Windows\n")
            b.write("Idea.md", "from the Pixel\n")
            a.syncOk()
            b.syncOk()
            val conflict = main { b.sync.findConflicts() }!!.single()
            main { b.sync.review(conflict).join() }

            assertEquals(Resolution.Done, main { b.sync.resolveNow(choice) })
            b.syncOk()
            a.syncOk()
            b.syncOk()

            assertSame(a, b)
            assertFalse(a.file(conflict.copyPath).exists())
        }
    }

    @Test
    fun anUnreadableListOfSeenCopiesHoldsThemUntilTheNextSync() {
        val (_, b, conflict) = conflicted()
        assertFalse(ConflictCopies.isHeld(b.paths, conflict))

        b.paths.seenCopies.writeText("not json")
        assertTrue(ConflictCopies.isHeld(b.paths, conflict))
        val copy = b.idOf(conflict.copyPath)
        await { b.session.delete(copy) }
        assertTrue(b.file(conflict.copyPath).exists())

        b.syncOk()
        assertFalse(ConflictCopies.isHeld(b.paths, conflict))
    }

    @Test
    fun aChoiceIsRefusedIfAFileChangedMeanwhile() {
        val (a, b) = pair()
        a.write("Idea.md", "start\n")
        a.syncOk()
        b.syncOk()
        a.write("Idea.md", "a\n")
        b.write("Idea.md", "b\n")
        a.syncOk()
        b.syncOk()
        val conflict = main { b.sync.findConflicts() }!!.single()
        main { b.sync.review(conflict).join() }
        b.write("Idea.md", "changed after it was shown\n")

        assertEquals(Resolution.Changed, main { b.sync.resolveNow(ConflictChoice.KeepThisDevice) })
        assertEquals("changed after it was shown\n", b.read("Idea.md"))
        assertEquals(2, b.names().size)
    }

    @Test
    fun manyDeletionsWaitForApproval() {
        val (a, b) = pair()
        repeat(30) { a.write("Note %02d.md".format(it), "$it\n") }
        a.syncOk()
        b.syncOk()
        a.names().take(29).forEach { assertTrue(a.file(it).delete()) }

        val blocked = a.syncNow()
        assertEquals(blocked.message, SyncStatus.NeedsConfirmation, blocked.status)
        assertEquals(29L, blocked.deletions!!.count)
        b.syncOk()
        assertEquals("nothing is removed without approval", 30, b.names().size)

        val approved = main { a.sync.confirmNow(blocked.deletions) }
        assertEquals(approved.message, SyncStatus.Done, approved.status)

        // The receiving device asks too before removing so much.
        val incoming = b.syncNow()
        assertEquals(incoming.message, SyncStatus.NeedsConfirmation, incoming.status)
        assertEquals(30, b.names().size)
        b.syncApproving()
        assertEquals(1, b.names().size)
    }

    @Test
    fun aNewProcessSyncsAndDisconnectKeepsEveryNote() {
        val (a, _) = pair()
        a.write("Mine.md", "mine\n")
        a.syncOk()
        onMain { a.sync.close() }

        val restarted = onMain { controller(a.paths, a.session, null) }
        assertNotNull(onMain { restarted.settings?.lastSyncMillis })
        var result = main { restarted.syncNow() }
        assertEquals(result.message, SyncStatus.Done, result.status)

        result = main { restarted.disconnectNow() }
        assertEquals(result.message, SyncStatus.Done, result.status)
        assertNull(onMain { restarted.settings })
        assertFalse(a.paths.syncSettings.exists())
        assertEquals(listOf("Mine.md"), a.names())

        result = main { restarted.connectNow(folder("Windows PC"), createNew = false) }
        assertEquals(result.message, SyncStatus.Done, result.status)
        result = main { restarted.syncNow() }
        assertEquals(result.message, SyncStatus.Done, result.status)
        assertEquals(listOf("Mine.md"), a.names())
        onMain { restarted.close() }
    }

    /** What happens when the app is put away in the middle of a sync. */
    @Test
    fun aStoppedSyncThenASaveLosesNothing() {
        val (a, b) = pair()
        repeat(200) { a.write("Bulk %03d.md".format(it), "x".repeat(20_000)) }
        await { a.session.newNote() }
        a.session.type("before")

        var onDisk = ""
        runBlocking {
            val running = async(Dispatchers.Main) { a.sync.syncNow() }
            waitFor("the sync to start") { onMain { a.session.syncing || !a.sync.running } }
            a.session.type(" and during")
            onMain {
                a.sync.stop()
                a.session.stop()
            }
            onDisk = a.read("Untitled.md")
            val result = running.await()
            assertTrue(
                result.message,
                result.status == SyncStatus.Done || result.status == SyncStatus.Cancelled,
            )
        }

        assertTrue("saved before the app is put away", onDisk.endsWith("before and during"))
        await { a.session.save() }
        a.syncOk()
        b.syncOk()
        assertEquals(201, b.names().size)
        assertTrue(b.read("Untitled.md").endsWith("before and during"))
    }

    private fun sentBulkNotes() = sharedFiles().count { it.name.startsWith("Bulk ") }

    /**
     * The closest an instrumented test gets to a killed process: a sync is cut
     * off part-way through a large upload, its controller is dropped without a
     * disconnect or a final sync, and a new controller (what a restart builds)
     * takes over the same folders. A real SIGKILL cannot be sent from inside
     * the test process; PSC's own crash tests cover its recovery step by step,
     * and the Pixel run in the owner checklist covers the real kill.
     */
    @Test
    fun anInterruptedSyncIsFinishedByTheNextOneAfterARestart() {
        val (a, b) = pair()
        val count = 200
        repeat(count) { a.write("Bulk %03d.md".format(it), "$it\n" + "x".repeat(20_000)) }
        val before = a.names().associateWith { hash(a.file(it)) }

        runBlocking {
            val running = async(Dispatchers.Main) { a.sync.syncNow() }
            waitFor("some notes to be sent") { sentBulkNotes() >= 5 || onMain { !a.sync.running } }
            onMain { a.sync.stop() }
            running.await()
        }
        val sent = sentBulkNotes()
        assertTrue("cut off part-way, $sent of $count sent", sent in 1 until count)
        onMain { a.sync.close() }

        val restarted = onMain { controller(a.paths, a.session, null) }
        val result = main { restarted.syncNow() }
        assertEquals(result.message, SyncStatus.Done, result.status)
        b.syncOk()
        assertEquals(before, a.names().associateWith { hash(a.file(it)) })
        assertEquals(before, b.names().associateWith { hash(b.file(it)) })
        assertEquals("no note duplicated", count, b.names().size)
        onMain { restarted.close() }
    }

    /**
     * PSC cannot be stopped while it publishes its batch (D-028). The folder
     * route has no batch, so a hook holds the lease the way that step would.
     */
    @Test
    fun puttingTheAppAwayDuringALastStepThatCannotStopKeepsTheText() {
        val (a, b) = pair()
        await { a.session.newNote() }
        a.session.type("before")
        val uploading = CountDownLatch(1)
        val finish = CountDownLatch(1)
        a.sync.afterPscSync = {
            val library = listOf(a.paths.library.path)
            val lease = runBlocking { a.session.withStore { it.files.acquire(library)!! } }
            uploading.countDown()
            finish.await(60, TimeUnit.SECONDS)
            runBlocking { a.session.withStore { it.files.release(lease) } }
        }

        runBlocking {
            val running = async(Dispatchers.Main) { a.sync.syncNow() }
            assertTrue(uploading.await(60, TimeUnit.SECONDS))
            a.session.type(" and during")
            onMain {
                a.sync.stop()
                a.session.stop()
            }
            assertTrue(onMain { a.sync.stopping })
            assertFalse("the step goes on past Stop", running.isCompleted)
            val kept = a.paths.recovered.listFiles()!!.single()
            assertTrue(kept.bytesAsText().endsWith("before and during"))
            assertFalse(a.read("Untitled.md").contains("and during"))

            finish.countDown()
            val result = running.await()
            assertEquals(result.message, SyncStatus.Done, result.status)
            assertEquals(1uL, result.report!!.uploaded)
        }

        assertFalse(onMain { a.sync.stopping })
        a.sync.afterPscSync = null
        await { a.session.save() }
        assertTrue(a.read("Untitled.md").endsWith("before and during"))
        a.syncOk()
        b.syncOk()
        assertTrue(b.read("Untitled.md").endsWith("before and during"))
    }

    @Test
    fun privateDataIsNeverShared() {
        val (a, _) = pair()
        await { a.session.newNote() }
        a.session.type("version one")
        await { a.session.save() }
        a.session.type(" version two")
        a.syncOk()

        val names = sharedFiles().map { it.relativeTo(shared).path }
        assertFalse(
            names.joinToString(),
            names.any { "history" in it || "sync.json" in it || "recovered" in it },
        )
    }

    @Test
    fun puttingTheAppAwayBeforeFilesMoveStillStopsTheSync() {
        val (a, _) = pair()
        a.write("Waiting.md", "not yet\n")

        val result = main {
            coroutineScope {
                // Runs up to its first pause, which is before PSC starts.
                val running = async(start = CoroutineStart.UNDISPATCHED) { a.sync.syncNow() }
                a.sync.stop()
                running.await()
            }
        }

        assertEquals(result.message, SyncStatus.Cancelled, result.status)
        assertFalse(sharedFiles().any { it.name == "Waiting.md" })
        assertFalse(onMain { a.session.syncing })
        a.syncOk()
    }

    /**
     * The time limit on holding writes. PSC checks it between steps, so a request
     * already on its way finishes or times out first.
     */
    @Test
    fun aSyncOverItsTimeLimitEndsAndSavingWorksAgain() {
        val (a, b) = pair()
        repeat(200) { a.write("Bulk %03d.md".format(it), "x".repeat(20_000)) }
        await { a.session.newNote() }
        val hurried = onMain { controller(a.paths, a.session, null, 1uL) }

        val result = main { hurried.syncNow() }

        assertEquals(result.message, SyncStatus.Cancelled, result.status)
        assertEquals(context.getString(R.string.sync_stopped_itself_one_second), result.message)
        assertFalse(onMain { a.session.syncing })
        a.session.type("saved afterwards")
        await { a.session.save() }
        assertTrue(a.read("Untitled.md").endsWith("saved afterwards"))
        onMain { hurried.close() }

        a.syncOk()
        b.syncOk()
        assertEquals(201, b.names().size)
    }

    @Test
    fun theSameNewNameOnBothDevicesKeepsBoth() {
        val (a, b) = pair()
        a.write("New.md", "from Windows\n")
        b.write("New.md", "from the Pixel\n")
        a.syncOk()
        b.syncOk()
        a.syncOk()

        assertEquals(a.names(), b.names())
        assertEquals(2, a.names().size)
        assertEquals(setOf("from Windows\n", "from the Pixel\n"), a.names().map { a.read(it) }.toSet())
        assertEquals(1, main { b.sync.findConflicts() }!!.size)
    }

    @Test
    fun aCaseOnlyRenameAgainstAnEditLosesNothing() {
        val (a, b) = pair()
        a.write("Name.md", "body\n")
        a.syncOk()
        b.syncOk()

        assertTrue(a.file("Name.md").renameTo(a.file("name.md")))
        b.write("Name.md", "body edited\n")
        b.syncOk()
        repeat(2) {
            a.syncNow()
            b.syncNow()
        }

        // The device that renamed may stay unsynced, but no version disappears.
        assertTrue("body edited\n" in b.names().map { b.read(it) })
        assertTrue(a.names().isNotEmpty())
        assertTrue(a.names().map { a.read(it) }.all { it == "body\n" || it == "body edited\n" })
        assertTrue(sharedFiles().any { it.bytesAsText() == "body edited\n" })
    }

    private fun Device.heldBy(task: Task): Boolean {
        val shown = onMain { session.notice } as? Notice.Failed
        return shown?.task == task && shown.error is FirstSyncException
    }

    /** D-030: reconnect, then delete or rename before the first sync. */
    @Test
    fun afterReconnectingRemovalsWaitForASyncAndThenTravel() {
        val (a, b) = pair()
        a.write("Trip.md", "pack\n")
        a.syncOk()
        b.syncOk()
        assertEquals(SyncStatus.Done, main { a.sync.disconnectNow() }.status)
        a.connect("Windows PC", createNew = false)
        await { a.session.refresh() }
        val id = a.idOf("Trip.md")
        val before = hash(a.file("Trip.md"))

        await { a.session.delete(id) }
        assertTrue(a.heldBy(Task.Delete))
        await { a.session.rename(id, "Journey") }
        assertTrue(a.heldBy(Task.Rename))
        assertEquals(listOf("Trip.md"), a.names())
        assertEquals(before, hash(a.file("Trip.md")))

        a.syncOk()
        await { a.session.delete(id) }
        a.syncApproving()
        b.syncApproving()
        a.syncOk()
        assertEquals(emptyList<String>(), a.names())
        assertEquals(emptyList<String>(), b.names())
    }

    @Test
    fun aFirstSyncThatFailsOrStopsKeepsRemovalsWaiting() {
        val a = device("a")
        repeat(200) { a.write("Bulk $it.md", "x".repeat(20_000)) }
        a.connect("Windows PC", createNew = true)
        await { a.session.refresh() }
        val id = a.idOf("Bulk 0.md")
        await { a.session.delete(id) }
        assertTrue("nothing has been synced yet", a.heldBy(Task.Delete))

        val away = File(root, "away")
        assertTrue(shared.renameTo(away))
        assertTrue(a.syncNow().status != SyncStatus.Done)
        onMain { a.session.dismissNotice() }
        await { a.session.delete(id) }
        assertTrue("a failed sync", a.heldBy(Task.Delete))
        shared.deleteRecursively()
        assertTrue(away.renameTo(shared))

        val limited = onMain { controller(a.paths, a.session, null, budgetMillis = 1uL) }
        assertEquals(SyncStatus.Cancelled, main { limited.syncNow() }.status)
        await { a.session.delete(id) }
        assertTrue("a stopped sync", a.heldBy(Task.Delete))
        assertEquals(200, a.names().size)
        onMain { limited.close() }

        val unlimited = onMain { controller(a.paths, a.session, null) }
        assertEquals(SyncStatus.Done, main { unlimited.syncNow() }.status)
        await { a.session.delete(id) }
        assertEquals(199, a.names().size)
        onMain { unlimited.close() }
    }

    @Test
    fun anUnreadableConnectionKeepsRemovalsWaiting() {
        val (a, _) = pair()
        a.write("Trip.md", "pack\n")
        a.syncOk()
        await { a.session.refresh() }
        val id = a.idOf("Trip.md")
        a.paths.syncSettings.writeText("not settings")

        val restarted = onMain { controller(a.paths, a.session, null) }
        await { a.session.delete(id) }
        assertTrue(a.heldBy(Task.Delete))
        assertEquals(listOf("Trip.md"), a.names())
        onMain { restarted.close() }
    }

    @Test
    fun theStoppedOnItsOwnMessageCountsWholeSeconds() {
        val messages = SyncMessages { id, values -> context.getString(id, *values) }
        assertEquals(context.getString(R.string.sync_stopped_itself_one_second), messages.stoppedOnItsOwn(0))
        assertEquals(context.getString(R.string.sync_stopped_itself, 121L), messages.stoppedOnItsOwn(120_004))
    }

    @Test
    fun syncThenDisconnectPublishesADeleteSoItStaysDeleted() {
        val (a, b) = pair()
        a.write("Gone.md", "going\n")
        a.write("Stay.md", "stay\n")
        a.syncOk()
        b.syncOk()
        await { a.session.refresh() }
        await { a.session.delete(a.session.notes.single { it.title == "Gone" }.id) }

        // Declining the deletion keeps the connection, also for the next sync.
        var result = main { a.sync.syncThenDisconnectNow() }
        assertEquals(result.message, SyncStatus.NeedsConfirmation, result.status)
        onMain { a.sync.declineDeletions() }
        assertNotNull(onMain { a.sync.settings })
        result = a.syncNow()
        result = main { a.sync.confirmNow(result.deletions!!) }
        assertEquals(result.message, SyncStatus.Done, result.status)
        assertNotNull(onMain { a.sync.settings })

        // Again with a new delete, this time approved.
        a.write("Gone2.md", "going too\n")
        a.syncOk()
        assertTrue(a.file("Gone2.md").delete())
        result = main { a.sync.syncThenDisconnectNow() }
        assertEquals(result.message, SyncStatus.NeedsConfirmation, result.status)
        result = main { a.sync.confirmNow(result.deletions!!) }
        assertEquals(result.message, SyncStatus.Done, result.status)
        assertNull(onMain { a.sync.settings })

        b.syncApproving()
        a.connect("Windows PC", createNew = false)
        a.syncOk()
        b.syncOk()
        assertEquals(listOf("Stay.md"), a.names())
        assertEquals(listOf("Stay.md"), b.names())
    }

    @Test
    fun syncThenDisconnectStaysConnectedWhenTheSyncFails() {
        val (a, _) = pair()
        a.write("Mine.md", "mine\n")
        a.syncOk()
        assertTrue(shared.renameTo(File(shared.path + "-away")))

        val result = main { a.sync.syncThenDisconnectNow() }

        assertTrue(result.message, result.status != SyncStatus.Done)
        assertTrue(result.message, result.message.startsWith(context.getString(R.string.sync_still_connected, "")))
        assertNotNull(onMain { a.sync.settings })
        assertTrue(a.paths.syncSettings.exists())
        assertEquals(listOf("Mine.md"), a.names())
    }

    @Test
    fun syncThenDisconnectStaysConnectedUntilAConflictIsDecided() {
        val (a, b) = pair()
        a.write("Both.md", "start\n")
        a.fill() // The copy is indexed now, so deleting it is a real deletion.
        a.syncOk()
        b.syncOk()
        a.write("Both.md", "from a\n")
        b.write("Both.md", "from b\n")
        b.syncOk()

        val result = main { a.sync.syncThenDisconnectNow() }

        assertTrue(
            result.message,
            result.message.startsWith(context.getString(R.string.sync_still_connected_conflicts, "")),
        )
        assertNotNull(onMain { a.sync.settings })

        // A missing file is not a decision: the conflict still counts.
        val conflict = main { a.sync.findConflicts() }!!.single()
        assertTrue(a.file(conflict.copyPath).delete())
        val again = main { a.sync.syncThenDisconnectNow() }
        assertTrue(
            again.message,
            again.message.startsWith(context.getString(R.string.sync_still_connected_conflicts, "")),
        )

        assertEquals(Resolution.Done, a.dismiss(main { a.sync.findConflicts() }!!.single()))
        val left = main { a.sync.syncThenDisconnectNow() }
        assertEquals(left.message, SyncStatus.Done, left.status)
        assertNull(onMain { a.sync.settings })
    }

    /** A device with one undecided conflict between Idea.md and its copy. */
    private fun conflicted(): Triple<Device, Device, Conflict> {
        val (a, b) = pair()
        a.write("Idea.md", "start\n")
        a.write("Other.md", "other\n")
        a.syncOk()
        b.syncOk()
        a.write("Idea.md", "from Windows\n")
        b.write("Idea.md", "from the Pixel\n")
        a.syncOk()
        b.syncOk()
        return Triple(a, b, main { b.sync.findConflicts() }!!.single())
    }

    /** Opens a conflict that offers no choice, then presses Dismiss. */
    private fun Device.dismiss(conflict: Conflict): Resolution {
        main { sync.review(conflict).join() }
        return main { sync.dismissNow() }
    }

    private fun Device.assertStillListed(conflict: Conflict) {
        assertEquals(conflict.copyPath, main { sync.findConflicts() }!!.single().copyPath)
        main { sync.review(conflict).join() }
        assertNull(onMain { sync.reviewing })
        assertNotNull(onMain { sync.incomplete })
    }

    @Test
    fun aConflictStaysListedWhenAFileIsGoneHere() {
        for (what in listOf("delete original", "rename original", "delete copy", "rename copy")) {
            shared.deleteRecursively()
            shared.mkdirs()
            val a = device("a-$what")
            val b = device("b-$what")
            a.connect("Windows PC", createNew = true)
            b.connect("Pixel 7", createNew = false)
            a.write("Idea.md", "start\n")
            a.write("Other.md", "other\n")
            a.syncOk()
            b.syncOk()
            a.write("Idea.md", "from Windows\n")
            b.write("Idea.md", "from the Pixel\n")
            a.syncOk()
            b.syncOk()
            val conflict = main { b.sync.findConflicts() }!!.single()
            val file = b.file(if (what.endsWith("copy")) conflict.copyPath else conflict.path)
            if (what.startsWith("delete")) {
                assertTrue(what, file.delete())
            } else {
                assertTrue(what, file.renameTo(b.file("Moved.md")))
            }

            b.assertStillListed(conflict)
            b.syncApproving()
            b.assertStillListed(conflict)
        }
    }

    @Test
    fun aConflictStaysListedWhenTheOtherDeviceDeletesTheOriginal() {
        val (a, b, conflict) = conflicted()
        a.syncOk()
        assertTrue(a.file("Idea.md").delete())
        a.syncApproving()
        b.syncApproving()

        assertFalse(b.file("Idea.md").exists())
        b.assertStillListed(conflict)
    }

    @Test
    fun dismissChangesNoFileAndANewFileAtTheCopyPathListsItAgain() {
        val (_, b, conflict) = conflicted()
        // Both files are there, so there is a choice to make and no dismissing.
        main { b.sync.review(conflict).join() }
        assertNull(onMain { b.sync.incomplete })
        onMain { b.sync.decideLater() }
        assertTrue(b.file("Idea.md").delete())
        val before = b.names().associateWith { hash(b.file(it)) }

        assertEquals(Resolution.Done, b.dismiss(conflict))

        assertEquals(0, main { b.sync.findConflicts() }!!.size)
        assertEquals(before, b.names().associateWith { hash(b.file(it)) })
        assertFalse("decisions hold no note text", b.paths.conflictDecisions.readText().contains("from the Pixel"))

        b.write(conflict.copyPath, "something else\n")
        assertEquals(1, main { b.sync.findConflicts() }!!.size)
    }

    @Test
    fun aChoiceHoldsOnlyWhileTheCopyPathStaysAsItWas() {
        val (_, b, conflict) = conflicted()
        main { b.sync.review(conflict).join() }
        assertEquals(Resolution.Done, main { b.sync.resolveNow(ConflictChoice.KeepOther) })
        assertEquals(0, main { b.sync.findConflicts() }!!.size)

        b.write(conflict.copyPath, "back again\n")

        assertEquals(1, main { b.sync.findConflicts() }!!.size)
    }

    @Test
    fun aNewConflictAtTheSamePathsShowsAgainEvenWithTheSameCopy() {
        val (_, b, conflict) = conflicted()
        val record = ConflictInfo(conflict.path, conflict.copyPath, false)
        main { b.sync.review(conflict).join() }
        assertEquals(Resolution.Done, main { b.sync.resolveNow(ConflictChoice.KeepBoth) })
        assertEquals(0, ConflictDecisions.waiting(b.paths, listOf(record)).size)

        // PSC adds a record for every conflict and removes none.
        assertEquals(1, ConflictDecisions.waiting(b.paths, listOf(record, record)).size)
        // A copy it has not written yet always waits, and cannot be dismissed.
        assertEquals(1, ConflictDecisions.waiting(b.paths, listOf(record.copy(pending = true))).size)
        assertEquals(Resolution.Changed, b.dismiss(conflict.copy(pending = true)))
        assertNull(onMain { b.sync.reviewing })
    }

    @Test
    fun unreadableDecisionsCountEveryConflict() {
        val (_, b, conflict) = conflicted()
        main { b.sync.review(conflict).join() }
        assertEquals(Resolution.Done, main { b.sync.resolveNow(ConflictChoice.KeepBoth) })
        b.paths.conflictDecisions.writeText("not json")

        assertEquals(1, main { b.sync.findConflicts() }!!.size)
        val result = main { b.sync.syncThenDisconnectNow() }
        assertTrue(
            result.message,
            result.message.startsWith(context.getString(R.string.sync_still_connected_conflicts, "")),
        )
        assertNotNull(onMain { b.sync.settings })
    }

    @Test
    fun unreadableRecordsAreNeverTreatedAsNoConflicts() {
        val (_, b, _) = conflicted()
        onMain { b.sync.close() }
        val states = b.paths.pscData.walkTopDown().filter { it.isFile && ".sqlite" in it.name }.toList()
        assertTrue(states.isNotEmpty())
        states.forEach { it.writeText("not a database, long enough to be read as a header ".padEnd(8192, 'x')) }
        val restarted = onMain { controller(b.paths, b.session, null) }

        assertNull(main { restarted.findConflicts() })
        val result = main { restarted.syncThenDisconnectNow() }
        assertTrue(result.message, result.status != SyncStatus.Done)
        assertNotNull(onMain { restarted.settings })
        onMain { restarted.close() }
    }

    @Test
    fun aSyncWithUnknownConflictsStaysConnected() {
        val (a, _) = pair()
        val done = a.syncOk()

        val reason = onMain { a.sync.whyStillConnected(done.copy(conflictsUnknown = true)) }

        assertTrue(reason, reason!!.startsWith(context.getString(R.string.sync_still_connected_unchecked, "")))
        assertNull(onMain { a.sync.whyStillConnected(done) })
    }

    @Test
    fun syncThenDisconnectStaysConnectedWhenTheSyncIsStopped() {
        val (a, _) = pair()
        repeat(200) { a.write("Bulk %03d.md".format(it), "x".repeat(20_000)) }
        val hurried = onMain { controller(a.paths, a.session, null, 1uL) }

        val result = main { hurried.syncThenDisconnectNow() }

        assertEquals(result.message, SyncStatus.Cancelled, result.status)
        assertEquals(
            context.getString(
                R.string.sync_still_connected,
                context.getString(R.string.sync_stopped_itself_one_second),
            ),
            result.message,
        )
        assertNotNull(onMain { hurried.settings })
        assertTrue(a.paths.syncSettings.exists())
        onMain { hurried.close() }
    }

    /** Simulated: the folder route cannot produce an incomplete listing. */
    @Test
    fun anIncompleteSyncIsNotTreatedAsSent() {
        val (a, _) = pair()
        val done = a.syncOk()
        assertNull(onMain { a.sync.whyStillConnected(done) })
        assertTrue(onMain { a.sync.sawEverything(done) })

        val report = done.report!!
        for (incomplete in listOf(report.copy(incompleteListing = true), report.copy(staleFullReconcile = true))) {
            val reason = onMain { a.sync.whyStillConnected(done.copy(report = incomplete)) }
            assertTrue(reason, reason!!.startsWith(context.getString(R.string.sync_still_connected, "")))
            // D-030 (no delete or rename) and D-027 (a copy is held) release only on a sync that saw everything.
            assertFalse(incomplete.toString(), onMain { a.sync.sawEverything(done.copy(report = incomplete)) })
        }
    }

    /**
     * PSC keeps what was last synced across a disconnect, so a delete that was
     * never synced travels after reconnecting.
     */
    @Test
    fun aDeleteNotSyncedBeforeDisconnectingStaysDeleted() {
        val (a, b) = pair()
        a.write("Gone.md", "maybe\n")
        a.write("Stay.md", "stay\n")
        a.syncOk()
        b.syncOk()

        await { a.session.refresh() }
        await { a.session.delete(a.session.notes.single { it.title == "Gone" }.id) }
        assertEquals(SyncStatus.Done, main { a.sync.disconnectNow() }.status)
        b.syncOk()
        assertEquals("a disconnected delete goes nowhere", 2, b.names().size)

        a.connect("Windows PC", createNew = false)
        // Half of this small library, so it asks before the delete travels.
        val asked = a.syncNow()
        assertEquals(asked.message, SyncStatus.NeedsConfirmation, asked.status)
        val approved = main { a.sync.confirmNow(asked.deletions!!) }
        assertEquals(approved.message, SyncStatus.Done, approved.status)
        b.syncApproving()

        assertEquals(listOf("Stay.md"), a.names())
        assertEquals(listOf("Stay.md"), b.names())
    }

    @Test
    fun aDuplicateIdAfterARestartStillActsOnTheRightFile() {
        val head = "---\nid: 33333333-3333-3333-3333-333333333333\n---\n"
        val (a, b) = pair()
        a.write("Idea.md", head + "start\n")
        a.syncOk()
        b.syncOk()
        a.write("Idea.md", head + "from Windows\n")
        b.write("Idea.md", head + "from the Pixel\n")
        a.syncOk()
        b.syncOk()
        onMain { b.sync.close() }

        val restarted = device("b")
        val conflict = main { restarted.sync.findConflicts() }!!.single()
        main { restarted.sync.review(conflict).join() }
        val shown = onMain { restarted.sync.reviewing }!!
        assertEquals(head + "from Windows\n", shown.original.text)
        assertEquals(head + "from the Pixel\n", shown.copy.text)

        assertEquals(Resolution.Done, main { restarted.sync.resolveNow(ConflictChoice.KeepThisDevice) })
        assertEquals(listOf("Idea.md"), restarted.names())
        assertEquals(head + "from the Pixel\n", restarted.read("Idea.md"))
    }

    /** A sign-in that is waiting on the network when the user gives up. */
    private class StalledServices : PlatformServices {
        val entered = CountDownLatch(1)
        val go = CountDownLatch(1)

        override fun isOffline(): Boolean {
            entered.countDown()
            go.await(30, TimeUnit.SECONDS)
            return true
        }

        override fun loadGithubCredential(connection: String): CredentialLookup = CredentialLookup.Missing

        override fun saveGithubCredential(connection: String, credential: GitHubCredential) = true

        override fun deleteGithubCredential(connection: String) = true
    }

    @Test
    fun aCancelledConnectLeavesNothingConnected() {
        val services = StalledServices()
        val a = device("a", services)
        val form = SyncSettings(owner = "example-owner", repository = "example-repo", clientId = "example-id")

        val result = runBlocking {
            val attempt = async(Dispatchers.Main) { a.sync.connectNow(form, createNew = false) }
            assertTrue(services.entered.await(30, TimeUnit.SECONDS))
            onMain { a.sync.cancelConnect() }
            withTimeout(30_000) { attempt.await() }
        }
        services.go.countDown()

        assertEquals(result.message, SyncStatus.Cancelled, result.status)
        assertNull(onMain { a.sync.settings })
        assertFalse(a.paths.syncSettings.exists())
        assertFalse(onMain { a.sync.connecting })
    }

    /** Simulated: no real sign-in expires here. */
    @Test
    fun anExpiredSignInAsksToSignInAgain() {
        val a = device("a")

        val result = a.sync.failure(PscException.AuthExpired())

        assertEquals(SyncStatus.SignInAgain, result.status)
    }

    /** A store that says "offline", so GitHub is never contacted. */
    private class OfflineServices : PlatformServices {
        var loads = 0

        override fun isOffline() = true

        override fun loadGithubCredential(connection: String): CredentialLookup {
            loads++
            return CredentialLookup.Available(GitHubCredential(SENTINEL, SENTINEL, null))
        }

        override fun saveGithubCredential(connection: String, credential: GitHubCredential) = true

        override fun deleteGithubCredential(connection: String) = true
    }

    @Test
    fun offlineGitHubSaysSoAndLeaksNothing() {
        val services = OfflineServices()
        val a = device("a", services)
        a.write("Mine.md", "mine\n")
        val form = SyncSettings(owner = "example-owner", repository = "example-repo", clientId = "example-id")
        assertEquals("nothing happens before Connect", 0, services.loads)

        val result = main { a.sync.connectNow(form, createNew = false) }

        assertEquals(context.getString(R.string.sync_offline), result.message)
        assertNull(onMain { a.sync.settings })
        assertEquals("mine\n", a.read("Mine.md"))
        a.paths.root.walkTopDown().filter { it.isFile }.forEach {
            assertFalse(it.name, SENTINEL in it.readBytes().toString(Charsets.ISO_8859_1))
        }
    }

    @Test
    fun noErrorMessageRepeatsWhatAnErrorCarries() {
        val messages = SyncMessages { id, values -> context.getString(id, *values) }
        val variants = PscException::class.java.declaredClasses
            .filter { PscException::class.java.isAssignableFrom(it) }
        assertTrue(variants.size.toString(), variants.size > 20)
        variants.forEach { variant ->
            val constructor = variant.declaredConstructors.filterNot { it.isSynthetic }.single()
            constructor.isAccessible = true
            val arguments = constructor.parameterTypes.map { type ->
                when (type) {
                    String::class.java -> SENTINEL
                    Long::class.javaPrimitiveType -> 0L
                    Int::class.javaPrimitiveType -> 0
                    Boolean::class.javaPrimitiveType -> false
                    else -> null
                }
            }
            val error = constructor.newInstance(*arguments.toTypedArray<Any?>()) as PscException
            val message = messages.describe(error)
            assertFalse(variant.simpleName, SENTINEL in message)
            assertTrue(variant.simpleName, message.isNotEmpty())
        }
    }

    private companion object {
        const val FILLER = 8
        const val SENTINEL = "sentinel-token-7f3a"
    }
}
