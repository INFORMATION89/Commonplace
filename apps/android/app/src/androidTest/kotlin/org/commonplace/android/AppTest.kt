package org.commonplace.android

import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import androidx.lifecycle.Lifecycle
import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import uniffi.psc_ffi.SyncCancellation
import uniffi.psc_ffi.uniffiEnsureInitialized

/** The installed app itself. */
@RunWith(AndroidJUnit4::class)
class AppTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val app = context.applicationContext as CommonplaceApp

    /** Sync needs these two. Nothing more was asked for. */
    @Test
    fun itAsksOnlyForTheAccessSyncNeeds() {
        val requested = context.packageManager
            .getPackageInfo(context.packageName, PackageManager.GET_PERMISSIONS)
            .requestedPermissions.orEmpty().toList()
        assertEquals(
            listOf("android.permission.ACCESS_NETWORK_STATE", "android.permission.INTERNET"),
            requested.filter { it.startsWith("android.permission.") }.sorted(),
        )
    }

    @Test
    fun androidBackupIsOffAndNotesLiveWhereBackupNeverLooks() {
        assertEquals(0, context.applicationInfo.flags and ApplicationInfo.FLAG_ALLOW_BACKUP)
        ActivityScenario.launch(MainActivity::class.java).use {
            waitFor("the library folder") { AppPaths(context.noBackupFilesDir).library.isDirectory }
        }
        assertTrue(context.noBackupFilesDir.path.endsWith("no_backup"))
    }

    @Test
    fun leavingTheScreenSavesTheOpenNote() {
        val paths = AppPaths(context.noBackupFilesDir)
        ActivityScenario.launch(MainActivity::class.java).use { activity ->
            val session = app.session
            await { session.newNote() }
            val title = onMain { session.open!!.title }
            val marker = "left the screen ${System.nanoTime()}"
            session.type(marker)
            activity.moveToState(Lifecycle.State.CREATED) // ON_STOP.
            assertTrue(paths.note("$title.md").bytesAsText().endsWith(marker))
            activity.moveToState(Lifecycle.State.RESUMED)
            await { session.delete(session.open!!.id) }
        }
    }

    /** The sync library loads and answers. SyncTest exercises it. */
    @Test
    fun theSyncLibraryLoads() {
        uniffiEnsureInitialized()
        SyncCancellation().use { it.cancel() }
    }
}
