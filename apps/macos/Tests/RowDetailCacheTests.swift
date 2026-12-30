import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

@MainActor struct RowDetailCacheTests {
    private struct Input {
        var title = "Plans"
        var preview = "- [ ] Call 📅 2027-01-04"
        var path = "Work/Plans.md"
        var edited: Int64 = 1_798_500_000_000
        var heading = "h-today"
        var scope = ""
        var searching = false
        var pinned: Set<String> = []
        var sorting = ListSorting.edited
        var compact = false
        var showDates = true
        var now = Date(timeIntervalSince1970: 1_798_550_000)
        var locale = "en_US"
        var zone = "UTC"
        var stickies: [String: Sticky] = [:]

        var rows: [ListRow] {
            let meta = NoteMeta(
                id: "a", path: path, title: title, modifiedMs: edited, createdMs: 1_700_000_000_000,
                hasStableId: true)
            return [.heading(id: heading, title: "Today"), .note(NoteHit(meta: meta, preview: preview))]
        }
        var calendar: Calendar {
            var calendar = Calendar(identifier: .gregorian)
            calendar.locale = Locale(identifier: locale)
            calendar.timeZone = TimeZone(identifier: zone)!
            return calendar
        }
    }

    @Test func everyChangedInputIsWorkedOutAgain() {
        let cache = RowDetailCache()
        var input = Input()
        func check() {
            let kept = cache.details(
                input.rows, scope: input.scope, searching: input.searching, pinned: input.pinned,
                showDates: input.showDates, compact: input.compact, now: input.now, calendar: input.calendar,
                sorting: input.sorting, stickies: input.stickies)
            let fresh = ListRow.details(
                input.rows, scope: input.scope, searching: input.searching, pinned: input.pinned,
                showDates: input.showDates, compact: input.compact, now: input.now, calendar: input.calendar,
                sorting: input.sorting, stickies: input.stickies)
            #expect(kept == fresh)
        }
        check()
        let changes: [(inout Input) -> Void] = [
            { $0.title = "Trips" }, { $0.preview = "Words" }, { $0.path = "Home/Plans.md" },
            { $0.edited -= 86_400_000 }, { $0.heading = "h-book-Home" }, { $0.scope = "Home" },
            { $0.searching = true }, { $0.pinned = ["a"] }, { $0.sorting = .created }, { $0.compact = true },
            { $0.showDates = false }, { $0.showDates = true }, { $0.now += 400 * 86_400 },
            { $0.locale = "de_DE" }, { $0.zone = "Asia/Tokyo" },
            { $0.stickies = ["a": Sticky()] },
        ]
        for change in changes {
            let before = cache.worked
            change(&input)
            check()
            #expect(cache.worked == before + 1)
        }
        let before = cache.worked
        input.now += 1
        check()
        #expect(cache.worked == before)
    }
}
