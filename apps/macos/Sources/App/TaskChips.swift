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

  var dates: some View { TaskChoiceMenu(options: self, field: .due) }
  var reminders: some View { TaskChoiceMenu(options: self, field: .reminder) }
  var repeats: some View { TaskChoiceMenu(options: self, field: .repeats) }

  /// The three as submenus, for the right-click and "…" menus.
  @ViewBuilder var all: some View {
    Menu("Due Date") { dates }
    Menu("Reminder") { reminders }
    Menu("Repeat") { repeats }
  }
}

/// Menu contents that are only worked out when SwiftUI asks for them, not each time the row holding the menu is drawn.
struct Deferred<Content: View>: View {
  @ViewBuilder let content: () -> Content
  var body: some View { content() }
}

/// One field's choices, with the system's checkmark on the current one. A view of its own, so the choices and their
/// calendar are worked out when the menu opens.
private struct TaskChoiceMenu: View {
  let options: TaskOptions
  let field: TaskChoiceField

  var body: some View {
    ForEach(Array(options.items(field).enumerated()), id: \.offset) { _, item in
      switch item {
      case .divider: Divider()
      case let .choice(name, current, enabled, run):
        Toggle(name, isOn: Binding(get: { current }, set: { _ in run() })).disabled(!enabled)
      }
    }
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
  /// The note's line as it reads, for its width.
  let noteName: String
  @ViewBuilder let note: () -> Note
  @ViewBuilder let more: () -> More

  /// One line is laid out, chosen from the widths, in a height that is the same for every row.
  var body: some View {
    let text = Words(schedule)
    GeometryReader { space in
      line(TaskLineFit.fitting(space.size.width, text.widths(noteName: noteName)), text)
        .frame(width: space.size.width, height: space.size.height, alignment: .leading)
    }
    .frame(height: Metric.taskLine)
    .controlSize(.small)
    .font(.system(size: NSFont.smallSystemFontSize))
    .lineLimit(1)
  }

  /// Everything the buttons can read, worked out once for a row.
  @MainActor private struct Words {
    let due, dueShort, reminder, reminderShort, repetition: String?

    init(_ schedule: Schedule) {
      let calendar = Day.choiceCalendar(), today = Day(Date(), Day.calendar())
      due = TaskChipText.due(schedule, short: false, today: today, calendar: calendar)
      dueShort = TaskChipText.due(schedule, short: true, today: today, calendar: calendar)
      reminder = TaskChipText.reminder(schedule, short: false, today: today, calendar: calendar)
      reminderShort = TaskChipText.reminder(schedule, short: true, today: today, calendar: calendar)
      repetition = TaskChipText.repetition(schedule, today: today)
    }

    func widths(noteName: String) -> TaskLineFit.Widths {
      func chip(_ words: String?) -> Double? {
        words.map { Metric.taskSymbol + Metric.taskSymbolGap + width($0, .systemFont(ofSize: NSFont.smallSystemFontSize)) }
      }
      return TaskLineFit.Widths(
        due: chip(due), dueShort: chip(dueShort), reminder: chip(reminder), repeats: chip(repetition),
        symbol: Metric.taskSymbol,
        note: min(width(noteName, .preferredFont(forTextStyle: .caption1)), Metric.taskNoteMin), gap: Metric.taskChipGap)
    }

    private func width(_ words: String, _ font: NSFont) -> Double {
      (words as NSString).size(withAttributes: [.font: font]).width.rounded(.up)
    }
  }

  private func line(_ fit: TaskLineFit, _ text: Words) -> some View {
    let options = TaskOptions(schedule: schedule, set: set, custom: custom)
    let due = fit.short ? text.dueShort : text.due
    let reminds = fit.short ? text.reminderShort : text.reminder
    return HStack(spacing: Metric.taskChipGap) {
      if fit.unset || due != nil {
        chip(0, "calendar", words: due, help: text.due.map { "Due \($0)" } ?? "Set Due Date", warns: overdue) { options.dates }
      }
      if fit.unset || reminds != nil {
        chip(1, "bell", words: reminds, shown: fit.words, help: text.reminder.map { "Reminds \($0)" } ?? "Set Reminder") {
          options.reminders
        }
      }
      if fit.unset || text.repetition != nil {
        chip(
          2, "repeat", words: text.repetition, shown: fit.words,
          help: text.repetition.map { "Repeats \($0.lowercased())" } ?? "Set Repeat"
        ) { options.repeats }
      }
      tracked(
        Menu { Deferred(content: more) } label: { symbol("ellipsis").accessibilityLabel("More") }
          .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
          .foregroundStyle(.tertiary)
          .help("More Actions"), 4)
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
    @ViewBuilder items: @escaping () -> some View
  ) -> some View {
    tracked(
      Menu {
        Deferred(content: items)
      } label: {
        HStack(spacing: Metric.taskSymbolGap) {
          symbol(name)
          if let words, shown { Text(words) }
        }
      }
      .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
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
