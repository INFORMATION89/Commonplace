import AppKit
import SwiftUI

/// The one look of a list heading, for the note list (an AppKit table), Tasks (a SwiftUI list) and Recently Deleted: a small
/// semibold secondary label, the number after it lighter, on the list's side margin, centred in a row of one height so the
/// space above and below the words is equal. The row itself is the system's: a group row that floats, which is where the
/// system draws the heading's material. Nothing here paints a background. The thin line under a heading is the note
/// table's own; in a SwiftUI list it is the first row's standard separator, so a header adds one only with no row below.
enum ListHeading {
  /// The heading's font, in points.
  static var fontSize: CGFloat { NSFont.smallSystemFontSize }
  /// Its row's height, the same in every list.
  static var height: CGFloat { Metric.listRow.heading }
  /// The side margin the words start from.
  static var margin: CGFloat { Metric.gap }
  /// The line under a heading: one device pixel of the system's separator.
  static var ruleColor: NSColor { .separatorColor }
  static func ruleWidth(scale: CGFloat) -> CGFloat { 1 / scale }

  /// The line along the bottom of an AppKit heading row (a flipped view).
  static func drawRule(in bounds: NSRect, scale: CGFloat) {
    let width = ruleWidth(scale: scale)
    ruleColor.setFill()
    NSRect(x: bounds.minX, y: bounds.maxY - width, width: bounds.width, height: width).fill()
  }
}

private struct HeadingRule: ViewModifier {
  let shown: Bool
  @Environment(\.displayScale) private var scale

  func body(content: Content) -> some View {
    content.frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) {
      Color(nsColor: ListHeading.ruleColor).frame(height: shown ? ListHeading.ruleWidth(scale: scale) : 0).accessibilityHidden(true)
    }
  }
}

extension View {
  /// The line under a SwiftUI list's heading that has no row below it, the width of its header.
  func headingRule(_ shown: Bool) -> some View { modifier(HeadingRule(shown: shown)) }
}

/// A heading for a SwiftUI list: put it in the section's header. `overdue` makes it red; `symbol` and `tint` carry a book's
/// own symbol and color.
struct ListHeadingLabel: View {
  let words: HeadingCount
  var unit: (one: String, many: String) = ("note", "notes")
  var overdue = false
  var symbol: Image?
  var tint: Color?

  var body: some View {
    let word = Text(words.title).foregroundStyle(overdue ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
    let number = Text("\(HeadingCount.separator)\(words.count)")
      .foregroundStyle(overdue ? AnyShapeStyle(Color.red.secondary) : AnyShapeStyle(.tertiary))
    HStack(spacing: Metric.headingSymbolGap) {
      if let symbol { symbol.foregroundStyle(tint.map(AnyShapeStyle.init) ?? AnyShapeStyle(.secondary)) }
      Text("\(word)\(number)").lineLimit(1).truncationMode(.middle)
    }
    .font(.system(size: ListHeading.fontSize, weight: .semibold))
    .padding(.leading, ListHeading.margin)
    .frame(maxWidth: .infinity, minHeight: ListHeading.height, alignment: .leading)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(words.spoken(unit: unit))
  }
}
