import Foundation

/// Where the tabs of the sliding switch are, as plain numbers: which tab is under a point, where the glass rests, which tab a
/// dragged glass is nearest, and where an arrow key goes. Positions are physical (left to right); in a right-to-left layout
/// the first option sits at the right end. No SwiftUI here, so it is checked without a window.
struct SwitchMath: Equatable {
    var width: CGFloat
    var inset: CGFloat
    var count: Int
    var rightToLeft = false

    /// One tab's width: equal segments between the insets.
    var segment: CGFloat { count > 0 ? max(0, (width - 2 * inset) / CGFloat(count)) : 0 }

    /// The physical place (0 is leftmost) of an option, and the option at a place. The same flip both ways.
    func slot(of index: Int) -> Int { rightToLeft ? count - 1 - index : index }

    /// Where the glass's leading edge rests for an option.
    func restX(of index: Int) -> CGFloat { inset + CGFloat(slot(of: index)) * segment }

    /// A dragged glass stays inside the track.
    func clampedX(_ x: CGFloat) -> CGFloat { min(max(x, inset), max(inset, width - inset - segment)) }

    /// The option whose tab is under `x`, for a plain click. Outside the tabs it is the nearest end.
    func index(at x: CGFloat) -> Int {
        guard count > 0, segment > 0 else { return 0 }
        let place = Int(((x - inset) / segment).rounded(.down))
        return slot(of: min(max(place, 0), count - 1))
    }

    /// The option a glass with its leading edge at `x` is nearest to, when it is let go.
    func nearestIndex(glassX x: CGFloat) -> Int {
        guard count > 0, segment > 0 else { return 0 }
        let place = Int(((x - inset) / segment).rounded())
        return slot(of: min(max(place, 0), count - 1))
    }

    /// The option an arrow key reaches: one place to the right or left on screen, never past the ends.
    func step(from index: Int, right: Bool) -> Int {
        guard count > 0 else { return 0 }
        let place = slot(of: min(max(index, 0), count - 1)) + (right ? 1 : -1)
        return slot(of: min(max(place, 0), count - 1))
    }
}
