import AppKit
import SwiftUI

/// The one look of a list heading, for the note list (an AppKit table), Tasks (a SwiftUI list) and Recently Deleted: a small
/// semibold secondary label, the number after it lighter, on the list's side margin, centred in a row of one height so the
/// space above and below the words is equal. The row itself is the system's: a group row that floats, which is where the
/// system draws the heading's material and the thin line under it. Nothing here paints a background.
enum ListHeading {
  /// The heading's font, in points.
  static var fontSize: CGFloat { NSFont.smallSystemFontSize }
  /// Its row's height, the same in every list.
  static var height: CGFloat { Metric.listRow.heading }
  /// The side margin the words start from.
  static var margin: CGFloat { Metric.gap }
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
