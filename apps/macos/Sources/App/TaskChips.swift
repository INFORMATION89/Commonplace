import SwiftUI

/// Days as the system says them: Today, Tomorrow, or the date.
enum TaskDates {
  static func text(_ day: Day, minutes: Int?, calendar: Calendar) -> String {
    let format = DateFormatter()
    format.timeZone = calendar.timeZone
    format.dateStyle = .medium
    format.timeStyle = minutes == nil ? .none : .short
    format.doesRelativeDateFormatting = true
    // Noon keeps a date without a time clear of a clock change.
    return format.string(from: day.date(minutes: minutes ?? 12 * 60, calendar) ?? Date())
  }
}

/// The Date, Reminder, Repeat and Note buttons of an open task. Each opens a system menu; a choice is one change.
struct TaskChips<Note: View>: View {
  let schedule: Schedule
  /// False for a task whose dates cannot be changed: only Note stays usable.
  let enabled: Bool
  let set: (Schedule) -> Void
  let custom: (ScheduleSheet.Focus) -> Void
  /// For the new task's row, which must know the keyboard is still in it.
  var focus: FocusState<TaskField?>.Binding?
  @ViewBuilder let note: () -> Note

  init(
    schedule: Schedule, enabled: Bool, set: @escaping (Schedule) -> Void, custom: @escaping (ScheduleSheet.Focus) -> Void,
    focus: FocusState<TaskField?>.Binding? = nil, @ViewBuilder note: @escaping () -> Note
  ) {
    (self.schedule, self.enabled, self.set, self.custom, self.focus, self.note) = (schedule, enabled, set, custom, focus, note)
  }

  @ViewBuilder private func tracked(_ content: some View, _ index: Int) -> some View {
    if let focus { content.focused(focus, equals: .chip(index)) } else { content }
  }

  var body: some View {
    // One line while there is room, then two, then one each.
    ViewThatFits(in: .horizontal) {
      HStack { tracked(date, 0); tracked(reminder, 1); tracked(repetition, 2); chipped(note()) }
      VStack(alignment: .leading) {
        HStack { tracked(date, 0); tracked(reminder, 1) }
        HStack { tracked(repetition, 2); chipped(note()) }
      }
      VStack(alignment: .leading) { tracked(date, 0); tracked(reminder, 1); tracked(repetition, 2); chipped(note()) }
    }
    .controlSize(.small)
  }

  private func chipped(_ content: some View) -> some View {
    content.menuStyle(.button).buttonStyle(.bordered)
  }

  private var date: some View {
    let calendar = Day.choiceCalendar(), now = Date()
    let offered = DueChoice.offered(now: now, calendar: calendar)
    let words = schedule.due.map { TaskDates.text($0, minutes: schedule.dueMinutes, calendar: calendar) }
    return chipped(
      Menu {
        choice("None", schedule.due == nil) { set(schedule.due(on: nil)) }
        ForEach(offered, id: \.choice) { entry in
          choice(entry.choice.name, schedule.due == entry.day) { set(schedule.due(on: entry.day)) }
        }
        Divider()
        choice("Custom…", schedule.due.map { day in !offered.contains { $0.day == day } } ?? false) { custom(.due) }
      } label: {
        Label(words ?? "Date", systemImage: "calendar")
      }
    )
    .fixedSize()
    .disabled(!enabled)
    .accessibilityLabel("Date, \(words ?? "none")")
  }

  private var reminder: some View {
    let calendar = Day.choiceCalendar()
    let preferred = UserDefaults.standard.object(forKey: AppConfig.remindersKey.time) as? Int ?? AppConfig.reminderDefaultMinutes
    let offered = ReminderChoice.offered(minutes: preferred, now: Date(), calendar: calendar)
    let words = schedule.reminder.map { TaskDates.text($0.day, minutes: $0.minutes, calendar: calendar) }
    return chipped(
      Menu {
        choice("None", schedule.reminder == nil) { set(schedule.reminding(nil)) }
        ForEach(offered, id: \.name) { entry in
          choice(entry.name, schedule.reminder == entry.moment) { set(schedule.reminding(entry.moment)) }
        }
        Divider()
        choice("Custom…", schedule.reminder.map { moment in !offered.contains { $0.moment == moment } } ?? false) { custom(.reminder) }
      } label: {
        Label(words ?? "Reminder", systemImage: "bell")
      }
    )
    .fixedSize()
    .disabled(!enabled)
    .accessibilityLabel("Reminder, \(words ?? "none")")
  }

  private var repetition: some View {
    let today = Day(Date(), Day.calendar())
    let current = schedule.rule
    let choices = Repeat.choices(current: current, due: schedule.due ?? today)
    let name = current.isEmpty ? nil : choices.first { $0.rule == current }?.name
    return chipped(
      Menu {
        ForEach(choices, id: \.rule) { entry in
          choice(entry.name, current == entry.rule) { set(schedule.repeating(entry.rule, today: today)) }
        }
        Divider()
        choice("End Date…", schedule.until != nil) { custom(.due) }.disabled(Repeat(current) == nil)
      } label: {
        Label(name ?? "Repeat", systemImage: "repeat")
      }
    )
    .fixedSize()
    .disabled(!enabled)
    .accessibilityLabel("Repeat, \(name ?? "never")")
  }

  /// A menu item with the system's checkmark when it is the current one.
  private func choice(_ name: String, _ current: Bool, _ run: @escaping () -> Void) -> some View {
    Toggle(name, isOn: Binding(get: { current }, set: { _ in run() }))
  }
}
