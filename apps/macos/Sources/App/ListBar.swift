import AppKit
import SwiftUI

/// The list column's header (place, count, search and what belongs to the list) as Apple's top accessory of the list's split
/// item, macOS 26 and later. The system keeps the list clear of it and draws one even surface under the toolbar and the bar; its
/// height follows the SwiftUI content.
@available(macOS 26, *)
@MainActor final class ListBarAccessory: NSSplitViewItemAccessoryViewController {
  private let host: NSHostingView<SidebarBar>
  private let state: SidebarState
  private let column: () -> NSView?

  /// The accessory's own view, for the keyboard-focus check.
  var hostView: NSView { host }

  init(notes: NotesModel, state: SidebarState, column: @escaping () -> NSView?) {
    host = NSHostingView(rootView: SidebarBar(notes: notes, state: state, bottom: Metric.barBottom))
    // Its height follows the content. Minimum and maximum sizes are not asked for: with them the system measured the whole
    // header, the Tasks switch and its fallback menu included, again on every change.
    host.sizingOptions = [.intrinsicContentSize]
    self.state = state
    self.column = column
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable) required init?(coder: NSCoder) { fatalError("not from a nib") }

  override func loadView() { view = host }

  /// The system sets the accessory in from the column's edge; the bar's own side margin makes up the difference, so its text
  /// starts where the rows' text does.
  override func viewDidLayout() {
    super.viewDidLayout()
    guard let column = column(), host.window != nil else { return }
    let margin = max(0, host.convert(host.bounds, to: column).minX)
    if abs(margin - state.accessoryMargin) > 0.5 {
      DispatchQueue.main.async { [state] in state.accessoryMargin = margin }
    }
  }
}
