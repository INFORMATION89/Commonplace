package org.commonplace.android

import android.system.Os
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.psc.android.KeyStoreServices
import uniffi.psc_ffi.PlatformServices
import java.io.File
import java.io.IOException
import java.security.cert.CertificateFactory

@RunWith(AndroidJUnit4::class)
class SecureConnectionTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext

    @Test
    fun androidsCertificateAuthoritiesAreHandedToPsc() {
        val file = testPaths().trustedRoots

        TrustedRoots.write(file)

        val certificates = file.inputStream().use {
            CertificateFactory.getInstance("X.509").generateCertificates(it)
        }
        // Android ships well over this many; none at all is the bug this guards.
        assertTrue("${certificates.size} certificates", certificates.size > 50)
    }

    @Test
    fun noAuthoritiesIsAFailureAndLeavesNoEmptyFile() {
        val file = testPaths().trustedRoots

        assertThrows(IOException::class.java) { TrustedRoots.write(file, emptyList()) }

        assertFalse(file.exists())
    }

    @Test
    fun anOlderFileIsReplacedNotAddedTo() {
        val file = testPaths().trustedRoots
        file.parentFile!!.mkdirs()
        file.writeText("an older copy")

        TrustedRoots.write(file, listOf(byteArrayOf(1, 2, 3)))

        assertEquals("-----BEGIN CERTIFICATE-----\nAQID\n-----END CERTIFICATE-----\n", file.readText())
    }

    @Test
    fun aWriteThatFailsIsReported() {
        val blocked = File(testPaths().root, "in-the-way").also {
            it.parentFile!!.mkdirs()
            it.writeText("a file where a folder is needed")
        }

        assertThrows(IOException::class.java) {
            TrustedRoots.write(File(blocked, "roots.pem"), listOf(byteArrayOf(1)))
        }
    }

    @Test
    fun theFileIsKeptWhereBackupNeverLooks() {
        val kept = AppPaths(context.noBackupFilesDir).trustedRoots

        assertTrue(kept.canonicalPath.startsWith(context.noBackupFilesDir.canonicalPath + File.separator))
    }

    @Test
    fun withoutASecureConnectionConnectingSaysSoNotOffline() {
        val paths = testPaths()
        val session = NotesSession(paths).start()
        val sync = onMain {
            controller(paths, session, KeyStoreServices(context, "commonplace-probe")) { false }
        }
        val form = SyncSettings(owner = "example", repository = "example", clientId = "Iv1.0000000000000000")

        // Stops before PSC is asked to connect, so nothing reaches the network.
        val result = runBlocking {
            withTimeout(60_000) { withContext(Dispatchers.Main) { sync.connectNow(form, createNew = false) } }
        }

        assertEquals(SyncStatus.Problem, result.status)
        assertEquals(context.getString(R.string.sync_no_secure_connection), result.message)
        assertNull(onMain { sync.settings })
    }

    @Test
    fun connectingPointsTheProcessAtThem() {
        val paths = testPaths()
        val shared = File(paths.root, "shared").also { it.mkdirs() }
        val session = NotesSession(paths, testSharedFolders = listOf(shared)).start()
        val sync = onMain { controller(paths, session, null) }
        val form = SyncSettings(deviceLabel = "Test", sharedFolder = shared.path)

        runBlocking {
            withTimeout(60_000) { withContext(Dispatchers.Main) { sync.connectNow(form, createNew = true) } }
        }

        // Set once per process, so an earlier test's folder may be the one named.
        val used = Os.getenv("SSL_CERT_FILE")
        assertNotNull(used)
        assertEquals(paths.trustedRoots.name, File(used!!).name)
    }

    /**
     * Reaches github.com with a made-up client ID, so it signs in to nothing.
     * It needs the network and only runs with `-e liveNetwork true`.
     */
    @Test
    fun aRealSecureConnectionIsNotReportedAsOffline() {
        assumeTrue(InstrumentationRegistry.getArguments().getString("liveNetwork") == "true")
        val paths = testPaths()
        val session = NotesSession(paths).start()
        val sync = onMain { controller(paths, session, KeyStoreServices(context, "commonplace-probe")) }
        val form = SyncSettings(owner = "example", repository = "example", clientId = "Iv1.0000000000000000")

        val result = runBlocking {
            withTimeout(60_000) { withContext(Dispatchers.Main) { sync.connectNow(form, createNew = false) } }
        }

        android.util.Log.i("CommonplaceProbe", result.message)
        assertNotEquals(context.getString(R.string.sync_offline), result.message)
    }

    private fun controller(
        paths: AppPaths,
        session: NotesSession,
        services: PlatformServices?,
        secureSetup: (File) -> Boolean = TrustedRoots::install,
    ) = SyncController(paths, session, services, secureSetup = secureSetup) { id, values ->
        context.getString(id, *values)
    }
}
