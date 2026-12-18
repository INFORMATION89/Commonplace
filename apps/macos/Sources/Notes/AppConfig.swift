import Foundation

/// The app's configurable values: every name, limit and timing lives here.
enum AppConfig {
    /// The one library this build uses (docs/specs/EDITOR_HOST.md, "Evaluation storage").
    static let appName = "Commonplace Evaluation"
    static let bundleIdentifier = "org.commonplace.mac.evaluation"
    static let dataFolderName = "Commonplace Evaluation"
    /// Folders of other builds. This build never opens them, whatever it is told.
    static let otherFolderNames: Set<String> = ["Commonplace", "Commonplace M1 Preview"]

    /// Environment variable that moves all app data, for testing.
    static let dataDirectoryVariable = "COMMONPLACE_DATA_DIR"
    static let libraryFolderName = "Library"
    static let stateFolderName = "State"
    static let recoveredFolderName = "recovered"
    static let logFolderName = "logs"

    /// Typing must pause this long before the note is saved...
    static let autosavePause: Duration = .milliseconds(800)
    /// ...and while typing goes on, a save still happens this long after the first unsaved change.
    static let autosaveLongest: Duration = .seconds(10)
    /// How long the page has to answer before it counts as not answering.
    static let pageAnswer: Duration = .seconds(5)
    /// How long a page that has not finished loading is waited for before a call to it gives up.
    static let pageLoad: Duration = .seconds(20)
    /// How long the message after deleting a note, with its Undo, stays up.
    static let undoMessage: Duration = .seconds(10)
    /// How many times leaving a note saves again when the page says it holds something newer.
    static let leaveAttempts = 8
    /// How long a search waits for typing to pause.
    static let searchPause: Duration = .milliseconds(250)

    /// The page's address for pictures. It reads only the attachments folder.
    static let attachmentScheme = "commonplace-attachment"
    static let attachmentHost = "library"
    static let attachmentFolder = "attachments"

    /// Where the last open note and place are kept (this Mac only, never in the library).
    static let lastPlaceKey = "lastPlace"
    /// Sidebar: the days that "Previous 7 Days" and "Previous 30 Days" reach back.
    static let recentDays = (week: 7, month: 30)

    /// Where the window remembers which of its columns are hidden.
    static let hiddenSidebarKey = "library.sidebarHidden"
    static let hiddenNoteListKey = "library.noteListHidden"
    /// The name the window's three columns are remembered under (the system keeps their widths under it).
    static let columnsAutosaveName = "library.columns"
    /// The places in the page that close with Escape before Escape means "go to the list".
    static let pagePopupIDs = ["sheet", "palette", "tools", "linkform"]
    /// How many notes the command palette lists below the commands.
    static let paletteNotes = 6
    /// The save-state words the window's title keeps room for, so it does not shift between them.
    static let stateWords = ["Saved", "Edited"]
    /// What a note without a name is called in the window's title.
    static let untitledName = "Untitled"
    /// The preference WebKit reads for "Check Spelling While Typing".
    static let spellCheckKey = "WebContinuousSpellCheckingEnabled"
}
