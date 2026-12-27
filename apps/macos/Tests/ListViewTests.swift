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
    private func hit(
        _ id: String, _ title: String, path: String? = nil, preview: String = "", ago: Double = 0
    ) -> NoteHit {
        let meta = NoteMeta(
            id: id, path: path ?? "\(id).md", title: title,
            modifiedMs: Int64((now.timeIntervalSince1970 - ago * 86_400) * 1000), hasStableId: true)
        return NoteHit(meta: meta, preview: preview)
    }
    private func groups(_ notes: [NoteHit], pinned: [String]) -> [NoteGroup] {
        groupNotes(
            notes: notes, pinned: pinned, nowMs: Int64(now.timeIntervalSince1970 * 1000), utcOffsetSeconds: 0)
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
                groups: groups(notes, pinned: ["old"]), notes: notes, query: "x", now: now,
                calendar: calendar,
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
        let suite = "ListViewTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var preferences = ListPreferences(defaults: defaults, library: "/one")
        preferences.density = .compact
        preferences.showDates = false
        preferences.choose(grouping: .binder)
        preferences.save(to: defaults, library: "/one")
        #expect(ListPreferences(defaults: defaults, library: "/one") == preferences)
        let other = ListPreferences(defaults: defaults, library: "/two")
        #expect(other.density == .compact && !other.showDates && other.grouping == .date)
    }

    @Test func groupBySavedBeforeTheRenameStillLoads() {
        let suite = "ListViewTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        for (saved, shown) in [("Binder", "Section"), ("Book", "Notebook")] {
            defaults.set(saved, forKey: "list.grouping./one")
            #expect(ListPreferences(defaults: defaults, library: "/one").grouping.title == shown)
        }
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
            EmptyList.list(scope: .loose, placeTitle: "Loose Notes", query: "q", failed: false).action
                == .clearSearch)
        #expect(
            EmptyList.list(scope: .all, placeTitle: "All Notes", query: "", failed: true).action == .retry)
        #expect(
            EmptyList.list(scope: .book("A/B"), placeTitle: "B", query: "", failed: false).action
                == .moveHere("A/B"))
    }

    @Test func aSearchThroughEveryNoteNamesTheLocationOfEachNoteEvenInTheOpenBook() {
        #expect(ListRow.locationScope(place: "A/B", searchesEverywhere: true, query: "q") == "")
        #expect(ListRow.locationScope(place: "A/B", searchesEverywhere: true, query: "") == "A/B")
        #expect(ListRow.locationScope(place: "A/B", searchesEverywhere: false, query: "q") == "A/B")
    }

    @Test func everyEmptyPlaceWhereWritingMakesSenseOffersANewNote() {
        func empty(_ scope: NotesModel.Scope, query: String = "", filter: TypeFilter = .all) -> EmptyList {
            EmptyList.list(scope: scope, placeTitle: "P", query: query, failed: false, filter: filter)
        }
        #expect(empty(.all).action == .newNote)
        #expect(empty(.loose).action == .newNote)
        #expect(empty(.binder("A")).offersNewNote)
        #expect(empty(.book("A/B")).offersNewNote)
        // A search or a filter with no results offers a way out, never a new note.
        for scope in [NotesModel.Scope.all, .loose, .binder("A"), .book("A/B")] {
            #expect(!empty(scope, query: "q").offersNewNote)
            #expect(empty(scope, query: "q").action == .clearSearch)
            #expect(!empty(scope, filter: .stickies).offersNewNote)
        }
    }

    @Test func theListGoesToANewNoteElseBackToWhereItWas() {
        func after(
            moved: Bool = false, openChanged: Bool = false, openAppeared: Bool = false,
            openShown: Bool = true,
            saved: Bool = false
        ) -> ListScroll {
            ListScroll.after(
                moved: moved, openChanged: openChanged, openAppeared: openAppeared, openShown: openShown,
                saved: saved)
        }
        #expect(after() == .held)
        #expect(after(openChanged: true) == .follow)
        #expect(after(openAppeared: true) == .follow)
        #expect(after(moved: true) == .top)
        #expect(after(moved: true, saved: true) == .saved)
        #expect(after(moved: true, openChanged: true, saved: true) == .follow)
        #expect(after(openAppeared: true, saved: true) == .saved)
    }

    @Test func aBinderHidingNestedNotesOffersThemBack() {
        let empty = EmptyList.list(
            scope: .binder("A"), placeTitle: "A", query: "", failed: false, nestedHidden: true)
        #expect(empty.action == .includeNested)
    }

    @Test func linkTitlesMatchThePastedLabels() {
        // The same cases as readableLabel in editor/test/links.test.mjs.
        let cases = [
            ("https://www.example.com/", "example.com"),
            ("https://example.com/guides/getting-started.html?utm=x#part", "Getting started"),
            ("https://example.com/p/8f3a9c2b7d1e", "example.com"),
            ("https://example.com/12345", "example.com"),
            ("https://example.com/%D9%85%D9%82%D8%A7%D9%84", "مقال"),
            ("HTTPS://WWW.Example.com/", "example.com"),
            ("mailto:a@example.com", "a@example.com"),
        ]
        for (address, words) in cases {
            #expect(LinkText.title.words(for: address) == words, "\(address)")
            #expect(LinkText.starting(text: words, address: address) == .title, "\(address)")
        }
    }

    @Test func onlyWebAndEmailAddressesOpen() {
        let cases: [(String, String?)] = [
            ("example.com/a", "https://example.com/a"), ("http://localhost:3000", "http://localhost:3000"),
            ("a@example.com", "mailto:a@example.com"), (" https://example.com ", "https://example.com"),
            ("javascript:alert(1)", nil), ("file:///etc/hosts", nil), ("two words.com", nil), ("nodot", nil),
            ("", nil),
        ]
        for (typed, opened) in cases {
            #expect(LinkText.destination(typed)?.absoluteString == opened, "\(typed)")
        }
    }
}

extension ListViewTests {
    @Test func createdSortsAndGroupsByCreationWithUnknownLast() {
        func made(_ id: String, _ created: Int64?) -> NoteHit {
            NoteHit(
                meta: NoteMeta(
                    id: id, path: "\(id).md", title: id, modifiedMs: 0, createdMs: created, hasStableId: true),
                preview: "")
        }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let today = Int64(now.timeIntervalSince1970 * 1000)
        let notes = [made("none", nil), made("old", today - 90 * 86_400_000), made("new", today)]
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        for reversed in [false, true] {
            let rows = ListRow.rows(
                groups: [], notes: notes, query: "", now: now, calendar: calendar, grouping: .date,
                sorting: .created, reversed: reversed)
            #expect(
                rows.compactMap(\.hit).map(\.meta.id)
                    == (reversed ? ["old", "new", "none"] : ["new", "old", "none"]))
            // The note keeps its own file date: only the headings are worked out from the creation date.
            #expect(rows.compactMap(\.hit).allSatisfy { $0.meta.modifiedMs == 0 })
            let flat = ListRow.rows(
                groups: [], notes: notes, query: "", now: now, calendar: calendar, grouping: .none,
                sorting: .created, reversed: reversed)
            #expect(flat.compactMap(\.hit).last?.meta.id == "none")
        }
        let rows = notes.map(ListRow.note)
        let details = ListRow.details(
            rows, scope: "", searching: false, pinned: [], showDates: true, compact: false, now: now,
            calendar: calendar, sorting: .created)
        #expect(details["n-none"]?.date == nil && details["n-new"]?.date != nil)
    }
}
