import AppKit
import SwiftUI
import UserNotifications

/// This Mac's reminders: waiting notifications rebuilt from the task lines, and what a notification's buttons do.
/// Nothing is written to the library from here; only Complete changes a note, through the same path as the Tasks list.
@MainActor @Observable final class ReminderCenter: NSObject, UNUserNotificationCenterDelegate {
  static let shared = ReminderCenter()
  /// Alerts macOS has accepted, and whether it refuses them.
  private(set) var scheduled = 0
  private(set) var refused = false
  /// Every upcoming alert, scheduled or not, and whether the last read missed a note.
  private(set) var total = 0
  private(set) var unread = false
  /// While more are due than macOS holds, the next one to fire frees a place to fill.
  @ObservationIgnored private var refill: Task<Void, Never>?
  @ObservationIgnored private var notes: NotesModel?
  @ObservationIgnored private var starting: Task<Void, Never>?
  @ObservationIgnored private var syncing: Task<Void, Never>?
  /// Lines the app rewrote since it opened, before and after: what is kept for them outlives the line, for Undo.
  @ObservationIgnored private var rewritten: Set<String> = []
  /// A rebuild is waiting to start, and will see whatever has changed until then.
  @ObservationIgnored private var queued = false

  private var center: UNUserNotificationCenter { .current() }
  private var defaults: UserDefaults { .standard }

  func attach(_ notes: NotesModel, starting: Task<Void, Never>) {
    (self.notes, self.starting) = (notes, starting)
    notes.taskRewritten = { [weak self] old, new in
      guard let self else { return }
      rewritten.formUnion([old, new])
      overrides = TaskAlert.moved(overrides, from: old, to: new)
    }
    center.delegate = self
    center.setNotificationCategories(Self.categories())
    // Waking, a new day or a changed clock or time zone can free places or move alerts.
    let changes: [(NotificationCenter, Notification.Name)] = [
      (NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification),
      (.default, .NSCalendarDayChanged), (.default, .NSSystemClockDidChange), (.default, .NSSystemTimeZoneDidChange),
    ]
    for (source, name) in changes {
      source.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated { self?.sync() }
      }
    }
    sync()
  }

  var snoozed: [String: Date] {
    get { defaults.dictionary(forKey: AppConfig.remindersKey.snoozed) as? [String: Date] ?? [:] }
    set { defaults.set(newValue, forKey: AppConfig.remindersKey.snoozed) }
  }
  var overrides: [String: Bool] {
    get { defaults.dictionary(forKey: AppConfig.remindersKey.overrides) as? [String: Bool] ?? [:] }
    set { defaults.set(newValue, forKey: AppConfig.remindersKey.overrides) }
  }

  /// Asked only when the person turns reminders on.
  func askPermission() async {
    _ = try? await center.requestAuthorization(options: [.alert, .sound])
    sync()
  }

  func sync() {
    guard !queued else { return }
    queued = true
    let before = syncing
    syncing = Task {
      await before?.value
      await starting?.value
      try? await Task.sleep(for: AppConfig.reminderSyncPause)
      queued = false
      await rebuild()
    }
  }

  private func rebuild() async {
    guard let notes else { return }
    let allowed = defaults.bool(forKey: AppConfig.remindersKey.allowed)
    let permission = await center.notificationSettings().authorizationStatus
    refused = permission == .denied
    // Nothing asked for: clear what may be waiting without reading the library.
    if !allowed, !overrides.values.contains(true) {
      center.removeAllPendingNotificationRequests()
      (scheduled, total, unread) = (0, 0, false)
      refill?.cancel()
      return
    }
    // A failed read leaves what is waiting as it was.
    guard let tasks = try? notes.allTasks() else { return }
    let now = Date(), calendar = Day.calendar()
    let upcoming = TaskAlert.plan(
      tasks, allowed: allowed, overrides: overrides, snoozed: snoozed, now: now, calendar: calendar, limit: .max)
    let open = Set(tasks.filter { !$0.task.done }.map { TaskAlert.id(note: $0.noteID, line: $0.task.line) })
    let cleanup = AlertCleanup(read: notes.tasksReadNotes, complete: notes.tasksReadWasComplete)
    snoozed = cleanup.snoozed(snoozed, open: open, keeping: rewritten, now: now)
    overrides = cleanup.overrides(overrides, tasks: tasks, keeping: rewritten)
    let requests = await center.pendingNotificationRequests()
    let waiting = Dictionary(
      requests.map { ($0.identifier, $0.content.userInfo["stamp"] as? String) }, uniquingKeysWith: { first, _ in first })
    let owners = Dictionary(
      requests.map { ($0.identifier, $0.content.userInfo["note"] as? String) }, uniquingKeysWith: { first, _ in first })
    let permitted = permission == .authorized || permission == .provisional
    let plan = permitted ? Array(upcoming.prefix(max(AppConfig.pendingAlerts - cleanup.kept(owners), 0))) : []
    center.removePendingNotificationRequests(withIdentifiers: cleanup.cancelled(owners, planned: Set(plan.map(\.id))))
    let shown = await center.deliveredNotifications().map {
      ($0.request.identifier, $0.request.content.userInfo["note"] as? String)
    }
    center.removeDeliveredNotifications(
      withIdentifiers: cleanup.removed(Dictionary(shown, uniquingKeysWith: { first, _ in first }), open: open))
    var accepted = 0
    for alert in plan {
      let next = request(alert, calendar: calendar)
      // Already waiting as it would be made: left alone. Otherwise the same identifier replaces the earlier request.
      if let stamp = waiting[alert.id] ?? nil, stamp == next.content.userInfo["stamp"] as? String {
        accepted += 1
      } else if (try? await center.add(next)) != nil {
        accepted += 1
      }
    }
    (scheduled, total, unread) = (accepted, upcoming.count, !cleanup.complete)
    refill?.cancel()
    if let first = plan.first, upcoming.count > plan.count {
      let wait = max(first.fire.timeIntervalSinceNow, 0) + 60
      refill = Task { [weak self] in
        guard (try? await Task.sleep(for: .seconds(wait))) != nil else { return }
        self?.sync()
      }
    }
  }

  private func request(_ alert: TaskAlert, calendar: Calendar) -> UNNotificationRequest {
    let content = UNMutableNotificationContent()
    let shows = defaults.bool(forKey: AppConfig.remindersKey.content)
    content.title = shows ? alert.item.task.text : "Task reminder"
    content.body = shows ? alert.item.title : "Open Commonplace to see it."
    if defaults.object(forKey: AppConfig.remindersKey.sound) as? Bool ?? true { content.sound = .default }
    let evening = Snooze.evening.date(after: alert.fire, calendar: calendar) != nil
    // Two lines that read alike get no buttons: a click only opens the note.
    content.categoryIdentifier =
      alert.ambiguous ? Self.reviewCategory : Self.category(complete: alert.item.canCheck(), evening: evening)
    // Everything the request shows or does, so an unchanged one is recognised. The id already stands for the line.
    var info = TaskAlert.userInfo(note: alert.item.noteID)
    info["stamp"] = TaskAlert.id(
      note: alert.item.noteID,
      line: [
        content.title, content.body, content.categoryIdentifier, String(content.sound != nil),
        String(alert.fire.timeIntervalSince1970), calendar.timeZone.identifier,
      ].joined(separator: "\n"))
    content.userInfo = info
    var when = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: alert.fire)
    when.calendar = calendar
    return UNNotificationRequest(
      identifier: alert.id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false))
  }

  private static let completeAction = "complete"
  private static let reviewCategory = "task.review"
  private static func category(complete: Bool, evening: Bool) -> String { "task.\(complete).\(evening)" }
  private static func categories() -> Set<UNNotificationCategory> {
    var all: Set<UNNotificationCategory> = [
      UNNotificationCategory(identifier: reviewCategory, actions: [], intentIdentifiers: [])
    ]
    for complete in [true, false] {
      for evening in [true, false] {
        var actions = complete ? [UNNotificationAction(identifier: completeAction, title: "Complete")] : []
        actions += Snooze.allCases.filter { evening || $0 != .evening }
          .map { UNNotificationAction(identifier: $0.rawValue, title: "Snooze: " + $0.name) }
        all.insert(UNNotificationCategory(identifier: category(complete: complete, evening: evening), actions: actions, intentIdentifiers: []))
      }
    }
    return all
  }

  nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
    [.banner, .list, .sound]
  }

  nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
    let request = response.notification.request
    let id = request.identifier, action = response.actionIdentifier
    guard action != UNNotificationDismissActionIdentifier,
      let note = request.content.userInfo["note"] as? String
    else { return }
    await act(action, id: id, note: note)
  }

  /// Checked again at the moment of acting. Anything stale, ambiguous or unknown opens the note and changes nothing.
  private func act(_ action: String, id: String, note: String) async {
    await starting?.value
    guard let notes, let tasks = try? notes.allTasks() else { return }
    let found = TaskAlert.match(tasks, note: note, id: id)
    let current = found.flatMap { $0.task.done ? nil : $0 }
    if let current, let snooze = Snooze(rawValue: action), let date = snooze.date(after: Date(), calendar: Day.calendar()) {
      snoozed[id] = date
      return sync()
    }
    if let current, action == Self.completeAction, current.canCheck() {
      await notes.setTask(current, done: true)
      return sync()
    }
    NSApp.activate()
    if let found { await notes.openTask(found) } else { await notes.openNote(note) }
  }
}

/// Settings > Notifications. Everything here belongs to this Mac.
struct NotificationSettings: View {
  @AppStorage(AppConfig.remindersKey.allowed) private var allowed = false
  @AppStorage(AppConfig.remindersKey.content) private var showsContent = false
  @AppStorage(AppConfig.remindersKey.time) private var defaultMinutes = AppConfig.reminderDefaultMinutes
  @AppStorage(AppConfig.remindersKey.sound) private var sound = true
  private let reminders = ReminderCenter.shared

  var body: some View {
    Form {
      Section {
        Toggle("Allow reminders on this device", isOn: $allowed)
        Toggle("Show task content", isOn: $showsContent)
        DatePicker("Default reminder time", selection: time, displayedComponents: .hourAndMinute)
        Toggle("Notification sound", isOn: $sound)
      } footer: {
        if allowed || reminders.total > 0, reminders.refused {
          VStack(alignment: .leading) {
            Text("Notifications for Commonplace are off in System Settings. Your reminders stay in their notes.")
            Button("Open Settings") {
              if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                NSWorkspace.shared.open(url)
              }
            }
          }
        } else if allowed || reminders.total > 0 {
          Text(TaskAlert.coverage(scheduled: reminders.scheduled, total: reminders.total, unread: reminders.unread))
        }
      }
    }
    .formStyle(.grouped)
    .onAppear { reminders.sync() }
    .onChange(of: allowed) { _, on in
      if on { Task { await reminders.askPermission() } } else { reminders.sync() }
    }
    .onChange(of: showsContent) { reminders.sync() }
    .onChange(of: sound) { reminders.sync() }
  }

  private var time: Binding<Date> {
    Binding {
      Day(Date(), Day.calendar()).date(minutes: defaultMinutes, Day.calendar()) ?? Date()
    } set: {
      let parts = Day.calendar().dateComponents([.hour, .minute], from: $0)
      defaultMinutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }
  }
}
