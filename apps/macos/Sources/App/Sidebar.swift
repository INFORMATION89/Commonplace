import CommonplaceCore
import SwiftUI

/// What the note list remembers between redraws.
@Observable @MainActor final class SidebarState {
  /// Raised to move focus into the search field.
  var searchFocus = 0
  var purging: DeletedNote?
}

/// What the sidebar offers: the library's notes, and the ones deleted.
private enum SidebarPlace: Hashable { case all, deleted }

/// The left column: All Notes and Recently Deleted, with the library's own commands.
struct LibrarySidebar: View {
  let notes: NotesModel
  let search: () -> Void

  var body: some View {
    VStack(spacing: 0) {
      List(selection: Binding<SidebarPlace?>(get: { notes.showingDeleted ? .deleted : .all }, set: { place in
        guard let place else { return }
        Task { if place == .deleted { await notes.showDeleted() } else { await notes.hideDeleted() } }
      })) {
        Section("Library") {
          Label("All Notes", systemImage: "note.text").tag(SidebarPlace.all).accessibilityIdentifier("allNotes")
          Label("Recently Deleted", systemImage: "trash").tag(SidebarPlace.deleted).accessibilityIdentifier("recentlyDeleted")
        }
        Section("Commands") {
          Button { Task { await notes.newNote() } } label: { Label("New Note", systemImage: "square.and.pencil") }
            .buttonStyle(.plain).accessibilityIdentifier("sidebarNewNote")
          Button(action: search) { Label("Search Notes", systemImage: "magnifyingglass") }
            .buttonStyle(.plain).accessibilityIdentifier("sidebarSearch")
        }
      }
      .listStyle(.sidebar)
      Text("Evaluation library. Separate from any other version of Commonplace.")
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .padding(Metric.gap)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("evaluationLabel")
    }
  }
}

/// The notes of the library, grouped by date, with search (or the deleted ones) and the app's messages.
struct Sidebar: View {
  let notes: NotesModel
  let library: Library?
  @Bindable var state: SidebarState

  var body: some View {
    VStack(spacing: 0) {
      if !notes.showingDeleted {
        SearchField(prompt: "Search Notes", text: query, focus: state.searchFocus, onCancel: { notes.search("") })
          .padding(.horizontal, Metric.gap)
          .padding(.vertical, Metric.gap)
      }
      if notes.showingDeleted { deleted } else { list }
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
        let now = Date()
        ForEach(notes.groups, id: \.listID) { group in
          Section(group.title(now: now, calendar: .current)) { ForEach(group.notes, id: \.meta.id) { row($0) } }
        }
      } else {
        Section("\(notes.notes.count) found") { ForEach(notes.notes, id: \.meta.id) { row($0) } }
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

  /// A row, with its actions: right-click and a swipe (a full swipe deletes, and the message offers Undo).
  private func row(_ hit: NoteHit) -> some View {
    Row(hit: hit)
      .contextMenu {
        Button("Open") { Task { await notes.openNote(hit.meta.id) } }
        Button("Rename") { Task { await notes.renameNote(hit.meta.id) } }
        pinButton(hit)
        if let url = library?.folder?.appending(path: hit.meta.path) {
          Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        }
        Divider()
        Button("Delete", role: .destructive) { Task { await notes.deleteNote(hit.meta.id) } }
      }
      // A short swipe shows Delete and Pin; a full swipe takes the first, Delete (decision A9, D-055).
      .swipeActions(edge: .trailing, allowsFullSwipe: true) {
        Button(role: .destructive) { Task { await notes.deleteNote(hit.meta.id) } } label: { Label("Delete", systemImage: "trash") }
        pinButton(hit).tint(.orange)
      }
  }

  /// Pin or Unpin, by whether the note is pinned now. A note that has never been edited has no id of its own to pin by.
  @ViewBuilder private func pinButton(_ hit: NoteHit) -> some View {
    let isPinned = notes.pinned.contains(hit.meta.id)
    Button { Task { await notes.setPinned(hit.meta.id, !isPinned) } } label: {
      Label(isPinned ? "Unpin" : "Pin", systemImage: isPinned ? "pin.slash" : "pin")
    }
    .disabled(!isPinned && !hit.meta.hasStableId)
  }

  private struct Row: View {
    let hit: NoteHit
    var body: some View {
      VStack(alignment: .leading, spacing: Metric.rowGap) {
        Text(hit.meta.title.isEmpty ? "Untitled" : hit.meta.title).font(.headline).lineLimit(1)
        Text(hit.preview.isEmpty ? "No additional text" : hit.preview).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
        let folders = Breadcrumb(path: hit.meta.path, title: hit.meta.title).folders
        if !folders.isEmpty { Text(folders.joined(separator: Breadcrumb.separator)).font(.caption).foregroundStyle(.tertiary).lineLimit(1) }
      }
      .tag(hit.meta.id)
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("noteRow.\(hit.meta.id)")
    }
  }
}
