import AppKit
import SwiftUI

/// The date panel: the due date and repeat, or the reminder. Nothing is written until Save, and Escape discards.
struct ScheduleSheet: View {
  enum Focus { case due, reminder }
  /// What this Mac does about the alert of a task already in a note.
  struct DeviceAlert {
    /// The choice kept for this line, or nil for the device default.
    var earlier: Bool?
    /// Why a choice for this device cannot be kept for this line alone, or nil when it can.
    var shared: String?
  }

  private let original: Schedule
  private let focus: Focus
  private let alert: DeviceAlert?
  private let close: () -> Void
  private let save: (Schedule, Bool?) -> Void
  @State private var due: Date
  @State private var hasTime: Bool
  @State private var time: Date
  @State private var reminder: Date
  @State private var repeats: String
  @State private var ends: Bool
  @State private var end: Day?
  /// The alert switch once it has been moved; until then nothing new is kept.
  @State private var alerting: Bool?

  init(original: Schedule, focus: Focus, alert: DeviceAlert?, close: @escaping () -> Void, save: @escaping (Schedule, Bool?) -> Void) {
    (self.original, self.focus, self.alert, self.close, self.save) = (original, focus, alert, close, save)
    let calendar = Day.calendar(), today = Day(Date(), calendar)
    let preferred = UserDefaults.standard.object(forKey: AppConfig.remindersKey.time) as? Int ?? AppConfig.reminderDefaultMinutes
    let dueDay = original.due ?? today
    _due = State(initialValue: dueDay.date(minutes: 12 * 60, calendar) ?? Date())
    _hasTime = State(initialValue: original.dueMinutes != nil)
    _time = State(initialValue: dueDay.date(minutes: original.dueMinutes ?? preferred, calendar) ?? Date())
    _reminder = State(initialValue: (original.reminder?.day ?? dueDay).date(minutes: original.reminder?.minutes ?? preferred, calendar) ?? Date())
    _repeats = State(initialValue: original.rule)
    _ends = State(initialValue: original.until != nil)
    _end = State(initialValue: original.until)
  }

  /// The panel for a task in a note.
  static func editing(_ item: NoteTask, notes: NotesModel, focus: Focus, close: @escaping () -> Void) -> ScheduleSheet {
    let tasks = try? notes.allTasks()
    var shared: String?
    if let tasks, TaskAlert.lines(like: item, in: tasks) > 1 {
      shared = "Another line in this note reads the same, so both follow one choice. Change one line to choose for it alone."
    } else if tasks == nil || !notes.tasksReadWasComplete {
      // Unknown is treated as shared: a twin may be in what could not be read.
      shared = "Not every note could be read, so another line may read the same. The choice for this device can’t be changed now."
    }
    let alert = DeviceAlert(earlier: ReminderCenter.shared.choice(for: item), shared: shared)
    return ScheduleSheet(original: item.task.schedule, focus: focus, alert: alert, close: close) { next, choice in
      write(next, of: item, choice: choice, shared: shared != nil, notes: notes)
    }
  }

  /// One save of a task's dates, with this device's alert choice following the line.
  static func write(_ edited: Schedule, of item: NoteTask, choice: Bool?, shared known: Bool? = nil, notes: NotesModel) {
    let next: Schedule
    switch DateChange(item.task, to: edited, now: Date(), calendar: Day.calendar()) {
    case .write(let schedule): next = schedule
    case .ask(let move):
      guard let chosen = ask(move) else { return }
      next = chosen
    }
    let shared = known ?? ((try? notes.allTasks()).map { TaskAlert.lines(like: item, in: $0) > 1 || !notes.tasksReadWasComplete } ?? true)
    let asks = next.reminder != nil && choice != false && (choice == true || UserDefaults.standard.bool(forKey: AppConfig.remindersKey.allowed))
    Task {
      var line = item.task.line
      if next != item.task.schedule {
        // The choice is kept only for a line that was saved.
        // Read before the change carries it to the new line.
        let earlier = ReminderCenter.shared.choice(for: item)
        let restore: ((String) -> Void)? = shared ? nil : { ReminderCenter.shared.restore(earlier, for: item, at: $0) }
        guard await notes.schedule(item, next, restoringAlert: restore) else { return }
        line = item.task.line(with: next) ?? line
      }
      if !shared { ReminderCenter.shared.choose(choice, for: item, line: line) }
      if asks { await ReminderCenter.shared.askPermission() } else { ReminderCenter.shared.sync() }
    }
  }

  /// Only this one, or all future ones. Nil for Cancel.
  private static func ask(_ move: RepeatMove) -> Schedule? {
    func outcome(_ day: Day?) -> String {
      day?.date(minutes: 12 * 60, Day.calendar()).map {
        "it next comes up on " + $0.formatted(date: .complete, time: .omitted) + "."
      } ?? "this is the last time it comes up."
    }
    let alert = NSAlert()
    alert.messageText = "Move only this one, or all future ones?"
    alert.informativeText = "Only This One: \(outcome(move.onlyNext))\n\nAll Future: \(outcome(move.allNext))"
      + (move.movesReminder ? "\n\nThe reminder moves with the date." : "")
    for title in ["Only This One", "All Future", "Cancel"] { alert.addButton(withTitle: title) }
    switch alert.runModal() {
    case .alertFirstButtonReturn: return move.only
    case .alertSecondButtonReturn: return move.all
    default: return nil
    }
  }

  /// For the menu bar commands, which have no row to point at, and for a chip in a note, which gives its place.
  static func present(_ item: NoteTask, notes: NotesModel, focus: Focus, beside rect: NSRect? = nil, of view: NSView? = nil) {
    guard let host = NSApp.mainWindow?.contentViewController else { return }
    var shown: NSViewController?
    let sheet = editing(item, notes: notes, focus: focus) { [weak host] in
      if let shown { host?.dismiss(shown) }
      shown = nil
    }
    let controller = NSHostingController(rootView: sheet)
    controller.sizingOptions = .preferredContentSize
    shown = controller
    // Beside the pointer, where the menu that asked for it was; near the top when the pointer is elsewhere.
    if let rect, let view {
      return host.present(
        controller, asPopoverRelativeTo: host.view.convert(rect, from: view), of: host.view,
        preferredEdge: .maxX, behavior: .semitransient)
    }
    let content = host.view
    var point = content.window.map { content.convert($0.mouseLocationOutsideOfEventStream, from: nil) } ?? .zero
    if !content.bounds.contains(point) {
      point = NSPoint(x: content.bounds.midX, y: content.isFlipped ? content.bounds.minY + 1 : content.bounds.maxY - 1)
    }
    host.present(
      controller, asPopoverRelativeTo: NSRect(origin: point, size: NSSize(width: 1, height: 1)), of: content,
      preferredEdge: .maxX, behavior: .semitransient)
  }

  var body: some View {
    VStack(spacing: 0) {
      Form {
        if focus == .due { dueFields } else { reminderFields }
      }
      .formStyle(.grouped)
      HStack {
        Spacer()
        Button("Cancel", role: .cancel, action: close).keyboardShortcut(.cancelAction)
        Button("Save", action: commit).keyboardShortcut(.defaultAction).disabled(pastNewReminder)
      }
      .padding([.horizontal, .bottom], Metric.gap * 2)
    }
    .frame(width: Metric.scheduleWidth)
    .fixedSize(horizontal: false, vertical: true)
    .onChange(of: dueDay) { old, day in
      repeats = original.rule(repeats, from: old, to: day)
    }
  }

  private var dueFields: some View {
    Section {
      DatePicker("Date", selection: $due, displayedComponents: .date)
        .datePickerStyle(.graphical)
        .labelsHidden()
      Toggle("Time", isOn: $hasTime).toggleStyle(.switch)
      if hasTime { DatePicker("At", selection: $time, displayedComponents: .hourAndMinute) }
      Picker("Repeat", selection: $repeats) {
        ForEach(Repeat.choices(current: repeats, due: dueDay), id: \.rule) { Text($0.name).tag($0.rule) }
      }
      if Repeat(repeats) != nil {
        Picker("Ends", selection: $ends) {
          Text("Never").tag(false)
          Text("On Date").tag(true)
        }
        if ends {
          // The range takes in a last day already before the due day, which the picker would otherwise move.
          DatePicker(
            "Last Day",
            selection: Binding(
              get: { lastDay.date(minutes: 12 * 60, Day.calendar()) ?? due }, set: { end = Day($0, Day.calendar()) }),
            in: ([dueDay, lastDay, original.until].compactMap { $0 }.min()?.date(Day.calendar()) ?? .distantPast)...,
            displayedComponents: .date)
        }
      }
      if let preview { Text(preview).font(.caption) }
    }
  }

  @ViewBuilder private var reminderFields: some View {
    Section {
      DatePicker("Date", selection: $reminder, displayedComponents: .date)
        .datePickerStyle(.graphical)
        .labelsHidden()
      DatePicker("Time", selection: $reminder, displayedComponents: .hourAndMinute)
      if reminder <= Date() { Text(pastNewReminder ? "Choose a time in the future." : "This time has passed, so no alert will be sent.").font(.caption) }
    }
    if let alert {
      Section {
        // Shows what will really happen; a choice that cannot be kept for this line alone is not offered.
        Toggle("Alert on This Mac", isOn: Binding(
          get: { alerting ?? alert.earlier ?? UserDefaults.standard.bool(forKey: AppConfig.remindersKey.allowed) },
          set: { alerting = $0 }))
          .toggleStyle(.switch)
          .disabled(alert.shared != nil)
        if let shared = alert.shared { Text(shared).font(.caption) }
      }
    }
  }

  private var dueDay: Day { Day(due, Day.calendar()) }
  /// The written or chosen last day; one not yet chosen follows the due day.
  private var lastDay: Day { end ?? dueDay }

  /// A new or moved reminder needs a time still to come. One already written in the past can stay.
  private var pastNewReminder: Bool { focus == .reminder && reminder <= Date() && result.reminder != original.reminder }

  private var preview: String? {
    guard let rule = Repeat(repeats) else { return nil }
    // An occurrence moved earlier counts on from its original day until its date or rule is changed.
    let unmoved = dueDay == original.due && repeats == original.rule
    let next = rule.next(after: unmoved ? original.movedFrom ?? dueDay : dueDay)
    if ends, next > lastDay { return "This is the last occurrence." }
    return next.date(minutes: 12 * 60, Day.calendar()).map { "Next: " + $0.formatted(date: .complete, time: .omitted) }
  }

  /// The fields this panel shows, over the task as it was.
  private var result: Schedule {
    let calendar = Day.calendar()
    func minutes(_ date: Date) -> Int {
      let parts = calendar.dateComponents([.hour, .minute], from: date)
      return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }
    switch focus {
    case .reminder:
      return original.reminding(Moment(day: Day(reminder, calendar), minutes: minutes(reminder)))
    case .due:
      return original.takingDate(from: Schedule(
        due: dueDay, dueMinutes: hasTime ? minutes(time) : nil,
        repeats: repeats.isEmpty ? nil : Repeat.joined(repeats, until: ends && Repeat(repeats) != nil ? lastDay : nil)))
    }
  }

  private func commit() {
    let next = result
    let choice = next.reminder == nil ? nil : alerting ?? alert?.earlier
    close()
    save(next, choice)
  }
}
