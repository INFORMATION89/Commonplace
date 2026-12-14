import SwiftUI

/// The plain editor. The writing editor replaces this view in a later batch.
struct EditorView: View {
    let model: NotesModel

    @FocusState private var focused: Bool
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        TextEditor(text: Binding(get: { model.editorText }, set: { model.edit($0) }))
            .font(.body)
            .autocorrectionDisabled()
            .focused($focused)
            .padding(DesignTokens.spacing)
            .accessibilityIdentifier("editor")
            .accessibilityLabel("Note text")
            // A fresh text view for each note.
            .id(model.openID)
            // Only a new note takes the keyboard, so arrowing through the list works.
            .task(id: model.openID) {
                if model.openID == model.createdID { focused = true }
            }
            // Undo must never bring back another version's text.
            .onChange(of: model.replacements) { undoManager?.removeAllActions() }
    }
}
