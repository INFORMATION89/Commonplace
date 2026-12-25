import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

/// The lifecycle of the transient message: hover, lost "pointer left" and replacement.
@MainActor struct NoticeTests {
    private let clock = ManualClock()
    private let problem = Notice(kind: .error, title: "A problem", message: "")
    private let brief = Notice(kind: .info, title: "Brief", message: "")

    private final class Pointer { var over = false }

    private func center(_ pointer: Pointer) -> MessageCenter {
        let messages = MessageCenter(sleep: { [clock] in try await clock.sleep($0) })
        messages.pointerIsOver = { pointer.over }
        return messages
    }

    @Test func theSameMessageShownAgainGetsItsOwnTime() async {
        let messages = center(Pointer())
        messages.show(brief)
        await clock.advance(AppConfig.briefMessage * 0.8)
        messages.show(brief)
        // The first showing's timer comes due here and must leave the second one up.
        await clock.advance(AppConfig.briefMessage * 0.5)
        #expect(messages.current == brief)
    }

    @Test func aMessageWithAPlaceToShowStaysAsLongAsUndo() {
        let show = Notice(
            kind: .info, title: "Created in Japan", message: "",
            reveal: .init(note: "a", folder: "Travel/Japan"))
        #expect(AppConfig.messageTime(show) == AppConfig.undoMessage)
        #expect(AppConfig.messageTime(brief) == AppConfig.briefMessage)
    }

    @Test func aMissedPointerExitStillLetsTheMessageGo() async {
        let pointer = Pointer()
        let messages = center(pointer)
        messages.show(brief)
        pointer.over = true
        messages.hold(true)
        await clock.advance(AppConfig.briefMessage * 3)
        #expect(messages.current == brief)
        // The pointer is gone, but no `hold(false)` ever arrives.
        pointer.over = false
        await clock.advance(AppConfig.holdCheck)
        await clock.advance(AppConfig.briefMessage - .milliseconds(1))
        #expect(messages.current == brief)
        await clock.advance(.milliseconds(1))
        #expect(messages.current == nil)
    }

    @Test func aReplacementUnderARestingPointerStaysAndThenGoes() async {
        let pointer = Pointer()
        let messages = center(pointer)
        messages.show(problem)
        pointer.over = true
        messages.hold(true)
        messages.show(brief)
        await clock.advance(AppConfig.briefMessage)
        #expect(messages.current == brief)
        pointer.over = false
        await clock.advance(AppConfig.holdCheck)
        await clock.advance(AppConfig.briefMessage)
        #expect(messages.current == nil)
    }

    @Test func dismissingWhileHeldLeavesTheNextMessageItsOwnTime() async {
        let pointer = Pointer()
        let messages = center(pointer)
        messages.show(problem)
        pointer.over = true
        messages.hold(true)
        messages.dismiss()
        pointer.over = false
        messages.show(brief)
        await clock.advance(AppConfig.briefMessage)
        #expect(messages.current == nil)
    }
}
