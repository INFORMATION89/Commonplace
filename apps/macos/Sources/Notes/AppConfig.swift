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
    /// How long a message stays up, by kind: a brief word, the Undo after a delete, and a problem the person should read.
    static let briefMessage: Duration = .seconds(3)
    static let undoMessage: Duration = .seconds(10)
    static let problemMessage: Duration = .seconds(15)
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
    /// Focus Mode: what entering it turns on, and the choices the person made are kept under these keys.
    static let focusKeys = (
        hideChrome: "focus.hideChrome", paragraph: "focus.paragraph", typewriter: "focus.typewriter"
    )
    static let focusDefaults = (hideChrome: true, paragraph: true, typewriter: false)
    /// The picture of the page kept over it while focus mode changes it is dropped after this long at the latest.
    static let focusVeilLongest: Duration = .seconds(1)
    /// Swipe on a note in the list: where each side's choice is kept, what it is until changed (the same as before the
    /// choice existed), and how many actions a side holds.
    static let swipeKeys = (leading: "swipe.leading", trailing: "swipe.trailing")
    static let swipeDefaults = (leading: "", trailing: "delete,pin")
    static let swipeSlots = 2
    /// The swipe on a note row: what share of the buttons' reach opens it, what share of the row's width runs the first action,
    /// how far ahead the fingers' speed looks (seconds), how much of the pull is drawn past the buttons (the rubber band) and
    /// at most how far a side without buttons moves, how many points of movement tell a sideways swipe from scrolling, the
    /// span the speed is read over, the spring (how long it seems to take, how much it bounces), how long Reduce Motion's
    /// slide lasts, how wide the buttons' fade-in is, and the smallest distance that counts as settled.
    static let swipe = (
        openFraction: CGFloat(0.4), fullFraction: CGFloat(0.6), projection: CGFloat(0.12),
        resistance: CGFloat(0.35),
        emptyGive: CGFloat(28), lockDistance: CGFloat(2), velocityWindow: TimeInterval(0.1),
        springDuration: 0.45, springBounce: 0.3,
        reducedSlide: 0.2, fadeWidth: CGFloat(48), rest: CGFloat(0.5), longestStep: TimeInterval(1.0 / 30),
        integrationStep: TimeInterval(1.0 / 240)
    )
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
        if notice.undo != nil { return undoMessage }
        return notice.kind == .info ? briefMessage : problemMessage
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
