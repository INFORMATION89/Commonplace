import AppKit
import SwiftUI

/// Set Due Date and Set Reminder for one task. Nothing is
/// written until Save, and Escape discards.
struct ScheduleSheet: View {
  enum Focus { case due, reminder }
  let item: NoteTask
  let notes: NotesModel
  let close: () -> Void
  @State private var hasDue: Bool
  @State private var due: Date
  @State private var hasTime: Bool
  @State private var time: Date
  @State private var hasReminder: Bool
  @State private var reminder: Date
  @State private var repeats: String
  @State private var ends: Bool
  @State private var end: Date
  @State private var alerting: Alerting
  @FocusState private var focused: Focus?
  private let focus: Focus
  /// Why a choice for this device cannot be kept for this line alone, or nil when it can.
  private let shared: String?

  static func present(_ item: NoteTask, notes: NotesModel, focus: Focus) {
    guard let host = NSApp.mainWindow?.contentViewController else { return }
    var shown: NSViewController?
    let view = ScheduleSheet(item: item, notes: notes, focus: focus) { [weak host] in
      if let shown { host?.dismiss(shown) }
      shown = nil
    }
    let controller = NSHostingController(rootView: view)
    controller.sizingOptions = .preferredContentSize
    shown = controller
    // Beside the pointer, where the row or menu that asked for it was; near the top when the pointer is elsewhere.
    let content = host.view
    var point = content.window.map { content.convert($0.mouseLocationOutsideOfEventStream, from: nil) } ?? .zero
    if !content.bounds.contains(point) {
      point = NSPoint(x: content.bounds.midX, y: content.isFlipped ? content.bounds.minY + 1 : content.bounds.maxY - 1)
    }
    host.present(
      controller, asPopoverRelativeTo: NSRect(origin: point, size: NSSize(width: 1, height: 1)), of: content,
      preferredEdge: .maxX, behavior: .semitransient)
  }

  private init(item: NoteTask, notes: NotesModel, focus: Focus, close: @escaping () -> Void) {
    (self.item, self.notes, self.close, self.focus) = (item, notes, close, focus)
    let tasks = try? notes.allTasks()
    if let tasks, TaskAlert.lines(like: item, in: tasks) > 1 {
      shared = "Another line in this note reads the same, so both follow one choice. Change one line to choose for it alone."
    } else if tasks == nil || !notes.tasksReadWasComplete {
      // Unknown is treated as shared: a twin may be in what could not be read.
      shared = "Not every note could be read, so another line may read the same. The choice for this device can’t be changed now."
    } else {
      shared = nil
    }
    _alerting = State(initialValue: Alerting(ReminderCenter.shared.choice(for: item)))
    let calendar = Day.calendar(), task = item.task, today = Day(Date(), calendar)
    let preferred = UserDefaults.standard.object(forKey: AppConfig.remindersKey.time) as? Int ?? AppConfig.reminderDefaultMinutes
    let dueDay = task.due ?? today
    _hasDue = State(initialValue: task.due != nil || focus == .due)
    _due = State(initialValue: dueDay.date(minutes: 12 * 60, calendar) ?? Date())
    _hasTime = State(initialValue: task.dueMinutes != nil)
    _time = State(initialValue: dueDay.date(minutes: task.dueMinutes ?? preferred, calendar) ?? Date())
    _hasReminder = State(initialValue: task.reminder != nil || focus == .reminder)
    _reminder = State(initialValue: (task.reminder?.day ?? dueDay).date(minutes: task.reminder?.minutes ?? preferred, calendar) ?? Date())
    let rule = task.repeats.flatMap(Repeat.split)
    _repeats = State(initialValue: rule?.rule ?? task.repeats ?? "")
    _ends = State(initialValue: rule?.until != nil)
    _end = State(initialValue: (rule?.until ?? dueDay).date(minutes: 12 * 60, calendar) ?? Date())
  }

  var body: some View {
    Form {
      Section {
        Toggle("Due date", isOn: $hasDue)
        if hasDue {
          DatePicker("Date", selection: $due, displayedComponents: .date)
            .focused($focused, equals: .due)
          QuickDates(date: $due)
          Toggle("Add time", isOn: $hasTime)
          if hasTime { DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute) }
          Picker("Repeat", selection: $repeats) {
            ForEach(choices, id: \.rule) { Text($0.name).tag($0.rule) }
          }
          if Repeat(repeats) != nil {
            Picker("Ends", selection: $ends) {
              Text("Never").tag(false)
              Text("On Date").tag(true)
            }
            if ends {
              DatePicker(
                "Last Day", selection: $end, in: (dueDay.date(Day.calendar()) ?? .distantPast)...,
                displayedComponents: .date)
            }
          }
          if let preview { Text(preview).font(.caption) }
        }
      }
      Section {
        Toggle("Reminder", isOn: $hasReminder)
        if hasReminder {
          DatePicker("Alert", selection: $reminder)
            .focused($focused, equals: .reminder)
          QuickDates(date: $reminder)
          if reminder <= Date() { Text(pastNewReminder ? "Choose a time in the future." : "This time has passed, so no alert will be sent.").font(.caption) }
          Picker("Alert on this device", selection: $alerting) {
            Text("Use Device Default (\(UserDefaults.standard.bool(forKey: AppConfig.remindersKey.allowed) ? "On" : "Off"))").tag(Alerting.device)
            Text("On").tag(Alerting.on)
            Text("Off").tag(Alerting.off)
          }
          .disabled(shared != nil)
          if let shared { Text(shared).font(.caption) }
        }
      }
      HStack {
        Spacer()
        Button("Cancel", role: .cancel, action: close).keyboardShortcut(.cancelAction)
        Button("Save", action: save).keyboardShortcut(.defaultAction).disabled(pastNewReminder)
      }
    }
    .formStyle(.grouped)
    .frame(width: Metric.scheduleWidth)
    .fixedSize(horizontal: false, vertical: true)
    // Set Due Date and Set Reminder each start in their own section.
    .onAppear { focused = focus }
    .onChange(of: dueDay) { _, day in
      repeats = Repeat.respelled(repeats, for: day)
      if Day(end, Day.calendar()) < day { end = due }
    }
  }

  private var dueDay: Day { Day(due, Day.calendar()) }

  /// A new or moved reminder needs a time still to come. One already written in the past can stay.
  private var pastNewReminder: Bool { hasReminder && reminder <= Date() && result.reminder != item.task.schedule.reminder }

  private var choices: [(rule: String, name: String)] {
    var list: [(rule: String, name: String)] = [("", "Never"), ("every day", "Daily"), ("every week", "Weekly"), (Repeat.monthlyRule(for: dueDay), "Monthly")]
    list.append((Repeat.yearlyRule(for: dueDay), "Yearly"))
    // A rule written by hand is kept as it is unless another is chosen.
    if !list.contains(where: { $0.rule == repeats }) { list.append((repeats, "As written: \(repeats)")) }
    return list
  }

  private var preview: String? {
    guard let rule = Repeat(repeats) else { return nil }
    let next = rule.next(after: dueDay)
    if ends, next > Day(end, Day.calendar()) { return "This is the last occurrence." }
    return next.date(minutes: 12 * 60, Day.calendar()).map { "Next: " + $0.formatted(date: .complete, time: .omitted) }
  }

  private var result: Schedule {
    let calendar = Day.calendar()
    func minutes(_ date: Date) -> Int {
      let parts = calendar.dateComponents([.hour, .minute], from: date)
      return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }
    return Schedule(
      due: hasDue ? dueDay : nil, dueMinutes: hasDue && hasTime ? minutes(time) : nil,
      reminder: hasReminder ? Moment(day: Day(reminder, calendar), minutes: minutes(reminder)) : nil,
      repeats: hasDue && !repeats.isEmpty
        ? Repeat.joined(repeats, until: ends && Repeat(repeats) != nil ? Day(end, calendar) : nil) : nil)
  }

  private func save() {
    let next = result, item = item, notes = notes
    let choice = hasReminder ? alerting.stored : nil
    let shared = shared != nil
    let asks = hasReminder && alerting != .off && (alerting == .on || UserDefaults.standard.bool(forKey: AppConfig.remindersKey.allowed))
    close()
    Task {
      var line = item.task.line
      if next != item.task.schedule {
        // The choice is kept only for a line that was saved.
        // Read before the change carries it to the new line.
        let earlier = ReminderCenter.shared.choice(for: item)
        let restore: (() -> Void)? = shared ? nil : {
          ReminderCenter.shared.choose(earlier, for: item, line: item.task.line)
          ReminderCenter.shared.sync()
        }
        guard await notes.schedule(item, next, restoringAlert: restore) else { return }
        line = item.task.line(with: next) ?? line
      }
      if !shared { ReminderCenter.shared.choose(choice, for: item, line: line) }
      if asks { await ReminderCenter.shared.askPermission() } else { ReminderCenter.shared.sync() }
    }
  }
}

/// Today, Tomorrow and Next Week for a date picker, keeping the time it holds.
struct QuickDates: View {
  @Binding var date: Date

  var body: some View {
    let calendar = Day.calendar(), today = Day(Date(), calendar)
    HStack {
      ForEach([("Today", 0), ("Tomorrow", 1), ("Next Week", 7)], id: \.0) { name, days in
        Button(name) {
          let parts = calendar.dateComponents([.hour, .minute], from: date)
          let minutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
          date = today.adding(days: days).date(minutes: minutes, calendar) ?? date
        }
      }
    }
    .controlSize(.small)
  }
}
