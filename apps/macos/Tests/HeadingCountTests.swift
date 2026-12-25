import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// A group heading's words: "Today · 3", and what VoiceOver says.

struct HeadingCountTests {
    @Test func headingShowsTitleDotAndNumber() {
        let heading = HeadingCount(title: "Today", count: 3)
        #expect(heading.text == "Today · 3")
        let range = heading.numberRange
        #expect((heading.text as NSString).substring(with: range) == "3")
    }

    @Test func voiceOverNamesTheUnit() {
        #expect(HeadingCount(title: "Today", count: 3).spoken() == "Today, 3 notes")
        #expect(HeadingCount(title: "Pinned", count: 1).spoken() == "Pinned, 1 note")
        #expect(HeadingCount(title: "Today", count: 2).spoken(unit: ("task", "tasks")) == "Today, 2 tasks")
    }
}
