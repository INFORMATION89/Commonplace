package org.commonplace.android

import android.app.Application

class CommonplaceApp : Application() {
    /** One per process: the core allows one open library per data folder. */
    val session: NotesSession by lazy { NotesSession(AppPaths(noBackupFilesDir)) }
}
