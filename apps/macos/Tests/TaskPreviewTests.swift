import CommonplaceCore
import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

@Suite struct TaskPreviewTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)  // January 2027, UTC
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.locale = Locale(identifier: "en_US")
        return calendar
    }
    private func read(_ text: String) -> TaskPreview? { TaskPreview.read(text, now: now, calendar: calendar) }

    @Test func aPlainLineIsLeftAlone() {
        #expect(read("Buy milk and eggs") == nil)
        #expect(read("The #tasks folder") == nil)
    }

    @Test func aReminderShowsWordsBellAndDate() throws {
        let task = try #require(read("Return the library book ⏰ 2027-01-04 09:00"))
        #expect(task.text == "Return the library book")
        #expect(task.date == "Jan 4")
        #expect(task.reminder && !task.repeats && task.dateIsReminder)
    }

    @Test func oneDateOnlyTheDueDate() throws {
        let task = try #require(read("Pay rent ⏰ 2027-01-02 08:00 📅 2027-01-05"))
        #expect(task.text == "Pay rent")
        #expect(task.date == "Jan 5")
        #expect(task.reminder && !task.dateIsReminder)
        #expect(task.spoken == "due Jan 5, has a reminder")
    }

    @Test func aRepeatShowsItsMark() throws {
        let task = try #require(read("Water plants 🔁 every week 📅 2027-01-09"))
        #expect(task.text == "Water plants")
        #expect(task.repeats && !task.reminder)
        #expect(task.date == "Jan 9")
        #expect(task.spoken == "due Jan 9, repeats")
    }

    @Test func theTagIsNeverShown() throws {
        let task = try #require(read("Call the bank #task"))
        #expect(task.text == "Call the bank")
        #expect(task.date == nil && !task.reminder && !task.repeats)
    }

    @Test func aBoxAndListMarkAreTakenOff() throws {
        #expect(try #require(read("- [ ] Send the form 📅 2027-03-01")).text == "Send the form")
    }

    @Test func aDateInAnotherYearShowsTheYear() throws {
        #expect(try #require(read("Renew 📅 2028-02-10")).date == "Feb 10, 2028")
    }

    @Test func aPreviewCutInsideAMarkerKeepsWhatIsWhole() throws {
        let cutInDate = try #require(read("Return the library book ⏰ 2027-01-0"))
        #expect(cutInDate.text == "Return the library book")
        #expect(cutInDate.reminder && cutInDate.date == nil)
        let cutAtMark = try #require(read("Return the library book ⏰"))
        #expect(cutAtMark.text == "Return the library book" && cutAtMark.reminder)
        let cutRepeat = try #require(read("Water plants 📅 2027-01-09 🔁 every we"))
        #expect(cutRepeat.text == "Water plants" && cutRepeat.repeats && cutRepeat.date == "Jan 9")
    }

    @Test func aMarkerAloneLeavesThePreviewAsWritten() {
        #expect(read("⏰ 2027-01-04 09:00") == nil)
    }

    @Test func theNoteListShowsTheTaskNotTheMarkers() {
        let meta = NoteMeta(
            id: "a", path: "a.md", title: "Chores", modifiedMs: 1_800_000_000_000, hasStableId: true)
        let rows: [ListRow] = [
            .note(NoteHit(meta: meta, preview: "Return the library book ⏰ 2027-01-04 09:00 #task"))
        ]
        let detail = ListRow.details(
            rows, scope: "", searching: false, pinned: [], showDates: true, compact: false, now: now,
            calendar: calendar)["n-a"]
        #expect(detail?.excerpt == "Return the library book")
        #expect(detail?.task?.date == "Jan 4")
        #expect(detail?.task?.reminder == true)
    }
}
