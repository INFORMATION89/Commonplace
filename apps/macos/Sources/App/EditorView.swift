import AppKit
import SwiftUI

/// Use the native plain-text control so Markdown punctuation stays literal.
/// Clear native undo history when switching documents.
struct EditorView: NSViewRepresentable {
    let model: NotesModel
    let revision: Int

    func makeCoordinator() -> Coordinator { Coordinator(model, revision: revision) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        guard let text = scroll.documentView as? NSTextView else { return scroll }
        text.isRichText = false
        text.importsGraphics = false
        text.isAutomaticQuoteSubstitutionEnabled = false
        text.isAutomaticDashSubstitutionEnabled = false
        text.isAutomaticTextReplacementEnabled = false
        text.isAutomaticSpellingCorrectionEnabled = false
        text.isAutomaticLinkDetectionEnabled = false
        text.isAutomaticDataDetectionEnabled = false
        text.isAutomaticTextCompletionEnabled = false
        text.font = .preferredFont(forTextStyle: .body)
        text.textContainerInset = NSSize(width: DesignTokens.spacing, height: DesignTokens.spacing)
        text.setAccessibilityIdentifier("editor")
        text.setAccessibilityLabel("Note text")
        text.string = model.editorText
        text.delegate = context.coordinator
        text.allowsUndo = true
        context.coordinator.observeUndo(in: text)

        if model.openID == model.createdID {
            // Put typing after the new note's id, never inside it.
            text.setSelectedRange(NSRange(location: text.string.utf16.count, length: 0))
            Task { @MainActor [weak text] in
                guard let text else { return }
                text.window?.makeFirstResponder(text)
            }
        }
        return scroll
    }

    // SwiftUI creates a new view for each replacement. Reassigning the string
    // on each keystroke would interrupt marked text, undo and the selection.
    func updateNSView(_ scroll: NSScrollView, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        let model: NotesModel
        let revision: Int
        private let history = UndoManager()
        private weak var editor: NSTextView?

        init(_ model: NotesModel, revision: Int) {
            self.model = model
            self.revision = revision
        }

        func undoManager(for view: NSTextView) -> UndoManager? { history }

        func observeUndo(in view: NSTextView) {
            editor = view
            // AppKit may update the text without a textDidChange notification
            // on undo/redo. Read the final string after the undo group finishes.
            for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
                NotificationCenter.default.addObserver(
                    self, selector: #selector(syncText), name: name, object: history)
            }
        }

        func textDidChange(_ notification: Notification) {
            syncText()
        }

        @objc private func syncText() {
            guard revision == model.replacements, let view = editor else { return }
            model.edit(view.string)
        }
    }
}
