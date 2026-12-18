import Foundation

/// The swipe on a note row as pure arithmetic: where the row is drawn for the fingers' offset, where it settles when they
/// lift, and when it closes. The numbers are `AppConfig.swipe`. Offsets are in points: negative moves the row left (the
/// trailing side shows), positive moves it right (the leading side shows).
enum SwipeSide: Equatable { case leading, trailing }

enum SwipeEnd: Equatable {
    case rest
    /// The row stays open with the buttons of this side showing.
    case open(SwipeSide)
    /// The swipe went all the way: the side's first action runs.
    case full(SwipeSide)
}

/// How far each side's buttons reach (zero when a side has no actions).
struct SwipeReach: Equatable {
    var leading: CGFloat
    var trailing: CGFloat

    func of(_ side: SwipeSide) -> CGFloat { side == .leading ? leading : trailing }
}

enum SwipeAxis: Equatable { case horizontal, vertical }

enum SwipeLogic {
    static func side(of offset: CGFloat) -> SwipeSide? {
        offset > 0 ? .leading : offset < 0 ? .trailing : nil
    }

    /// Horizontal or vertical, once the first movement is long enough to tell; nil until then.
    static func axis(dx: CGFloat, dy: CGFloat) -> SwipeAxis? {
        guard abs(dx) + abs(dy) >= AppConfig.swipe.lockDistance else { return nil }
        return abs(dx) > abs(dy) ? .horizontal : .vertical
    }

    /// Where the row is drawn for the fingers' offset: one to one up to the buttons, then pulled back (the rubber band).
    /// A side with no buttons only gives a little.
    static func shown(offset: CGFloat, reach: SwipeReach) -> CGFloat {
        guard let side = side(of: offset) else { return 0 }
        let sign: CGFloat = side == .leading ? 1 : -1
        let beyond = abs(offset)
        let own = reach.of(side)
        let drawn: CGFloat
        if own <= 0 {
            drawn = min(beyond * AppConfig.swipe.resistance, AppConfig.swipe.emptyGive)
        } else {
            drawn = beyond <= own ? beyond : own + (beyond - own) * AppConfig.swipe.resistance
        }
        return sign * drawn
    }

    /// What the row does when the fingers lift. `velocity` is the fingers' speed in points per second, signed like the
    /// offset; it moves the decision by where the row would have gone, so a short, quick swipe opens it.
    static func settle(offset: CGFloat, velocity: CGFloat, reach: SwipeReach, rowWidth: CGFloat) -> SwipeEnd {
        guard let side = side(of: offset), reach.of(side) > 0 else { return .rest }
        let own = reach.of(side)
        let sign: CGFloat = side == .leading ? 1 : -1
        if abs(offset) >= rowWidth * AppConfig.swipe.fullFraction { return .full(side) }
        let projected = (offset + velocity * AppConfig.swipe.projection) * sign
        return projected >= own * AppConfig.swipe.openFraction ? .open(side) : .rest
    }

    /// Where the row's content rests for an end.
    static func target(for end: SwipeEnd, reach: SwipeReach, rowWidth: CGFloat) -> CGFloat {
        switch end {
        case .rest: 0
        case .open(let side): (side == .leading ? 1 : -1) * reach.of(side)
        case .full(let side): (side == .leading ? 1 : -1) * rowWidth
        }
    }

    /// A click closes an open row unless it is on one of the buttons.
    static func closes(openRow: Bool, onButtons: Bool) -> Bool { openRow && !onButtons }
}

/// The fingers' speed from their latest movements.
struct SwipeVelocity: Equatable {
    private var samples: [(time: TimeInterval, delta: CGFloat)] = []

    static func == (a: SwipeVelocity, b: SwipeVelocity) -> Bool {
        a.samples.count == b.samples.count
            && zip(a.samples, b.samples).allSatisfy { $0.time == $1.time && $0.delta == $1.delta }
    }

    mutating func add(delta: CGFloat, at time: TimeInterval) {
        samples.append((time, delta))
        samples.removeAll { time - $0.time > AppConfig.swipe.velocityWindow }
    }

    /// Points per second over the window, 0 without movement.
    var value: CGFloat {
        guard let first = samples.first, let last = samples.last, last.time > first.time else { return 0 }
        let moved = samples.dropFirst().reduce(0) { $0 + $1.delta }
        return moved / CGFloat(last.time - first.time)
    }

    mutating func reset() { samples.removeAll() }
}

/// A damped spring from the system's two spring numbers (how long it seems to take, how much it bounces), stepped by time.
struct SwipeSpring {
    var position: CGFloat
    var velocity: CGFloat = 0
    var target: CGFloat

    /// Moves by `dt` seconds (long steps are cut so a slow frame cannot throw the row). True once it has come to rest.
    mutating func step(_ dt: TimeInterval) -> Bool {
        let omega = 2 * CGFloat.pi / CGFloat(AppConfig.swipe.springDuration)
        let damping = 2 * (1 - CGFloat(AppConfig.swipe.springBounce)) * omega
        var remaining = min(dt, AppConfig.swipe.longestStep)
        let slice: TimeInterval = AppConfig.swipe.integrationStep
        while remaining > 0 {
            let h = CGFloat(min(slice, remaining))
            let force = -omega * omega * (position - target) - damping * velocity
            velocity += force * h
            position += velocity * h
            remaining -= slice
        }
        let settled =
            abs(position - target) < AppConfig.swipe.rest && abs(velocity) < AppConfig.swipe.rest * 10
        if settled {
            position = target
            velocity = 0
        }
        return settled
    }
}
