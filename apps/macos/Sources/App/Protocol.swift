import Foundation

// Values exchanged with the bundled editor page. The notes contract itself
// (open, take, saved, ...) is in docs/specs/EDITOR_HOST.md and WebTransport.swift.

struct ClientRect: Codable, Equatable { var left, top, right, bottom: Double }

enum Plain: Codable, Equatable, Hashable {
  case text(String), number(Double), flag(Bool), none
  init(from decoder: Decoder) throws {
    let value = try decoder.singleValueContainer()
    if value.decodeNil() { self = .none }
    else if let flag = try? value.decode(Bool.self) { self = .flag(flag) }
    else if let number = try? value.decode(Double.self) { self = .number(number) }
    else { self = .text(try value.decode(String.self)) }
  }
  func encode(to encoder: Encoder) throws {}
  var string: String? { if case .text(let value) = self { value } else { nil } }
  func scaled(_ factor: Double) -> Plain { if case .number(let value) = self { .number((value * factor * 1000).rounded() / 1000) } else { self } }
  var double: Double? { if case .number(let value) = self { value } else { nil } }
  /// The form JavaScript receives.
  var object: Any {
    switch self { case .text(let v): v; case .number(let v): v; case .flag(let v): v; case .none: NSNull() }
  }
}

struct CommandInfo: Decodable, Identifiable, Hashable {
  let id, label, category: String
  /// The name without the ellipsis that only menus use.
  var name: String { label.replacingOccurrences(of: "…", with: "") }
}
struct CommandState: Decodable, Equatable {
  var enabled = false, active = Plain.flag(false)
  var isOn: Bool { active == .flag(true) }
  var isMixed: Bool { active == .text("mixed") }
}
struct KeyBinding: Decodable, Equatable { let key: String?; let label: String; let standard: String?; let custom: Bool }
struct NoteInfo: Decodable, Identifiable, Equatable { let id, title: String }
struct Statistics: Decodable, Equatable { var words = 0, characters = 0, minutes = 0 }
struct Flags: Decodable, Equatable { var source = false, codeLines = false, chrome = false, emphasis = "off", typewriter = false }
struct FontPreview: Equatable {
  var size = NSSize.zero, nameSize: CGFloat = 0, sampleSize: CGFloat = 0, nameHeight: CGFloat = 0, sample = ""
}
struct OutlineItem: Decodable, Equatable { let level: Int; let text: String; let folded: Bool }

struct SearchQuery: Decodable, Equatable { var text = "", fuzzy = true, matchCase = false, matchAccents = false, wholeWord = false }
struct SearchHit: Decodable, Identifiable, Equatable {
  struct Excerpt: Decodable, Equatable { let text: String; let marks: [[Int]] }
  let index: Int, exact, replaceable: Bool, excerpt: Excerpt
  var id: Int { index }
}
struct SearchGroup: Decodable, Identifiable, Equatable { let section: Int; let heading: String; let hits: [SearchHit]; var id: Int { section } }
struct SearchState: Decodable, Equatable {
  var query = SearchQuery(), hit = -1, groups: [SearchGroup] = [], truncated = false
  var count: Int { groups.reduce(0) { $0 + $1.hits.count } }
  var exact: Int { groups.reduce(0) { $0 + $1.hits.filter(\.exact).count } }
}

/// A named picture width; nil is Automatic.
struct SizeChoice { let label: String; let width: Int? }
struct Choice: Decodable, Identifiable, Hashable { let id, label: String }
struct PaletteColor: Decodable, Hashable { let name, hex: String }
struct Palette: Decodable, Identifiable, Hashable { let id, name: String; let colors: [PaletteColor] }
struct Catalogue: Decodable {
  struct Property: Decodable { let label: String; let min, max, step: Double? }
  struct Range: Decodable { let min, max, step: Double }
  /// A named choice: its label, the roles it applies to (nil for all) and its options in order.
  struct Options: Decodable { let label: String; let roles: [String]?; let options: [Choice] }
  var roles: [Choice] = [], properties: [String: Property] = [:], families: [Choice] = [], typography: [String] = [], layout: [String] = []
  var choices: [String: Options] = [:], treatments: [Choice] = [], bodySize = Range(min: 80, max: 160, step: 5)
  var palettes: [Palette] = [], automatic: [String] = []
}
struct Appearance: Decodable, Equatable {
  /// `preset` is the current style's own default for the setting, whether or not this scope has an override.
  struct Setting: Decodable, Equatable { let value: Plain; let from: String?; let preset: Plain? }
  struct RoleValue: Decodable, Equatable { let value: Plain; let from: String?; let own: Bool }
  struct Preset: Decodable, Identifiable, Hashable { let id, label: String; let custom: Bool; let family: String? }
  var settings: [String: Setting] = [:], roles: [String: [String: RoleValue]] = [:]
  var palette = "", automatic = true, section: String?, presets: [Preset] = [], palettes: [Palette] = [], favorites: [String] = []
}
struct Colors: Decodable, Equatable { let paper, accent: String }

struct LinkDraft: Decodable { let from, to: Int; let text, url: String; let existing: Bool; let rect: ClientRect? }
struct Language: Decodable { let id, label: String; let highlighted: Bool }
struct ContextTarget: Decodable {
  var editor = false, link: Int?, table = false, file = false, picture: Int?, asFile: Bool?
  /// "found" or "missing" when the link clicked is a note mention.
  var mention: String?
  /// "row" or "column" when a whole table row or column is selected.
  var tableLine: String?
  /// The clicked checkbox line's Tasks command, when it has one: where it is, and whether it is tagged.
  var task: Int?, tagged: Bool?
  /// The clicked checkbox line itself, tagged or not, for the date items. Only where the host has Tasks.
  var session: String?, revision: Int?, line: Int?, text: String?
}

enum Scope: String, CaseIterable, Identifiable {
  case application, notebook, document, section, paragraph
  var id: Self { self }
  var label: String {
    switch self {
    case .application: "All Notes"
    case .notebook: "This Library"
    case .document: "This Note"
    case .section: "Text Under This Heading"
    case .paragraph: "This Paragraph"
    }
  }
}

enum Pane: String, CaseIterable, Identifiable {
  case find, outline, info, appearance
  var id: Self { self }
  var label: String { self == .find ? "Search" : rawValue.capitalized }
  var symbol: String { Symbol.names[rawValue] ?? "circle" }
}
