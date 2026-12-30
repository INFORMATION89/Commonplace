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

    /** The most notes the list of a mention offers. The same as on the Mac. */
    const val MENTION_MATCHES = 50

    /** The longest title a shared note is given. */
    const val SHARED_TITLE_LENGTH = 60

    const val LIBRARY_FOLDER = "Library"
    const val STATE_FOLDER = "State"
    const val RECOVERED_FOLDER = "recovered"

    const val SYNC_APP_ID = "commonplace"
    const val SYNC_APP_NAME = "Commonplace"
    const val SYNC_FOLDER_NAME = "Commonplace"
    val SYNC_FORMAT = 1u
    const val DEFAULT_DEVICE_LABEL = "Android"
    const val CREDENTIAL_NAMESPACE = "org.commonplace.android"
    val SYNC_BUDGET_MILLIS = 120_000uL

    /** The longest the app waits for a sync to stop when it is put away. */
    const val SYNC_STOP_WAIT_MILLIS = 5_000L
    val SYNC_EXTENSIONS = listOf(".md")

    // The list replaces PSC's own, so its six are repeated before ours.
    val SYNC_IGNORED_NAMES =
        listOf(".DS_Store", "Thumbs.db", "desktop.ini", "*.tmp", "*.partial", "~$*", ".cp-tmp-*")
}

/**
 * Where things live under [root], which must be a folder Android never backs up
 * or transfers (`Context.noBackupFilesDir`). Notes and private data are kept in
 * separate folders.
 */
class AppPaths(base: File) {
    // PSC's file lock only accepts paths with no links left in them.
    val root: File = base.canonicalFile
    val library = File(root, AppConfig.LIBRARY_FOLDER)
    val state = File(root, AppConfig.STATE_FOLDER)
    val recovered = File(state, AppConfig.RECOVERED_FOLDER)

    /** The conflict copies a finished sync has seen: paths and counts only. */
    val seenCopies = File(state, "sync-copies.json")

    /** PSC's private data. Never synced; same storage as the library. */
    val pscData = File(state, "psc")

    /** The repository and sign-in settings the user chose. */
    val syncSettings = File(state, "sync.json")

    /** Android's certificate authorities, written for PSC. Not private data. */
    val trustedRoots = File(state, "trusted-roots.pem")

    /** Optional developer file that prefills the connect screen. */
    val syncDefaults = File(state, "sync-defaults.json")

    /** What the user decided about conflicts: paths and hashes only. */
    val conflictDecisions = File(state, "sync-decisions.json")
}
