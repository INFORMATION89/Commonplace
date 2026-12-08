package org.commonplace.android

import android.system.Os
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.psc.android.KeyStoreServices
import uniffi.psc_ffi.PlatformServices
import java.io.File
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

    private fun controller(paths: AppPaths, session: NotesSession, services: PlatformServices?) =
        SyncController(paths, session, services) { id, values -> context.getString(id, *values) }
}
