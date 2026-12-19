package org.commonplace.android

import java.io.File

/** Every adjustable value of the app that is not a version, a string or a size. */
object AppConfig {
    /** Idle time after typing before the note is saved. The same as on Windows. */
    const val AUTOSAVE_DELAY_MILLIS = 800L

    /** The longest the app holds back being put away while the last save runs. */
    const val STOP_SAVE_WAIT_MILLIS = 3_000L

    /** Pause in typing before a search runs. One search reads every note. */
    const val SEARCH_DELAY_MILLIS = 250L

    const val LIBRARY_FOLDER = "Library"
    const val STATE_FOLDER = "State"
    const val RECOVERED_FOLDER = "recovered"
}

/**
 * Where things live under [root], which must be a folder Android never backs up
 * or transfers (`Context.noBackupFilesDir`). Notes and private data are kept in
 * separate folders.
 */
class AppPaths(val root: File) {
    val library = File(root, AppConfig.LIBRARY_FOLDER)
    val state = File(root, AppConfig.STATE_FOLDER)
    val recovered = File(state, AppConfig.RECOVERED_FOLDER)
}
