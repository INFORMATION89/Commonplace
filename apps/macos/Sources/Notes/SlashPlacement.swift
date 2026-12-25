import Foundation

/// Which side of the typed "/" line the command list opens on, and how many rows it shows there. Pure, so it is checked
/// without a window. Room is in points from the line's edge to the edge of what the list may use, the gap already taken off.
enum SlashPlacement {
    struct Choice: Equatable {
        var above: Bool
        var rows: Int
        /// The kept side could not hold one row, so the list crossed to the other: it must jump, not slide over the line.
        var moved = false
    }

    /// `keptAbove` is the side the open list is already on; nil when it is opening. An open list stays on its side while one
    /// row still fits there; only the number of rows changes. Opening, it goes below unless that holds fewer rows than
    /// above. Nil when neither side holds a row.
    static func choose(
        below: CGFloat, above: CGFloat, matches: Int, maxRows: Int, row: CGFloat, chrome: CGFloat,
        keptAbove: Bool?
    ) -> Choice? {
        let wanted = min(matches, maxRows)
        guard wanted > 0, row > 0 else { return nil }
        func rows(_ room: CGFloat) -> Int { max(0, min(wanted, Int(((room - chrome) / row).rounded(.down)))) }
        let down = rows(below)
        let up = rows(above)
        if let keptAbove {
            let kept = keptAbove ? up : down
            if kept >= 1 { return Choice(above: keptAbove, rows: kept) }
        }
        let goesAbove = down < wanted && up > down
        let count = goesAbove ? up : down
        guard count >= 1 else { return nil }
        return Choice(above: goesAbove, rows: count, moved: keptAbove != nil)
    }
}
