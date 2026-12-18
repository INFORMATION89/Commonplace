import AppKit

/// One button a swipe on a note row can show.
struct SwipeSpec {
  let title: String
  let symbol: String
  let color: NSColor
  let run: () -> Void
}

/// A row's buttons for one side, side by side, each taking an equal share of the width they are given.
final class SwipeGroup: NSView {
  private let buttons: [NSButton]
  let specs: [SwipeSpec]

  init(specs: [SwipeSpec], done: @escaping () -> Void) {
    self.specs = specs
    buttons = specs.map { spec in
      let button = SwipeButton(spec: spec, done: done)
      return button
    }
    super.init(frame: .zero)
    wantsLayer = true
    buttons.forEach(addSubview)
    setAccessibilityElement(false)
  }
  required init?(coder: NSCoder) { nil }

  override func layout() {
    super.layout()
    let each = bounds.width / CGFloat(max(buttons.count, 1))
    for (index, button) in buttons.enumerated() {
      button.frame = NSRect(x: CGFloat(index) * each, y: 0, width: each, height: bounds.height)
    }
  }
}

private final class SwipeButton: NSButton {
  private let spec: SwipeSpec
  private let done: () -> Void

  init(spec: SwipeSpec, done: @escaping () -> Void) {
    self.spec = spec
    self.done = done
    super.init(frame: .zero)
    isBordered = false
    wantsLayer = true
    layer?.backgroundColor = spec.color.cgColor
    image = NSImage(systemSymbolName: spec.symbol, accessibilityDescription: spec.title)?.withSymbolConfiguration(.init(pointSize: Metric.swipeSymbol, weight: .medium))
    imagePosition = .imageAbove
    contentTintColor = .white
    attributedTitle = NSAttributedString(
      string: spec.title, attributes: [.foregroundColor: NSColor.white, .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)])
    target = self
    action = #selector(press)
    setAccessibilityLabel(spec.title)
  }
  required init?(coder: NSCoder) { nil }

  @objc private func press() {
    done()
    spec.run()
  }
}

/// The swipe on the note list: two fingers sideways on a row move it with the fingers, past the buttons it is pulled back
/// (the rubber band), and when the fingers lift it settles open or closed on a spring. A swipe all the way runs the first
/// action. One row is open at a time; a click elsewhere, or scrolling, closes it. The arithmetic is `SwipeLogic` (tested).
@MainActor final class SwipeController: NSObject {
  weak var table: NoteTableView?
  /// The actions of a side for the note in a row, in the order the settings give them.
  var specs: (_ row: Int, _ side: SwipeSide) -> [SwipeSpec] = { _, _ in [] }

  private var tracking: (row: Int, axis: SwipeAxis?, raw: CGFloat, velocity: SwipeVelocity)?
  /// The row that is open (or settling), by its note, so it stays with its note while the list changes.
  fileprivate(set) var openRow: Int?
  private var spring: SwipeSpring?
  private var link: CADisplayLink?
  /// A test run on a locked screen gets no display frames, so it is ticked by a timer instead.
  private var ticker: Timer?
  private var arrival: SwipeEnd = .rest
  private var click: Any?

  private func rowView(_ row: Int) -> NoteRowView? { table?.rowView(atRow: row, makeIfNecessary: false) as? NoteRowView }
  private func reach(_ row: Int) -> SwipeReach {
    SwipeReach(leading: width(of: row, .leading), trailing: width(of: row, .trailing))
  }
  private func width(of row: Int, _ side: SwipeSide) -> CGFloat { CGFloat(specs(row, side).count) * Metric.swipeButton }

  func watch() {
    guard click == nil else { return }
    click = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
      MainActor.assumeIsolated {
        guard let self, let table = self.table, let open = self.openRow, event.window === table.window else { return }
        let point = table.convert(event.locationInWindow, from: nil)
        let onButtons = self.rowView(open).map { $0.buttonsContain(table.convert(point, to: $0)) } ?? false
        if SwipeLogic.closes(openRow: true, onButtons: onButtons) { self.close() }
      }
      return event
    }
  }

  // MARK: Fingers

  /// A scroll event over the table. True when the swipe takes it (the table does not scroll).
  func handle(_ event: NSEvent) -> Bool {
    guard let table, event.hasPreciseScrollingDeltas else { return false }
    switch event.phase {
    case .began, .mayBegin:
      let row = table.row(at: table.convert(event.locationInWindow, from: nil))
      if let open = openRow, open != row { close() }
      tracking = row >= 0 && !specs(row, .trailing).isEmpty || row >= 0 && !specs(row, .leading).isEmpty
        ? (row, nil, spring == nil ? shown(row) * 1 : (spring?.position ?? 0), SwipeVelocity()) : nil
      if tracking != nil { stopSpring() }
      fallthrough
    case .changed:
      guard var state = tracking else { return false }
      let dx = event.scrollingDeltaX * (event.isDirectionInvertedFromDevice ? 1 : -1) * -1
      let dy = event.scrollingDeltaY
      if state.axis == nil { state.axis = SwipeLogic.axis(dx: dx, dy: dy) }
      guard state.axis == .horizontal else {
        // Scrolling the list closes an open row and is left to the table.
        if state.axis == .vertical, openRow != nil { close() }
        tracking = state
        return false
      }
      state.raw += dx
      state.velocity.add(delta: dx, at: event.timestamp)
      tracking = state
      draw(row: state.row, offset: SwipeLogic.shown(offset: state.raw, reach: reach(state.row)))
      openRow = state.row
      return true
    case .ended, .cancelled:
      guard let state = tracking else { return false }
      tracking = nil
      guard state.axis == .horizontal else { return false }
      let reach = reach(state.row)
      let end = SwipeLogic.settle(offset: state.raw, velocity: state.velocity.value, reach: reach, rowWidth: table.bounds.width)
      go(to: end, row: state.row, velocity: state.velocity.value)
      return true
    default:
      // The coasting that follows a swipe is ours too, so the list does not move under it.
      return tracking != nil || (event.momentumPhase != [] && openRow != nil && spring != nil)
    }
  }

  private func shown(_ row: Int) -> CGFloat { rowView(row)?.swipeOffset ?? 0 }

  // MARK: Settling

  private func go(to end: SwipeEnd, row: Int, velocity: CGFloat) {
    guard let view = rowView(row) else { return }
    let rowWidth = table?.bounds.width ?? 0
    let target = SwipeLogic.target(for: end, reach: reach(row), rowWidth: rowWidth)
    arrival = end
    openRow = end == .rest ? nil : row
    if Motion.still {
      // No bounce: it slides there over a short time.
      var slide = SwipeSpring(position: view.swipeOffset, target: target)
      slide.velocity = 0
      spring = slide
      reducedStart = (view.swipeOffset, target, CACurrentMediaTime())
    } else {
      spring = SwipeSpring(position: view.swipeOffset, velocity: velocity, target: target)
      reducedStart = nil
    }
    runLink(row)
  }
  private var reducedStart: (from: CGFloat, to: CGFloat, at: CFTimeInterval)?
  private var moving = -1
  private var last: CFTimeInterval = 0

  private func runLink(_ row: Int) {
    moving = row
    last = CACurrentMediaTime()
    stopTicking()
    guard let view = rowView(row) else { return finish(row) }
    if Motion.unattended {
      ticker = Timer.scheduledTimer(withTimeInterval: AppConfig.swipe.integrationStep * 4, repeats: true) { [weak self] _ in
        MainActor.assumeIsolated { self?.tick(nil) }
      }
      return
    }
    let link = view.displayLink(target: self, selector: #selector(tickFrame))
    link.add(to: .main, forMode: .common)
    self.link = link
  }
  private func stopTicking() {
    link?.invalidate()
    link = nil
    ticker?.invalidate()
    ticker = nil
  }
  @objc private func tickFrame(_ link: CADisplayLink) { tick(link) }
  private func stopSpring() {
    stopTicking()
    spring = nil
    reducedStart = nil
  }
  private func tick(_ link: CADisplayLink?) {
    guard var spring, rowView(moving) != nil else { return finish(moving) }
    let now = CACurrentMediaTime()
    let dt = now - last
    last = now
    var settled: Bool
    if let slide = reducedStart {
      let t = min(1, (now - slide.at) / AppConfig.swipe.reducedSlide)
      spring.position = slide.from + (slide.to - slide.from) * CGFloat(t)
      settled = t >= 1
    } else {
      settled = spring.step(dt)
    }
    self.spring = spring
    draw(row: moving, offset: spring.position)
    if settled { finish(moving) }
  }
  private func finish(_ row: Int) {
    stopSpring()
    if case .full(let side) = arrival {
      // All the way: the side's first action runs, and the row goes back to rest (the list redraws without it if it was deleted).
      arrival = .rest
      let first = specs(row, side).first
      openRow = nil
      rowView(row)?.resetSwipe()
      first?.run()
    }
  }

  private func draw(row: Int, offset: CGFloat) {
    guard let view = rowView(row) else { return }
    let side = SwipeLogic.side(of: offset)
    if let side, view.activeSide != side { view.showSwipe(side, specs(row, side), done: { [weak self] in self?.close() }) }
    view.moveContent(to: offset)
  }

  /// Puts the open row back, with the same spring.
  func close() {
    guard let row = openRow, rowView(row) != nil else { openRow = nil; return }
    go(to: .rest, row: row, velocity: 0)
  }
  /// The list changed under an open row: nothing stays open.
  func reset() {
    if let row = openRow { rowView(row)?.resetSwipe() }
    stopSpring()
    openRow = nil
    tracking = nil
  }
}

#if SELF_TEST
extension SwipeController {
  /// For the self-test: opens a row's trailing buttons at once, as a finished swipe would.
  func openForTest(row: Int) {
    guard let view = table?.rowView(atRow: row, makeIfNecessary: false) as? NoteRowView else { return }
    let side = SwipeSide.trailing
    view.showSwipe(side, specs(row, side), done: { [weak self] in self?.close() })
    view.moveContent(to: -CGFloat(specs(row, side).count) * Metric.swipeButton)
    openRow = row
  }
  func isOpenForTest(row: Int) -> Bool { openRow == row }
}
#endif
