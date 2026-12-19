import CommonplaceCore
import SwiftUI

/// What the note list remembers between redraws.
@Observable @MainActor final class SidebarState {
  /// Raised to move focus into the search field.
  var searchFocus = 0
  var purging: DeletedNote?
  /// The window's own colour (the writing paper): the list is drawn in it, so list, window and note are one surface.
  var paper: NSColor?
  /// True when the place, count and search field are in the column's top accessory (macOS 26), not in this view.
  var headerInAccessory = false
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
      if !state.headerInAccessory { ListHeader(notes: notes, state: state) }
      if notes.showingDeleted { deleted } else { list }
    }
    .background(Color(nsColor: state.paper ?? .windowBackgroundColor))
    .confirmationDialog(
      "Delete “\(state.purging?.title ?? "")” permanently?", isPresented: Binding(get: { state.purging != nil }, set: { if !$0 { state.purging = nil } }),
      presenting: state.purging
    ) { note in
      Button("Delete Permanently", role: .destructive) { Task { await notes.purge(note.deletionId) } }
    } message: { _ in
      Text("This cannot be undone.")
    }
  }

  private var list: some View {
    let now = Date()
    let rows = ListRow.rows(groups: notes.groups, notes: notes.notes, query: notes.query, now: now, calendar: .current)
    let actions = NoteListActions(
      open: { id in if id != notes.openID { Task { await notes.openNote(id) } } },
      rename: { id in Task { await notes.renameNote(id) } },
      setPinned: { id, pin in Task { await notes.setPinned(id, pin) } },
      delete: { id in Task { await notes.deleteNote(id) } },
      showInFinder: { hit in
        if let url = library?.folder?.appending(path: hit.meta.path) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
      },
      focusNote: { library?.focusNote() })
    return NoteListView(rows: rows, openID: notes.openID, pinned: Set(notes.pinned), paper: state.paper, actions: actions)
      // Under the place and count in the column's top accessory: rows scroll beneath it.
      .ignoresSafeArea(.container, edges: state.headerInAccessory ? .top : [])
      .overlay {
        if notes.notes.isEmpty {
          ContentUnavailableView(notes.query.isEmpty ? "No Notes" : "No Results", systemImage: notes.query.isEmpty ? "note.text" : "magnifyingglass",
            description: Text(notes.query.isEmpty ? "Press ⌘N to write one." : "Try other words."))
        }
      }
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
    .scrollContentBackground(.hidden)
    .overlay { if notes.deleted.isEmpty { ContentUnavailableView("Nothing Deleted", systemImage: "trash") } }
  }
}

/// Where the list is, with how many notes it holds, and the search field under it (as Apple Notes shows its folder and count).
/// On macOS 26 it is the list column's top accessory, so the rows scroll under it; before, it is the top of the column.
struct ListHeader: View {
  let notes: NotesModel
  @Bindable var state: SidebarState

  var body: some View {
    VStack(spacing: 0) {
      VStack(alignment: .leading, spacing: Metric.rowGap) {
        Text(notes.placeTitle).font(.title3.bold())
        Text(notes.countText).font(.subheadline).foregroundStyle(.secondary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, Metric.gap + Metric.rowGap * 2)
      .padding(.top, Metric.gap)
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("listHeader")
      if !notes.showingDeleted {
        SearchField(prompt: "Search Notes", text: Binding(get: { notes.query }, set: { notes.search($0) }), focus: state.searchFocus,
          onCancel: { notes.search("") })
          .padding(.horizontal, Metric.gap)
          .padding(.vertical, Metric.gap)
      } else {
        Spacer().frame(height: Metric.gap)
      }
    }
  }
}
