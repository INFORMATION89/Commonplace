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

enum GlassSwitchSize {
  case tall, regular, compact
  var height: CGFloat {
    switch self {
    case .tall: Metric.glassSwitch.tall
    case .regular: Metric.glassSwitch.regular
    case .compact: Metric.glassSwitch.compact
    }
  }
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
  var size = GlassSwitchSize.regular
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
private struct SlidingSwitch<Value: Hashable>: View {
  let spec: GlassSwitch<Value>
  /// A choice made and not yet answered: the glass sits there meanwhile, and goes back to `selection` when it is answered.
  @State private var pending: (value: Value, token: Int)?
  @State private var token = 0
  @State private var width: CGFloat = 0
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

  private var shown: Value { pending?.value ?? spec.selection }
  private var shownIndex: Int { spec.options.firstIndex { $0.value == shown } ?? 0 }
  private var math: SwitchMath { SwitchMath(width: width, inset: Metric.glassSwitch.inset, count: spec.options.count, rightToLeft: direction == .rightToLeft) }
  private var spring: Animation? {
    Motion.still ? nil : .spring(duration: Timing.switchDuration, bounce: Timing.switchBounce)
  }

  var body: some View {
    SwitchLayout(fills: spec.fills, truncates: spec.truncates, height: spec.size.height) {
      ForEach(spec.options) { option in cell(option) }
    }
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    .background(alignment: .topLeading) { glass }
    .background { Capsule().fill(.quaternary) }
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
    .accessibilityElement(children: .contain)
    .accessibilityLabel(spec.label)
    .accessibilityIdentifier(spec.identifier ?? "")
  }

  private func cell(_ option: GlassSwitchOption<Value>) -> some View {
    let selected = option.value == shown, strong = selected && contrast == .increased
    return Group {
      if let symbol = option.symbol {
        Image(systemName: symbol).symbolVariant(strong ? .fill : .none)
      } else {
        Text(option.text ?? option.name).lineLimit(1).truncationMode(.tail).fontWeight(strong ? .semibold : nil)
      }
    }
    .padding(.horizontal, Metric.glassSwitch.padding)
    .foregroundStyle(!enabled ? AnyShapeStyle(.tertiary) : selected ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
    .help(option.name)
    // Each choice is its own element with its name and state; the touch layer is the whole control.
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(option.name)
    .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    .accessibilityAction { activate(option.value) }
  }

  /// The one glass, a view that only moves: never replaced, so the system can carry it between tabs.
  private var glass: some View {
    let glassX: CGFloat = {
      if let press, press.dragging { return math.clampedX(press.x - math.segment / 2) }
      return math.restX(of: shownIndex)
    }()
    return GlassEffectContainer {
      Color.clear
        .frame(width: math.segment, height: spec.size.height - 2 * Metric.glassSwitch.inset)
        .glassEffect(enabled ? .regular.interactive() : .regular, in: .capsule)
        .glassEffectID("thumb", in: space)
    }
    .offset(x: glassX, y: Metric.glassSwitch.inset)
    .animation(press == nil ? spring : nil, value: glassX)
    .allowsHitTesting(false)
  }

  private var drag: some Gesture {
    DragGesture(minimumDistance: 0)
      .updating($press) { value, state, _ in
        let moved = abs(value.location.x - value.startLocation.x) > Metric.glassSwitch.dragStart
        state = Press(x: value.location.x, dragging: moved || state?.dragging == true)
      }
      .onEnded { value in
        let dragged = abs(value.location.x - value.startLocation.x) > Metric.glassSwitch.dragStart
        let index = dragged ? math.nearestIndex(glassX: math.clampedX(value.location.x - math.segment / 2)) : math.index(at: value.location.x)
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
      if pending?.token == mine { withAnimation(spring) { pending = nil } }
    }
  }
}

/// Equal segments side by side, each as wide as the widest content (or `shortest` when text may be cut). It reports that as
/// its width, so a parent can tell when it does not fit, and never gives less. With `fills` it takes whatever more it is offered.
@available(macOS 26, *)
private struct SwitchLayout: Layout {
  let fills: Bool
  let truncates: Bool
  let height: CGFloat

  private func segment(_ subviews: Subviews) -> CGFloat {
    truncates ? Metric.glassSwitch.shortest : subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let least = segment(subviews) * CGFloat(subviews.count) + 2 * Metric.glassSwitch.inset
    let offered = proposal.width.flatMap { $0.isFinite ? $0 : nil }
    return CGSize(width: fills ? max(offered ?? least, least) : least, height: height)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let math = SwitchMath(width: bounds.width, inset: Metric.glassSwitch.inset, count: subviews.count, rightToLeft: subviews.layoutDirection == .rightToLeft)
    for (index, subview) in subviews.enumerated() {
      subview.place(at: CGPoint(x: bounds.minX + math.restX(of: index) + math.segment / 2, y: bounds.midY), anchor: .center,
        proposal: ProposedViewSize(width: math.segment, height: bounds.height - 2 * Metric.glassSwitch.inset))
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
