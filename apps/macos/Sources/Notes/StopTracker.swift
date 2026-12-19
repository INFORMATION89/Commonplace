/// Follows a slider with a few stops while the app learns of each change late.
///
/// The control reports a stop as it passes it, but the value it shows only catches up after the change has made its
/// way through the page. Comparing a new stop with the one shown loses the way back: dragging 1 → 2 → 1 within one
/// drag never reported the second 1, as 1 was still "shown". It is compared with the last stop chosen instead.
struct StopTracker {
    /// The stop last chosen, or the stop shown when nothing is on its way.
    private(set) var last: Int
    /// Stops chosen whose arrival has not been seen yet, oldest first.
    private var pending: [Int] = []

    init(shown: Int) { last = shown }

    /// The control moved to `stop`. The stop to apply, or nil when it is the one already chosen.
    mutating func choose(_ stop: Int) -> Int? {
        guard stop != last else { return nil }
        last = stop
        pending.append(stop)
        return stop
    }

    /// The stop shown changed. A stop we chose arriving is not news; anything else (a reset, another window) is.
    mutating func shown(_ stop: Int) {
        if let arrived = pending.firstIndex(of: stop) {
            pending.removeFirst(arrived + 1)
            if pending.isEmpty { last = stop }
        } else {
            pending = []
            last = stop
        }
    }
}
