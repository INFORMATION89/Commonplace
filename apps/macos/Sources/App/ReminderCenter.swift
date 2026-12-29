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
            (.default, .NSCalendarDayChanged), (.default, .NSSystemClockDidChange),
            (.default, .NSSystemTimeZoneDidChange),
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

    /// This device's choice for one task's alert, if it made one.
    func choice(for item: NoteTask) -> Bool? {
        let cleanup = cleanup
        return cleanup.applicable(cleanup.following(overrides, tasks: [item]), tasks: [item])[
            TaskAlert.id(note: item.noteID, line: item.task.line)]
    }

    /// Sets that choice, remembered with the file it was made in.
    func choose(_ choice: Bool?, for item: NoteTask, line: String) {
        overrides = TaskAlert.choosing(
            choice, in: overrides, id: TaskAlert.id(note: item.noteID, line: line), path: item.path,
            written: notes?.tasksWritten[item.path])
    }

    /// The choice from before a change that was undone, for the file the note is in now.
    func restore(_ choice: Bool?, for item: NoteTask, at path: String) {
        overrides = TaskAlert.restoring(
            choice, in: overrides, id: TaskAlert.id(note: item.noteID, line: item.task.line), from: item.path,
            to: path,
            written: notes?.tasksWritten[path] ?? notes?.tasksWritten[item.path])
        sync()
    }

    private var cleanup: AlertCleanup {
        guard let notes else { return AlertCleanup(unread: nil) }
        return AlertCleanup(unread: notes.tasksUnread, read: notes.tasksNotes, written: notes.tasksWritten)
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
        guard let tasks = try? await notes.reminderTasks() else { return }
        let now = Date()
        let calendar = Day.calendar()
        let cleanup = cleanup
        // An earlier build kept each line's file apart from the entry; it is read once and then dropped.
        let homes = defaults.dictionary(forKey: AppConfig.remindersKey.homes) as? [String: String] ?? [:]
        snoozed = cleanup.following(snoozed, tasks: tasks, homes: homes)
        overrides = cleanup.following(overrides, tasks: tasks, homes: homes)
        if cleanup.complete { defaults.removeObject(forKey: AppConfig.remindersKey.homes) }
        let upcoming = TaskAlert.plan(
            tasks, allowed: allowed, overrides: cleanup.applicable(overrides, tasks: tasks),
            snoozed: cleanup.applicable(snoozed, tasks: tasks), now: now, calendar: calendar, limit: .max)
        let open = Set(
            tasks.filter { !$0.task.done }.map { TaskAlert.id(note: $0.noteID, line: $0.task.line) })
        (snoozed, overrides) = cleanup.remembered(
            snoozed: snoozed, overrides: overrides, tasks: tasks, open: open, rewritten: rewritten, now: now)
        let requests = await center.pendingNotificationRequests()
        let waiting = Dictionary(
            requests.map { ($0.identifier, $0.content.userInfo["stamp"] as? String) },
            uniquingKeysWith: { first, _ in first })
        let permitted = permission == .authorized || permission == .provisional
        let pass = cleanup.pass(
            Self.known(requests), upcoming: upcoming, allowed: allowed,
            overrides: cleanup.applicable(overrides, tasks: tasks), stored: overrides,
            showsContent: defaults.bool(forKey: AppConfig.remindersKey.content),
            limit: permitted ? AppConfig.pendingAlerts : 0)
        let plan = pass.plan
        center.removePendingNotificationRequests(withIdentifiers: Array(pass.cancel))
        for old in requests where pass.redact.contains(old.identifier) { await hide(old) }
        let shown = await center.deliveredNotifications().map(\.request)
        center.removeDeliveredNotifications(
            withIdentifiers: Array(cleanup.removed(Self.known(shown), open: open)))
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

    private static func known(_ requests: [UNNotificationRequest]) -> [String: AlertCleanup.Request] {
        Dictionary(
            requests.map {
                (
                    $0.identifier,
                    AlertCleanup.Request(
                        path: $0.content.userInfo["path"] as? String,
                        hidden: $0.content.title == TaskAlert.hidden.title
                            && $0.content.body == TaskAlert.hidden.body)
                )
            }, uniquingKeysWith: { first, _ in first })
    }

    /// The same alert at the same time, without the task's words. Cancelled if it cannot be replaced.
    private func hide(_ old: UNNotificationRequest) async {
        guard let content = old.content.mutableCopy() as? UNMutableNotificationContent else { return }
        (content.title, content.body) = (TaskAlert.hidden.title, TaskAlert.hidden.body)
        // Without its stamp it is made afresh once the note reads again.
        content.userInfo["stamp"] = nil
        let next = UNNotificationRequest(identifier: old.identifier, content: content, trigger: old.trigger)
        if (try? await center.add(next)) == nil {
            center.removePendingNotificationRequests(withIdentifiers: [old.identifier])
        }
    }

    private func request(_ alert: TaskAlert, calendar: Calendar) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        let shows = defaults.bool(forKey: AppConfig.remindersKey.content)
        content.title = shows ? alert.item.task.title : TaskAlert.hidden.title
        content.body = shows ? alert.item.title : TaskAlert.hidden.body
        if defaults.object(forKey: AppConfig.remindersKey.sound) as? Bool ?? true { content.sound = .default }
        let evening = Snooze.evening.date(after: alert.fire, calendar: calendar) != nil
        // Two lines that read alike get no buttons: a click only opens the note.
        let complete = AlertCleanup.offersComplete(alert.item, written: notes?.tasksWritten[alert.item.path])
        content.categoryIdentifier =
            alert.ambiguous ? Self.reviewCategory : Self.category(complete: complete, evening: evening)
        // Everything the request shows or does, so an unchanged one is recognised. The id already stands for the line.
        var info = TaskAlert.userInfo(
            note: alert.item.noteID, path: alert.item.path, written: notes?.tasksWritten[alert.item.path])
        info["stamp"] = TaskAlert.stamp(
            note: alert.item.noteID, path: alert.item.path,
            shown: [
                content.title, content.body, content.categoryIdentifier, String(content.sound != nil),
                String(alert.fire.timeIntervalSince1970), calendar.timeZone.identifier,
            ])
        content.userInfo = info
        var when = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: alert.fire)
        when.calendar = calendar
        return UNNotificationRequest(
            identifier: alert.id, content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false))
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
                var actions =
                    complete ? [UNNotificationAction(identifier: completeAction, title: "Complete")] : []
                actions += Snooze.allCases.filter { evening || $0 != .evening }
                    .map { UNNotificationAction(identifier: $0.rawValue, title: "Snooze: " + $0.name) }
                all.insert(
                    UNNotificationCategory(
                        identifier: category(complete: complete, evening: evening), actions: actions,
                        intentIdentifiers: []))
            }
        }
        return all
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let request = response.notification.request
        let action = response.actionIdentifier
        guard action != UNNotificationDismissActionIdentifier,
            let note = request.content.userInfo["note"] as? String
        else { return }
        let content = request.content
        let shown = Shown(
            id: request.identifier, title: content.title, body: content.body,
            category: content.categoryIdentifier,
            sound: content.sound != nil, note: note, path: content.userInfo["path"] as? String,
            written: content.userInfo["written"] as? String)
        await act(action, on: shown)
    }

    /// What a clicked alert said and was made for.
    private struct Shown: Sendable {
        let id, title, body, category: String
        let sound: Bool
        let note: String
        let path: String?
        let written: String?
    }

    /// Checked again at the moment of acting. Anything stale, ambiguous or unknown opens the note and changes nothing.
    private func act(_ action: String, on shown: Shown) async {
        let (id, note, path) = (shown.id, shown.note, shown.path)
        await starting?.value
        guard let notes else { return }
        let tasks = try? notes.allTasks()
        let cleanup = cleanup
        // Nothing could be read, a folder among it perhaps: the same as an unreadable note.
        let answer =
            tasks.map { cleanup.answer($0, note: note, id: id, path: path, written: shown.written) }
            ?? .unreadable
        let snooze = Snooze(rawValue: action)
        let date = snooze?.date(after: Date(), calendar: Day.calendar())
        let found: NoteTask?
        let writes: Bool
        switch answer {
        case .unreadable:
            var message = AlertCleanup.unreadableNotice
            if snooze != nil {
                var again = false
                if let date, let path { again = await repeatAlert(shown, at: date, path: path) }
                message = AlertCleanup.unreadableSnooze(scheduled: again)
            }
            NSApp.activate()
            notes.notice = message
            return
        case .act(let item): (found, writes) = (item, true)
        case .open(let item): (found, writes) = (item, false)
        }
        let current = found.flatMap { $0.task.done ? nil : $0 }
        if let current, let date {
            // Under the task's id as it is now, which is not the alert's if a copy has taken that.
            let line = TaskAlert.id(note: current.noteID, line: current.task.line)
            snoozed[TaskAlert.key(line, path: current.path, written: notes.tasksWritten[current.path])] = date
            return sync()
        }
        if writes, let current, action == Self.completeAction, current.canCheck() {
            // A task that was not saved says why in the window, which may be behind other apps.
            if !(await notes.saveTask(current, done: true)) { NSApp.activate() }
            return sync()
        }
        if snooze != nil {
            notes.notice = Notice(
                kind: .error, title: "The reminder was not snoozed", message: "Nothing was changed.")
        }
        NSApp.activate()
        let target = found?.noteID ?? cleanup.note(note, path: path, written: shown.written)
        let before = notes.notice
        if let found { await notes.openTask(found) } else { await notes.openNote(target) }
        // After opening, so that the note's own loading does not replace it. A Complete that wrote has returned above.
        if action == Self.completeAction,
            let told = AlertCleanup.completeNotice(
                found: found?.task, written: false,
                located: cleanup.locates(note, path: path, written: shown.written),
                opened: notes.openID == target, before: before, after: notes.notice)
        {
            notes.notice = told
        }
    }

    /// Snooze for a note that cannot be read: the same alert again later, and kept as a snooze for when it reads.
    private func repeatAlert(_ old: Shown, at date: Date, path: String) async -> Bool {
        let content = UNMutableNotificationContent()
        (content.title, content.body, content.categoryIdentifier) = (old.title, old.body, old.category)
        if old.sound { content.sound = .default }
        // No stamp, so it is made afresh once the note reads again.
        var info = ["note": old.note, "path": path]
        info["written"] = old.written
        content.userInfo = info
        let calendar = Day.calendar()
        var when = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        when.calendar = calendar
        let next = UNNotificationRequest(
            identifier: old.id, content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false))
        guard (try? await center.add(next)) != nil else { return false }
        snoozed["\(old.id)@\(path)@\(old.written ?? "")"] = date
        return true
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
                        Text(
                            "Notifications for Commonplace are off in System Settings. Your reminders stay in their notes."
                        )
                        Button("Open Settings") {
                            if let url = URL(
                                string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
                            ) {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
                } else if allowed || reminders.total > 0 {
                    Text(
                        TaskAlert.coverage(
                            scheduled: reminders.scheduled, total: reminders.total, unread: reminders.unread))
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
