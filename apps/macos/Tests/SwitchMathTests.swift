import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

// The sliding switch's positions: widths, a click, a dragged glass, the arrows, and a right-to-left layout.

struct SwitchMathTests {
    private func math(_ widths: [CGFloat], inset: CGFloat = 2, rtl: Bool = false) -> SwitchMath {
        SwitchMath(
            segments: SwitchMath.segments(widths: widths, inset: inset, rightToLeft: rtl), rightToLeft: rtl)
    }

    @Test func tabsKeepTheirOwnWidthAndShareWhatIsLeft() {
        #expect(SwitchMath.fit(naturals: [30, 40, 70, 20], total: 200) == [40, 50, 80, 30])
        #expect(SwitchMath.fit(naturals: [50, 50], total: 100) == [50, 50])
        #expect(SwitchMath.fit(naturals: [], total: 100).isEmpty)
        #expect(SwitchMath.fit(naturals: [10, 20], total: 0) == [0, 0])
    }

    @Test func tabsThatDoNotFitCutBackTheWidestOnly() {
        // 20 and 30 stay whole; the 200 is cut to what is left.
        #expect(SwitchMath.fit(naturals: [200, 20, 30], total: 100) == [50, 20, 30])
        // Two long ones share evenly.
        #expect(SwitchMath.fit(naturals: [100, 100], total: 120) == [60, 60])
    }

    @Test func segmentsFollowTheirWidthsInOrder() {
        let value = math([30, 50, 20])
        #expect(value.segments == [.init(x: 2, width: 30), .init(x: 32, width: 50), .init(x: 82, width: 20)])
    }

    @Test func aClickChoosesTheTabUnderIt() {
        let value = math([30, 50, 20])
        #expect(value.index(at: 10) == 0)
        #expect(value.index(at: 31) == 0)
        #expect(value.index(at: 33) == 1)
        #expect(value.index(at: 90) == 2)
        #expect(value.index(at: -20) == 0)
        #expect(value.index(at: 500) == 2)
    }

    @Test func aDraggedGlassMovesBetweenTabsAtTheirOwnWidths() {
        let value = math([30, 50, 20])
        // Centres at 17, 57 and 92.
        #expect(value.position(atX: 17) == 0)
        #expect(value.position(atX: 37) == 0.5)
        #expect(value.position(atX: 57) == 1)
        #expect(value.position(atX: -50) == 0)
        #expect(value.position(atX: 900) == 2)
        #expect(value.glass(at: 0.5) == .init(x: 17, width: 40))
        #expect(value.glass(at: 2) == .init(x: 82, width: 20))
        #expect(value.glass(at: 9) == .init(x: 82, width: 20))
        #expect(value.glass(at: -1) == .init(x: 2, width: 30))
    }

    @Test func arrowsStepOneTabAndStopAtTheEnds() {
        let value = math([30, 50, 20, 40])
        #expect(value.step(from: 1, right: true) == 2)
        #expect(value.step(from: 1, right: false) == 0)
        #expect(value.step(from: 0, right: false) == 0)
        #expect(value.step(from: 3, right: true) == 3)
    }

    @Test func rightToLeftFlipsPlacesNotTheOrder() {
        let value = math([30, 50, 20], rtl: true)
        #expect(value.segments == [.init(x: 72, width: 30), .init(x: 22, width: 50), .init(x: 2, width: 20)])
        // The first option is at the right end, so a click there chooses it.
        #expect(value.index(at: 90) == 0)
        #expect(value.index(at: 5) == 2)
        #expect(value.position(atX: 87) == 0)
        #expect(value.position(atX: 900) == 0)
        #expect(value.position(atX: -900) == 2)
        // Right on screen is towards the first option.
        #expect(value.step(from: 1, right: true) == 0)
        #expect(value.step(from: 1, right: false) == 2)
        #expect(value.step(from: 0, right: true) == 0)
    }

    @Test func noTabsOrOneTabNeverCrash() {
        let empty = math([])
        #expect(
            empty.index(at: 10) == 0 && empty.position(atX: 10) == 0 && empty.step(from: 0, right: true) == 0)
        #expect(empty.glass(at: 1) == .init(x: 0, width: 0))
        let one = math([40])
        #expect(
            one.index(at: 900) == 0 && one.position(atX: 900) == 0
                && one.glass(at: 3) == .init(x: 2, width: 40))
    }
}
