import AppKit
import SwiftUI

/// The tasks of the whole library in four lists. Clicking a title renames it, clicking a date changes it, the box
/// checks it, and the note's name opens the note at the task.
struct TaskList: View {
  @Bindable var notes: NotesModel
  let focusNote: () -> Void
  /// Chosen in View Options.
  let completed: Bool
  let pastReminders: Bool
  let showCompleted: () -> Void
  /// The task being renamed, as it read when the rename began.
  @State private var renaming: NoteTask?
  @State private var typed = ""
  @FocusState private var naming: Bool

  private var viewSwitch: some View {
    Picker("Task list", selection: $notes.taskView) {
      ForEach(TaskView.allCases, id: \.self) { Text($0.rawValue).tag($0) }
    }
    .labelsHidden()
  }

  var body: some View {
    let calendar = Day.calendar()
    let sections = TaskGroup.sections(
      notes.tasks, view: notes.taskView, inbox: notes.inboxNote, query: notes.query, completed: completed,
      pastReminders: pastReminders, now: Date(), calendar: calendar)
    let shown = sections.flatMap(\.tasks)
    VStack(spacing: 0) {
      // All four views stay visible while there is room; a narrow column or larger text gets the standard pop-up menu, which
      // shows the current view's full name. Same selection and label either way. ViewThatFits takes the first that fits, and
      // `LeastWidth` makes "fits" mean the segmented control's real minimum, not its roomier ideal width.
      ViewThatFits(in: .horizontal) {
        LeastWidth { viewSwitch.pickerStyle(.segmented) }
        HStack(spacing: 0) {
          viewSwitch.pickerStyle(.menu).fixedSize()
          Spacer(minLength: 0)
        }
      }
      .disabled(pastReminders)
      // In the column's body, not its top accessory: nothing adds the rest of the margin there, so the full one.
      .padding(.horizontal, Metric.listInset.plain)
      .padding(.vertical, Metric.rowGap * 2)
      ScrollViewReader { scroll in
        List(selection: $notes.taskSelection) {
          ForEach(sections, id: \.group) { section in
            Section(section.group.rawValue) {
              ForEach(section.tasks) { item in row(item, calendar: calendar).tag(item.id) }
            }
          }
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
        .onKeyPress(keys: [.return, .space, "d", "r"]) { press in key(press, in: shown) }
        // The list is built again on coming back to Tasks: the chosen row is brought back into view.
        .onAppear { if let chosen = notes.taskSelection { scroll.scrollTo(chosen) } }
      }
      .overlay {
        if sections.isEmpty { empty }
      }
    }
  }

  private var empty: some View {
    let title = if !notes.query.isEmpty {
      "No tasks found"
    } else if pastReminders {
      "No past reminders"
    } else {
      switch notes.taskView {
      case .inbox: "Inbox is empty"
      case .today: "Nothing due today"
      case .upcoming: "Nothing upcoming"
      case .all: completed ? "No tasks" : "No open tasks"
      }
    }
    let explains = switch notes.taskView {
    case .inbox: "Tasks without a date in your “Tasks” note appear here."
    case .today: "Tasks due today or overdue appear here."
    case .upcoming: "Tasks due after today appear here."
    case .all: "Checkboxes with a due date, reminder, repeat or #task appear here."
    }
    return ContentUnavailableView {
      Text(title).font(.headline)
    } description: {
      if notes.query.isEmpty, !pastReminders { Text(explains) }
    } actions: {
      if !notes.query.isEmpty {
        Button("Clear Search") { notes.search("") }
      } else if !pastReminders {
        Button("New Task…") { NewTaskSheet.present(notes) }
        if !completed, notes.tasks.contains(where: { $0.task.done && $0.task.listed }) {
          Button("Show Completed", action: showCompleted)
        }
      }
    }
  }

  private func key(_ press: KeyPress, in shown: [NoteTask]) -> KeyPress.Result {
    guard renaming == nil, let item = shown.first(where: { $0.id == notes.taskSelection }) else { return .ignored }
    switch press.key {
    case .return: press.modifiers.contains(.command) ? open(item) : rename(item)
    case .space: check(item)
    case "d" where press.modifiers.isEmpty: schedule(item, .due)
    case "r" where press.modifiers.isEmpty: schedule(item, .reminder)
    default: return .ignored
    }
    return .handled
  }

  private func open(_ item: NoteTask) {
    notes.taskSelection = item.id
    Task { await notes.openTask(item); focusNote() }
  }

  private func check(_ item: NoteTask) {
    guard item.canCheck() else { return }
    notes.taskSelection = item.id
    Task { await notes.setTask(item, done: !item.task.done) }
  }

  private func canSchedule(_ item: NoteTask) -> Bool { !item.task.done && item.task.canSchedule }

  private func schedule(_ item: NoteTask, _ focus: ScheduleSheet.Focus) {
    guard canSchedule(item) else { return }
    notes.taskSelection = item.id
    ScheduleSheet.present(item, notes: notes, focus: focus)
  }

  private func canRename(_ item: NoteTask) -> Bool { item.task.head != nil && !item.task.editableTitle.isEmpty }

  private func rename(_ item: NoteTask) {
    guard canRename(item) else { return open(item) }
    notes.taskSelection = item.id
    typed = item.task.editableTitle
    renaming = item
    naming = true
  }

  /// A title that was refused stays in its field after Return, to be put right.
  private func commit(keeping: Bool) {
    guard let item = renaming else { return }
    let words = typed
    renaming = nil
    Task {
      // Not while another title is being typed: that field holds another task's words.
      if !(await notes.renameTask(item, to: words)), keeping, renaming == nil {
        typed = words
        renaming = item
        naming = true
      }
    }
  }

  @ViewBuilder private func title(_ item: NoteTask) -> some View {
    if renaming?.id == item.id {
      TextField("Task title", text: $typed)
        .textFieldStyle(.roundedBorder)
        .focused($naming)
        .onSubmit { commit(keeping: true) }
        .onExitCommand { renaming = nil }
        .onChange(of: naming) { _, focused in if !focused { commit(keeping: false) } }
    } else {
      HStack(alignment: .firstTextBaseline) {
        if item.task.done, !item.canCheck() { Image(systemName: "checkmark").accessibilityLabel("Completed") }
        Button { rename(item) } label: { Text(item.task.title).multilineTextAlignment(.leading).lineLimit(2) }
          .buttonStyle(.plain)
          .help(canRename(item) ? "Rename" : "Open in Note")
      }
    }
  }

  private func date(_ words: String, _ item: NoteTask, _ focus: ScheduleSheet.Focus, overdue: Bool = false) -> some View {
    Button { schedule(item, focus) } label: {
      if overdue {
        Label("Overdue · " + words, systemImage: "exclamationmark.circle").foregroundStyle(.red)
      } else if focus == .reminder {
        Label(words, systemImage: "bell")
      } else {
        Text(words)
      }
    }
    .buttonStyle(.plain)
    .font(.caption)
    .disabled(!canSchedule(item))
  }

  private func row(_ item: NoteTask, calendar: Calendar) -> some View {
    let due = item.task.due.flatMap { day in
      day.date(minutes: item.task.dueMinutes ?? 0, calendar).map {
        "Due " + $0.formatted(date: .abbreviated, time: item.task.dueMinutes == nil ? .omitted : .shortened)
      }
    }
    let reminder = item.task.reminder.flatMap { moment in
      moment.day.date(minutes: moment.minutes, calendar).map { "Reminder " + $0.formatted(date: .abbreviated, time: .shortened) }
    }
    let overdue = TaskGroup(item.task, now: Date(), calendar: calendar) == .overdue
    return HStack(alignment: .firstTextBaseline) {
      if item.canCheck() {
        Button { check(item) } label: {
          Image(systemName: item.task.done ? "checkmark.square" : "square")
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(item.task.done ? "Uncheck \(item.task.title)" : "Check \(item.task.title)")
      }
      VStack(alignment: .leading, spacing: Metric.rowGap) {
        title(item)
        if let due { date(due, item, .due, overdue: overdue) }
        if let reminder { date(reminder, item, .reminder) }
        if let repeats = item.task.repeats { Text("Repeats " + repeats).font(.caption) }
        Button { open(item) } label: {
          Label(item.location, systemImage: "arrow.up.forward.square").lineLimit(1)
        }
        .buttonStyle(.plain)
        .font(.caption)
        .foregroundStyle(.secondary)
        .help("Open in Note")
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .contextMenu { actions(item) }
    .accessibilityElement(children: .contain)
    .accessibilityActions { actions(item) }
  }

  @ViewBuilder private func actions(_ item: NoteTask) -> some View {
    Button("Open in Note") { open(item) }
    if canRename(item) { Button("Rename") { rename(item) } }
    if item.canCheck() { Button(item.task.done ? "Mark as Not Done" : "Mark as Done") { check(item) } }
    if canSchedule(item) {
      Button("Set Due Date…") { schedule(item, .due) }
      Button("Set Reminder…") { schedule(item, .reminder) }
    }
  }
}

/// New Task, a floating panel. Only the title is needed. What was typed stays until it is in a note.
struct NewTaskSheet: View {
  let notes: NotesModel
  let close: () -> Void
  @State private var text = ""
  @State private var hasDue: Bool
  @State private var due: Date
  @State private var hasTime = false
  @State private var time: Date
  @State private var hasReminder = false
  @State private var reminder: Date
  /// The note picked for the task; nil is the Tasks note.
  @State private var target: String?
  @State private var targets: [(id: String, name: String)] = []
  /// A note called "Tasks" that the app did not set up, waiting for the person's yes.
  @State private var existing: String?
  /// The note used before and a newer Tasks.md, waiting for the person to pick one.
  @State private var choice: (named: NotesModel.TaskNote, earlier: NotesModel.TaskNote)?
  /// Whether the answer to either question keeps the panel open.
  @State private var keeping = false
  @State private var failure: String?
  @State private var added: String?
  @State private var adding = false
  @FocusState private var typing: Bool

  private static weak var shown: NewTaskPanel?

  /// Opens New Task over the main window, with today's date when Today is the list on screen.
  static func present(_ notes: NotesModel) {
    guard let window = NSApp.mainWindow else { return }
    if let shown, shown.isVisible, !shown.closing {
      if shown.notes === notes, shown.parent === window { return shown.makeKeyAndOrderFront(nil) }
      shown.finish()
    }
    let today = notes.showingTasks && notes.taskView == .today
    let panel = NewTaskPanel(notes: notes, today: today)
    shown = panel
    panel.open(over: window)
  }

  init(notes: NotesModel, today: Bool, close: @escaping () -> Void) {
    (self.notes, self.close) = (notes, close)
    let calendar = Day.calendar()
    let preferred = UserDefaults.standard.object(forKey: AppConfig.remindersKey.time) as? Int ?? AppConfig.reminderDefaultMinutes
    let start = Day(Date(), calendar).date(minutes: preferred, calendar) ?? Date()
    _hasDue = State(initialValue: today)
    _due = State(initialValue: start)
    _time = State(initialValue: start)
    // The usual reminder time, today if it is still ahead and otherwise tomorrow.
    let next = start > Date() ? start : Day(Date(), calendar).adding(days: 1).date(minutes: preferred, calendar) ?? start
    _reminder = State(initialValue: next)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Metric.gap) {
      Text("New Task").font(.headline).accessibilityAddTraits(.isHeader)
      TextField("Title", text: $text).textFieldStyle(.roundedBorder).focused($typing).disabled(adding)
      Toggle("Due date", isOn: $hasDue)
      if hasDue {
        DatePicker("Date", selection: $due, displayedComponents: .date)
        QuickDates(date: $due)
        Toggle("Add time", isOn: $hasTime)
        if hasTime { DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute) }
      }
      Toggle("Reminder", isOn: $hasReminder)
      if hasReminder {
        DatePicker("Alert", selection: $reminder)
        QuickDates(date: $reminder)
        if past { Text("Choose a time in the future.").font(.caption) }
      }
      Picker("Note", selection: $target) {
        Text(NewTask.noteTitle).tag(String?.none)
        ForEach(targets, id: \.id) { Text($0.name).tag(String?.some($0.id)) }
      }
      .onChange(of: target) { (existing, choice, failure) = (nil, nil, nil) }
      if existing != nil {
        message("A note called “Tasks” already exists. Add new tasks to the end of it?")
      }
      if let choice {
        message("Two notes could take this task: “\(choice.named.path)” and “\(choice.earlier.path)”, used before. Which one?")
      }
      if let failure { message("The task was not added. " + failure) }
      if let added { message("Added “\(added)”.") }
      HStack {
        Button("Cancel", role: .cancel) { close() }.keyboardShortcut(.cancelAction).disabled(adding)
        Spacer()
        if let choice {
          Button("Add to “\(choice.earlier.path)”") { add(using: choice.earlier.id, keep: keeping) }.disabled(!ready)
          Button("Add to “\(choice.named.path)”") { add(using: choice.named.id, keep: keeping) }
            .keyboardShortcut(.defaultAction)
            .disabled(!ready)
        } else {
          Button("Add and New") { add(using: existing, keep: true) }
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(!ready)
          Button(existing == nil ? "Add" : "Add to “Tasks”") { add(using: existing, keep: existing != nil && keeping) }
            .keyboardShortcut(.defaultAction)
            .disabled(!ready)
        }
      }
      Text("⌘Return adds and keeps this open for another task.").font(.caption).foregroundStyle(.secondary)
    }
    .padding(Metric.gap * 2)
    .frame(width: Metric.scheduleWidth)
    .fixedSize(horizontal: false, vertical: true)
    .onAppear {
      typing = true
      targets = notes.taskTargets().map { meta in
        let place = NoteFolders(path: meta.path).line
        let name = meta.title.isEmpty ? AppConfig.untitledName : meta.title
        return (meta.id, place.isEmpty ? name : "\(name) — \(place)")
      }
    }
  }

  private func message(_ words: String) -> some View {
    Text(words).font(.callout).fixedSize(horizontal: false, vertical: true)
  }

  private var past: Bool { hasReminder && reminder <= Date() }
  private var ready: Bool { !adding && !past && NewTask.line(text) != nil }

  private var schedule: Schedule {
    let calendar = Day.calendar()
    func minutes(_ date: Date) -> Int {
      let parts = calendar.dateComponents([.hour, .minute], from: date)
      return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }
    return Schedule(
      due: hasDue ? Day(due, calendar) : nil, dueMinutes: hasDue && hasTime ? minutes(time) : nil,
      reminder: hasReminder ? Moment(day: Day(reminder, calendar), minutes: minutes(reminder)) : nil)
  }

  private func add(using agreed: String?, keep: Bool) {
    guard ready else { return }
    (adding, failure, added, keeping) = (true, nil, nil, keep)
    let words = text, dates = schedule, picked = target
    Task {
      let result = await notes.addTask(words, schedule: dates, to: picked, using: agreed)
      adding = false
      switch result {
      case .added, .addedToCopy:
        (existing, choice) = (nil, nil)
        if dates.reminder != nil {
          if UserDefaults.standard.bool(forKey: AppConfig.remindersKey.allowed) {
            await ReminderCenter.shared.askPermission()
          } else {
            ReminderCenter.shared.sync()
          }
        }
        // A copy made on the side has its own message in the window.
        guard keep, result == .added else { return close() }
        // The date and note stay for the next one; a reminder is chosen for each task.
        (text, added, hasReminder) = ("", words, false)
        typing = true
      case .ask(let note): (existing, choice) = (note, nil)
      case .choose(let named, let earlier): (existing, choice) = (nil, (named, earlier))
      case .notAdded(let why): failure = why
      }
    }
  }
}

/// The floating window New Task is in. It grows and shrinks with what it holds, its top edge staying put.
private final class NewTaskPanel: GlassPanel {
  let notes: NotesModel
  private var top: CGFloat = 0

  init(notes: NotesModel, today: Bool) {
    self.notes = notes
    let host = NSHostingView(rootView: AnyView(EmptyView()))
    host.sizingOptions = []
    super.init(content: host, size: NSSize(width: Metric.scheduleWidth, height: Metric.scheduleWidth), corner: Metric.palette.corner)
    title = "New Task"
    host.rootView = AnyView(
      NewTaskSheet(notes: notes, today: today) { [weak self] in self?.finish() }
        .onGeometryChange(for: CGSize.self, of: \.size) { [weak self] in self?.fit($0) }
        .frame(maxHeight: .infinity, alignment: .top))
    measure = { NSHostingController(rootView: NewTaskSheet(notes: notes, today: today) {}).sizeThatFits(in: NSSize(width: Metric.scheduleWidth, height: .greatestFiniteMagnitude)) }
  }

  private var measure: () -> CGSize = { .zero }

  func open(over window: NSWindow) {
    dress(like: window)
    let size = measure()
    top = Self.top(over: window, field: size.height)
    setFrame(place(glass: size, over: window, top: top), display: false)
    window.addChildWindow(self, ordered: .above)
    makeKeyAndOrderFront(nil)
    comeIn()
  }

  private func fit(_ size: CGSize) {
    guard let parent, size.height > 0 else { return }
    guard !closing else { return }
    resize(to: place(glass: size, over: parent, top: top))
  }

  func finish() {
    let owner = parent
    owner?.removeChildWindow(self)
    owner?.makeKey()
    // Lets go of the view and what it holds once it has gone.
    leave { [weak self] in self?.contentView = nil }
  }
}

/// Reports its one child's smallest width as the width it would like, so `ViewThatFits` chooses it whenever the child can be
/// shown at its real minimum. Asked for a width, it gives the child that width (never less than its minimum).
private struct LeastWidth: Layout {
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    guard let view = subviews.first else { return .zero }
    let least = view.sizeThatFits(ProposedViewSize(width: 0, height: proposal.height))
    guard let width = proposal.width else { return least }
    return view.sizeThatFits(ProposedViewSize(width: max(width, least.width), height: proposal.height))
  }
  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
  }
}
