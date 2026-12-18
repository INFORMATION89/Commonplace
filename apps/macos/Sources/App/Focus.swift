import SwiftUI

/// Focus mode's way out: a small glass button in the window's top trailing corner, always there while the interface is
/// hidden, faint until the pointer comes near. Everywhere else the corner lets clicks through to the note.
final class FocusEdgeView: NSView {
  private let host: NSHostingView<ExitFocusButton>
  /// True while the pointer is near the corner (the button is at full strength).
  private(set) var isRevealed = false

  init(hint: String, leave: @escaping () -> Void) {
    host = NSHostingView(rootView: ExitFocusButton(hint: hint, leave: leave))
    super.init(frame: .zero)
    host.translatesAutoresizingMaskIntoConstraints = false
    host.alphaValue = Metric.focusRestAlpha
    addSubview(host)
    NSLayoutConstraint.activate([
      host.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Metric.gap),
      host.topAnchor.constraint(equalTo: topAnchor, constant: Metric.gap),
    ])
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    setAccessibilityElement(false)
  }
  required init?(coder: NSCoder) { nil }

  override func hitTest(_ point: NSPoint) -> NSView? {
    // Only the button itself takes clicks.
    guard host.frame.contains(convert(point, from: superview)) else { return nil }
    return super.hitTest(point)
  }
  override func mouseEntered(with event: NSEvent) { reveal(true) }
  override func mouseExited(with event: NSEvent) { reveal(false) }

  func reveal(_ near: Bool) {
    guard near != isRevealed else { return }
    isRevealed = near
    let alpha = near ? 1 : Metric.focusRestAlpha
    guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return host.alphaValue = alpha }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Timing.capsule
      host.animator().alphaValue = alpha
    }
  }
}

private struct ExitFocusButton: View {
  let hint: String
  let leave: () -> Void
  var body: some View {
    Button(action: leave) {
      Image(systemName: "arrow.down.right.and.arrow.up.left")
        .font(.callout.weight(.medium))
        .frame(width: Metric.barControl, height: Metric.barControl)
        .contentShape(.circle)
    }
    .buttonStyle(.plain)
    .surface(.glassBar)
    .help(hint)
    .accessibilityLabel("Leave Focus Mode")
    .accessibilityIdentifier("leaveFocus")
  }
}
