import Foundation

/// A group heading with how many notes it holds: "Today · 3". One place makes the words, so the note list and the Tasks list say
/// the same thing, and VoiceOver hears "Today, 3 notes".
struct HeadingCount: Equatable {
    var title: String
    var count: Int
    /// What a person sees: the heading, a middle dot and the number. `numberRange` is the number, for a lighter tint.
    var text: String { "\(title)\(Self.separator)\(count)" }
    var numberRange: NSRange {
        NSRange(
            location: (title as NSString).length + (Self.separator as NSString).length,
            length: ("\(count)" as NSString).length)
    }
    /// What VoiceOver says, with the unit named: "Today, 3 notes".
    func spoken(unit: (one: String, many: String) = ("note", "notes")) -> String {
        "\(title), \(count) \(count == 1 ? unit.one : unit.many)"
    }
    static let separator = " · "
}
