import CommonplaceCore
import SwiftUI

struct NoteList: View {
    let model: NotesModel

    @State private var selection: String?

    var body: some View {
        List(model.notes, id: \.id, selection: $selection) { note in
            NoteRow(title: note.title, detail: detail(note))
        }
        .accessibilityIdentifier("noteList")
        .accessibilityLabel("Notes")
        .onAppear { selection = model.openID }
        .onChange(of: model.openID) { selection = model.openID }
        .onChange(of: selection) {
            guard let selection, selection != model.openID else { return }
            // Stays on the open note if it could not be saved or opened.
            if !model.openNote(selection) { self.selection = model.openID }
        }
    }

    /// When the note changed, and its folder if it is in one.
    private func detail(_ note: NoteMeta) -> String {
        let changed = Date(timeIntervalSince1970: Double(note.modifiedMs) / 1000)
            .formatted(date: .abbreviated, time: .shortened)
        guard let slash = note.path.lastIndex(of: "/") else { return changed }
        return "\(changed) · \(note.path[..<slash])"
    }
}

struct DeletedList: View {
    let model: NotesModel
    let ui: UIState

    var body: some View {
        List(model.deleted, id: \.deletionId) { entry in
            HStack(spacing: DesignTokens.spacing) {
                NoteRow(
                    title: entry.title,
                    detail: Date(timeIntervalSince1970: Double(entry.deletedMs) / 1000)
                        .formatted(date: .abbreviated, time: .shortened))
                Spacer()
                Button("Restore", systemImage: "arrow.uturn.backward") {
                    model.restore(entry.deletionId)
                }
                .help("Restore")
                .accessibilityLabel("Restore \(entry.title)")
                Button("Delete Permanently", systemImage: "trash.slash") {
                    ui.prompt = .purge(deletionId: entry.deletionId, title: entry.title)
                }
                .help("Delete Permanently")
                .accessibilityLabel("Delete \(entry.title) permanently")
            }
            .labelStyle(.iconOnly)
        }
        .accessibilityIdentifier("deletedList")
        .accessibilityLabel("Recently Deleted")
        .overlay {
            if model.deleted.isEmpty {
                Text("Nothing deleted").foregroundStyle(.secondary)
            }
        }
    }
}

struct NoteRow: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.spacingSmall) {
            Text(title).font(.headline).lineLimit(1)
            Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}
