import SwiftUI

/// The system search field, with the keys a result list needs.
struct SearchField: NSViewRepresentable {
  let prompt: String
  @Binding var text: String
  /// Change this to move focus here and select the text.
  var focus = 0
  var onMove: (Int) -> Void = { _ in }
  var onReturn: (_ backward: Bool) -> Void = { _ in }
  var onCancel: () -> Void = {}
  /// A large plain field with no frame, icon or clear button (the command palette draws its own).
  var large = false

  func makeCoordinator() -> Coordinator { Coordinator(self) }
  func makeNSView(context: Context) -> FocusingSearchField {
    let field = FocusingSearchField()
    field.placeholderString = prompt
    field.setAccessibilityLabel(prompt)
    field.sendsWholeSearchString = false
    field.delegate = context.coordinator
    if large {
      field.isBordered = false
      field.isBezeled = false
      field.drawsBackground = false
      field.focusRingType = .none
      field.font = .systemFont(ofSize: Metric.palette.fontSize)
      (field.cell as? NSSearchFieldCell)?.searchButtonCell = nil
      (field.cell as? NSSearchFieldCell)?.cancelButtonCell = nil
    }
    return field
  }
  func updateNSView(_ field: FocusingSearchField, context: Context) {
    context.coordinator.parent = self
    if field.stringValue != text { field.stringValue = text }
    field.placeholderString = field.stringValue.isEmpty ? prompt : ""
    guard focus != context.coordinator.focused else { return }
    context.coordinator.focused = focus
    field.awaitsFocus = true
    DispatchQueue.main.async { field.takeFocus() }
  }
  @MainActor final class Coordinator: NSObject, NSSearchFieldDelegate {
    var parent: SearchField
    var focused = 0
    init(_ parent: SearchField) { self.parent = parent }
    func controlTextDidChange(_ notification: Notification) {
      guard let field = notification.object as? NSSearchField else { return }
      parent.text = field.stringValue
      // The field draws its placeholder under the field editor's text, so it is
      // hidden explicitly while there is text and put back when the field is empty.
      field.placeholderString = field.stringValue.isEmpty ? parent.prompt : ""
    }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
      switch selector {
      case #selector(NSResponder.moveDown): parent.onMove(1)
      case #selector(NSResponder.moveUp): parent.onMove(-1)
      case #selector(NSResponder.insertNewline): parent.onReturn(NSApp.currentEvent?.modifierFlags.contains(.shift) == true)
      case #selector(NSResponder.insertNewlineIgnoringFieldEditor): parent.onReturn(true)
      case #selector(NSResponder.cancelOperation): parent.onCancel()
      default: return false
      }
      return true
    }
  }
}

/// Takes the keyboard when asked, or as soon as it has joined its window and
/// is visible. A panel that is still opening may not be ready when asked.
final class FocusingSearchField: NSSearchField {
  var awaitsFocus = false
  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    takeFocus()
  }
  override func viewDidUnhide() {
    super.viewDidUnhide()
    takeFocus()
  }
  func takeFocus() {
    guard awaitsFocus, !isHiddenOrHasHiddenAncestor, let window, window.makeFirstResponder(self) else { return }
    awaitsFocus = false
  }
}
