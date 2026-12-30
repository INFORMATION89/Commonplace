import CommonplaceCore
import PSC
import SwiftUI
import UniformTypeIdentifiers

/// What the note list remembers between redraws.
@Observable @MainActor final class SidebarState {
  /// Tasks lists the reminders that have gone by instead of its views.
  var showsPastReminders = false
  /// Nil when this window has nothing to sync.
  var sync: SyncScreenModel?
  /// The Removed by sync entry about to be deleted for good.
  var forgetting: RemovedNote?
  /// Raised to move focus into the search field.
  var searchFocus = 0
  /// How far the system sets the header bar in from the column's edge when the bar is a split-view accessory (macOS 26).
  /// Measured by the accessory; the bar takes it off its own side margin so its text lines up with the rows'.
  var accessoryMargin: CGFloat = 0
  /// The header's side margin: the column's one margin, less what the accessory already leaves.
  var barInset: CGFloat { max(0, Metric.listInset - accessoryMargin) }
  /// View Options, remembered: density and dates on this Mac, the order with the library.
  var preferences: ListPreferences { didSet { if preferences != oldValue { preferences.save(to: defaults, library: libraryKey) } } }
  var grouping: ListGrouping {
    get { preferences.grouping }
    set { preferences.choose(grouping: newValue) }
  }
  var sorting: ListSorting {
    get { preferences.sorting }
    set { preferences.choose(sorting: newValue) }
  }
  /// The binders shown open in the sidebar, remembered with the library.
  var expanded: Set<String> { didSet { defaults.set(expanded.sorted(), forKey: expandedKey) } }
  /// How many notes are selected in the list, when more than one.
  var selectedCount = 0
  /// Hands the keyboard to the note's text, for a command chosen in the list's header.
  @ObservationIgnored var focusNote: () -> Void = {}
  /// Where the list was scrolled to in each place it has shown, so coming back returns there.
  @ObservationIgnored let memory = ListMemory()
  /// The note list's rows as last worked out.
  @ObservationIgnored let rowDetails = RowDetailCache()
  @ObservationIgnored private let defaults: UserDefaults
  @ObservationIgnored private let libraryKey: String
  private var expandedKey: String { "sidebar.expanded." + libraryKey }

  init(defaults: UserDefaults = .standard, library: String = "") {
    self.defaults = defaults
    libraryKey = library
    preferences = ListPreferences(defaults: defaults, library: library)
    expanded = Set(defaults.stringArray(forKey: "sidebar.expanded." + library) ?? [])
  }
  /// The empty book a note is being chosen for.
  var movingHere: InfoRequest?
  var purging: DeletedNote?
  /// The Recently Deleted entry chosen, by its deletion id.
  var deletedSelection: String?
  /// The window's own colour (the writing paper): the list is drawn in it, so list, window and note are one surface.
  var paper: NSColor?
  /// The binder a new book goes under, while its name is being asked for.
  var newBookParent: String?
  var newBookName = ""
  /// Whether the name being asked for is a binder's rather than a book's.
  var newIsBinder = false
  /// Where a binder made from the book's destination picker will go.
  var newBinderBase = ""

  /// Asks for the name of a new book, or binder, inside `parent`.
  func askName(under parent: String, binder: Bool = false) {
    newBookName = ""
    newIsBinder = binder
    newBookParent = parent
  }
  /// The note whose destination is being chosen.
  struct MoveRequest: Identifiable, Equatable {
    let id: String
    let title: String
  }
  var moving: MoveRequest?
  /// The book whose info is open.
  struct InfoRequest: Identifiable, Equatable {
    let id: String
  }
  var info: InfoRequest?
  /// The binder or book being renamed, or moved elsewhere.
  var renaming: InfoRequest?
  var movingFolder: InfoRequest?
  /// The binder or book whose deletion is being asked about.
  var deletingFolder: FolderDeletion?

  /// The open binders follow a folder that moved.
  func follow(from: String, to: String) {
    expanded = Set(expanded.map { FolderPaths.following($0, from: from, to: to) ?? $0 })
  }
}

/// What a binder or book offers in its menus, built once for the sidebar and the list.
struct FolderCommand {
  let title: String
  let symbol: String
  let enabled: Bool
  let run: @MainActor () -> Void

  @MainActor static func all(_ path: String, isBook: Bool, notes: NotesModel, state: SidebarState) -> [FolderCommand] {
    let kind = isBook ? "Notebook" : "Section"
    let moves = [
      FolderCommand(title: "Rename \(kind)…", symbol: "pencil", enabled: true) { state.renaming = SidebarState.InfoRequest(id: path) },
      FolderCommand(title: "Move \(kind) To…", symbol: "tray.and.arrow.up", enabled: true) {
        state.movingFolder = SidebarState.InfoRequest(id: path)
      },
    ]
    let delete = FolderCommand(title: "Delete \(kind)…", symbol: "trash", enabled: true) {
      state.deletingFolder = notes.folderDeletion(path)
    }
    return moves + [
      FolderCommand(title: "Move Up", symbol: "arrow.up", enabled: notes.canMoveSibling(path, by: -1)) {
        Task { await notes.moveSibling(path, by: -1) }
      },
      FolderCommand(title: "Move Down", symbol: "arrow.down", enabled: notes.canMoveSibling(path, by: 1)) {
        Task { await notes.moveSibling(path, by: 1) }
      },
      delete,
    ]
  }
}

/// What the sidebar offers: the whole library, the loose notes, a binder, a book, and the ones deleted.
private enum SidebarPlace: Hashable { case all, loose, tasks, deleted, binder(String), book(String) }

/// A binder or book in the sidebar: one folder, with the folders inside it.
private struct BinderNode: Identifiable {
  let path: String
  let name: String
  /// A book was given that role explicitly; depth never makes one.
  let isBook: Bool
  let children: [BinderNode]?
  var id: String { path }

  /// The folders "A", "A/B"... as a tree, each with the folders directly inside it.
  static func tree(_ paths: [String], books: Set<String>, under parent: String? = nil, ordered: ([String], String) -> [String]) -> [BinderNode] {
    let depth = parent.map { $0.split(separator: "/").count } ?? 0
    let here = paths.filter { path in
      let parts = path.split(separator: "/")
      return parts.count == depth + 1 && (parent.map { path.hasPrefix($0 + "/") } ?? true)
    }
    // The saved order of what is inside this folder; what it does not mention follows A to Z.
    let names = ordered(here.map(FolderPaths.name), parent ?? "")
    return names.compactMap { name -> BinderNode? in
      guard let path = here.first(where: { FolderPaths.name($0) == name }) else { return nil }
      let parts = path.split(separator: "/").map(String.init)
      let children = tree(paths, books: books, under: path, ordered: ordered)
      return BinderNode(path: path, name: parts.last ?? path, isBook: books.contains(path), children: children.isEmpty ? nil : children)
    }
  }
}

/// The left column: All Notes and Recently Deleted, with the library's own commands.
struct LibrarySidebar: View {
  let notes: NotesModel
  @Bindable var state: SidebarState

  private func place(_ place: SidebarPlace) -> Task<Void, Never> {
    Task {
      switch place {
      case .deleted: await notes.showDeleted()
      case .tasks: await notes.showTasks()
      case .all: await notes.showScope(.all)
      case .loose: await notes.showScope(.loose)
      case .binder(let path): await notes.showScope(.binder(path))
      case .book(let path): await notes.showScope(.book(path))
      }
    }
  }

  /// How often each library row has been left, to draw it afresh.
  @State private var redraws: [SidebarPlace: Int] = [:]

  /// Its own for each row, and new each time the row is left.
  private func drawing(_ place: SidebarPlace) -> String { "\(place) \(redraws[place, default: 0])" }

  private var chosen: SidebarPlace {
    if notes.showingDeleted { return .deleted }
    if notes.showingTasks { return .tasks }
    switch notes.scope {
    case .all: return .all
    case .loose: return .loose
    case .binder(let path): return .binder(path)
    case .book(let path): return .book(path)
    }
  }

  var body: some View {
    VStack(spacing: 0) {
      List(selection: Binding<SidebarPlace?>(get: { chosen }, set: { place in if let place { _ = self.place(place) } })) {
        Section("Library") {
          Label("All Notes", systemImage: "note.text").id(drawing(.all)).help("All Notes").tag(SidebarPlace.all).accessibilityIdentifier("allNotes")
          DropTarget(destination: "", notes: notes) { Label("Loose Notes", systemImage: "doc").id(drawing(.loose)) }
            .help("Loose Notes").tag(SidebarPlace.loose).accessibilityIdentifier("looseNotes")
          Label("Tasks", systemImage: "checklist").id(drawing(.tasks)).help("Tasks").tag(SidebarPlace.tasks).accessibilityIdentifier("tasks")
          DropTarget(destination: nil, notes: notes) { Label("Recently Deleted", systemImage: "trash").id(drawing(.deleted)) }
            .help("Recently Deleted").tag(SidebarPlace.deleted).accessibilityIdentifier("recentlyDeleted")
        }
        // The heading stays when there is nothing under it: it is where the first binder is made.
        Section {
          let books = Set(notes.roles.folders.filter { notes.roles.isBook($0) })
          ForEach(BinderNode.tree(notes.binders, books: books, ordered: { notes.details.ordered($0, in: $1) })) { node in
            BinderRows(node: node, notes: notes, state: state)
          }
        } header: {
          DropTarget(destination: "", notes: notes, folders: { from, to in state.follow(from: from, to: to) }) {
            HStack {
              Text("Notebooks")
              Spacer()
              Menu {
                Button("New Section…") { state.askName(under: "", binder: true) }
                Button("New Notebook…") { state.askName(under: notes.newBookParent) }
              } label: {
                Image(systemName: "plus")
              }
              .menuStyle(.borderlessButton)
              .menuIndicator(.hidden)
              .fixedSize()
              .accessibilityLabel("New Section or Notebook")
              .accessibilityIdentifier("newContainer")
            }
          }
          .help("Drop a section or notebook here to move it to the top level")
        }
      }
      .listStyle(.sidebar)
      // A row the app chose itself can keep its chosen weight after the choice moves on, so a row that is left is made again.
      .onChange(of: chosen) { left, _ in redraws[left, default: 0] += 1 }
      // As in Finder: Return renames the chosen binder or book.
      .onKeyPress(.return) {
        guard let path = notes.chosenFolder else { return .ignored }
        state.renaming = SidebarState.InfoRequest(id: path)
        return .handled
      }
      // The Delete key asks about the chosen binder or book, as its menu command does.
      .onDeleteCommand {
        if let path = notes.chosenFolder { state.deletingFolder = notes.folderDeletion(path) }
      }
      if let line = state.sync?.statusLine {
        Text(line).font(.caption).foregroundStyle(.secondary).lineLimit(2)
          .frame(maxWidth: .infinity, alignment: .leading).padding(Metric.gap)
          .accessibilityIdentifier("syncStatusLine")
      }
    }
    .sheet(isPresented: Binding(get: { state.newBookParent != nil }, set: { if !$0 { state.newBookParent = nil } })) {
      NewContainerSheet(notes: notes, state: state)
    }
  }
}

/// Names a new binder or book and shows where it goes. A binder made from here for a book is only
/// created together with it, so Cancel leaves nothing behind and the typed name is kept.
private struct NewContainerSheet: View {
  let notes: NotesModel
  @Bindable var state: SidebarState
  @State private var destination = ""
  @State private var binderName = ""
  @State private var creating = false
  @State private var running = false
  @State private var look = BookAppearance()
  /// Said when the binder was made and the book was not.
  @State private var partial: String?
  @State private var addedBinder = ""
  private static let newBinder = "/new"

  var body: some View {
    let binder = state.newIsBinder
    let inNewBinder = destination == Self.newBinder
    VStack(alignment: .leading, spacing: Metric.gap) {
      Text(binder ? "New Section" : "New Notebook").font(.headline)
      Form {
        HStack {
          Group {
            if binder { Image(systemName: "folder") } else { BookIcon(look: look) }
          }
          .accessibilityHidden(true)
          TextField("Name", text: $state.newBookName)
        }
        Picker("In", selection: $destination) {
          ForEach(notes.containerDestinations, id: \.self) { path in
            Text(path.isEmpty ? "Library" : path.split(separator: "/").joined(separator: " › ")).tag(path)
          }
          if !binder {
            Divider()
            Text("New Section…").tag(Self.newBinder)
          }
        }
        if inNewBinder {
          TextField(state.newBinderBase.isEmpty ? "New section in Library" : "New section in \(state.newBinderBase)", text: $binderName)
        }
        if !binder { BookAppearancePickers(look: $look) }
      }
      if let partial {
        Text(partial).font(.callout).fixedSize(horizontal: false, vertical: true)
      }
      if let notice = notes.notice, creating {
        Text(notice.title).font(.callout).foregroundStyle(.secondary)
      }
      // An exact match is offered to open; Create still refuses it and changes nothing.
      let existing = binder || inNewBinder ? nil : notes.roles.book(named: state.newBookName, under: destination)
      if existing != nil, !creating {
        Text("There is already a notebook with that name here.").font(.callout).foregroundStyle(.secondary)
      }
      HStack {
        if let existing {
          Button("Open Existing Notebook") {
            state.newBookParent = nil
            Task { await notes.jumpToContainer(existing) }
          }
          .accessibilityIdentifier("openExistingBook")
        }
        Spacer()
        Button("Cancel", role: .cancel) { state.newBookParent = nil }.keyboardShortcut(.cancelAction)
        Button("Create") { create() }
          .keyboardShortcut(.defaultAction)
          .disabled(running || state.newBookName.isEmpty || (inNewBinder && binderName.isEmpty))
      }
    }
    .padding(Metric.gap * 2)
    .frame(width: Metric.moveSheet.width)
    .onAppear { destination = state.newBookParent ?? "" }
    .onChange(of: destination) { old, new in if new == Self.newBinder { state.newBinderBase = old } }
  }

  private func create() {
    let name = state.newBookName
    guard !running else { return }
    creating = true
    running = true
    partial = nil
    Task {
      defer { running = false }
      var parent = destination
      if parent == Self.newBinder {
        guard let made = await notes.createBinder(named: binderName, under: state.newBinderBase) else { return }
        // Kept as the destination, so a second try does not make it twice.
        parent = made
        destination = made
        addedBinder = made
      }
      let made = state.newIsBinder
        ? await notes.createBinder(named: name, under: parent)
        : await notes.createBook(named: name, under: parent, appearance: look)
      guard let made else {
        if !addedBinder.isEmpty {
          partial = "The section “\(addedBinder)” was made, but the notebook was not. Change the name and try again, or Cancel to keep the empty section."
        }
        return
      }
      // Its binders open, so the new one is in sight.
      let parts = made.split(separator: "/")
      if parts.count > 1 {
        for end in 1..<parts.count { state.expanded.insert(parts.prefix(end).joined(separator: "/")) }
      }
      state.newBookParent = nil
    }
  }
}

/// Renames a binder or book: its folder and everything in it keep their notes, ids and places.
private struct RenameFolderSheet: View {
  let notes: NotesModel
  @Bindable var state: SidebarState
  let path: String
  let close: () -> Void
  @State private var name = ""
  @State private var running = false
  @State private var failed = false

  var body: some View {
    let kind = notes.roles.isBook(path) ? "Notebook" : "Section"
    VStack(alignment: .leading, spacing: Metric.gap) {
      Text("Rename \(kind)").font(.headline)
      TextField("Name", text: $name).onSubmit(rename)
      if failed, let notice = notes.notice { Text(notice.title).font(.callout).foregroundStyle(.secondary) }
      HStack {
        Spacer()
        Button("Cancel", role: .cancel, action: close).keyboardShortcut(.cancelAction)
        Button("Rename", action: rename).keyboardShortcut(.defaultAction)
          .disabled(running || name.isEmpty || name == FolderPaths.name(path))
      }
    }
    .padding(Metric.gap * 2)
    .frame(width: Metric.moveSheet.width)
    .onAppear { name = FolderPaths.name(path) }
  }

  private func rename() {
    guard !running, !name.isEmpty, name != FolderPaths.name(path) else { return }
    running = true
    Task {
      defer { running = false }
      let target = FolderPaths.join(FolderPaths.parent(path), name)
      if await notes.moveContainer(path, toParent: FolderPaths.parent(path), as: name) {
        state.follow(from: path, to: target)
        close()
      } else {
        failed = true
      }
    }
  }
}

/// Chooses where a binder or book goes: another binder or the library, never inside itself.
private struct MoveFolderSheet: View {
  let notes: NotesModel
  @Bindable var state: SidebarState
  let path: String
  let close: () -> Void
  @State private var destination: String?
  @State private var running = false
  @State private var failed = false

  var body: some View {
    let current = FolderPaths.parent(path)
    let choices = notes.containerDestinations.filter { !FolderPaths.isInside($0, path) }
    VStack(alignment: .leading, spacing: Metric.gap) {
      Text("Move “\(FolderPaths.name(path))”").font(.headline)
      Text("Choose where to put it. Nothing with the same name there is ever replaced.")
        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      List(choices, id: \.self, selection: $destination) { choice in
        Label(choice.isEmpty ? "Library" : choice.split(separator: "/").joined(separator: " › "), systemImage: choice.isEmpty ? "tray" : "folder")
          .tag(Optional(choice))
          .disabled(choice == current)
      }
      .frame(height: Metric.moveSheet.height)
      if failed, let notice = notes.notice { Text(notice.title).font(.callout).foregroundStyle(.secondary) }
      HStack {
        Spacer()
        Button("Cancel", role: .cancel, action: close).keyboardShortcut(.cancelAction)
        Button("Move") {
          guard let destination, !running else { return }
          running = true
          Task {
            defer { running = false }
            let target = FolderPaths.join(destination, FolderPaths.name(path))
            if await notes.moveContainer(path, toParent: destination, as: FolderPaths.name(path)) {
              state.follow(from: path, to: target)
              close()
            } else {
              failed = true
            }
          }
        }
        .keyboardShortcut(.defaultAction)
        .disabled(destination == nil || destination == current || running)
      }
    }
    .padding(Metric.gap + Metric.rowGap * 2)
    .frame(width: Metric.moveSheet.width)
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
        Label {
          Text(choice.title)
        } icon: {
          if choice.role == .book {
            BookIcon(look: notes.details[choice.path])
          } else {
            Image(systemName: choice.path.isEmpty ? "tray" : "folder")
          }
        }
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

/// Chooses a note to file in an empty book. The move is the one Move To makes: nothing is replaced, and Undo takes
/// it back.
private struct MoveHereSheet: View {
  let notes: NotesModel
  let book: String
  let close: () -> Void
  @State private var query = ""
  @State private var found: [NoteHit] = []
  @State private var chosen: String?

  var body: some View {
    let name = book.split(separator: "/").joined(separator: " › ")
    VStack(alignment: .leading, spacing: Metric.gap) {
      Text("Move a Note to “\(name)”").font(.headline)
      TextField("Search Notes", text: $query).textFieldStyle(.roundedBorder)
      List(found, id: \.meta.id, selection: $chosen) { hit in
        let from = NoteFolders(path: hit.meta.path).names.joined(separator: " › ")
        VStack(alignment: .leading, spacing: Metric.rowGap) {
          Text(hit.meta.title.isEmpty ? AppConfig.untitledName : hit.meta.title).lineLimit(1)
          Text("From " + (from.isEmpty ? "Loose Notes" : from)).font(.caption).foregroundStyle(.secondary)
            .lineLimit(1).truncationMode(.middle)
        }
        .accessibilityElement(children: .combine)
        .tag(hit.meta.id)
      }
      .frame(height: Metric.moveSheet.height)
      .overlay {
        if found.isEmpty { Text(query.isEmpty ? "No other notes" : "No results").foregroundStyle(.secondary) }
      }
      HStack {
        Spacer()
        Button("Cancel", role: .cancel, action: close).keyboardShortcut(.cancelAction)
        Button("Move") {
          guard let id = chosen else { return }
          close()
          Task { await notes.moveNote(id, to: book) }
        }
        .keyboardShortcut(.defaultAction)
        .disabled(!found.contains { $0.meta.id == chosen })
      }
    }
    .padding(Metric.gap * 2)
    .frame(width: Metric.moveSheet.width)
    .onExitCommand(perform: close)
    .onChange(of: query, initial: true) { _, text in found = notes.findNotes(text).filter { $0.canMove(into: book) } }
  }
}

/// A binder or book and, when it is open, what is inside it.
private struct BinderRows: View {
  let node: BinderNode
  let notes: NotesModel
  @Bindable var state: SidebarState

  var body: some View {
    if let children = node.children {
      DisclosureGroup(isExpanded: Binding(get: { state.expanded.contains(node.path) }, set: { open in
        if open { state.expanded.insert(node.path) } else { state.expanded.remove(node.path) }
      })) {
        ForEach(children) { child in BinderRows(node: child, notes: notes, state: state) }
      } label: { row }
      .tag(tag)
    } else {
      row.tag(tag)
    }
  }

  private var tag: SidebarPlace { node.isBook ? .book(node.path) : .binder(node.path) }

  private var row: some View {
    // A closed binder opens when a note rests over it, so it can be filed further in.
    DropTarget(
      destination: node.path, notes: notes, open: node.children == nil ? nil : { state.expanded.insert(node.path) },
      folders: node.isBook ? nil : { from, to in state.follow(from: from, to: to) }
    ) {
      if node.isBook {
        Label { Text(node.name) } icon: { BookIcon(look: notes.details[node.path]) }
      } else {
        Label { Text(node.name) } icon: { BinderIcon(color: notes.details.binderColors[node.path]) }
      }
    }
    .help(node.name)
    .onDrag {
      FolderDragSession.shared.begin(node.path)
      // The drag has no end signal here: it is over when the mouse button is up, and a stale one never reaches a drop.
      Task { @MainActor in
        while NSEvent.pressedMouseButtons != 0 { try? await Task.sleep(for: .seconds(Timing.dragPoll)) }
        try? await Task.sleep(for: .seconds(Timing.dragEnd))
        FolderDragSession.shared.end()
      }
      let provider = NSItemProvider()
      let path = node.path
      provider.registerDataRepresentation(forTypeIdentifier: FolderDragSession.type, visibility: .ownProcess) { done in
        done(Data(path.utf8), nil)
        return nil
      }
      return provider
    }
    .contextMenu {
      Button("New Note Here") { Task { await notes.newNote(in: node.path); state.focusNote() } }
      Button("New Sticky Here") { Task { await notes.newSticky(in: node.path); state.focusNote() } }
      // A book holds no books: from a book, the new one goes beside it.
      Button("New Notebook…") {
        state.askName(under: node.isBook ? node.path.split(separator: "/").dropLast().joined(separator: "/") : node.path)
      }
      Button(node.isBook ? "Notebook Info…" : "Section Info…") { state.info = SidebarState.InfoRequest(id: node.path) }
      Divider()
      ForEach(FolderCommand.all(node.path, isBook: node.isBook, notes: notes, state: state), id: \.title) { command in
        Button(command.title, action: command.run).disabled(!command.enabled)
      }
    }
  }
}

/// A sidebar row a note can be dropped on. The whole row lights only for a drop it would take: one note from this app's
/// list that is not already there, or on Recently Deleted the notes dragged. Anything else is refused before it looks
/// accepted.
private struct DropTarget<Content: View>: View {
  /// A folder's path, "" for the top level, or nil for Recently Deleted, where dropped notes are deleted.
  let destination: String?
  let notes: NotesModel
  /// Shows what is inside, when the row has something closed.
  var open: (() -> Void)?
  /// Set for a binder or the top level: a dragged binder or book may be dropped here, and this says where it went.
  var folders: ((String, String) -> Void)?
  @ViewBuilder let content: Content
  @State private var targeted = false

  var body: some View {
    content
      .frame(maxWidth: .infinity, alignment: .leading)
      .contentShape(.rect)
      .background(targeted ? Color.accentColor.opacity(Metric.currentRow) : Color.clear, in: .rect(cornerRadius: Metric.corner))
      .onDrop(of: [UTType(exportedAs: NoteDragSession.type), UTType(exportedAs: FolderDragSession.type)], delegate: NoteDropDelegate(destination: destination, notes: notes, folders: folders, targeted: $targeted))
      // Cancelled when the drag leaves before the wait is over.
      .task(id: targeted) {
        guard targeted, let open, (try? await Task.sleep(for: .seconds(Timing.dragOpen))) != nil else { return }
        open()
      }
  }
}

private struct NoteDropDelegate: DropDelegate {
  let destination: String?
  let notes: NotesModel
  let folders: ((String, String) -> Void)?
  @Binding var targeted: Bool

  private var welcome: Bool {
    MainActor.assumeIsolated {
      // Recently Deleted takes notes only, never a binder or book.
      guard let destination else {
        return FolderDragSession.shared.current == nil && NoteDragSession.shared.current?.ids.isEmpty == false
      }
      if let dragged = FolderDragSession.shared.current {
        return folders != nil && FolderDrop.welcomes(dragged, on: destination, destinationIsBook: notes.roles.isBook(destination))
      }
      // The top-level target takes binders and books only; a note goes to Loose Notes or a binder or book.
      if folders != nil && destination.isEmpty { return false }
      return NoteDrop.welcomes(NoteDragSession.shared.current, on: destination) { id in
        notes.notes.first { $0.meta.id == id }.map { NoteFolders(path: $0.meta.path).names.joined(separator: "/") }
      }
    }
  }

  func dropEntered(info: DropInfo) { targeted = welcome }
  func dropExited(info: DropInfo) { targeted = false }
  func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: welcome ? .move : .forbidden) }

  func performDrop(info: DropInfo) -> Bool {
    targeted = false
    let providers = info.itemProviders(for: [UTType(exportedAs: NoteDragSession.type)])
    // A binder or book dropped here: moved into this place, and the move says where it went. What was dropped must
    // carry the path of the drag this app started, so nothing else (and no stale drag) moves a folder.
    if let dragged = MainActor.assumeIsolated({ FolderDragSession.shared.current }) {
      let carried = info.itemProviders(for: [UTType(exportedAs: FolderDragSession.type)])
      guard welcome, let destination, let folders, let provider = carried.first else { return false }
      let notes = notes
      Task { @MainActor in
        let data = await Self.payload(provider, FolderDragSession.type)
        guard data == dragged else { return }
        let name = FolderPaths.name(dragged)
        if await notes.moveContainer(dragged, toParent: destination, as: name) {
          folders(dragged, FolderPaths.join(destination, name))
        }
      }
      return true
    }
    // Taken now: the drag is over by the time the items are read.
    let drag = MainActor.assumeIsolated { NoteDragSession.shared.current }
    guard welcome, !providers.isEmpty else { return false }
    let notes = notes, destination = destination
    Task { @MainActor in
      var tokens: [String] = []
      for provider in providers { tokens.append(await Self.token(provider)) }
      if let destination {
        await notes.drop(NoteDrop.decide(drag, tokens: tokens), on: destination)
      } else {
        // The same delete and Undo as the Delete command, for the notes dragged and not the selection.
        await notes.deleteNotes(NoteDrop.deleting(drag, tokens: tokens))
      }
    }
    return true
  }

  private static func payload(_ provider: NSItemProvider, _ type: String) async -> String {
    await withCheckedContinuation { done in
      _ = provider.loadDataRepresentation(forTypeIdentifier: type) { data, _ in
        done.resume(returning: data.map { String(decoding: $0, as: UTF8.self) } ?? "")
      }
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
  /// Set once Tasks has been shown: its list is then kept.
  @State private var keepsTasks = false
  let notes: NotesModel
  let library: Library?
  @Bindable var state: SidebarState
  /// True when the header is a bar above the list (macOS 14 and 15). On macOS 26 it is an accessory of the list's split item
  /// and the lists reach the column's top under it.
  var barAbove = true
  @Environment(\.colorSchemeContrast) private var contrast

  /// The list's own surface: the window's colour, or an open book's pale tint. Increase Contrast drops the tint (the card and
  /// the name stay).
  private var surface: NSColor? {
    guard contrast == .standard, notes.scopeIsBook, !notes.showingDeleted, !notes.showingTasks, case .book(let path) = notes.scope else {
      return state.paper
    }
    return notes.details[path].listTint ?? state.paper
  }

  var body: some View {
    column
    .background(Color(nsColor: surface ?? .windowBackgroundColor))
    .sheet(item: $state.moving) { request in
      MoveSheet(notes: notes, request: request) { state.moving = nil }
    }
    .sheet(item: $state.movingHere) { request in
      MoveHereSheet(notes: notes, book: request.id) { state.movingHere = nil }
    }
    .sheet(item: $state.renaming) { request in
      RenameFolderSheet(notes: notes, state: state, path: request.id) { state.renaming = nil }
    }
    .sheet(item: $state.movingFolder) { request in
      MoveFolderSheet(notes: notes, state: state, path: request.id) { state.movingFolder = nil }
    }
    .sheet(item: $state.info) { request in
      if notes.roles.isBook(request.id) {
        BookInfoSheet(notes: notes, path: request.id) { state.info = nil }
      } else {
        BinderInfoSheet(notes: notes, path: request.id) { state.info = nil }
      }
    }
    .confirmationDialog(
      "Delete “\(state.deletingFolder.map { FolderPaths.name($0.path) } ?? "")”?",
      isPresented: Binding(get: { state.deletingFolder != nil }, set: { if !$0 { state.deletingFolder = nil } }),
      presenting: state.deletingFolder
    ) { plan in
      Button(plan.isBook ? "Delete Notebook" : "Delete Section", role: .destructive) {
        Task { if let again = await notes.deleteFolder(plan) { state.deletingFolder = again } }
      }
    } message: { plan in
      Text(Self.deletionMessage(plan))
    }
    .confirmationDialog(
      "Delete “\(state.purging?.title ?? "")” permanently?", isPresented: Binding(get: { state.purging != nil }, set: { if !$0 { state.purging = nil } }),
      presenting: state.purging
    ) { note in
      // The entry was captured when the action began; if it has since gone, nothing else is deleted in its place.
      Button("Delete Permanently", role: .destructive) {
        guard notes.deleted.contains(where: { $0.deletionId == note.deletionId }) else { return }
        Task { await notes.purge(note.deletionId) }
        }
      } message: { _ in
        Text("This cannot be undone.")
      }
      .confirmationDialog(
        "Delete “\(state.forgetting.map(DeletedCommands.title) ?? "")” forever?",
        isPresented: Binding(
          get: { state.forgetting != nil }, set: { if !$0 { state.forgetting = nil } }),
        presenting: state.forgetting
      ) { note in
        Button("Delete Forever", role: .destructive) {
          Task { await state.sync?.forgetRemoved(note.id) }
      }
    } message: { _ in
      Text("This cannot be undone.")
    }
  }

  static func deletionMessage(_ plan: FolderDeletion) -> String {
    let count = plan.notes.count
    let notes = count == 1 ? "1 note" : "\(count) notes"
    let kind = plan.isBook ? "notebook" : "section"
    var text: String
    if count > 0 {
      text = "It holds \(notes), nested ones included. You can restore \(count == 1 ? "it" : "them") from Recently Deleted."
      if plan.hasOtherFiles { text += " Other files in it stay where they are, and so does their folder." }
    } else if plan.hasOtherFiles {
      text = "The \(kind) holds no notes but holds other files, so it is kept. Only empty folders inside it are removed."
    } else {
      text = "The \(kind) is removed from the sidebar."
    }
    return plan.changed ? "The notes inside changed. " + text : text
  }

  /// The list fills the column up to the window's top and the header is a bar over it, so toolbar, title, count and search are
  /// one surface that ends where the notes begin. Older systems put the header above the list.
  @ViewBuilder private var column: some View {
    if barAbove {
      content.safeAreaInset(edge: .top, spacing: 0) { SidebarBar(notes: notes, state: state, bottom: 0) }
    } else {
      content
    }
  }

  /// Notes, Tasks and Recently Deleted replace each other: the new one fades in while the header bar above stays. The note
  /// and task lists stay built once shown, because building their rows again takes long enough to be seen.
  private var content: some View {
    let tasks = notes.showingTasks && !notes.showingDeleted
    return ZStack {
      list.page(shown: !notes.showingTasks && !notes.showingDeleted)
      if tasks || keepsTasks {
        TaskList(notes: notes, focusNote: { library?.focusNote() }, pastReminders: state.showsPastReminders, leads: barAbove, onScreen: tasks)
          .page(shown: tasks, fadesFirst: true)
      }
      Group { if notes.showingDeleted { deleted } }
        .arriving(notes.showingDeleted)
        .zIndex(notes.showingDeleted ? 1 : 0)
    }
    .onChange(of: tasks, initial: true) { if tasks { keepsTasks = true } }
  }

  private var list: some View {
    let now = Date()
    let preferences = state.preferences
    // While Tasks or Recently Deleted covers the list it is not worked out; it catches up when it returns.
    let shown = !notes.showingTasks && !notes.showingDeleted
    let rows = !shown ? [] : ListRow.rows(groups: notes.groups, notes: notes.notes, query: notes.query, now: now, calendar: .current, grouping: preferences.grouping.effective(inBook: notes.scopeIsBook), sorting: preferences.sorting, reversed: preferences.reversed, roles: notes.roles, containers: notes.containers)
    let pinned = Set(notes.pinned)
    let details = !shown ? [:] : state.rowDetails.details(rows, scope: ListRow.locationScope(place: scopePath, searchesEverywhere: notes.searchesEverywhere, query: notes.query), searching: !notes.query.isEmpty, pinned: pinned, showDates: preferences.showDates, compact: preferences.density == .compact, now: now, calendar: .current, sorting: preferences.sorting, stickies: notes.details.stickies, stickyLines: notes.stickyLines)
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
          await notes.jumpToContainer(folders.names.joined(separator: "/"))
        }
      },
      move: { hit in state.moving = SidebarState.MoveRequest(id: hit.meta.id, title: hit.meta.title) },
      noteInfo: { hit in
        Task {
          await notes.openNote(hit.meta.id)
          if notes.openID == hit.meta.id { library?.showInfo() }
        }
      },
      focusNote: { library?.focusNote() },
      openContainer: { path in Task { await notes.jumpToContainer(path) } },
      newBook: { binder in state.askName(under: binder) },
      newNoteHere: { path in Task { await notes.newNote(in: path); library?.focusNote() } },
      bookInfo: { path in state.info = SidebarState.InfoRequest(id: path) },
      folderCommands: { path, isBook in FolderCommand.all(path, isBook: isBook, notes: notes, state: state) },
      stickyItems: { hit in StickyMenu.items(hit.meta.id, stable: hit.meta.hasStableId, notes) })
    let books = Dictionary(uniqueKeysWithValues: notes.roles.folders.filter { notes.roles.isBook($0) }.map { ($0, notes.details[$0]) })
    return NoteListView(rows: rows, details: details, density: preferences.density, openID: notes.openID, pinned: pinned, books: books, binderColors: notes.details.binderColors, paper: surface, coloredTitles: AppConfig.colorsTitlesByBook && !notes.scopeIsBook, actions: actions,
      place: "\(notes.scope)", query: notes.query, memory: state.memory, reachesTop: !barAbove,
      shown: shown, selected: { count in
        let shown = count > 1 ? count : 0
        if state.selectedCount != shown { Task { @MainActor in state.selectedCount = shown } }
      })
      .ignoresSafeArea(.container, edges: barAbove ? [] : .top)
      .overlay {
        if notes.notes.isEmpty && notes.containers.isEmpty { empty }
      }
  }

  private var scopePath: String {
    switch notes.scope {
    case .all, .loose: ""
    case .binder(let path), .book(let path): path
    }
  }

  private var empty: some View {
    let state = state, notes = notes
    let content = EmptyList.list(scope: notes.scope, placeTitle: notes.searchPlaceTitle, query: notes.query, failed: notes.listFailed,
      nestedHidden: !notes.includesNested && notes.binders.contains { $0.hasPrefix(scopePath + "/") },
      filter: notes.typeFilter, color: notes.colorFilter?.name)
    return ContentUnavailableView {
      Text(content.title).font(.headline)
    } description: {
      if let message = content.message { Text(message) }
    } actions: {
      switch content.action {
      case .newNote: Button("New Note") { Task { await notes.newNote() } }.accessibilityIdentifier("emptyNewNote")
      case .moveHere(let book):
        Button("Move a Note Here…") { state.movingHere = SidebarState.InfoRequest(id: book) }.accessibilityIdentifier("emptyMoveHere")
      case .newBook(let parent): Button("New Notebook…") { state.askName(under: parent) }
      case .clearSearch: Button("Clear Search") { notes.search("") }.accessibilityIdentifier("emptyClearSearch")
      case .retry: Button("Retry") { Task { await notes.retryList() } }
      case .includeNested: Button("Include Nested Notes") {
        state.preferences.includeNested = true
        Task { await notes.setIncludesNested(true) }
      }
      case .clearColor:
        Button("Any Color") { Task { await notes.setColorFilter(nil) } }.accessibilityIdentifier("emptyClearColor")
      case .clearFilter: Button("Clear Filter") { Task { await notes.setTypeFilter(.all) } }.accessibilityIdentifier("emptyClearFilter")
      case nil: EmptyView()
      }
      if content.offersNewNote {
        Button("New Note Here") { Task { await notes.newNote() } }.buttonStyle(.borderless).accessibilityIdentifier("emptyNewNoteHere")
      }
      if content.offersNewBinder {
        Button("New Section…") { state.askName(under: "", binder: true) }.buttonStyle(.borderless)
      }
    }
  }

  private var deletedCommands: DeletedCommands { DeletedCommands(notes: notes, state: state) }
  private func restoreDeleted(_ id: String) { deletedCommands.restore(id) }
  private func askPurge(_ id: String) { deletedCommands.askPurge(id) }

  private var removed: [RemovedNote] { state.sync?.removed ?? [] }

  private var deleted: some View {
    // The place and count above already say "Recently Deleted": no second heading.
    VStack(spacing: 0) {
      List(selection: $state.deletedSelection) {
        if barAbove { LeadRoom() }
        ForEach(notes.deleted, id: \.deletionId) { note in
          VStack(alignment: .leading, spacing: Metric.rowGap) {
            Text(note.title.isEmpty ? AppConfig.untitledName : note.title).lineLimit(1)
            // Two entries with one title differ by where they were and when they were deleted.
            let from = NoteFolders(path: note.path).names.joined(separator: " › ")
            let when = Date(timeIntervalSince1970: Double(note.deletedMs) / 1000).formatted(date: .abbreviated, time: .shortened)
            Text((from.isEmpty ? "" : from + " · ") + when).font(.caption).foregroundStyle(.secondary)
              .lineLimit(1).truncationMode(.middle)
          }
          .padding(.vertical, Metric.rowGap)
          .tag(note.deletionId)
          .accessibilityElement(children: .combine)
          .accessibilityIdentifier("deletedRow.\(note.deletionId)")
        }
        if !removed.isEmpty {
          Section("Removed by sync") {
            ForEach(removed, id: \.id) { note in
              let place = NoteFolders(path: note.path).names.joined(separator: " › ")
              VStack(alignment: .leading, spacing: Metric.rowGap) {
                Text(DeletedCommands.title(note)).lineLimit(1)
                if !place.isEmpty {
                  Text(place).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    .truncationMode(.middle)
                }
              }
              .padding(.vertical, Metric.rowGap)
              .tag(DeletedCommands.tag(note.id))
              .accessibilityElement(children: .combine)
              .accessibilityIdentifier("removedRow")
            }
          }
        }
      }
      // The same list style as Tasks, so the spacing and the system's heading banner are the same in every list.
      .listStyle(.inset)
      .scrollContentBackground(.hidden)
      .contextMenu(forSelectionType: String.self) { ids in
        if let id = ids.first, ids.count == 1 {
          Button("Restore") { restoreDeleted(id) }
          Divider()
          Button(
            DeletedCommands.removedID(id) == nil ? "Delete Permanently…" : "Delete Forever…",
            role: .destructive
          ) { askPurge(id) }
        }
      }
      .onKeyPress(.return) {
        guard let id = state.deletedSelection else { return .ignored }
        restoreDeleted(id)
        return .handled
      }
      .onDeleteCommand { if let id = state.deletedSelection { askPurge(id) } }
      // An entry that is gone (restored, purged, removed elsewhere) leaves no selection pointing at nothing.
      .onChange(of: notes.deleted.map(\.deletionId) + removed.map { DeletedCommands.tag($0.id) }) {
        _, ids in
        if let id = state.deletedSelection, !ids.contains(id) { state.deletedSelection = nil }
      }
      .overlay {
        if notes.deleted.isEmpty, removed.isEmpty {
          ContentUnavailableView("Nothing Deleted", systemImage: "trash", description: Text("Notes you delete appear here."))
        }
      }
    }
  }
}

/// Restoring and purging a deleted entry, for the list's rows and the bar's buttons alike.
@MainActor struct DeletedCommands {
  let notes: NotesModel
  let state: SidebarState

  /// A Removed by sync row is chosen by its entry id behind this mark, which no deletion id starts with.
  private static let mark = "removed:"
  static func tag(_ id: String) -> String { mark + id }
  static func removedID(_ selection: String) -> String? {
    selection.hasPrefix(mark) ? String(selection.dropFirst(mark.count)) : nil
  }
  static func title(_ note: RemovedNote) -> String {
    ((note.path as NSString).lastPathComponent as NSString).deletingPathExtension
  }

  func restore(_ id: String) {
    if let removed = Self.removedID(id) {
      Task { await state.sync?.restoreRemoved(removed) }
      return
    }
    // The identity is taken now: a selection that changes later never redirects the restore.
    guard notes.deleted.contains(where: { $0.deletionId == id }) else { return }
    Task { await notes.restore(id, thenOpen: false) }
  }

  func askPurge(_ id: String) {
    if let removed = Self.removedID(id) {
      state.forgetting = state.sync?.removed.first { $0.id == removed }
      return
    }
    guard let note = notes.deleted.first(where: { $0.deletionId == id }) else { return }
    state.purging = note
  }
}

/// What stays above every list: the place, its count and the search, then what belongs to the list itself. It is a bar over the
/// list before macOS 26 and the content of the list column's top accessory from macOS 26. It shows no sheet or dialog: the list
/// column, the one other view of the same state, presents them.
struct SidebarBar: View {
  let notes: NotesModel
  @Bindable var state: SidebarState
  /// Room under the search field and what follows it, before the first line of the list.
  let bottom: CGFloat

  var body: some View {
    VStack(spacing: 0) {
      ListHeader(notes: notes, state: state)
      if notes.showingDeleted { DeletedActions(notes: notes, state: state) }
      else if notes.showingTasks { TaskViewSwitch(notes: notes, pastReminders: state.showsPastReminders, inset: state.barInset) }
    }
    .padding(.bottom, bottom)
  }
}

/// Always there, so selecting a row moves nothing: it only enables the actions.
private struct DeletedActions: View {
  let notes: NotesModel
  @Bindable var state: SidebarState

  private var selected: Bool {
    guard let chosen = state.deletedSelection else { return false }
    if let removed = DeletedCommands.removedID(chosen) {
      return state.sync?.removed.contains { $0.id == removed } == true
    }
    return notes.deleted.contains { $0.deletionId == chosen }
  }

  var body: some View {
    HStack(spacing: Metric.gap) {
      Button("Restore") { if let id = state.deletedSelection { DeletedCommands(notes: notes, state: state).restore(id) } }
        .accessibilityIdentifier("deletedRestore")
      Menu {
        Button("Delete Permanently…", role: .destructive) { if let id = state.deletedSelection { DeletedCommands(notes: notes, state: state).askPurge(id) } }
      } label: {
        Image(systemName: "ellipsis.circle")
      }
      .menuStyle(.borderlessButton)
      .menuIndicator(.hidden)
      .fixedSize()
      .help("More")
      .accessibilityLabel("More")
      .accessibilityIdentifier("deletedMore")
      Spacer(minLength: 0)
    }
    .disabled(!selected)
    .frame(minHeight: Metric.barControl)
    .padding(.horizontal, state.barInset)
  }
}

/// Where the list is, with how many notes it holds, and the search field under it (as Apple Notes shows its folder and count).
/// View Options and Add are in the window's toolbar, not here.
/// It is the top of the column, on every macOS version: the list starts below it, and header, list and Tasks share the column's one background.
struct ListHeader: View {
  let notes: NotesModel
  @Bindable var state: SidebarState

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: Metric.gap) {
          backButton
          bookMark
          // The title gives way first; the count (title, then count, for VoiceOver) never shortens.
          title
          Text(subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1).fixedSize().layoutPriority(1)
        }
        .frame(minHeight: Metric.barControl)
      }
      .padding(.horizontal, inset)
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("listHeader")
      if !notes.showingDeleted {
        SearchField(prompt: notes.showingTasks ? "Search Tasks" : "Search Notes", text: Binding(get: { notes.query }, set: { notes.search($0) }), focus: state.searchFocus,
          onCancel: { notes.search("") })
          .padding(.horizontal, inset)
          .padding(.vertical, Metric.gap)
        if notes.offersSearchScope {
          // A long place name is cut with an ellipsis; its full name is the tooltip and what VoiceOver says.
          GlassSwitch(label: "Search in", options: [GlassSwitchOption(value: false, name: "In \(notes.placeTitle)"), GlassSwitchOption(value: true, name: "All Notes")],
            selection: notes.searchesEverywhere, truncates: true, identifier: "searchScope") { everywhere in await notes.searchEverywhere(everywhere) }
          .padding(.horizontal, inset)
          .padding(.bottom, Metric.gap)
        }
      } else {
        Spacer().frame(height: Metric.gap)
      }
      // A filtered list says so, with the way out.
      if notes.typeFilter != .all && !notes.showingDeleted && !notes.showingTasks {
        Button { Task { await notes.setTypeFilter(.all) } } label: {
          Label(notes.typeFilter.rawValue, systemImage: "xmark.circle.fill").font(.caption).reach(y: 4)
        }
        .buttonStyle(.borderless)
        .reached(y: 4)
        .help("Clear Filter")
        .accessibilityLabel("Clear filter: \(notes.typeFilter.rawValue)")
        .accessibilityIdentifier("clearTypeFilter")
        .padding(.horizontal, inset)
        .padding(.bottom, Metric.gap)
      }
      if let paper = notes.colorFilter, !notes.showingDeleted && !notes.showingTasks {
        Button { Task { await notes.setColorFilter(nil) } } label: {
          Label(paper.name, systemImage: "xmark.circle.fill").font(.caption).reach(y: 4)
        }
        .buttonStyle(.borderless)
        .reached(y: 4)
        .help("Any Color")
        .accessibilityLabel("Clear color filter: \(paper.name)")
        .accessibilityIdentifier("clearColorFilter")
        .padding(.horizontal, inset)
        .padding(.bottom, Metric.gap)
      }
    }
  }

  /// Only there after a jump; the arrow alone says where it leads.
  @ViewBuilder private var backButton: some View {
    if notes.canGoBack && !notes.showingDeleted {
      SymbolButton(symbol: "chevron.backward") { Task { await notes.goBack() } }
        .buttonStyle(.borderless)
        .help("Back")
        .accessibilityLabel("Back")
        .accessibilityIdentifier("back")
    }
  }

  @ViewBuilder private var bookMark: some View {
    if case .book(let path) = notes.scope, !notes.showingDeleted, !notes.showingTasks {
      BookIcon(look: notes.details[path], height: Metric.bookCard.header).accessibilityHidden(true)
    }
  }

  @ViewBuilder private var title: some View {
    if case .book(let path) = notes.scope, !notes.showingDeleted, !notes.showingTasks {
      let binder = path.split(separator: "/").dropLast().joined(separator: "/")
      Menu {
        Section(path.split(separator: "/").joined(separator: " › ")) {
          Button(binder.isEmpty ? "Show in Library" : "Show in Section") { Task { await notes.jumpToContainer(binder) } }
          Button("Notebook Info…") { state.info = SidebarState.InfoRequest(id: path) }
        }
      } label: {
        Text(notes.placeTitle).font(.title3.bold()).lineLimit(1).foregroundStyle(nameColor(path))
      }
      .menuStyle(.borderlessButton)
      .fixedSize(horizontal: false, vertical: true)
      .help(notes.placeTitle)
      .accessibilityAddTraits(.isHeader)
      .frame(minWidth: 0, idealWidth: Metric.headerTitle, maxWidth: .infinity, alignment: .leading)
    } else {
      plainTitle
    }
  }

  /// The open book's name in its color, on the list's tint; plain without a pair. Increase Contrast keeps it.
  private func nameColor(_ path: String) -> Color {
    notes.details[path].titleColor(paper: notes.details[path].listTint).map { Color(nsColor: $0) } ?? .primary
  }

  private var plainTitle: some View {
    Text(notes.placeTitle).font(.title3.bold()).lineLimit(1)
      .help(notes.placeTitle)
      .accessibilityAddTraits(.isHeader)
      .frame(minWidth: 0, idealWidth: Metric.headerTitle, maxWidth: .infinity, alignment: .leading)
  }

  /// A selection of several says how many; otherwise the search's matches or the place's notes.
  private var subtitle: String {
    state.selectedCount > 1 && !notes.showingDeleted ? "\(state.selectedCount) selected" : notes.countText
  }

  private var inset: CGFloat { state.barInset }
}

/// The empty room under the header bar at the head of a SwiftUI list before macOS 26, part of what scrolls. From macOS 26 the
/// bar's own bottom padding gives it.
struct LeadRoom: View {
  var body: some View {
    Color.clear.frame(height: Metric.listLead)
      .listRowInsets(EdgeInsets())
      .listRowSeparator(.hidden)
      .listRowBackground(Color.clear)
      .selectionDisabled()
      .accessibilityHidden(true)
  }
}
