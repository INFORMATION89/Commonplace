package org.commonplace.android

import android.system.ErrnoException
import android.system.Os
import android.util.AtomicFile
import java.io.File
import java.io.IOException
import java.security.GeneralSecurityException
import java.security.KeyStore
import java.util.Base64

/**
 * PSC's connection library looks for certificate authorities only where desktop
 * Linux keeps them. It finds none on Android, so every secure connection fails
 * and PSC reports "offline" (D-024). The library also reads `SSL_CERT_FILE`, so
 * we hand it Android's own system authorities. Certificate checks stay on.
 *
 * Remove this when PSC checks certificates the Android way
 * (`rustls-platform-verifier`): see "Known PSC problem on Android" in
 * docs/PSC_SDK.md.
 */
object TrustedRoots {
    private var installed = false

    /**
     * Writes the file afresh once per process, before the first connection, so an
     * older copy is never used. [file] must stay readable. False means there is
     * no secure connection to be had; the next call tries again.
     */
    @Synchronized
    fun install(file: File): Boolean {
        if (installed) return true
        try {
            write(file)
            Os.setenv("SSL_CERT_FILE", file.path, true)
            installed = true
        } catch (_: IOException) {
            return false
        } catch (_: GeneralSecurityException) {
            return false
        } catch (_: ErrnoException) {
            return false
        }
        return true
    }

    /**
     * The system authorities Android trusts now: one the user has switched off is
     * left out, and so are user-added ones, which apps do not trust by default.
     */
    private fun systemAuthorities(): List<ByteArray> {
        val store = KeyStore.getInstance("AndroidCAStore").apply { load(null) }
        return store.aliases().asSequence()
            .filter { it.startsWith("system:") }
            .map { store.getCertificate(it).encoded }
            .toList()
    }

    /** Throws rather than leave a file that is empty, partial or out of date. */
    fun write(file: File, authorities: List<ByteArray> = systemAuthorities()) {
        if (authorities.isEmpty()) throw IOException("No certificate authorities")
        val encoder = Base64.getMimeEncoder(64, "\n".toByteArray())
        val pem = authorities.joinToString("") {
            "-----BEGIN CERTIFICATE-----\n${encoder.encodeToString(it)}\n-----END CERTIFICATE-----\n"
        }.toByteArray(Charsets.US_ASCII)
        file.parentFile?.mkdirs()
        val target = AtomicFile(file)
        val output = target.startWrite()
        try {
            output.write(pem)
            target.finishWrite(output)
        } catch (error: IOException) {
            target.failWrite(output)
            throw error
        }
        // finishWrite only logs its own failures, so look at what is there now.
        if (!file.readBytes().contentEquals(pem)) throw IOException("Certificate file not written")
    }
}
