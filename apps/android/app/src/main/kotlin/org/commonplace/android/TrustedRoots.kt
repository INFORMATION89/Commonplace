package org.commonplace.android

import android.system.Os
import android.util.AtomicFile
import java.io.File
import java.io.IOException
import java.security.KeyStore
import java.util.Base64

/**
 * PSC's connection library looks for certificate authorities only where desktop
 * Linux keeps them. It finds none on Android, so every secure connection fails
 * and PSC reports "offline" (D-024). The library also reads `SSL_CERT_FILE`, so
 * we hand it Android's own system authorities. Certificate checks stay on.
 */
object TrustedRoots {
    private var installed = false

    /** Once per process, before the first connection. [file] must stay readable. */
    @Synchronized
    fun install(file: File) {
        if (installed) return
        try {
            write(file)
            Os.setenv("SSL_CERT_FILE", file.path, true)
            installed = true
        } catch (_: IOException) {
            // PSC then fails to connect, and the next attempt tries again.
        }
    }

    /**
     * The system authorities Android trusts now: one the user has switched off is
     * left out, and so are user-added ones, which apps do not trust by default.
     */
    fun write(file: File) {
        val store = KeyStore.getInstance("AndroidCAStore").apply { load(null) }
        val encoder = Base64.getMimeEncoder(64, "\n".toByteArray())
        val pem = store.aliases().asSequence()
            .filter { it.startsWith("system:") }
            .joinToString("") { alias ->
                val encoded = encoder.encodeToString(store.getCertificate(alias).encoded)
                "-----BEGIN CERTIFICATE-----\n$encoded\n-----END CERTIFICATE-----\n"
            }
        file.parentFile?.mkdirs()
        val target = AtomicFile(file)
        val output = target.startWrite()
        try {
            output.write(pem.toByteArray(Charsets.US_ASCII))
            target.finishWrite(output)
        } catch (error: IOException) {
            target.failWrite(output)
            throw error
        }
    }
}
