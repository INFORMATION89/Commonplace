import CommonplaceCore
import SwiftUI

/// What the note list remembers between redraws.
@Observable @MainActor final class SidebarState {
  /// Raised to move focus into the search field.
  var searchFocus = 0
  var grouping: ListGrouping = .date
  var sorting: ListSorting = .edited
  var purging: DeletedNote?
  /// The window's own colour (the writing paper): the list is drawn in it, so list, window and note are one surface.
  var paper: NSColor?
  /// True when the place, count and search field are in the column's top accessory (macOS 26), not in this view.
  var headerInAccessory = false
}

/// What the sidebar offers: the whole library, the loose notes, a binder, and the ones deleted.
private enum SidebarPlace: Hashable { case all, loose, deleted, binder(String) }

/// A binder in the sidebar: one folder, with the folders inside it.
private struct BinderNode: Identifiable {
  let path: String
  let name: String
  let children: [BinderNode]?
  var id: String { path }

  /// The folders "A", "A/B"... as a tree, each with the folders directly inside it.
  static func tree(_ paths: [String], under parent: String? = nil) -> [BinderNode] {
    let depth = parent.map { $0.split(separator: "/").count } ?? 0
    return paths.compactMap { path in
      let parts = path.split(separator: "/").map(String.init)
      guard parts.count == depth + 1, parent.map({ path.hasPrefix($0 + "/") }) ?? true else { return nil }
      let children = tree(paths, under: path)
      return BinderNode(path: path, name: parts.last ?? path, children: children.isEmpty ? nil : children)
    }
  }
}

/// The left column: All Notes and Recently Deleted, with the library's own commands.
struct LibrarySidebar: View {
  let notes: NotesModel
  let search: () -> Void

  private func place(_ place: SidebarPlace) -> Task<Void, Never> {
    Task {
      switch place {
      case .deleted: await notes.showDeleted()
      case .all: await notes.showScope(.all)
      case .loose: await notes.showScope(.loose)
      case .binder(let path): await notes.showScope(.binder(path))
      }
    }
  }

  var body: some View {
    VStack(spacing: 0) {
      List(selection: Binding<SidebarPlace?>(get: {
        if notes.showingDeleted { return .deleted }
        switch notes.scope {
        case .all: return .all
        case .loose: return .loose
        case .binder(let path): return .binder(path)
        }
      }, set: { place in if let place { _ = self.place(place) } })) {
        Section("Library") {
          Label("All Notes", systemImage: "note.text").tag(SidebarPlace.all).accessibilityIdentifier("allNotes")
          Label("Loose Notes", systemImage: "doc").tag(SidebarPlace.loose).accessibilityIdentifier("looseNotes")
          Label("Recently Deleted", systemImage: "trash").tag(SidebarPlace.deleted).accessibilityIdentifier("recentlyDeleted")
        }
        if !notes.binders.isEmpty {
          Section("Binders") {
            OutlineGroup(BinderNode.tree(notes.binders), children: \.children) { node in
              Label(node.name, systemImage: "folder").tag(SidebarPlace.binder(node.path))
            }
          }
        }
        Section("Commands") {
          Button { Task { await notes.newNote() } } label: { Label("New Note", systemImage: "square.and.pencil") }
            .buttonStyle(.plain).accessibilityIdentifier("sidebarNewNote")
          Button(action: search) { Label("Search Notes", systemImage: "magnifyingglass") }
            .buttonStyle(.plain).accessibilityIdentifier("sidebarSearch")
        }
      }
      .listStyle(.sidebar)
      Text("Evaluation library. Kept on this Mac, separate from any other version of Commonplace.")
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
    let rows = ListRow.rows(groups: notes.groups, notes: notes.notes, query: notes.query, now: now, calendar: .current, grouping: state.grouping, sorting: state.sorting)
    let actions = NoteListActions(
      open: { id in if id != notes.openID { Task { await notes.openNote(id) } } },
      rename: { id in Task { await notes.renameNote(id) } },
      setPinned: { id, pin in Task { await notes.setPinned(id, pin) } },
      delete: { id in Task { await notes.deleteNote(id) } },
      setPinnedMany: { ids, pin in Task { for id in ids { await notes.setPinned(id, pin) } } },
      deleteMany: { ids in Task { await notes.deleteNotes(ids) } },
      showInFinder: { hit in
        if let url = library?.folder?.appending(path: hit.meta.path) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
      },
      showInBinder: { hit in
        let folders = NoteFolders(path: hit.meta.path)
        guard !folders.isEmpty else { return }
        Task {
          await notes.openNote(hit.meta.id)
          guard notes.openID == hit.meta.id else { return }
          await notes.showScope(.binder(folders.names.joined(separator: "/")))
        }
      },
      noteInfo: { hit in
        Task {
          await notes.openNote(hit.meta.id)
          if notes.openID == hit.meta.id { library?.showInfo() }
        }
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
      HStack(alignment: .top, spacing: Metric.gap) {
        VStack(alignment: .leading, spacing: Metric.rowGap) {
          Text(notes.placeTitle).font(.title3.bold())
          Text(notes.countText).font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("listHeader")
        // Compose sits above the search field, at the list's trailing edge, as in Apple Notes.
        if !notes.showingDeleted {
          Menu {
            Picker("Group By", selection: $state.grouping) {
              ForEach(ListGrouping.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            Picker("Sort By", selection: $state.sorting) {
              ForEach(ListSorting.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
          } label: { Image(systemName: "slider.horizontal.3") }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("View Options")
            .accessibilityLabel("View Options")
            .accessibilityIdentifier("listViewOptions")
          Button { Task { await notes.newNote() } } label: { Image(systemName: "square.and.pencil") }
            .buttonStyle(.borderless)
            .help("New Note")
            .accessibilityLabel("New Note")
            .accessibilityIdentifier("listNewNote")
        }
      }
      .padding(.horizontal, Metric.gap + Metric.rowGap * 2)
      .padding(.top, Metric.gap)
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
