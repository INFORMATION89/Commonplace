package org.commonplace.android

import android.app.Application
import org.psc.android.KeyStoreServices
import java.io.File

open class CommonplaceApp : Application() {
    protected open val starter: ((File) -> Unit)? = null

    private val pageEditor get() = packageName.endsWith(".a2")

    private val paths by lazy { AppPaths(noBackupFilesDir) }

    /** One per process: the core allows one open library per data folder. */
    val session: NotesSession by lazy { NotesSession(paths, starter = starter, pageEditor = pageEditor) }

    /** Does nothing on the network until the user asks. */
    val sync: SyncController by lazy {
        SyncController(
            paths,
            session,
            KeyStoreServices(this, AppConfig.CREDENTIAL_NAMESPACE),
            text = ::getString,
        )
    }
}
