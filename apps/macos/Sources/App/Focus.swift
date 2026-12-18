import SwiftUI

/// Focus mode's exit: a band along the top edge of the window. The pointer entering it shows a quiet control that leaves
/// focus mode; the pointer leaving hides it again. Everywhere else it lets clicks through to the note.
final class FocusEdgeView: NSView {
  private let host: NSHostingView<ExitFocusButton>
  private(set) var isRevealed = false

  init(leave: @escaping () -> Void) {
    host = NSHostingView(rootView: ExitFocusButton(leave: leave))
    super.init(frame: .zero)
    host.translatesAutoresizingMaskIntoConstraints = false
    host.alphaValue = 0
    addSubview(host)
    NSLayoutConstraint.activate([
      host.centerXAnchor.constraint(equalTo: centerXAnchor),
      host.topAnchor.constraint(equalTo: topAnchor, constant: Metric.gap),
    ])
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    setAccessibilityElement(false)
  }
  required init?(coder: NSCoder) { nil }

  override func hitTest(_ point: NSPoint) -> NSView? {
    // Only the control itself takes clicks, and only while it shows.
    guard isRevealed, host.frame.contains(convert(point, from: superview)) else { return nil }
    return super.hitTest(point)
  }
  override func mouseEntered(with event: NSEvent) { reveal(true) }
  override func mouseExited(with event: NSEvent) { reveal(false) }

  func reveal(_ show: Bool) {
    guard show != isRevealed else { return }
    isRevealed = show
    guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return host.alphaValue = show ? 1 : 0 }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Timing.capsule
      host.animator().alphaValue = show ? 1 : 0
    }
  }
}

private struct ExitFocusButton: View {
  let leave: () -> Void
  var body: some View {
    Button(action: leave) {
      Label("Exit Focus", systemImage: "arrow.down.right.and.arrow.up.left")
        .font(.callout)
        .padding(.horizontal, Metric.gap + 4)
        .frame(height: Metric.barControl)
    }
    .buttonStyle(.plain)
    .surface(.glassBar)
    .help("Leave Focus Mode (Escape)")
    .accessibilityLabel("Exit Focus Mode")
  }
}
