import AppKit
import SwiftUI

/// The one look of a list heading, for the note list and Tasks (AppKit tables) and Recently Deleted: a small
/// semibold secondary label, the number after it lighter, on the list's side margin, centred in a row of one height so the
/// space above and below the words is equal. The row itself is the system's: a group row that floats, which is where the
/// system draws the heading's material. Nothing here paints a background. The thin line under a heading is the
/// tables' own.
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
