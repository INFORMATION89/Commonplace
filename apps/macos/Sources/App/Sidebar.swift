import CommonplaceCore
import SwiftUI

/// What the note list remembers between redraws.
@Observable @MainActor final class SidebarState {
  /// Raised to move focus into the search field.
  var searchFocus = 0
  var purging: DeletedNote?
}

/// The notes of the library, grouped by date, with search, Recently Deleted and the app's messages.
struct Sidebar: View {
  let notes: NotesModel
  @Bindable var state: SidebarState

  var body: some View {
    VStack(spacing: 0) {
      if !notes.showingDeleted {
        SearchField(prompt: "Search Notes", text: query, focus: state.searchFocus, onCancel: { notes.search("") })
          .padding(.horizontal, Metric.gap)
          .padding(.vertical, Metric.gap)
      }
      if notes.showingDeleted { deleted } else { list }
      footer
    }
    .confirmationDialog(
      "Delete “\(state.purging?.title ?? "")” permanently?", isPresented: Binding(get: { state.purging != nil }, set: { if !$0 { state.purging = nil } }),
      presenting: state.purging
    ) { note in
      Button("Delete Permanently", role: .destructive) { Task { await notes.purge(note.deletionId) } }
    } message: { _ in
      Text("This cannot be undone.")
    }
  }

  /// The search words live in the notes model only; the field reads and writes them there.
  private var query: Binding<String> { Binding(get: { notes.query }, set: { notes.search($0) }) }

  private var list: some View {
    let selection = Binding<String?>(get: { notes.openID }, set: { id in if let id, id != notes.openID { Task { await notes.openNote(id) } } })
    return List(selection: selection) {
      if notes.query.isEmpty {
        ForEach(DateGroups.group(notes.notes, now: Date(), calendar: .current)) { group in
          Section(group.title) { ForEach(group.notes, id: \.meta.id) { Row(hit: $0) } }
        }
      } else {
        Section("\(notes.notes.count) found") { ForEach(notes.notes, id: \.meta.id) { Row(hit: $0) } }
      }
    }
    .listStyle(.sidebar)
    .overlay {
      if notes.notes.isEmpty {
        ContentUnavailableView(notes.query.isEmpty ? "No Notes" : "No Results", systemImage: notes.query.isEmpty ? "note.text" : "magnifyingglass",
          description: Text(notes.query.isEmpty ? "Press ⌘N to write one." : "Try other words."))
      }
    }
    .accessibilityIdentifier("noteList")
  }

  private var deleted: some View {
    List {
      Section("Recently Deleted") {
        ForEach(notes.deleted, id: \.deletionId) { note in
          HStack {
            Text(note.title.isEmpty ? "Untitled" : note.title).lineLimit(1)
            Spacer()
            Button("Restore") { Task { await notes.restore(note.deletionId, thenOpen: false) } }
            Button("Delete…", role: .destructive) { state.purging = note }
          }
          .accessibilityIdentifier("deletedRow.\(note.deletionId)")
        }
      }
    }
    .listStyle(.sidebar)
    .overlay { if notes.deleted.isEmpty { ContentUnavailableView("Nothing Deleted", systemImage: "trash") } }
  }

  private var footer: some View {
    VStack(alignment: .leading, spacing: Metric.rowGap) {
      Divider()
      Button { Task { if notes.showingDeleted { await notes.hideDeleted() } else { await notes.showDeleted() } } } label: {
        Label(notes.showingDeleted ? "Back to Notes" : "Recently Deleted", systemImage: notes.showingDeleted ? "chevron.backward" : "trash")
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("recentlyDeleted")
      Text("Evaluation library. Separate from any other version of Commonplace.")
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("evaluationLabel")
    }
    .padding(Metric.gap)
  }

  private struct Row: View {
    let hit: NoteHit
    var body: some View {
      VStack(alignment: .leading, spacing: Metric.rowGap) {
        Text(hit.meta.title.isEmpty ? "Untitled" : hit.meta.title).font(.headline).lineLimit(1)
        Text(hit.preview.isEmpty ? "No additional text" : hit.preview).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
      }
      .tag(hit.meta.id)
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("noteRow.\(hit.meta.id)")
    }
  }
}
