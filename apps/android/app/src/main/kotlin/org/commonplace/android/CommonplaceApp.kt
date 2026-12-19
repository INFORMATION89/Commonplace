package org.commonplace.android

import android.app.Application
import java.io.File

open class CommonplaceApp : Application() {
    protected open val starter: ((File) -> Unit)? = null

    private val pageEditor get() = packageName.endsWith(".a2")

    /** One per process: the core allows one open library per data folder. */
    val session: NotesSession by lazy { NotesSession(AppPaths(noBackupFilesDir), starter = starter, pageEditor = pageEditor) }
}
