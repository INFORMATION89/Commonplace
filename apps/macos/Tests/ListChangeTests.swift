import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// How the note list goes from the lines it shows to the lines it should show: row changes, never a whole reload.

@MainActor
struct ListChangeTests {
    /// What the table ends up with after the steps, and the steps.
    private func run(_ old: [String], _ new: [String]) -> (result: [String], change: ListChange) {
        let change = ListChange(from: old, to: new)
        return (change.apply(to: old, new: new), change)
    }

    @Test func nothingChangedMeansNoSteps() {
        let (result, change) = run(["h-a", "n-1", "n-2"], ["h-a", "n-1", "n-2"])
        #expect(change.isEmpty)
        #expect(result == ["h-a", "n-1", "n-2"])
    }

    @Test func pinningMovesTheRowAndAddsTheHeading() {
        let (result, change) = run(
            ["h-today", "n-1", "n-2", "n-3"], ["h-pinned", "n-2", "h-today", "n-1", "n-3"])
        #expect(result == ["h-pinned", "n-2", "h-today", "n-1", "n-3"])
        // The pinned row is moved, not removed and put back: it appears in no remove or insert step.
        #expect(!change.steps.contains(.remove(2)))
        #expect(change.steps.contains { if case .move = $0 { true } else { false } })
    }

    @Test func unpinningTakesTheHeadingAway() {
        let old = ["h-pinned", "n-2", "h-today", "n-1", "n-3"]
        let new = ["h-today", "n-1", "n-2", "n-3"]
        #expect(run(old, new).result == new)
    }

    @Test func deletingRemovesOneRow() {
        let (result, change) = run(["h-a", "n-1", "n-2", "n-3"], ["h-a", "n-1", "n-3"])
        #expect(result == ["h-a", "n-1", "n-3"])
        #expect(change.steps == [.remove(2)])
    }

    @Test func undoingADeleteInsertsTheRowWhereItWas() {
        let (result, change) = run(["h-a", "n-1", "n-3"], ["h-a", "n-1", "n-2", "n-3"])
        #expect(result == ["h-a", "n-1", "n-2", "n-3"])
        #expect(change.steps == [.insert(2)])
    }

    @Test func aSearchRemovesAndInsertsAndGoesBack() {
        let all = ["h-today", "n-1", "n-2", "n-3", "h-old", "n-4"]
        let found = ["h-results", "n-3"]
        #expect(run(all, found).result == found)
        #expect(run(found, all).result == all)
        #expect(run(all, []).result.isEmpty)
        #expect(run([], all).result == all)
    }

    @Test func aChangeMadeOutsideTheAppAnyWhereInTheListIsReached() {
        // Notes renamed or touched elsewhere change order, appear and go at once.
        let old = ["h-today", "n-1", "n-2", "n-3", "h-old", "n-4", "n-5"]
        let new = ["h-today", "n-5", "n-1", "n-9", "h-march", "n-4", "n-3"]
        #expect(run(old, new).result == new)
    }

    @Test func anyTwoListsAreReached() {
        // Pseudo-random lists, the same every run: the steps always end on the new list.
        var seed: UInt64 = 7
        func next(_ bound: Int) -> Int {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((seed >> 33) % UInt64(bound))
        }
        func list() -> [String] {
            var pool = (0..<12).map { "n-\($0)" } + ["h-a", "h-b", "h-c"]
            var out: [String] = []
            for _ in 0..<next(pool.count + 1) { out.append(pool.remove(at: next(pool.count))) }
            return out
        }
        for _ in 0..<300 {
            let old = list()
            let new = list()
            #expect(run(old, new).result == new, "\(old) → \(new)")
        }
    }

    @Test func linesAreMadeFromGroupsOrFromASearch() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.locale = Locale(identifier: "en_US")
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 12))!
        func hit(_ id: String, ago: Double) -> NoteHit {
            let meta = NoteMeta(
                id: id, path: "\(id).md", title: id,
                modifiedMs: Int64((now.timeIntervalSince1970 - ago * 86_400) * 1000),
                hasStableId: true)
            return NoteHit(meta: meta, preview: id)
        }
        let notes = [hit("a", ago: 0), hit("b", ago: 3)]
        let groups = groupNotes(
            notes: notes, pinned: ["b"], nowMs: Int64(now.timeIntervalSince1970 * 1000), utcOffsetSeconds: 0)
        let rows = ListRow.rows(groups: groups, notes: notes, query: "", now: now, calendar: calendar)
        #expect(rows.map(\.id) == ["h-" + groups[0].listID, "n-b", "h-" + groups[1].listID, "n-a"])
        // Each heading says how many notes are under it.
        #expect(
            rows.compactMap { row -> Int? in if case .heading(_, _, let count) = row { count } else { nil } }
                == [1, 1])
        let found = ListRow.rows(groups: groups, notes: notes, query: "x", now: now, calendar: calendar)
        #expect(found.map(\.id) == ["n-a", "n-b"])
        #expect(ListRow.rows(groups: [], notes: [], query: "x", now: now, calendar: calendar).isEmpty)
    }

    @Test func presentationSortsAndGroupsDuplicateTitlesByTheirRealPaths() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func hit(_ id: String, _ path: String, _ title: String, _ modified: Int64) -> NoteHit {
            NoteHit(
                meta: NoteMeta(id: id, path: path, title: title, modifiedMs: modified, hasStableId: true),
                preview: "")
        }
        let notes = [
            hit("work", "Work/Japan/Trip.md", "Trip", 1),
            hit("travel", "Travel/Japan/Trip.md", "Trip", 3),
            hit("loose", "Alpha.md", "Alpha", 2),
        ]
        let groups = groupNotes(
            notes: notes, pinned: [], nowMs: Int64(now.timeIntervalSince1970 * 1000), utcOffsetSeconds: 0)
        func rows(_ group: ListGrouping, _ sort: ListSorting) -> [ListRow] {
            ListRow.rows(
                groups: groups, notes: notes, query: "", now: now, calendar: .current, grouping: group,
                sorting: sort)
        }
        #expect(rows(.none, .title).compactMap(\.hit).map(\.meta.id) == ["loose", "travel", "work"])
        #expect(rows(.none, .edited).compactMap(\.hit).map(\.meta.id) == ["travel", "loose", "work"])
        let binder = rows(.binder, .title)
        #expect(
            binder.map(\.id) == [
                "h-binder-", "n-loose", "h-binder-Travel › Japan", "n-travel", "h-binder-Work › Japan",
                "n-work",
            ])
        #expect(rows(.date, .title).compactMap(\.hit).map(\.meta.id) == ["loose", "travel", "work"])
    }

    @Test func theHeadingAndCountSayWhereTheListIsAndHowManyNotesItHolds() async {
        let rig = Rig()
        rig.note("a")
        rig.note("b")
        await rig.model.start()
        #expect(rig.model.placeTitle == "All Notes")
        #expect(rig.model.countText == "2 notes")
        rig.model.search("zzz")
        await rig.clock.advance(AppConfig.searchPause)
        await rig.model.idle()
        #expect(rig.model.countText == "0 found")
    }
}

@Suite("The list's place when its header changes height")
struct ListTopTests {
    @Test func aListAtItsTopStaysThereWhenTheInsetGrowsOrShrinks() {
        // Placed under a header 100 pt tall (origin -100), then the system settles on 119.
        let top = ListTop.place(origin: -100, inset: 100)
        #expect(top == 0)
        #expect(ListTop.origin(place: top, inset: 119) == -119)
        #expect(ListTop.origin(place: top, inset: 100) == -100)
        // Placed before the system had set any inset (origin 0, inset 0).
        #expect(ListTop.origin(place: 0, inset: 120) == -120)
    }

    @Test func aPlaceComesBackAtTheSameOffsetFromTheMiddleAndTheBottomWhateverTheInsetWhenItWasPlaced() {
        // A list 1500 pt tall in a 700 pt view, under a header of 142 pt. The row at 900 is first in view; the list is saved from
        // the middle (origin 600) and from the very bottom (origin 800, the most it can scroll).
        let inset: CGFloat = 142
        for origin: CGFloat in [600, 800] {
            let row: CGFloat = 900
            let top = ListTop.place(origin: origin, inset: inset)
            let offset = row - top
            // Placed again with no inset yet: the place is kept as asked, then converted when the inset arrives.
            let place = row - offset
            #expect(place == top)
            #expect(ListTop.origin(place: place, inset: inset) == origin)
            // The row is at the same distance under the header as before.
            #expect(
                row - ListTop.place(origin: ListTop.origin(place: place, inset: inset), inset: inset)
                    == offset)
        }
        // The bottom case is beyond what a list can scroll while the inset is zero (942 against 800): converting at once would lose
        // the 142 pt, converting after the inset arrives does not.
        #expect(ListTop.place(origin: 800, inset: 142) == 942)
        #expect(ListTop.origin(place: 942, inset: 142) == 800)
    }
}

@Suite("The room under the list header")
struct ListLeadTests {
    @Test func aListStartsWithTheRoomAndAnEmptyOneHasNone() {
        #expect(ListRow.withLead([]).isEmpty)
        let lines = ListRow.withLead([.heading(id: "today", title: "Today", count: 0)])
        #expect(lines.first == .lead)
        #expect(lines.count == 2)
        #expect(lines.first?.isSelectable == false && lines[1].isSelectable == false)
        #expect(lines.first?.isHeading == false && lines.first?.hit == nil && lines.first?.container == nil)
    }
}
