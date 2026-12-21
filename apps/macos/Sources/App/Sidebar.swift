import CommonplaceCore
import SwiftUI
import UniformTypeIdentifiers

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
  /// The binder a new book goes under, while its name is being asked for.
  var newBookParent: String?
  var newBookName = ""
  /// The note whose destination is being chosen.
  struct MoveRequest: Identifiable, Equatable {
    let id: String
    let title: String
  }
  var moving: MoveRequest?
}

/// What the sidebar offers: the whole library, the loose notes, a binder, a book, and the ones deleted.
private enum SidebarPlace: Hashable { case all, loose, deleted, binder(String), book(String) }

/// A binder or book in the sidebar: one folder, with the folders inside it.
private struct BinderNode: Identifiable {
  let path: String
  let name: String
  /// A book was given that role explicitly; depth never makes one.
  let isBook: Bool
  let children: [BinderNode]?
  var id: String { path }

  /// The folders "A", "A/B"... as a tree, each with the folders directly inside it.
  static func tree(_ paths: [String], books: Set<String>, under parent: String? = nil) -> [BinderNode] {
    let depth = parent.map { $0.split(separator: "/").count } ?? 0
    return paths.compactMap { path in
      let parts = path.split(separator: "/").map(String.init)
      guard parts.count == depth + 1, parent.map({ path.hasPrefix($0 + "/") }) ?? true else { return nil }
      let children = tree(paths, books: books, under: path)
      return BinderNode(path: path, name: parts.last ?? path, isBook: books.contains(path), children: children.isEmpty ? nil : children)
    }
  }
}

/// The left column: All Notes and Recently Deleted, with the library's own commands.
struct LibrarySidebar: View {
  let notes: NotesModel
  let search: () -> Void
  @Bindable var state: SidebarState

  private func place(_ place: SidebarPlace) -> Task<Void, Never> {
    Task {
      switch place {
      case .deleted: await notes.showDeleted()
      case .all: await notes.showScope(.all)
      case .loose: await notes.showScope(.loose)
      case .binder(let path): await notes.showScope(.binder(path))
      case .book(let path): await notes.showScope(.book(path))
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
        case .book(let path): return .book(path)
        }
      }, set: { place in if let place { _ = self.place(place) } })) {
        Section("Library") {
          Label("All Notes", systemImage: "note.text").tag(SidebarPlace.all).accessibilityIdentifier("allNotes")
          DropTarget(destination: "", notes: notes) { Label("Loose Notes", systemImage: "doc") }
            .tag(SidebarPlace.loose).accessibilityIdentifier("looseNotes")
          Label("Recently Deleted", systemImage: "trash").tag(SidebarPlace.deleted).accessibilityIdentifier("recentlyDeleted")
        }
        if !notes.binders.isEmpty {
          Section("Binders") {
            let books = Set(notes.roles.folders.filter { notes.roles.isBook($0) })
            OutlineGroup(BinderNode.tree(notes.binders, books: books), children: \.children) { node in
              DropTarget(destination: node.path, notes: notes) {
                Label(node.name, systemImage: node.isBook ? "book.pages" : "folder")
              }
              .tag(node.isBook ? SidebarPlace.book(node.path) : SidebarPlace.binder(node.path))
              .contextMenu {
                Button("New Book…") { state.newBookName = ""; state.newBookParent = node.path }
              }
            }
          }
        }
        Section("Commands") {
          Button { Task { await notes.newNote() } } label: { Label("New Note", systemImage: "square.and.pencil") }
            .buttonStyle(.plain).accessibilityIdentifier("sidebarNewNote")
          Button { state.newBookName = ""; state.newBookParent = notes.newBookParent } label: {
            Label("New Book", systemImage: "book.pages")
          }
          .buttonStyle(.plain).accessibilityIdentifier("sidebarNewBook")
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
    .alert("New Book", isPresented: Binding(get: { state.newBookParent != nil }, set: { if !$0 { state.newBookParent = nil } })) {
      TextField("Name", text: $state.newBookName)
      Button("Create") {
        let parent = state.newBookParent ?? ""
        let name = state.newBookName
        state.newBookParent = nil
        Task { await notes.createBook(named: name, under: parent) }
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("It appears under its binder even before a note is filed in it.")
    }
  }
}

/// Chooses a note's destination. One list of every binder, book and Loose Notes,
/// the current place disabled, the full path shown so two books with one name differ.
private struct MoveSheet: View {
  let notes: NotesModel
  let request: SidebarState.MoveRequest
  let close: () -> Void
  @State private var destination = ""

  var body: some View {
    let choices = notes.moveDestinations(for: request.id)
    let current = choices.first { $0.isCurrent }?.path
    VStack(alignment: .leading, spacing: Metric.gap) {
      Text("Move “\(request.title)”").font(.headline)
      Text("Choose where to file it. A note with the same name there is never replaced.")
        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      List(choices, selection: $destination) { choice in
        Label(choice.title, systemImage: choice.role == .book ? "book.pages" : choice.path.isEmpty ? "tray" : "folder")
          .tag(choice.path)
          .disabled(choice.isCurrent)
      }
      .frame(height: Metric.moveSheet.height)
      HStack {
        Spacer()
        Button("Cancel", role: .cancel) { close() }
        Button("Move") {
          let to = destination
          close()
          Task { await notes.moveNote(request.id, to: to) }
        }
        .keyboardShortcut(.defaultAction)
        .disabled(destination.isEmpty || destination == current)
      }
    }
    .padding(Metric.gap + Metric.rowGap * 2)
    .frame(width: Metric.moveSheet.width)
    .onAppear { destination = choices.first { !$0.isCurrent }?.path ?? "" }
  }
}

/// A sidebar row a note can be dropped on. It highlights only while a drag is over
/// it, and does nothing with anything but a note from this app's list.
private struct DropTarget<Content: View>: View {
  let destination: String
  let notes: NotesModel
  @ViewBuilder let content: Content
  @State private var targeted = false

  var body: some View {
    content
      .background(targeted ? Color.accentColor.opacity(Metric.currentRow) : Color.clear, in: .rect(cornerRadius: Metric.corner))
      .onDrop(of: [UTType(exportedAs: NoteDragSession.type)], isTargeted: $targeted) { providers in
        // Taken now: the drag is over by the time the items are read.
        let drag = NoteDragSession.shared.current
        guard drag != nil, !providers.isEmpty else { return false }
        Task { @MainActor in
          var tokens: [String] = []
          for provider in providers { tokens.append(await Self.token(provider)) }
          await notes.drop(NoteDrop.decide(drag, tokens: tokens), on: destination)
        }
        return true
      }
  }

  private static func token(_ provider: NSItemProvider) async -> String {
    await withCheckedContinuation { done in
      _ = provider.loadDataRepresentation(forTypeIdentifier: NoteDragSession.type) { data, _ in
        done.resume(returning: data.map { String(decoding: $0, as: UTF8.self) } ?? "")
      }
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
    .sheet(item: $state.moving) { request in
      MoveSheet(notes: notes, request: request) { state.moving = nil }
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

  private var list: some View {
    let now = Date()
    let rows = ListRow.rows(groups: notes.groups, notes: notes.notes, query: notes.query, now: now, calendar: .current, grouping: state.grouping.effective(inBook: notes.scopeIsBook), sorting: state.sorting, roles: notes.roles)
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
          await notes.showContainer(folders.names.joined(separator: "/"))
        }
      },
      move: { hit in state.moving = SidebarState.MoveRequest(id: hit.meta.id, title: hit.meta.title) },
      noteInfo: { hit in
        Task {
          await notes.openNote(hit.meta.id)
          if notes.openID == hit.meta.id { library?.showInfo() }
        }
      },
      focusNote: { library?.focusNote() })
    let books = Set(notes.roles.folders.filter { notes.roles.isBook($0) })
    return NoteListView(rows: rows, openID: notes.openID, pinned: Set(notes.pinned), books: books, paper: state.paper, actions: actions)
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
    // The place and count above already say "Recently Deleted": no second heading.
    List {
      ForEach(notes.deleted, id: \.deletionId) { note in
        HStack(spacing: Metric.gap) {
          Text(note.title.isEmpty ? "Untitled" : note.title).lineLimit(1)
          Spacer(minLength: Metric.gap)
          Button("Restore") { Task { await notes.restore(note.deletionId, thenOpen: false) } }
            .buttonStyle(.borderless)
          Button(role: .destructive) { state.purging = note } label: { Text("Delete…") }
            .buttonStyle(.borderless).foregroundStyle(.red)
        }
        .padding(.vertical, Metric.rowGap)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("deletedRow.\(note.deletionId)")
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
    VStack(alignment: .leading, spacing: 0) {
      VStack(alignment: .leading, spacing: 0) {
        // The actions share the title's line.
        HStack(spacing: Metric.gap) {
          Text(notes.placeTitle).font(.title3.bold()).lineLimit(1)
            .accessibilityAddTraits(.isHeader)
          Spacer(minLength: 0)
          if !notes.showingDeleted { actions }
        }
        .frame(minHeight: Metric.barControl)
        Text(notes.countText).font(.subheadline).foregroundStyle(.secondary)
      }
      .padding(.horizontal, inset)
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("listHeader")
      if !notes.showingDeleted {
        SearchField(prompt: "Search Notes", text: Binding(get: { notes.query }, set: { notes.search($0) }), focus: state.searchFocus,
          onCancel: { notes.search("") })
          .padding(.horizontal, inset)
          .padding(.vertical, Metric.gap)
      } else {
        Spacer().frame(height: Metric.gap)
      }
    }
  }

  /// The column's side margin. The column's top accessory (macOS 26) already adds part of it.
  private var inset: CGFloat { state.headerInAccessory ? Metric.listInset.accessory : Metric.listInset.plain }

  /// View Options and New Note: two of the same system button, so weight, tint, hover and target match. At the
  /// trailing edge, above the search field, as compose sits in Apple Notes.
  private var actions: some View {
    HStack(spacing: Metric.rowGap * 2) {
      ListActionButton(symbol: "slider.horizontal.3", label: "View Options", identifier: "listViewOptions", opensMenu: true) { button in
        viewOptions().popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY + Metric.rowGap * 2), in: button)
      }
      ListActionButton(symbol: "square.and.pencil", label: "New Note", identifier: "listNewNote") { _ in
        Task { await notes.newNote() }
      }
    }
    .fixedSize()
  }

  private func viewOptions() -> NSMenu {
    let menu = NSMenu()
    let state = state, inBook = notes.scopeIsBook
    menu.addItem(.sectionHeader(title: "Group By"))
    for choice in ListGrouping.allCases where !(choice == .book && inBook) {
      let item = ActionItem(choice.rawValue) { state.grouping = choice }
      item.checked = { state.grouping.effective(inBook: inBook) == choice }
      menu.addItem(item)
    }
    menu.addItem(.sectionHeader(title: "Sort By"))
    for choice in ListSorting.allCases {
      let item = ActionItem(choice.rawValue) { state.sorting = choice }
      item.checked = { state.sorting == choice }
      menu.addItem(item)
    }
    return menu
  }
}

/// A symbol button of the list's header: the system's accessory-bar button, which lights on hover.
private struct ListActionButton: NSViewRepresentable {
  let symbol: String
  let label: String
  let identifier: String
  var opensMenu = false
  let action: (NSButton) -> Void

  func makeCoordinator() -> Coordinator { Coordinator() }

  final class Coordinator: NSObject {
    var action: (NSButton) -> Void = { _ in }
    @MainActor @objc func choose(_ sender: NSButton) { action(sender) }
  }

  func makeNSView(context: Context) -> NSButton {
    let image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)?
      .withSymbolConfiguration(.init(pointSize: Metric.listActionSymbol, weight: .regular))
    let button = NSButton(image: image ?? NSImage(), target: context.coordinator, action: #selector(Coordinator.choose(_:)))
    button.bezelStyle = .accessoryBar
    button.showsBorderOnlyWhileMouseInside = true
    button.imagePosition = .imageOnly
    button.contentTintColor = .secondaryLabelColor
    button.toolTip = label
    button.setAccessibilityLabel(label)
    button.setAccessibilityIdentifier(identifier)
    if opensMenu { button.setAccessibilityRole(.menuButton) }
    return button
  }

  func updateNSView(_ button: NSButton, context: Context) { context.coordinator.action = action }

  func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSButton, context: Context) -> CGSize? {
    CGSize(width: Metric.barControl, height: Metric.barControl)
  }
}
