import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

/// The command palette keeps the notes a command was offered for and checks them again before it runs.
struct CommandTargetTests {
    private let all: Set<String> = ["a", "b", "c", "open"]

    @Test func theSameNotesRun() {
        let target = CommandTarget(focus: .rows, selected: ["a", "b"], open: "open")
        #expect(target.ids == ["a", "b"])
        #expect(target.verdict(open: "open", exists: all.contains) == .run)
        // The note open meanwhile does not matter to commands on the list's selection.
        #expect(target.verdict(open: "c", exists: all.contains) == .run)
    }

    @Test func aNoteGoneMeanwhileMakesTheWholeCommandStale() {
        let target = CommandTarget(focus: .rows, selected: ["a", "gone"], open: "open")
        #expect(target.verdict(open: "open", exists: all.contains) == .stale)
    }

    @Test func anEmptyListNeverTargetsTheOpenNote() {
        let target = CommandTarget(focus: .rows, selected: [], open: "open")
        #expect(target.ids.isEmpty)
        #expect(target.verdict(open: "open", exists: all.contains) == .stale)
        #expect(CommandTarget(focus: .aside, selected: ["a"], open: "open").ids.isEmpty)
        #expect(CommandTarget.none.verdict(open: "open", exists: all.contains) == .stale)
    }

    @Test func aCommandFromTheNoteMeansTheNoteThatWasOpenThen() {
        let target = CommandTarget(focus: .note, selected: ["a"], open: "open")
        #expect(target.ids == ["open"])
        #expect(target.verdict(open: "open", exists: all.contains) == .run)
        #expect(target.verdict(open: "c", exists: all.contains) == .stale)
        #expect(target.verdict(open: nil, exists: all.contains) == .stale)
    }

    @Test func aSelectionOfTheSameSizeButOtherNotesIsNotWhatWasOffered() {
        let offered = CommandTarget(focus: .rows, selected: ["a", "b"], open: nil)
        let later = CommandTarget(focus: .rows, selected: ["a", "c"], open: nil)
        #expect(offered != later && offered.ids.count == later.ids.count)
    }

    @Test func theNameItWasOfferedUnderIsTheNameItRunsUnder() {
        #expect(CommandTarget.agrees(offered: "Pin Note", now: "Pin Note"))
        #expect(!CommandTarget.agrees(offered: "Pin Note", now: "Unpin Note"))
        #expect(!CommandTarget.agrees(offered: "Delete Note", now: "Delete Notes"))
    }
}
