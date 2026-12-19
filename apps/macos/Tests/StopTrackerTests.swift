import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

struct StopTrackerTests {
    @Test func returningToTheStartStopWithinOneDragIsReported() {
        var tracker = StopTracker(shown: 0)
        #expect(tracker.choose(1) == 1)
        // The value shown has not caught up when the pointer comes back.
        #expect(tracker.choose(0) == 0)
        tracker.shown(1)
        tracker.shown(0)
        #expect(tracker.last == 0)
    }

    @Test(arguments: [(0, 1, 2), (2, 1, 0), (1, 0, 2), (1, 2, 0)])
    func everyWayThereAndBackIsReportedAtEveryStop(start: Int, middle: Int, end: Int) {
        var tracker = StopTracker(shown: start)
        #expect(tracker.choose(middle) == middle)
        #expect(tracker.choose(start) == start)
        #expect(tracker.choose(middle) == middle)
        #expect(tracker.choose(end) == end)
    }

    @Test func theSameStopTwiceIsReportedOnce() {
        var tracker = StopTracker(shown: 1)
        #expect(tracker.choose(1) == nil)
        #expect(tracker.choose(2) == 2)
        #expect(tracker.choose(2) == nil)
    }

    @Test func aChangeNotMadeHereIsFollowed() {
        var tracker = StopTracker(shown: 2)
        tracker.shown(1)
        #expect(tracker.last == 1)
        #expect(tracker.choose(2) == 2)
    }

    @Test func aLateArrivalDoesNotMoveTheTrackerBackward() {
        var tracker = StopTracker(shown: 0)
        _ = tracker.choose(2)
        _ = tracker.choose(0)
        tracker.shown(2)  // our own first change arrives after we have moved on
        #expect(tracker.last == 0)
        #expect(tracker.choose(2) == 2)
    }
}
