import AppKit
import SwiftUI

// Sizes and timings for the Mac window. Type, colour and writing geometry
// come from the shared editor; everything else is a system default.
enum Metric {
  static let window = CGSize(width: 1280, height: 760)
  static let quickSticky = CGSize(width: 420, height: 320)
  static let quickStickyMinimum = CGSize(width: 400, height: 220)
  /// How much of the paper shows in the Quick Sticky window's frame and footer.
  static let quickStickyWash = CGFloat(0.55)
  static let scheduleWidth = CGFloat(380)
  static let minimumWindow = CGSize(width: 480, height: 400)
  static let minimumEditor: CGFloat = 400
  /// How far inside the page's edge a click beside it lands.
  static let bandClickInset: CGFloat = 1
  /// Under a pixel of `covered.right`: the page only keeps its layout width, ahead of a wider web view.
  static let holdCovered: CGFloat = 0.5
  static let inspector = (minimum: CGFloat(270), ideal: CGFloat(300), maximum: CGFloat(440))
  /// The sidebar (All Notes, Recently Deleted) on the far left. The minimum fits "Recently Deleted", the longest
  /// built-in label, with its icon and the row insets of macOS 26, which cut it off at 170.
  static let sidebar = (minimum: CGFloat(180), ideal: CGFloat(190), maximum: CGFloat(260))
  /// The note list between the sidebar and the note.
  static let noteList = (minimum: CGFloat(240), ideal: CGFloat(300), maximum: CGFloat(420))
  /// Spacing steps by 2 pt. The odd values here are kept on purpose, each a match or a fit that shows: `taskSymbolGap` (a
  /// chip's width), `listRow` (a note row's height), `styleRow.padding` (a command row's height) and `popUpGap` and
  /// `popUpInset` (measured on a system pop-up button).
  static let rowGap: CGFloat = 2
  /// Above the note's (250), below the sidebar's (260) and the inspector's (261): the note absorbs every column change.
  static let listHolding = NSLayoutConstraint.Priority(255)
  /// Between a book heading's symbol and its name.
  static let headingSymbolGap: CGFloat = 6
  /// The gray an ink must stand out from, in light and in dark: the list's and sidebar's backgrounds.
  static let bookInk = (light: CGFloat(BookPalette.sidebar.light.red), dark: CGFloat(BookPalette.sidebar.dark.red))
  /// A book's card: a flat one-color rectangle, as wide as `ratio` of its height. The height in each place it is drawn; the
  /// open book's header gets the largest. A motif other than the plain book is cut out of it at `motif` of the height.
  static let bookCard = (ratio: CGFloat(30) / 38, corner: CGFloat(2.5), motif: CGFloat(0.55), header: CGFloat(22), picker: CGFloat(13))
  /// The list column's one side margin: title, search field, headings and rows line up on it.
  static let listInset: CGFloat = 24
  /// A task's check in the Tasks list: the editor's round check, a ring that gains an inner dot when done.
  static let taskCheck = (open: "circle", done: "circle.inset.filled")
  /// The least width of the note's name on a task's row before it is left out.
  static let taskNoteMin: CGFloat = 40
  /// A task's buttons: the line's height, each symbol's width, symbol to words and button to button.
  static let taskLine: CGFloat = 16
  static let taskSymbol: CGFloat = 16
  static let taskSymbolGap: CGFloat = 3
  /// A task's date, reminder, repeat and more buttons, set or empty: an empty one has no words beside it.
  /// Tertiary was too faint to find.
  static let taskChipColor = NSColor.secondaryLabelColor
  static let taskChipGap: CGFloat = 8
  /// The note list's lines. A note row is its lines of text plus this padding above and below (less in Compact). A
  /// heading stays short: the system's inset table adds its own space above each later one.
  static let listRow = (padding: CGFloat(9), compactPadding: CGFloat(5), heading: CGFloat(20))
  /// Before macOS 26, the room between the list header and the first line below it (the note list, Tasks and Recently Deleted
  /// use the same). It scrolls away with the list, so a pinned heading never carries it.
  static let listLead: CGFloat = gap * 2
  /// From macOS 26, the room under the header bar's last control, the same above the note list, Tasks and Recently Deleted. The
  /// inset table and the Tasks list already leave their own space before the first line.
  static let barBottom: CGFloat = gap / 2
  /// A row's title keeps at least this width: the date goes first.
  static let rowTitle: CGFloat = 90
  /// The list header's title would like this width; it gives way first to the count beside it (and to the back button).
  static let headerTitle: CGFloat = 110
  /// The top inset every inspector tab starts at, matching the grouped form's.
  static let paneInset: CGFloat = 10
  /// The widest a message from the app grows, and the height of its capsule.
  static let notice: CGFloat = 420
  static let noticeHeight: CGFloat = 36
  /// Inside the capsule: between its parts, and after the close button.
  static let noticePadding = (spacing: CGFloat(10), trailing: CGFloat(12))
  /// What cannot be used, or only hints, is drawn at this strength; quiet words on a selected row at the other.
  static let faded: CGFloat = 0.5, quietSelected: CGFloat = 0.85
  /// The room a percentage gets beside a stepper, so the controls next to it stay put as 95% becomes 100%.
  static let percentField: CGFloat = 44
  /// Where the capsule rests above the window's bottom edge, and how far it rises as it comes in.
  static let noticeRest: CGFloat = 32
  static let noticeRise: CGFloat = 6
  /// The command palette (Spotlight's proportions): its width, the height of its search field and of a row, how many rows
  /// show before it scrolls, and its corner.
  static let palette = (width: CGFloat(640), minWidth: CGFloat(360), field: CGFloat(52), row: CGFloat(40), rows: 8, compact: 3, corner: CGFloat(26), fontSize: CGFloat(20), header: CGFloat(28), empty: CGFloat(64))
  /// The palette's inner spacing: the inset from its edge for the search field and the section titles, a row's own
  /// inset, the gap after a row's icon, the list's inset, the corner of the chosen row, and the width kept for an icon.
  static let paletteInsets = (text: CGFloat(16), row: CGFloat(10), icon: CGFloat(12), list: CGFloat(4), chosenCorner: CGFloat(16), iconWidth: CGFloat(25))
  /// How much of the window's colour the palette's glass is tinted with, so the note behind it cannot compete with the typing.
  static let paletteTint: CGFloat = 0.55
  /// How far down the window the top of the palette sits, as a share of its height.
  static let panelDrop: CGFloat = 0.16
  /// Below this window width the inspector opens as a popover instead.
  /// (The note list takes room on the left too.)
  static var compactBelow: CGFloat { minimumEditor + inspector.minimum + sidebar.minimum + noteList.minimum }
  static let popover = CGSize(width: 320, height: 460)
  /// The destination list in the Move sheet.
  static let moveSheet = (width: CGFloat(360), height: CGFloat(260))
  /// The sliding glass switch (inspector tabs, Tasks views, search scope and matching): one track height for all four, the space
  /// between the track and the glass, a segment's side padding, the narrowest a segment whose text may be cut short can be, and how
  /// far a press must move before it is a drag. The glass is `height - 2 * inset` tall.
  static let glassSwitch = (height: CGFloat(30), inset: CGFloat(2), padding: CGFloat(6), shortest: CGFloat(64), dragStart: CGFloat(3))
  /// The "/" command list: a rounded glass panel under the typed text. `inset` is the space between the panel's edge and a
  /// row's highlight, so the highlight's corner (`corner - inset`) is concentric with the panel's.
  static let slash = (width: CGFloat(300), rows: 8, row: CGFloat(36), corner: CGFloat(18), inset: CGFloat(6))
  /// A note a mention can name: its title over its section and notebook.
  static let mentionRow: CGFloat = 44
  static let gap: CGFloat = 8
  /// The smallest square a click is answered in (Apple's least size for a Mac control). What is drawn can be smaller.
  static let clickMin: CGFloat = 20
  /// Below this window width the toolbar status keeps the save word but drops the optional word count.
  static let statusCountMinimum: CGFloat = 900
  static let swatch: CGFloat = 18
  static let corner: CGFloat = 6
  /// Floating panels: clear room around the glass so its edge is not cut off,
  /// and the padding between the glass and what it holds.
  static let panelMargin: CGFloat = 12, panelPadding: CGFloat = 4
  /// The transparent room a floating panel keeps around its glass, so the glass's shadow fades out before the
  /// window's rectangular bounds cut it.
  static let glassShadow: CGFloat = 28
  static let linkForm: CGFloat = 460
  static let shortcutField: CGFloat = 72
  /// The current row in a list that does not own the keyboard.
  static let currentRow = 0.2
  /// How strongly a sticky's paper colors its row.
  static let stickyWash = (light: CGFloat(0.45), dark: CGFloat(0.16))
  /// Style previews stop growing here so the list stays scannable.
  static let largestPreview: CGFloat = 26
  /// The style choices: a compact inspector row (its preview column, the type
  /// sample's height, the vertical inset, the check's reserved width and the
  /// selection tint) and a Settings card (its height and the room a two-line name gets).
  static let styleRow = (aa: CGFloat(20), check: CGFloat(14), padding: CGFloat(5), tint: CGFloat(0.12))
  static let styleCard = (height: CGFloat(64), name: CGFloat(32))
  /// The font menu: list size. Sample sizes come with the page's pictures.
  static let fontList = CGSize(width: 340, height: 420)
  static let settings = CGSize(width: 620, height: 520)
  /// The Settings window's pane list, the same kind of column as the note sidebar.
  static let settingsSidebar = (minimum: CGFloat(150), ideal: CGFloat(170), maximum: CGFloat(220))
  /// The conflicts sheet and its list.
  static let conflictSheet = CGSize(width: 720, height: 460)
  static let conflictList: CGFloat = 180
  /// Height of a button in the selection bar, the size of the window toolbar's own.
  static let barControl: CGFloat = 28
  /// The round chevron a pop-up draws beside its value, and the space between them (as measured on the Style row).
  static let popUpBadge: CGFloat = 20, popUpGlyph: CGFloat = 10, popUpGap: CGFloat = 12.5, popUpInset: CGFloat = 3.5, popUpHeight: CGFloat = 24
}

/// Named surfaces, defined once and mapped to each platform's own material. Every panel, card and bar uses one.
enum Surface {
  /// The floating toolbar and the brief message: a capsule of glass.
  case glassBar
  /// A popover or floating panel beside the text.
  case popover
  /// A message card.
  case card
  /// A list of choices.
  case menu
  var corner: CGFloat {
    switch self {
    case .glassBar: Metric.corner * 4
    case .popover, .menu: Metric.corner + Metric.panelPadding
    case .card: Metric.corner * 2.5
    }
  }
}

/// Whether motion is skipped (Reduce Motion, or a test run on a locked screen that draws no animation frames).
@MainActor enum Motion {
  /// The longest a closing inspector waits for the page to paint before it slides anyway.
  static let paintWait = Duration.milliseconds(250)
  /// A test run on a locked screen, where nothing is drawn and picture-taking never answers.
  static var unattended: Bool {
    #if SELF_TEST
    ProcessInfo.processInfo.environment["W1_UNATTENDED"] != nil
    #else
    false
    #endif
  }
  static var still: Bool {
    var still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    #if SELF_TEST
    still = still || ProcessInfo.processInfo.environment["W1_UNATTENDED"] != nil
    #endif
    return still
  }

  /// Columns hiding or showing: starts fast and settles, in `Timing.columns`, as one animation.
  /// A split view's columns slide ease in and out whatever the curve here, so the page's text does the same, for the same
  /// time: `slideMs` and `slideEasing` in editor/src/config.mjs.
  static var columnCurve: CAMediaTimingFunction { CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1) }

  /// Runs `changes` (columns collapsing or opening) as one animation with the columns' curve; none with Reduce Motion.
  static func columns(_ changes: () -> Void, completion: @escaping @MainActor () -> Void = {}) {
    if still {
      changes()
      return completion()
    }
    NSAnimationContext.runAnimationGroup({ context in
      context.duration = Timing.columns
      context.timingFunction = columnCurve
      context.allowsImplicitAnimation = true
      changes()
    }, completionHandler: { MainActor.assumeIsolated { completion() } })
  }

  /// Task rows opening, moving and leaving, and the Completed section: the system's spring, none with Reduce Motion.
  static var spring: Animation? { still ? nil : .snappy(duration: Timing.rowMove) }

  /// New content fades in: a deliberately chosen destination or panel, never typing, scrolling, filtering, selection or a
  /// refresh. The view itself stays, so it keeps its place; a new call replaces a fade still running.
  static func arrive(_ view: NSView) {
    guard !still else { return }
    view.wantsLayer = true
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = 0
    fade.toValue = 1
    fade.duration = Timing.arrive
    fade.timingFunction = CAMediaTimingFunction(name: .easeIn)
    view.layer?.add(fade, forKey: "arrive")
  }
}

extension View {
  /// A control that is only sometimes there fades in the same way and leaves at once. The container animates.
  func arrives() -> some View { transition(.asymmetric(insertion: .opacity, removal: .identity)) }

  /// A page that stays built while another shows, so coming back costs no rebuild. It fades in as `arriving` does; hidden,
  /// it takes no click, key or VoiceOver. `fadesFirst` is for one built when it is first shown.
  @MainActor func page(shown: Bool, fadesFirst: Bool = false) -> some View {
    refading(shown, fadesFirst: fadesFirst)
      .opacity(shown ? 1 : 0)
      .zIndex(shown ? 1 : 0)
      .allowsHitTesting(shown)
      .disabled(!shown)
      .accessibilityHidden(!shown)
  }
  /// The same incoming fade without building anything anew, for a list whose rows mostly stay: what `key` chose is there
  /// at once, faded in from nothing.
  @MainActor func refading(_ key: some Hashable, fadesFirst: Bool = false) -> some View {
    modifier(Refade(key: AnyHashable(key), still: Motion.still, fadesFirst: fadesFirst))
  }
  /// The same incoming fade for content that is replaced when `key` changes; what was there goes at once. It builds the
  /// content anew, so a view that must keep its place uses `Motion.arrive` instead.
  @MainActor func arriving(_ key: some Hashable) -> some View {
    VStack(spacing: 0) {
      self.id(key).transition(.asymmetric(insertion: .opacity, removal: .identity))
    }
    .animation(Motion.still ? nil : .easeIn(duration: Timing.arrive), value: key)
  }
}

/// The fade starts a turn after the change, when the new rows are laid out: timed from the change itself, a slow layout
/// would use it up.
private struct Refade: ViewModifier {
  let key: AnyHashable
  let still: Bool
  @State private var drawn: AnyHashable?

  init(key: AnyHashable, still: Bool, fadesFirst: Bool) {
    self.key = key
    self.still = still
    _drawn = State(initialValue: fadesFirst ? nil : key)
  }

  func body(content: Content) -> some View {
    let arrived = still || drawn == key
    content
      .opacity(arrived ? 1 : 0)
      .animation(arrived && !still ? .easeIn(duration: Timing.arrive) : nil, value: drawn)
      .task(id: key) { drawn = key }
  }
}

enum Timing {
  /// A ticked task stays where it is this long before its row moves.
  static let settle = 2.0
  static let rowMove = 0.25
  static let fade = 0.12
  /// Content that replaces other content fades in this long (`Motion.arrive`).
  static let arrive = 0.18
  /// The floating toolbar fades out this slowly (none with Reduce Motion).
  static let toolbarFade = 0.25
  /// The message capsule and focus mode's exit control fade this long (none with Reduce Motion).
  static let capsule = 0.2
  /// A message fades in (and rises a little) and fades out. The palette fades in, springing up from
  /// `paletteScale`, leave faster towards `paletteLeaveScale`, and change height in `panelResize`.
  static let messageIn = 0.2
  static let messageOut = 0.15
  static let paletteIn = 0.2
  static let paletteOut = 0.1
  static let paletteScale: CGFloat = 0.96
  static let paletteLeaveScale: CGFloat = 0.98
  static let paletteBounce = 0.15
  static let panelResize = 0.12
  /// The glass of the sliding switch springs to its tab in this long, with this bounce (none with Reduce Motion).
  static let switchDuration = 0.38
  static let switchBounce = 0.22
  /// After a choice is answered, the switch waits this long for the model's value to arrive before the glass goes back to it.
  static let switchGrace = 0.3
  /// How long the toolbar's focus button takes to leave; the columns use the system's own motion; columns shown or hidden by hand use `columns`.
  static let focus = 0.25
  static let columns = 0.25
  /// The reset arrow fades in and out of its reserved slot.
  static let reset = 0.15
  /// A dragged note rests this long over a closed binder before it opens.
  static let dragOpen = 0.6
  /// A dragged folder: how often the mouse button is looked at, and how long after it is up the drag is forgotten.
  static let dragPoll = 0.1
  static let dragEnd = 0.3
}

/// System symbols for shared commands. Commands without one use their name.
enum Symbol {
  static let note = "doc.text"
  static let names: [String: String] = [
    "mention": "at",
    "bold": "bold", "italic": "italic", "strikethrough": "strikethrough", "code": "chevron.left.forwardslash.chevron.right",
    "link": "link", "paragraph": "paragraphsign", "heading1": "1.square", "heading2": "2.square", "heading3": "3.square",
    "heading4": "4.square", "heading5": "5.square", "heading6": "6.square", "bullet": "list.bullet", "number": "list.number",
    "task": "checkmark.square", "newTask": "checklist", "tasksTag": "checklist", "quote": "text.quote", "toggleTask": "checkmark.circle", "indent": "increase.indent",
    "outdent": "decrease.indent", "table": "tablecells", "codeBlock": "curlybraces", "divider": "minus",
    "attachment": "paperclip", "undo": "arrow.uturn.backward", "redo": "arrow.uturn.forward", "find": "magnifyingglass",
    "outline": "list.bullet.indent", "info": "info.circle", "appearance": "paintpalette", "inspector": "sidebar.trailing",
    "source": "chevron.left.slash.chevron.right", "commands": "command", "focus.chrome": "rectangle.center.inset.filled",
    "focus.paragraph": "text.aligncenter", "focus.sentence": "text.line.first.and.arrowtriangle.forward",
    "focus.typewriter": "arrow.up.and.down.text.horizontal", "focus.off": "xmark.circle",
  ]
  static func image(_ id: String, _ label: String) -> NSImage? {
    names[id].flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: label) }
  }
}

extension View {
  /// On a button's label: answers clicks this much further out. Follow the button with `reached` of the same, so nothing moves.
  func reach(x: CGFloat = 0, y: CGFloat = 0) -> some View { padding(.horizontal, x).padding(.vertical, y).contentShape(.rect) }
  func reached(x: CGFloat = 0, y: CGFloat = 0) -> some View { padding(.horizontal, -x).padding(.vertical, -y) }
}

/// A symbol button that takes the symbol's own room and answers clicks in at least a `Metric.clickMin` square.
struct SymbolButton: View {
  let symbol: String
  let action: () -> Void

  var body: some View {
    Image(systemName: symbol).hidden().accessibilityHidden(true).overlay {
      Button(action: action) {
        Image(systemName: symbol).frame(minWidth: Metric.clickMin, minHeight: Metric.clickMin).contentShape(.rect)
      }
      .fixedSize()
    }
  }
}
