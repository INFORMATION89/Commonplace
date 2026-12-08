package org.commonplace.android

import android.app.Application
import org.psc.android.KeyStoreServices

class CommonplaceApp : Application() {
    /** One per process: the core allows one open library per data folder. */
    val session: NotesSession by lazy { NotesSession(paths) }

    /** Does nothing on the network until the user asks. */
    val sync: SyncController by lazy {
        SyncController(
            paths,
            session,
            KeyStoreServices(this, AppConfig.CREDENTIAL_NAMESPACE),
            text = ::getString,
        )
    }

    private val paths by lazy { AppPaths(noBackupFilesDir) }
}
