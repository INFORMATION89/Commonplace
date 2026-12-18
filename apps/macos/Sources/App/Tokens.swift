import AppKit

// Sizes and timings for the Mac window. Type, colour and writing geometry
// come from the shared editor; everything else is a system default.
enum Metric {
  static let window = CGSize(width: 1280, height: 760)
  static let minimumWindow = CGSize(width: 480, height: 400)
  static let minimumEditor: CGFloat = 400
  static let inspector = (minimum: CGFloat(270), ideal: CGFloat(300), maximum: CGFloat(440))
  /// The sidebar (All Notes, Recently Deleted) on the far left.
  static let sidebar = (minimum: CGFloat(150), ideal: CGFloat(190), maximum: CGFloat(260))
  /// The note list between the sidebar and the note.
  static let noteList = (minimum: CGFloat(240), ideal: CGFloat(300), maximum: CGFloat(420))
  static let rowGap: CGFloat = 2
  /// The widest a message from the app grows.
  static let notice: CGFloat = 420
  /// Below this window width the inspector opens as a popover instead.
  /// (The note list takes room on the left too.)
  static var compactBelow: CGFloat { minimumEditor + inspector.minimum + sidebar.minimum + noteList.minimum }
  static let popover = CGSize(width: 320, height: 460)
  static let commandSearch = CGSize(width: 460, height: 340)
  static let slash = (width: CGFloat(270), rows: 8, row: CGFloat(28))
  static let gap: CGFloat = 8
  static let swatch: CGFloat = 18
  static let corner: CGFloat = 6
  /// Floating panels: clear room around the glass so its edge is not cut off,
  /// and the padding between the glass and what it holds.
  static let panelMargin: CGFloat = 12, panelPadding: CGFloat = 4
  /// Opacity of the paper-coloured fade under the toolbar, from the top edge down.
  static let edgeFade: [CGFloat] = [1, 0.96, 0.8, 0.45, 0.13, 0]
  static let linkForm: CGFloat = 380
  static let shortcutField: CGFloat = 72
  /// The current row in a list that does not own the keyboard.
  static let currentRow = 0.2
  /// Style previews stop growing here so the list stays scannable.
  static let largestPreview: CGFloat = 26
  /// The font menu: list size. Sample sizes come with the page's pictures.
  static let fontList = CGSize(width: 340, height: 420)
  static let settings = CGSize(width: 620, height: 520)
  /// Height of a button in the selection bar, the size of the window toolbar's own.
  static let barControl: CGFloat = 28
  /// The round chevron a pop-up draws beside its value, and the space between them (as measured on the Style row).
  static let popUpBadge: CGFloat = 20, popUpGlyph: CGFloat = 10, popUpGap: CGFloat = 12.5, popUpInset: CGFloat = 3.5, popUpHeight: CGFloat = 24
  /// The most a family's name may take of the closed Font row before it is cut off.
  static let fontNameMax: CGFloat = 130
  /// Full screen's toolbar band, as the checks sample it: how far down, the
  /// distance either side of the inspector's edge, and how many levels of
  /// 255 two neighbours or the paper may differ by.
  static let fullScreenWait = 100 // tenths of a second to wait for the system to finish a full-screen change
  /// Where the band is sampled: through the middle of the toolbar's controls, or, with the note list's controls across the left, above them.
  static let bandEdge: CGFloat = 3
  static let bandSample: CGFloat = 24, bandStep: CGFloat = 4, bandTolerance: CGFloat = 4
  /// The note's name in the toolbar: widest, narrowest, the width the buttons keep, and the most its path may use.
  static let title = (widest: CGFloat(260), narrowest: CGFloat(80), reserve: CGFloat(330), path: CGFloat(640))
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

enum Timing {
  static let hint = Duration.seconds(2.2)
  static let fade = 0.12
  /// The note's name fading in beside its folders as the page's own title scrolls away.
  static let nameFade: TimeInterval = 0.2
  /// The name rises this many points as it fades in, and sinks as it fades out (not with Reduce Motion).
  static let nameRise: CGFloat = 4
  /// The floating toolbar fades out this slowly (none with Reduce Motion).
  static let toolbarFade = 0.25
  /// The reset arrow fades in and out of its reserved slot.
  static let reset = 0.15
}

/// System symbols for shared commands. Commands without one use their name.
enum Symbol {
  static let names: [String: String] = [
    "bold": "bold", "italic": "italic", "strikethrough": "strikethrough", "code": "chevron.left.forwardslash.chevron.right",
    "link": "link", "paragraph": "paragraphsign", "heading1": "1.square", "heading2": "2.square", "heading3": "3.square",
    "heading4": "4.square", "heading5": "5.square", "heading6": "6.square", "bullet": "list.bullet", "number": "list.number",
    "task": "checklist", "quote": "text.quote", "toggleTask": "checkmark.circle", "indent": "increase.indent",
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
