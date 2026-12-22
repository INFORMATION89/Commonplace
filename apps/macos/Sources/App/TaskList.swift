import SwiftUI

/// The tasks of the whole library, by deadline. A row opens its note at the task; its box checks it. Dates are read
/// only until the line format has passed its trial.
struct TaskList: View {
  let notes: NotesModel
  let focusNote: () -> Void
  /// Chosen in View Options.
  let completed: Bool
  let pastReminders: Bool
  let showCompleted: () -> Void

  var body: some View {
    let calendar = Day.calendar()
    let sections = TaskGroup.sections(notes.tasks, query: notes.query, completed: completed, pastReminders: pastReminders, now: Date(), calendar: calendar)
    List {
      ForEach(sections, id: \.group) { section in
        Section(section.group.rawValue) {
          ForEach(section.tasks) { item in row(item, calendar: calendar) }
        }
      }
    }
    .listStyle(.inset)
    .scrollContentBackground(.hidden)
    .overlay {
      if sections.isEmpty {
        ContentUnavailableView {
          Text(!notes.query.isEmpty ? "No tasks found" : pastReminders ? "No past reminders" : completed ? "No tasks" : "No open tasks")
            .font(.headline)
        } description: {
          if notes.query.isEmpty, !pastReminders {
            Text("Checkboxes with a due date, reminder or repeat appear here.")
          }
        } actions: {
          if !notes.query.isEmpty {
            Button("Clear Search") { notes.search("") }
          } else if !completed, !pastReminders, notes.tasks.contains(where: { $0.task.done && $0.task.listed }) {
            Button("Show Completed", action: showCompleted)
          }
        }
      }
    }
  }

  private func title(_ item: NoteTask) -> some View {
    HStack(alignment: .firstTextBaseline) {
      if item.task.done, !item.canCheck() { Image(systemName: "checkmark").accessibilityLabel("Completed") }
      Text(item.task.text)
    }
  }

  private func row(_ item: NoteTask, calendar: Calendar) -> some View {
    let due = item.task.due.flatMap { day in
      day.date(minutes: item.task.dueMinutes ?? 0, calendar).map {
        "Due " + $0.formatted(date: .abbreviated, time: item.task.dueMinutes == nil ? .omitted : .shortened)
      }
    }
    let later = [
      item.task.reminder.flatMap { moment in
        moment.day.date(minutes: moment.minutes, calendar).map { "Reminder " + $0.formatted(date: .abbreviated, time: .shortened) }
      },
      item.task.repeats.map { "Repeats " + $0 },
    ].compactMap { $0 }
    let open = Button {
      Task { await notes.openTask(item); focusNote() }
    } label: {
      VStack(alignment: .leading, spacing: Metric.rowGap) {
        // The deadline trails the task where both fit on one line, and drops below it where they do not.
        ViewThatFits(in: .horizontal) {
          HStack(alignment: .firstTextBaseline) {
            title(item).lineLimit(1)
            if let due {
              Spacer(minLength: Metric.gap)
              Text(due).font(.caption).lineLimit(1)
            }
          }
          VStack(alignment: .leading, spacing: Metric.rowGap) {
            title(item).lineLimit(2)
            if let due { Text(due).font(.caption) }
          }
        }
        Text(item.location).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        if !later.isEmpty { Text(later.joined(separator: " · ")).font(.caption) }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    return HStack(alignment: .firstTextBaseline) {
      if item.canCheck() {
        Button {
          Task { await notes.setTask(item, done: !item.task.done) }
        } label: {
          Image(systemName: item.task.done ? "checkmark.square" : "square")
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(item.task.done ? "Uncheck \(item.task.text)" : "Check \(item.task.text)")
      }
      open
    }
    .contextMenu {
      Button("Open in Note") { Task { await notes.openTask(item); focusNote() } }
      if !item.task.done, item.task.canSchedule {
        Button("Set Due Date…") { ScheduleSheet.present(item, notes: notes, focus: .due) }
        Button("Set Reminder…") { ScheduleSheet.present(item, notes: notes, focus: .reminder) }
      }
    }
  }
}
