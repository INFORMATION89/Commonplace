import Foundation

/// The app's configurable values: every name, limit and timing lives here.
enum AppConfig {
    /// The most notes a mention's list offers; typing narrows it.
    static let mentionMatches = 50
    /// The one library this build uses (docs/specs/EDITOR_HOST.md, "Evaluation storage").
    static let appName = "Commonplace Evaluation"
    static let bundleIdentifier = "org.commonplace.mac.evaluation"
    static let dataFolderName = "Commonplace Evaluation"
    /// Shown in the About window.
    static let aboutNote =
        "Evaluation library. Kept on this Mac, separate from any other version of Commonplace."
    /// Folders of other builds. This build never opens them, whatever it is told.
    static let otherFolderNames: Set<String> = ["Commonplace", "Commonplace M1 Preview"]

    /// Environment variable that moves all app data, for testing.
    static let dataDirectoryVariable = "COMMONPLACE_DATA_DIR"
    static let libraryFolderName = "Library"
    static let stateFolderName = "State"
    static let recoveredFolderName = "recovered"
    /// Quick Sticky text not yet in a note, under the State folder.
    static let draftFolderName = "drafts"

    static let remindersKey = (
        allowed: "reminders.allowed", content: "reminders.showContent", time: "reminders.defaultMinutes",
        sound: "reminders.sound", snoozed: "reminders.snoozed", overrides: "reminders.overrides",
        homes: "reminders.homes"
    )
    /// Trial: in a list across books (All Notes, a binder, a search), a note's title takes its book's cover color. Off, the
    /// titles are plain; nothing else depends on it.
    static let colorsTitlesByBook = true
    /// Whether the Completed section of Tasks is open.
    static let completedTasksKey = "tasks.completedExpanded"
    static let showsCompletedKey = "tasks.showsCompleted"
    static let taskSortKey = "tasks.sort"
    static let taskSortReversedKey = "tasks.sortReversed"
    static let reminderDefaultMinutes = 9 * 60
    static let snoozeHours = (evening: 18, morning: 9)
    /// macOS keeps no more than this many waiting notifications for an app.
    static let pendingAlerts = 64
    /// Saves arriving within this share one rebuild of the waiting reminders.
    static let reminderSyncPause: Duration = .seconds(2)
    /// The Quick Sticky system-wide shortcut.
    static let quickShortcutKey = "quickSticky.shortcut"
    static let logFolderName = "logs"

    /// Typing must pause this long before the note is saved...
    static let autosavePause: Duration = .milliseconds(800)
    /// ...and while typing goes on, a save still happens this long after the first unsaved change.
    static let autosaveLongest: Duration = .seconds(10)
    /// How long the page has to answer before it counts as not answering.
    static let pageAnswer: Duration = .seconds(5)
    /// How long a page that has not finished loading is waited for before a call to it gives up.
    static let pageLoad: Duration = .seconds(20)
    /// How long a message stays up, by kind: a brief word, the Undo after a delete, and a problem the person should read.
    static let briefMessage: Duration = .seconds(3)
    static let undoMessage: Duration = .seconds(10)
    static let problemMessage: Duration = .seconds(15)
    /// How often a held message checks that the pointer is still over it.
    static let holdCheck: Duration = .milliseconds(500)
    /// How many times leaving a note saves again when the page says it holds something newer.
    static let leaveAttempts = 8
    /// How many passes quitting saves both editors, so typing during a save is saved by the next.
    static let quitPasses = 3
    /// How long a search waits for typing to pause.
    static let searchPause: Duration = .milliseconds(250)

    /// The page's address for pictures. It reads only the attachments folder.
    static let attachmentScheme = "commonplace-attachment"
    static let attachmentHost = "library"
    static let attachmentFolder = "attachments"
    /// The app's own folder in the library, and the explicit binder/book roles inside it.
    static let appFolder = ".commonplace"
    static let rolesFile = "roles.json"
    /// Kept only while a folder move is unfinished.
    static let pendingMoveFile = "pending-move.json"

    // MARK: Sync (values shared with the other apps: docs/specs/SYNC_CONTRACT.md)

    static let pscFolderName = "psc"
    static let syncSettingsFile = "sync.json"
    static let syncDefaultsFile = "sync-defaults.json"
    static let syncDecisionsFile = "sync-decisions.json"
    static let syncCopiesFile = "sync-copies.json"
    static let syncAppID = "commonplace"
    static let syncAppName = "Commonplace"
    static let syncFolderName = "commonplace"
    static let syncFormat: UInt32 = 1
    static let appVersion = "0.1.0"
    static let defaultDeviceLabel = "Mac"
    static let syncBudgetMilliseconds: UInt64 = 120_000
    /// How long quitting or disconnecting waits for PSC to stop safely.
    static let syncStopTimeout: Duration = .seconds(10)
    static let syncExtensions = [".md"]
    static let syncIgnoredNames = [
        ".DS_Store", "Thumbs.db", "desktop.ini", "~$*", "*.tmp", ".~lock.*", ".cp-tmp-*",
    ]
    /// The one file synced besides notes, relative to the library.
    static var syncExtraFile: String { "\(appFolder)/\(rolesFile)" }
    /// Each device's file of last edited dates (9.12): the folder synced besides the notes.
    static var syncDatesFolder: String { "\(appFolder)/dates" }
    static let syncDatesFormat = 1
    /// What PSC puts in the name of a conflict copy.
    static let syncCopyMark = " (conflict "
    /// Sizes, dates and hashes of note files as last seen, so a sync does not read them all. This Mac only.
    static let syncDatesCacheFile = "sync-dates-cache.json"
    static let syncStateFile = "sync-state.json"
    static let syncHistoryFile = "sync-history.json"
    static let syncRolesBaseFile = "sync-roles-base.json"
    static let syncHistoryLimit = 500

    // MARK: Automatic sync (docs/specs/SYNC_CONTRACT.md section 9)

    static let autoAfterChange: TimeInterval = 30
    static let autoCheckEvery: TimeInterval = 60
    static let autoUnsentLongest: TimeInterval = 120
    static let autoTypingPause: TimeInterval = 5
    static let autoStartGap: TimeInterval = 60
    /// The wait after a failure with no wait named: the first, doubled each time, up to the longest.
    static let autoRetryFirst: TimeInterval = 60
    static let autoRetryLongest: TimeInterval = 30 * 60
    /// How often the app looks at whether anything is due.
    static let autoTick: Duration = .seconds(1)
    /// How long quitting waits for the last changes to be sent.
    static let quitSendWait: Duration = .seconds(10)
    static let keychainService = "org.commonplace.mac.evaluation.github"

    /// Where the last open note and place are kept (this Mac only, never in the library).
    static let lastPlaceKey = "lastPlace"
    static let removedRolesKey = "removedRoles"
    static let tasksNoteKey = "tasks.noteID"
    /// Sidebar: the days that "Previous 7 Days" and "Previous 30 Days" reach back.
    static let recentDays = (week: 7, month: 30)

    /// Where the window remembers which of its columns are hidden.
    static let hiddenSidebarKey = "library.sidebarHidden"
    static let hiddenNoteListKey = "library.noteListHidden"
    /// The name the window's three columns are remembered under (the system keeps their widths under it).
    static let columnsAutosaveName = "library.columns"
    /// The command palette: notes and commands listed while typing, notes shown as "Recent" and commands as "Suggested"
    /// when the field is empty.
    static let paletteNotes = 6
    static let paletteCommands = 6
    static let paletteRecent = 5
    static let paletteSuggested = 5
    /// The menus whose commands are suggested first (their order in the menu bar decides which).
    static let paletteSuggestedMenus = ["File", "View"]
    /// Menu items the system answers (they have no target of ours) that the palette still offers.
    static let paletteSystemActions: Set<String> = [
        "toggleSidebar:", "toggleToolbarShown:", "toggleFullScreen:", "runToolbarCustomizationPalette:",
    ]
    /// The preference that remembers Light, Dark or System ("light", "dark", "system").
    static let appearanceModeKey = "appearance.mode"
    /// Whether the toolbar shows the word count.
    static let wordCountKey = "toolbar.wordCount"
    /// Settings › Writing › Links: the shape of new link names (a `LinkText` raw value).
    static let linkDisplayKey = "writing.linkDisplay"
    /// The address the examples under that setting are made from.
    static let linkExample = "https://example.com/guides/getting-started"
    /// The shortcuts the person changed, kept by command id ("", or a missing id, means the default).
    static let shortcutsKey = "shortcuts.custom"
    /// Focus Mode: what entering it turns on, and the choices the person made are kept under these keys.
    static let focusKeys = (
        hideChrome: "focus.hideChrome", paragraph: "focus.paragraph", typewriter: "focus.typewriter"
    )
    static let focusDefaults = (hideChrome: true, paragraph: true, typewriter: false)
    /// Swipe on a note in the list: where each side's choice is kept, what it is until changed (the same as before the
    /// choice existed), and how many actions a side holds.
    static let swipeKeys = (leading: "swipe.leading", trailing: "swipe.trailing")
    static let swipeDefaults = (leading: "pin", trailing: "delete,pin")
    static let swipeLabels = (
        left: "Swipe Left", right: "Swipe Right", full: "Full swipe", second: "Second action", none: "None"
    )
    static let swipeSlots = 2
    /// The save-state words the window's title keeps room for, so it does not shift between them.
    static let stateWords = ["Saved", "Edited", sourceWord]
    /// Shown in place of the save state while the note is edited as Markdown source.
    static let sourceWord = "Source"
    /// What a note without a name is called in the window's title.
    static let untitledName = "Untitled"
    /// The preference WebKit reads for "Check Spelling While Typing".
    static let spellCheckKey = "WebContinuousSpellCheckingEnabled"

    /// How long a message of this kind stays.
    static func messageTime(_ notice: Notice) -> Duration {
        // A problem stays its full time; anything with something to press stays long enough to reach it.
        if notice.kind != .info { return problemMessage }
        return notice.undo != nil || notice.reveal != nil ? undoMessage : briefMessage
    }

    /// The right-click menu inside a table, group by group (the page's `table.*` commands; a group the page lacks is left out).
    enum TableMenuEntry {
        case commands([String])
        case submenu(String, [String])
    }
    /// The command that comes first in the table menu when a whole row or column is selected.
    static let tableLineDelete = ["row": "table.deleteRow", "column": "table.deleteColumn"]
    static let tableMenu: [TableMenuEntry] = [
        .commands(["table.rowAbove", "table.rowBelow"]),
        .commands(["table.columnBefore", "table.columnAfter"]),
        .commands(["table.deleteRow", "table.deleteColumn"]),
        .submenu("Align Column", ["table.alignLeft", "table.alignCenter", "table.alignRight"]),
        .submenu("Move", ["table.rowUp", "table.rowDown", "table.columnLeft", "table.columnRight"]),
        .commands(["table.delete"]),
    ]
}
