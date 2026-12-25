import SwiftUI

/// One choice of a `GlassSwitch`: its value, its full name (what VoiceOver says and the tooltip shows), and what is drawn:
/// a symbol, or text (the name when none is given).
struct GlassSwitchOption<Value: Hashable>: Identifiable {
  let value: Value
  let name: String
  var symbol: String?
  var text: String?
  var id: Value { value }
}

/// A switch between a few choices, as one piece of the system's glass that slides to the chosen one over a quiet track. It
/// is the shared form of the inspector's tabs, the Tasks views, the search scope and the search matching. Before macOS 26
/// it is the plain segmented picker. The model is the truth: the glass always ends on `selection`, even when a choice is
/// refused or answered late.
struct GlassSwitch<Value: Hashable>: View {
  /// The group's name for VoiceOver.
  let label: String
  let options: [GlassSwitchOption<Value>]
  let selection: Value
  /// Takes the width it is given (equal segments), or only the width its content needs.
  var fills = true
  /// Text may be cut with an ellipsis (a place's name). Otherwise the least width keeps every word whole.
  var truncates = false
  var identifier: String?
  /// Called when the chosen tab is clicked again (nothing changes, but Search still takes the keyboard).
  var again: ((Value) -> Void)?
  /// Called once per click or drag, when it is let go, with the new value. It may take time.
  let choose: @MainActor (Value) async -> Void

  var body: some View {
    if #available(macOS 26, *) {
      SlidingSwitch(spec: self)
    } else {
      // Keep the explicit closure: Swift 6.3 (CI's Xcode) crashes compiling `set: choose`.
      LeastWidth {
        Picker(label, selection: Binding(get: { selection }, set: { value in Task { await choose(value) } })) {
          ForEach(options) { option in
            Group {
              if let symbol = option.symbol { Image(systemName: symbol) } else { Text(option.text ?? option.name) }
            }
            .accessibilityLabel(option.name).help(option.name).tag(option.value)
          }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .accessibilityIdentifier(identifier ?? "")
        .fixedSize(horizontal: !fills, vertical: false)
      }
    }
  }
}

@available(macOS 26, *)
private struct IsGlass: LayoutValueKey { static let defaultValue = false }

@available(macOS 26, *)
private struct SlidingSwitch<Value: Hashable>: View {
  let spec: GlassSwitch<Value>
  /// A choice made and not yet answered: the glass sits there meanwhile, and goes back to `selection` once the model has had time to answer.
  @State private var pending: (value: Value, token: Int)?
  @State private var token = 0
  /// Where each tab was placed, in the switch's own coordinates.
  @State private var frames: [Value: CGRect] = [:]
  @GestureState private var press: Press?
  @Environment(\.layoutDirection) private var direction
  @Environment(\.isEnabled) private var enabled
  @Environment(\.colorSchemeContrast) private var contrast
  @Namespace private var space

  /// A press in progress: where the pointer is, and whether it has moved far enough to be a drag.
  private struct Press: Equatable {
    var x: CGFloat
    var dragging: Bool
  }

  private static var area: String { "glassSwitch" }
  private var shown: Value { pending?.value ?? spec.selection }
  private var shownIndex: Int { spec.options.firstIndex { $0.value == shown } ?? 0 }
  private var math: SwitchMath {
    SwitchMath(segments: spec.options.map { option in
      frames[option.value].map { SwitchMath.Segment(x: $0.minX, width: $0.width) } ?? SwitchMath.Segment(x: 0, width: 0)
    }, rightToLeft: direction == .rightToLeft)
  }
  /// The glass's place as a fractional option number: the shown option, or wherever a drag has taken it.
  private var position: Double {
    if let press, press.dragging { return math.position(atX: press.x) }
    return Double(shownIndex)
  }
  private var spring: Animation? {
    Motion.still ? nil : .spring(duration: Timing.switchDuration, bounce: Timing.switchBounce)
  }

  var body: some View {
    SwitchLayout(fills: spec.fills, truncates: spec.truncates, equal: spec.options.allSatisfy { $0.symbol != nil }, position: position) {
      glass.layoutValue(key: IsGlass.self, value: true)
      ForEach(spec.options) { option in cell(option) }
    }
    // The layout animates the glass's place and width itself, so it is one piece the whole way.
    .animation(press == nil ? spring : nil, value: position)
    .background { Capsule().fill(.quaternary) }
    .coordinateSpace(.named(Self.area))
    .contentShape(.capsule)
    // One gesture for a click and a drag. The choice is made once, when it is let go; the glass follows the pointer meanwhile.
    .gesture(drag, including: enabled ? .all : .none)
    // One Tab stop for the group (by keyboard only, so a click never takes the keyboard from the note); the arrows move the choice.
    .focusable(true, interactions: .activate)
    .onMoveCommand { direction in
      guard enabled else { return }
      switch direction {
      case .left: step(right: false)
      case .right: step(right: true)
      default: break
      }
    }
    // The model's value arrived: nothing is pending any more.
    .onChange(of: spec.selection) { _, value in if pending?.value == value { pending = nil } }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(spec.label)
    .accessibilityIdentifier(spec.identifier ?? "")
  }

  private func cell(_ option: GlassSwitchOption<Value>) -> some View {
    let selected = option.value == shown, strong = selected && contrast == .increased
    // Read here: the geometry closure below is Sendable and cannot reach the view's own type.
    let area = Self.area
    return Group {
      if let symbol = option.symbol {
        Image(systemName: symbol).symbolVariant(strong ? .fill : .none)
      } else {
        Text(option.text ?? option.name).lineLimit(1).truncationMode(.tail).fontWeight(strong ? .semibold : nil)
      }
    }
    .font(.callout)
    .padding(.horizontal, Metric.glassSwitch.padding)
    .foregroundStyle(!enabled ? AnyShapeStyle(.tertiary) : selected ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
    .help(option.name)
    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(area)) } action: { frames[option.value] = $0 }
    // Each choice is its own element with its name and state; the touch layer is the whole control.
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(option.name)
    .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    .accessibilityAction { activate(option.value) }
  }

  /// The one glass, a view that only moves: never replaced, so the system can carry it between tabs.
  private var glass: some View {
    GlassEffectContainer {
      Color.clear
        .glassEffect(enabled ? .regular.interactive() : .regular, in: .capsule)
        .glassEffectID("thumb", in: space)
    }
    .allowsHitTesting(false)
  }

  private var drag: some Gesture {
    DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.area))
      .updating($press) { value, state, _ in
        let moved = abs(value.location.x - value.startLocation.x) > Metric.glassSwitch.dragStart
        state = Press(x: value.location.x, dragging: moved || state?.dragging == true)
      }
      .onEnded { value in
        let index = math.index(at: value.location.x)
        if spec.options.indices.contains(index) { activate(spec.options[index].value) }
      }
  }

  private func step(right: Bool) {
    let index = math.step(from: shownIndex, right: right)
    if index != shownIndex, spec.options.indices.contains(index) { activate(spec.options[index].value) }
  }

  /// A choice. The glass goes to it at once and stays until the model answers; whatever the answer, it then rests on the model's value.
  private func activate(_ value: Value) {
    guard enabled else { return }
    if value == spec.selection && pending == nil {
      spec.again?(value)
      return
    }
    if value == shown { return }
    token += 1
    let mine = token
    withAnimation(spring) { pending = (value, mine) }
    Task { @MainActor in
      await spec.choose(value)
      // Answered, but the value may not have arrived yet: it gets a moment, so the glass does not jump back and forth.
      if spec.selection != value { try? await Task.sleep(for: .seconds(Timing.switchGrace)) }
      if pending?.token == mine { withAnimation(spring) { pending = nil } }
    }
  }
}

/// Tabs side by side: each as wide as its own content plus an even share of the spare width (icons all as wide as the widest),
/// and the one glass between them at a fractional `position`, which is animatable so the glass slides and changes width in
/// one piece. It reports the least width its content needs and never gives less. With `fills` it takes whatever more it is offered.
@available(macOS 26, *)
private struct SwitchLayout: Layout {
  let fills: Bool
  let truncates: Bool
  let equal: Bool
  var position: Double
  var animatableData: Double {
    get { position }
    set { position = newValue }
  }

  private func cells(_ subviews: Subviews) -> [LayoutSubview] { subviews.filter { !$0[IsGlass.self] } }
  private func naturals(_ cells: [LayoutSubview]) -> [CGFloat] {
    let widths = cells.map { $0.sizeThatFits(.unspecified).width }
    return equal ? widths.map { _ in widths.max() ?? 0 } : widths
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let cells = cells(subviews), widths = naturals(cells)
    let inset = Metric.glassSwitch.inset
    let tallest = cells.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
    // Larger text makes the track taller instead of clipping.
    let height = max(Metric.glassSwitch.height, tallest + 2 * inset)
    let least = (truncates ? widths.map { min($0, Metric.glassSwitch.shortest) } : widths).reduce(0, +) + 2 * inset
    let offered = proposal.width.flatMap { $0.isFinite ? $0 : nil }
    return CGSize(width: fills ? max(offered ?? least, least) : least, height: height)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let cells = cells(subviews), inset = Metric.glassSwitch.inset
    let widths = SwitchMath.fit(naturals: naturals(cells), total: bounds.width - 2 * inset)
    let rtl = subviews.layoutDirection == .rightToLeft
    let math = SwitchMath(segments: SwitchMath.segments(widths: widths, inset: inset, rightToLeft: rtl), rightToLeft: rtl)
    for (index, cell) in cells.enumerated() where math.segments.indices.contains(index) {
      let segment = math.segments[index]
      cell.place(at: CGPoint(x: bounds.minX + segment.mid, y: bounds.midY), anchor: .center,
        proposal: ProposedViewSize(width: segment.width, height: bounds.height - 2 * inset))
    }
    let glass = math.glass(at: position)
    for subview in subviews where subview[IsGlass.self] {
      subview.place(at: CGPoint(x: bounds.minX + glass.x, y: bounds.minY + inset), anchor: .topLeading,
        proposal: ProposedViewSize(width: glass.width, height: bounds.height - 2 * inset))
    }
  }
}

/// Reports its one child's smallest width as the width it would like, so `ViewThatFits` chooses it whenever the child can be
/// shown at its real minimum. Used for the plain picker before macOS 26.
private struct LeastWidth: Layout {
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    guard let view = subviews.first else { return .zero }
    let least = view.sizeThatFits(ProposedViewSize(width: 0, height: proposal.height))
    guard let width = proposal.width else { return least }
    return view.sizeThatFits(ProposedViewSize(width: max(width, least.width), height: proposal.height))
  }
  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
  }
}
