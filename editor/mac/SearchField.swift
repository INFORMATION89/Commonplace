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

  func makeCoordinator() -> Coordinator { Coordinator(self) }
  func makeNSView(context: Context) -> NSSearchField {
    let field = NSSearchField()
    field.placeholderString = prompt
    field.setAccessibilityLabel(prompt)
    field.sendsWholeSearchString = false
    field.delegate = context.coordinator
    return field
  }
  func updateNSView(_ field: NSSearchField, context: Context) {
    context.coordinator.parent = self
    if field.stringValue != text { field.stringValue = text }
    guard focus != context.coordinator.focused else { return }
    context.coordinator.focused = focus
    // The field may still be joining its window.
    DispatchQueue.main.async { field.window?.makeFirstResponder(field) }
  }
  @MainActor final class Coordinator: NSObject, NSSearchFieldDelegate {
    var parent: SearchField
    var focused = 0
    init(_ parent: SearchField) { self.parent = parent }
    func controlTextDidChange(_ notification: Notification) {
      if let field = notification.object as? NSSearchField { parent.text = field.stringValue }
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
