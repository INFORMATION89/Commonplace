import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// The sliding switch's positions: a click, a dragged glass, the arrows, and a right-to-left layout.

struct SwitchMathTests {
    // 4 tabs in 306 pt with a 3 pt inset: each tab is 75 pt.
    private let math = SwitchMath(width: 306, inset: 3, count: 4)
    private var rtl: SwitchMath { var value = math; value.rightToLeft = true; return value }

    @Test func tabsAreEqualBetweenTheInsets() {
        #expect(math.segment == 75)
        #expect(math.restX(of: 0) == 3 && math.restX(of: 3) == 228)
    }

    @Test func aClickChoosesTheTabUnderIt() {
        #expect(math.index(at: 4) == 0)
        #expect(math.index(at: 77) == 0)
        #expect(math.index(at: 79) == 1)
        #expect(math.index(at: 303) == 3)
        // Outside the tabs: the nearest end.
        #expect(math.index(at: -20) == 0)
        #expect(math.index(at: 500) == 3)
    }

    @Test func aDraggedGlassStaysInTheTrackAndSettlesOnTheNearestTab() {
        #expect(math.clampedX(-40) == 3)
        #expect(math.clampedX(1000) == 228)
        #expect(math.nearestIndex(glassX: 3) == 0)
        #expect(math.nearestIndex(glassX: 40) == 0)
        #expect(math.nearestIndex(glassX: 41) == 1)
        #expect(math.nearestIndex(glassX: 228) == 3)
        #expect(math.nearestIndex(glassX: math.clampedX(900)) == 3)
    }

    @Test func arrowsStepOneTabAndStopAtTheEnds() {
        #expect(math.step(from: 1, right: true) == 2)
        #expect(math.step(from: 1, right: false) == 0)
        #expect(math.step(from: 0, right: false) == 0)
        #expect(math.step(from: 3, right: true) == 3)
    }

    @Test func rightToLeftFlipsPlacesNotTheOrder() {
        #expect(rtl.restX(of: 0) == 228 && rtl.restX(of: 3) == 3)
        // The first option is at the right end, so a click there chooses it.
        #expect(rtl.index(at: 300) == 0)
        #expect(rtl.index(at: 5) == 3)
        #expect(rtl.nearestIndex(glassX: 228) == 0)
        // Right on screen is towards the first option.
        #expect(rtl.step(from: 1, right: true) == 0)
        #expect(rtl.step(from: 1, right: false) == 2)
        #expect(rtl.step(from: 0, right: true) == 0)
    }

    @Test func noTabsOrNoWidthNeverCrashes() {
        let empty = SwitchMath(width: 0, inset: 3, count: 0)
        #expect(empty.segment == 0 && empty.index(at: 10) == 0 && empty.nearestIndex(glassX: 10) == 0 && empty.step(from: 0, right: true) == 0)
        let narrow = SwitchMath(width: 4, inset: 3, count: 2)
        #expect(narrow.segment == 0 && narrow.index(at: 1) == 0)
    }
}
