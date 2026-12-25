import Foundation

/// Where the tabs of the sliding switch are, as plain numbers: the width each tab gets, which tab is under a point, the
/// fractional place a dragged glass is at, and where an arrow key goes. Tabs may differ in width (text) or not (icons).
/// Segments are in option order and carry physical positions; in a right-to-left layout the first option sits at the right
/// end. No SwiftUI here, so it is checked without a window.
struct SwitchMath: Equatable {
    struct Segment: Equatable {
        var x: CGFloat
        var width: CGFloat
        var maxX: CGFloat { x + width }
        var mid: CGFloat { x + width / 2 }
    }

    var segments: [Segment]
    var rightToLeft = false

    /// The widths tabs get in `total` points: each its own natural width and an even share of what is left. When the
    /// naturals do not fit, the widest are cut back to a common limit and the narrow ones keep their whole width.
    static func fit(naturals: [CGFloat], total: CGFloat) -> [CGFloat] {
        guard !naturals.isEmpty else { return [] }
        guard total > 0 else { return naturals.map { _ in 0 } }
        let sum = naturals.reduce(0, +)
        if sum <= total {
            let spare = (total - sum) / CGFloat(naturals.count)
            return naturals.map { $0 + spare }
        }
        var remaining = total
        var count = CGFloat(naturals.count)
        var cap = CGFloat.infinity
        for value in naturals.sorted() {
            if value * count <= remaining {
                remaining -= value
                count -= 1
            } else {
                cap = remaining / count
                break
            }
        }
        return naturals.map { min($0, cap) }
    }

    /// Segments for `widths` (in option order) side by side after `inset`.
    static func segments(widths: [CGFloat], inset: CGFloat, rightToLeft: Bool) -> [Segment] {
        var result = [Segment](repeating: Segment(x: 0, width: 0), count: widths.count)
        var x = inset
        for index in rightToLeft ? Array(widths.indices.reversed()) : Array(widths.indices) {
            result[index] = Segment(x: x, width: widths[index])
            x += widths[index]
        }
        return result
    }

    /// The option whose tab is under `x`, for a plain click or the end of a drag. Outside the tabs it is the nearest end.
    func index(at x: CGFloat) -> Int {
        guard !segments.isEmpty else { return 0 }
        func distance(_ segment: Segment) -> CGFloat {
            x < segment.x ? segment.x - x : x >= segment.maxX ? x - segment.maxX + 0.001 : 0
        }
        return segments.indices.min { distance(segments[$0]) < distance(segments[$1]) } ?? 0
    }

    /// The fractional option position (0 is the first option's tab, 1.5 is halfway between the second and third) of a glass
    /// centred at `x`, which is how a dragged glass follows the pointer. Never beyond the first or last tab.
    func position(atX x: CGFloat) -> Double {
        guard segments.count > 1 else { return 0 }
        for index in 0..<(segments.count - 1) {
            let from = segments[index].mid
            let to = segments[index + 1].mid
            if x >= min(from, to) && x <= max(from, to) {
                return Double(index) + Double((x - from) / (to - from))
            }
        }
        let towards = segments[1].mid - segments[0].mid
        return (x - segments[0].mid) * towards < 0 ? 0 : Double(segments.count - 1)
    }

    /// The glass at a fractional position: between two tabs it is between their places and widths.
    func glass(at position: Double) -> Segment {
        guard !segments.isEmpty else { return Segment(x: 0, width: 0) }
        let clamped = min(max(position, 0), Double(segments.count - 1))
        let index = min(Int(clamped.rounded(.down)), segments.count - 1)
        guard index + 1 < segments.count else { return segments[index] }
        let t = CGFloat(clamped - Double(index))
        let from = segments[index]
        let to = segments[index + 1]
        return Segment(x: from.x + (to.x - from.x) * t, width: from.width + (to.width - from.width) * t)
    }

    /// The option an arrow key reaches: one place to the right or left on screen, never past the ends.
    func step(from index: Int, right: Bool) -> Int {
        guard !segments.isEmpty else { return 0 }
        let next = index + (right != rightToLeft ? 1 : -1)
        return min(max(next, 0), segments.count - 1)
    }
}
