import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// The "/" list's side and row count.

struct SlashPlacementTests {
    private let row: CGFloat = 36, chrome: CGFloat = 12

    private func choose(below: CGFloat, above: CGFloat, matches: Int = 8, kept: Bool? = nil) -> SlashPlacement
        .Choice?
    {
        SlashPlacement.choose(
            below: below, above: above, matches: matches, maxRows: 8, row: row, chrome: chrome,
            keptAbove: kept)
    }

    @Test func roomBelowOpensBelowWithEveryRow() {
        #expect(choose(below: 400, above: 100) == .init(above: false, rows: 8))
        #expect(choose(below: 400, above: 500, matches: 3) == .init(above: false, rows: 3))
    }

    @Test func noRoomBelowOpensAboveWhenAboveHoldsMore() {
        #expect(choose(below: 60, above: 400) == .init(above: true, rows: 8))
        // Both short: the side with more rows, fewer than all.
        #expect(choose(below: 100, above: 200) == .init(above: true, rows: 5))
        #expect(choose(below: 200, above: 100) == .init(above: false, rows: 5))
    }

    @Test func aListKeepsItsSideWhileTheMatchesNarrow() {
        // It opened above for eight rows; two matches would fit below, but it stays.
        #expect(choose(below: 200, above: 400, matches: 2, kept: true) == .init(above: true, rows: 2))
        #expect(choose(below: 400, above: 100, matches: 8, kept: false) == .init(above: false, rows: 8))
        // Growing again on the kept side changes only the rows.
        #expect(choose(below: 200, above: 400, matches: 8, kept: true) == .init(above: true, rows: 8))
        #expect(choose(below: 120, above: 400, matches: 8, kept: false) == .init(above: false, rows: 3))
    }

    @Test func aListMovesOnlyWhenItsSideCannotHoldOneRow() {
        // The line moved to the top: nothing fits above any more.
        #expect(choose(below: 400, above: 20, kept: true) == .init(above: false, rows: 8, moved: true))
        #expect(choose(below: 10, above: 400, kept: false) == .init(above: true, rows: 8, moved: true))
    }

    @Test func aSmallWindowWithRoomOnTheScreenStillOpens() {
        // The window's own bottom no longer limits it: the caller passes the screen's room below.
        #expect(choose(below: 250, above: 40) == .init(above: false, rows: 6))
    }

    @Test func noRoomOnEitherSideMeansNoList() {
        #expect(choose(below: 40, above: 30) == nil)
        #expect(choose(below: 40, above: 30, kept: true) == nil)
        #expect(choose(below: 400, above: 400, matches: 0) == nil)
    }
}
