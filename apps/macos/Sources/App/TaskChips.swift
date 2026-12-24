import SwiftUI

/// Which of a task's three choices, by the name the page gives a chip (docs/specs/EDITOR_HOST.md, `chip`).
enum TaskChoiceField: String { case due, reminder, repeats }

/// The choices for a task's date, reminder and repeat, shared by its buttons and its menus.
@MainActor struct TaskOptions {
  let schedule: Schedule
  let set: (Schedule) -> Void
  let custom: (ScheduleSheet.Focus) -> Void

  /// One line of a choices menu.
  enum Item {
    case divider
    case choice(name: String, current: Bool, enabled: Bool = true, run: () -> Void)
  }

  /// What one field's menu lists, for the list's SwiftUI menus and the menu a chip in a note opens.
  func items(_ field: TaskChoiceField) -> [Item] {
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

  var dates: some View { menu(.due) }
  var reminders: some View { menu(.reminder) }
  var repeats: some View { menu(.repeats) }

  /// The items with the system's checkmark on the current one.
  private func menu(_ field: TaskChoiceField) -> some View {
    ForEach(Array(items(field).enumerated()), id: \.offset) { _, item in
      switch item {
      case .divider: Divider()
      case let .choice(name, current, enabled, run):
        Toggle(name, isOn: Binding(get: { current }, set: { _ in run() })).disabled(!enabled)
      }
    }
  }

  /// The three as submenus, for the right-click and "…" menus.
  @ViewBuilder var all: some View {
    Menu("Due Date") { dates }
    Menu("Reminder") { reminders }
    Menu("Repeat") { repeats }
  }
}

/// One line of date, reminder and repeat, a "…" menu and the note. Set values are always there and unset ones are faint.
/// As room runs out the note's name shortens and then goes, reminder and repeat lose their words, the date is shortened
/// and last the unset buttons are left to the "…" menu. It never wraps.
struct TaskChips<Note: View, More: View>: View {
  let schedule: Schedule
  /// False for a task whose dates cannot be changed.
  let enabled: Bool
  let overdue: Bool
  let set: (Schedule) -> Void
  let custom: (ScheduleSheet.Focus) -> Void
  /// For the new task's row, which must know the keyboard is still in it.
  var focus: FocusState<TaskField?>.Binding?
  @ViewBuilder let note: () -> Note
  @ViewBuilder let more: () -> More

  private struct Fit {
    var note = false
    var words = false
    var short = false
    var unset = true
  }

  var body: some View {
    ViewThatFits(in: .horizontal) {
      line(Fit(note: true, words: true))
      line(Fit(words: true))
      line(Fit())
      line(Fit(short: true))
      line(Fit(short: true, unset: false))
    }
    .controlSize(.small)
    .lineLimit(1)
  }

  private func line(_ fit: Fit) -> some View {
    let calendar = Day.choiceCalendar(), today = Day(Date(), Day.calendar())
    let options = TaskOptions(schedule: schedule, set: set, custom: custom)
    let due = TaskChipText.due(schedule, short: fit.short, today: today, calendar: calendar)
    let reminds = TaskChipText.reminder(schedule, short: fit.short, today: today, calendar: calendar)
    let repeating = TaskChipText.repetition(schedule, today: today)
    let fullDue = TaskChipText.due(schedule, short: false, today: today, calendar: calendar)
    let fullReminder = TaskChipText.reminder(schedule, short: false, today: today, calendar: calendar)
    return HStack(spacing: Metric.rowGap) {
      if fit.unset || due != nil {
        chip(0, "calendar", words: due, help: fullDue.map { "Due \($0)" } ?? "Set Due Date", warns: overdue) { options.dates }
      }
      if fit.unset || reminds != nil {
        chip(1, "bell", words: reminds, shown: fit.words, help: fullReminder.map { "Reminds \($0)" } ?? "Set Reminder") { options.reminders }
      }
      if fit.unset || repeating != nil {
        chip(2, "repeat", words: repeating, shown: fit.words, help: repeating.map { "Repeats \($0.lowercased())" } ?? "Set Repeat") { options.repeats }
      }
      tracked(
        Menu { more() } label: { Label("More", systemImage: "ellipsis").labelStyle(.iconOnly) }
          .menuStyle(.button).buttonStyle(.accessoryBar).menuIndicator(.hidden).fixedSize()
          .foregroundStyle(.tertiary)
          .help("More Actions"), 4)
      if fit.note {
        // Its least width is what is asked for, so it is shortened before it is given up.
        note().frame(minWidth: Metric.taskNoteMin, idealWidth: Metric.taskNoteMin, maxWidth: .infinity, alignment: .trailing)
      } else {
        Spacer(minLength: 0)
      }
    }
  }

  @ViewBuilder private func chip(
    _ index: Int, _ symbol: String, words: String?, shown: Bool = true, help: String, warns: Bool = false,
    @ViewBuilder items: () -> some View
  ) -> some View {
    let content = items()
    tracked(
      Menu {
        content
      } label: {
        if let words, shown {
          Label(words, systemImage: symbol).labelStyle(.titleAndIcon)
        } else {
          Label(help, systemImage: symbol).labelStyle(.iconOnly)
        }
      }
      .menuStyle(.button).buttonStyle(.accessoryBar).menuIndicator(.hidden).fixedSize()
      .foregroundStyle(words == nil ? AnyShapeStyle(.tertiary) : warns ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
      .contentTransition(.opacity)
      .disabled(!enabled)
      .help(help)
      .accessibilityLabel(help), index)
  }

  @ViewBuilder private func tracked(_ content: some View, _ index: Int) -> some View {
    if let focus { content.focused(focus, equals: .chip(index)) } else { content }
  }
}
