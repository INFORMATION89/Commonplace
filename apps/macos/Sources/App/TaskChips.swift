import SwiftUI

/// Which of a task's three choices, by the name the page gives a chip (docs/specs/EDITOR_HOST.md, `chip`).
enum TaskChoiceField: String { case due, reminder, repeats }

/// The choices for a task's date, reminder and repeat, shared by its buttons and its menus.
@MainActor struct TaskOptions {
  let schedule: Schedule
  let set: (Schedule) -> Void
  let custom: (ScheduleSheet.Focus) -> Void

  /// What one field's menu lists, in the list and on a chip in a note.
  func items(_ field: TaskChoiceField) -> [TaskMenuItem] {
    switch field {
    case .due:
      let offered = DueChoice.offered(now: Date(), calendar: Day.choiceCalendar())
      return [.choice(name: "None", current: schedule.due == nil) { set(schedule.due(on: nil)) }]
        + offered.map { entry in
          .choice(name: entry.choice.name, current: schedule.due == entry.day) { set(schedule.due(on: entry.day)) }
        }
        + [.divider, .choice(name: "Custom…", current: schedule.due.map { day in !offered.contains { $0.day == day } } ?? false) { custom(.due) }]
    case .reminder:
      let preferred = UserDefaults.standard.object(forKey: AppConfig.remindersKey.time) as? Int ?? AppConfig.reminderDefaultMinutes
      let offered = ReminderChoice.offered(minutes: preferred, now: Date(), calendar: Day.choiceCalendar())
      return [.choice(name: "None", current: schedule.reminder == nil) { set(schedule.reminding(nil)) }]
        + offered.map { entry in
          .choice(name: entry.name, current: schedule.reminder == entry.moment) { set(schedule.reminding(entry.moment)) }
        }
        + [.divider, .choice(name: "Custom…", current: schedule.reminder.map { moment in !offered.contains { $0.moment == moment } } ?? false) { custom(.reminder) }]
    case .repeats:
      let today = Day(Date(), Day.calendar())
      let current = schedule.rule
      return Repeat.choices(current: current, due: schedule.due ?? today).map { entry in
        .choice(name: entry.name, current: current == entry.rule) { set(schedule.repeating(entry.rule, today: today)) }
      } + [.divider, .choice(name: "End Date…", current: schedule.until != nil, enabled: Repeat(current) != nil) { custom(.due) }]
    }
  }

  /// The three as submenus, for the right-click and "…" menus.
  var all: [TaskMenuItem] {
    [("Due Date", .due), ("Reminder", .reminder), ("Repeat", .repeats)].map { name, field in
      .submenu(name) { items(field) }
    }
  }
}

/// One line of a task's menus, written once for the system menu a button opens and for the SwiftUI right-click menu.
@MainActor indirect enum TaskMenuItem {
  case divider
  case command(String, destructive: Bool = false, run: () -> Void)
  case choice(name: String, current: Bool, enabled: Bool = true, run: () -> Void)
  case submenu(String, () -> [TaskMenuItem])
}

/// The system menu for a list of lines. Each line keeps the task it was made for, whatever is chosen when it runs.
@MainActor enum TaskMenu {
  static func menu(_ items: [TaskMenuItem]) -> NSMenu {
    let menu = NSMenu()
    menu.autoenablesItems = false
    for entry in items {
      switch entry {
      case .divider: menu.addItem(.separator())
      case let .command(name, _, run): menu.addItem(Action(name, run))
      case let .choice(name, current, enabled, run):
        let row = Action(name, run)
        row.state = current ? .on : .off
        row.isEnabled = enabled
        menu.addItem(row)
      case let .submenu(name, inner):
        let row = NSMenuItem(title: name, action: nil, keyEquivalent: "")
        row.submenu = TaskMenu.menu(inner())
        menu.addItem(row)
      }
    }
    return menu
  }

  #if SELF_TEST
    /// Takes the menu a button would have opened.
    static var opened: ((NSMenu) -> Void)?
  #endif

  /// Opens under `view`, as a menu button's does.
  static func open(_ items: [TaskMenuItem], below view: NSView) {
    let menu = menu(items)
    #if SELF_TEST
      if let opened { return opened(menu) }
    #endif
    // A list's button reaches past what it draws; the menu opens under what is drawn.
    let drawn = (view as? TaskChipButton)?.drawn ?? view.bounds
    menu.popUp(positioning: nil, at: NSPoint(x: drawn.minX, y: view.isFlipped ? drawn.maxY : 0), in: view)
  }

  private final class Action: NSMenuItem {
    private let run: () -> Void
    init(_ title: String, _ run: @escaping () -> Void) {
      self.run = run
      super.init(title: title, action: #selector(fire), keyEquivalent: "")
      target = self
    }
    @available(*, unavailable) required init(coder: NSCoder) { fatalError("not used") }
    @objc private func fire() { run() }
  }
}

/// The same lines inside a SwiftUI menu, with the system's checkmark on the current choice.
struct TaskMenuContent: View {
  let items: [TaskMenuItem]

  var body: some View {
    ForEach(Array(items.enumerated()), id: \.offset) { _, item in
      switch item {
      case .divider: Divider()
      case let .command(name, destructive, run): Button(name, role: destructive ? .destructive : nil, action: run)
      case let .choice(name, current, enabled, run):
        Toggle(name, isOn: Binding(get: { current }, set: { _ in run() })).disabled(!enabled)
      case let .submenu(name, inner):
        // Erased, as a view cannot name itself in its own body.
        Menu(name) { AnyView(Deferred { TaskMenuContent(items: inner()) }) }
      }
    }
  }
}

/// Menu contents that are only worked out when SwiftUI asks for them, not each time the row holding the menu is drawn.
struct Deferred<Content: View>: View {
  @ViewBuilder let content: () -> Content
  var body: some View { content() }
}

/// Where a task button's menu opens. It takes no clicks of its own.
final class TaskMenuAnchorView: NSView {
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// A plain button that opens a system menu. A SwiftUI `Menu` is a pop-up button of its own, and four in every row
/// made the list slow to build and change.
private struct TaskMenuButton<Label: View>: View {
  let items: () -> [TaskMenuItem]
  @ViewBuilder let label: () -> Label
  @State private var anchor = Anchor()
  /// From the line's height and a lone symbol's width up to the least size a click is answered in.
  private var reach: CGFloat { (Metric.clickMin - Metric.taskLine) / 2 }

  var body: some View {
    Button {
      if let view = anchor.view { TaskMenu.open(items(), below: view) }
    } label: {
      label().background(AnchorView(anchor: anchor)).reach(x: reach, y: reach)
    }
    .buttonStyle(.plain)
    .reached(x: reach, y: reach)
    .fixedSize()
  }

  @MainActor final class Anchor { weak var view: NSView? }

  private struct AnchorView: NSViewRepresentable {
    let anchor: Anchor
    func makeNSView(context: Context) -> TaskMenuAnchorView { TaskMenuAnchorView() }
    func updateNSView(_ view: TaskMenuAnchorView, context: Context) { anchor.view = view }
  }
}

/// Everything a task's buttons say, worked out once for a row, for the table's rows and the new task's.
@MainActor struct TaskChipWords {
  static let dueSymbol = "calendar", reminderSymbol = "bell", repeatSymbol = "repeat", moreSymbol = "ellipsis"
  static let moreLabel = "More", moreHelp = "More Actions"

  let due, dueShort, reminder, reminderShort, repetition: String?

  init(_ schedule: Schedule) {
    let calendar = Day.choiceCalendar(), today = Day(Date(), Day.calendar())
    due = TaskChipText.due(schedule, short: false, today: today, calendar: calendar)
    dueShort = TaskChipText.due(schedule, short: true, today: today, calendar: calendar)
    reminder = TaskChipText.reminder(schedule, short: false, today: today, calendar: calendar)
    reminderShort = TaskChipText.reminder(schedule, short: true, today: today, calendar: calendar)
    repetition = TaskChipText.repetition(schedule, today: today)
  }

  var dueHelp: String { due.map { "Due \($0)" } ?? "Set Due Date" }
  var reminderHelp: String { reminder.map { "Reminds \($0)" } ?? "Set Reminder" }
  var repeatHelp: String { repetition.map { "Repeats \($0.lowercased())" } ?? "Set Repeat" }

  func widths(noteName: String) -> TaskLineFit.Widths {
    func chip(_ words: String?) -> Double? {
      words.map { Metric.taskSymbol + Metric.taskSymbolGap + Self.width($0, .systemFont(ofSize: NSFont.smallSystemFontSize)) }
    }
    return TaskLineFit.Widths(
      due: chip(due), dueShort: chip(dueShort), reminder: chip(reminder), repeats: chip(repetition),
      symbol: Metric.taskSymbol,
      note: min(Self.width(noteName, .preferredFont(forTextStyle: .caption1)), Metric.taskNoteMin), gap: Metric.taskChipGap)
  }

  private static func width(_ words: String, _ font: NSFont) -> Double {
    (words as NSString).size(withAttributes: [.font: font]).width.rounded(.up)
  }
}

/// One line of date, reminder and repeat, a "…" menu and the note. Set values are always there and unset ones are faint.
/// As room runs out the note's name shortens and then goes, reminder and repeat lose their words, the date is shortened
/// and last the unset buttons are left to the "…" menu. It never wraps.
struct TaskChips<Note: View>: View {
  let schedule: Schedule
  /// False for a task whose dates cannot be changed.
  let enabled: Bool
  let overdue: Bool
  let set: (Schedule) -> Void
  let custom: (ScheduleSheet.Focus) -> Void
  /// For the new task's row, which must know the keyboard is still in it.
  var focus: FocusState<TaskField?>.Binding?
  /// The note's line as it reads, for its width.
  let noteName: String
  let more: () -> [TaskMenuItem]
  @ViewBuilder let note: () -> Note

  /// One line is laid out, chosen from the widths, in a height that is the same for every row.
  var body: some View {
    let text = TaskChipWords(schedule)
    GeometryReader { space in
      line(TaskLineFit.fitting(space.size.width, text.widths(noteName: noteName)), text)
        .frame(width: space.size.width, height: space.size.height, alignment: .leading)
    }
    .frame(height: Metric.taskLine)
    .controlSize(.small)
    .font(.system(size: NSFont.smallSystemFontSize))
    .lineLimit(1)
  }

  private func line(_ fit: TaskLineFit, _ text: TaskChipWords) -> some View {
    let options = TaskOptions(schedule: schedule, set: set, custom: custom)
    let due = fit.short ? text.dueShort : text.due
    let reminds = fit.short ? text.reminderShort : text.reminder
    return HStack(spacing: Metric.taskChipGap) {
      if fit.unset || due != nil {
        chip(0, TaskChipWords.dueSymbol, words: due, help: text.dueHelp, warns: overdue) { options.items(.due) }
      }
      if fit.unset || reminds != nil {
        chip(1, TaskChipWords.reminderSymbol, words: reminds, shown: fit.words, help: text.reminderHelp) {
          options.items(.reminder)
        }
      }
      if fit.unset || text.repetition != nil {
        chip(2, TaskChipWords.repeatSymbol, words: text.repetition, shown: fit.words, help: text.repeatHelp) { options.items(.repeats) }
      }
      tracked(
        TaskMenuButton(items: more) { symbol(TaskChipWords.moreSymbol).accessibilityLabel(TaskChipWords.moreLabel) }
          .foregroundStyle(Color(nsColor: Metric.taskChipColor))
          .help(TaskChipWords.moreHelp), 4)
      if fit.note {
        // Its least width is what is asked for, so it is shortened before it is given up.
        note().frame(minWidth: 0, maxWidth: .infinity, alignment: .trailing)
      } else {
        Spacer(minLength: 0)
      }
    }
  }

  private func symbol(_ name: String) -> some View {
    Image(systemName: name).frame(width: Metric.taskSymbol, height: Metric.taskLine).contentShape(Rectangle())
  }

  private func chip(
    _ index: Int, _ name: String, words: String?, shown: Bool = true, help: String, warns: Bool = false,
    items: @escaping () -> [TaskMenuItem]
  ) -> some View {
    tracked(
      TaskMenuButton(items: items) {
        HStack(spacing: Metric.taskSymbolGap) {
          symbol(name)
          if let words, shown { Text(words) }
        }
      }
      .foregroundStyle(words != nil && warns ? Color.red : Color(nsColor: Metric.taskChipColor))
      .contentTransition(.opacity)
      .disabled(!enabled)
      .help(help)
      .accessibilityLabel(help), index)
  }

  @ViewBuilder private func tracked(_ content: some View, _ index: Int) -> some View {
    if let focus { content.focused(focus, equals: .chip(index)) } else { content }
  }
}
