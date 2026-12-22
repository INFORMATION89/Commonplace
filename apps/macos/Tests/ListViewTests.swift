import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

@Suite struct ListViewTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.locale = Locale(identifier: "en_US")
        return calendar
    }
    private func hit(_ id: String, _ title: String, path: String? = nil, preview: String = "", ago: Double = 0) -> NoteHit {
        let meta = NoteMeta(
            id: id, path: path ?? "\(id).md", title: title,
            modifiedMs: Int64((now.timeIntervalSince1970 - ago * 86_400) * 1000), hasStableId: true)
        return NoteHit(meta: meta, preview: preview)
    }
    private func groups(_ notes: [NoteHit], pinned: [String]) -> [NoteGroup] {
        groupNotes(notes: notes, pinned: pinned, nowMs: Int64(now.timeIntervalSince1970 * 1000), utcOffsetSeconds: 0)
    }

    @Test func pinnedNotesLeadEveryGroupingOnceInPinOrder() {
        let notes = [hit("a", "Zoo"), hit("b", "Ant", path: "Work/b.md"), hit("c", "Bee")]
        let groups = groups(notes, pinned: ["b", "a"])
        for grouping in ListGrouping.allCases {
            let ids = ListRow.rows(
                groups: groups, notes: notes, query: "", now: now, calendar: calendar, grouping: grouping
            ).compactMap(\.hit).map(\.meta.id)
            #expect(ids == ["b", "a", "c"], "\(grouping)")
        }
    }

    @Test func aSearchIsOneFlatSetNewestFirstWhateverTheView() {
        let notes = [hit("old", "A", ago: 9), hit("new", "B")]
        for grouping in ListGrouping.allCases {
            let rows = ListRow.rows(
                groups: groups(notes, pinned: ["old"]), notes: notes, query: "x", now: now, calendar: calendar,
                grouping: grouping, sorting: .title)
            #expect(rows.map(\.id) == ["n-new", "n-old"])
        }
    }

    @Test func titlesSortNaturallyBothWays() {
        let notes = [hit("ten", "Trip 10"), hit("two", "Trip 2"), hit("same", "Trip 2")]
        func ids(_ reversed: Bool) -> [String] {
            ListRow.rows(
                groups: groups(notes, pinned: []), notes: notes, query: "", now: now, calendar: calendar,
                grouping: .none, sorting: .title, reversed: reversed
            ).map(\.id)
        }
        #expect(ids(false) == ["n-same", "n-two", "n-ten"])
        #expect(ids(true) == ["n-ten", "n-same", "n-two"])
    }

    @Test func choosingTitleLeavesDateGroupingAndDateComesBackByDate() {
        var preferences = ListPreferences()
        preferences.choose(sorting: .title)
        #expect(preferences.grouping == .none)
        preferences.choose(grouping: .date)
        #expect(preferences.sorting == .edited)
        preferences.choose(grouping: .binder)
        preferences.choose(sorting: .title)
        #expect(preferences.grouping == .binder)
    }

    @Test func choicesAreRememberedAndDensityBelongsToTheMac() {
        let defaults = UserDefaults(suiteName: "ListViewTests.\(UUID().uuidString)")!
        var preferences = ListPreferences(defaults: defaults, library: "/one")
        preferences.density = .compact
        preferences.showDates = false
        preferences.choose(grouping: .binder)
        preferences.save(to: defaults, library: "/one")
        #expect(ListPreferences(defaults: defaults, library: "/one") == preferences)
        let other = ListPreferences(defaults: defaults, library: "/two")
        #expect(other.density == .compact && !other.showDates && other.grouping == .date)
    }

    @Test func rowsSayOnlyWhatAddsSomething() {
        let notes = [
            hit("a", "Milk", path: "Home/a.md", preview: "milk"), hit("b", "Blank", path: "Home/Sub/b.md"),
        ]
        let rows = notes.map(ListRow.note)
        let details = ListRow.details(
            rows, scope: "Home", searching: true, pinned: ["a"], showDates: false, compact: false, now: now,
            calendar: calendar)
        #expect(details["n-a"] == RowDetail(pinMark: true))
        #expect(details["n-b"] == RowDetail(location: ["Home", "Sub"]))
    }

    @Test func datesAreShortAndCarryTheYearOnlyWhenNeeded() {
        let lastYear = NoteDate.short(
            Int64((now.timeIntervalSince1970 - 400 * 86_400) * 1000), now: now, calendar: calendar)
        #expect(lastYear.contains("2025"))
        let today = NoteDate.short(Int64(now.timeIntervalSince1970 * 1000), now: now, calendar: calendar)
        #expect(today.contains(":"))
    }

    @Test @MainActor func aDragIsWelcomedOnlyWhenItWouldMoveOneNote() {
        let one = NoteDragSession.Drag(token: "t", ids: ["a"])
        let two = NoteDragSession.Drag(token: "t", ids: ["a", "b"])
        #expect(NoteDrop.welcomes(one, on: "Work") { _ in "" })
        #expect(!NoteDrop.welcomes(one, on: "Work") { _ in "Work" })
        #expect(!NoteDrop.welcomes(two, on: "Work") { _ in "" })
        #expect(!NoteDrop.welcomes(nil, on: "Work") { _ in "" })
    }

    @Test func theEmptyListNamesThePlaceAndOffersOneThing() {
        #expect(
            EmptyList.list(scope: .loose, placeTitle: "Loose Notes", query: "q", failed: false).action == .clearSearch)
        #expect(EmptyList.list(scope: .all, placeTitle: "All Notes", query: "", failed: true).action == .retry)
        #expect(EmptyList.list(scope: .book("A/B"), placeTitle: "B", query: "", failed: false).action == nil)
    }
}
