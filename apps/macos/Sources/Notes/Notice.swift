import Foundation
import Observation

/// Something the user needs to be told.
struct Notice: Equatable {
    enum Kind {
        case info
        case warning
        case error
    }

    let kind: Kind
    let title: String
    let message: String
    /// Set when the notice offers to undo what just happened.
    var undo: Undo?
    /// Set when the note the message is about is not on screen, so it can be shown where it is.
    var reveal: Reveal?
    /// The one thing a sync message offers.
    var action: Action?
    /// Files outside the library that the person may want to see in Finder.
    var files: [URL]

    init(
        kind: Kind, title: String, message: String, undo: Undo? = nil, reveal: Reveal? = nil,
        files: [URL] = [], action: Action? = nil
    ) {
        self.kind = kind
        self.title = title
        self.message = message
        self.undo = undo
        self.reveal = reveal
        self.files = files
        self.action = action
    }

    enum Action: Equatable {
        case review
        case signIn
        case restoreRemoved(String)
    }

    struct Reveal: Equatable {
        let note: String
        /// Where it was made; names the button.
        let folder: String
    }

    enum Undo: Equatable {
        /// One entry, or a batch deleted together: the ids still in Recently Deleted.
        case delete(deletionIds: [String])
        /// A note moved from `to`'s folder: undo files it there again.
        case move(id: String, to: String)
        /// A note turned into a sticky or back: undo turns it again.
        case sticky(id: String, was: Bool)
        /// A repeating task was completed: undo puts its line back, if it still reads as it was left.
        case task(note: String, before: String, after: String)
        /// A task was renamed: undo writes its old words back the same way.
        case taskTitle(note: String, line: Int, before: String, after: String)
        case taskDelete(note: String, removal: TaskRemoval)
        /// A binder or book moved: undo moves it back under `toParent` as `name`.
        case folder(path: String, toParent: String, name: String)
        /// A binder or book was deleted: undo makes its folders again, restores its notes and gives back its roles.
        case folderDelete(FolderRemoval)
    }
}

enum SaveState: Equatable {
    case none
    case saved
    case saving
    case failed
    case conflict
}

/// The one place every transient message goes through: a message from the model, a failure, or a brief word from the
/// page. One at a time, the newest replacing the one before; it goes by itself after the time its kind has in
/// `AppConfig`, and not while the pointer is over it.
@MainActor @Observable final class MessageCenter {
    private(set) var current: Notice?
    /// Which showing `current` is: two messages with the same words are still two, each with its own time.
    /// It only grows, so an action can tell whether a message was raised while it ran.
    @ObservationIgnored private(set) var showing = 0
    @ObservationIgnored private let sleep: @MainActor (Duration) async throws -> Void
    @ObservationIgnored private var dismissing: Task<Void, Never>?
    /// Whether the pointer really is over the message now. The view's "pointer left" is not always sent (the message
    /// is replaced or moves from under a still pointer, or the app stops being active), so it is asked, not assumed.
    @ObservationIgnored var pointerIsOver: (@MainActor () -> Bool)?

    init(sleep: @escaping @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.sleep = sleep
    }

    func show(_ next: Notice) {
        showing += 1
        current = next
        schedule()
    }

    func dismiss() {
        dismissing?.cancel()
        current = nil
    }

    func hold(_ hold: Bool) {
        if hold { watch() } else { schedule() }
    }

    /// Waits while the pointer stays, then gives the message its full time again.
    private func watch() {
        dismissing?.cancel()
        guard current != nil, let pointerIsOver else { return }
        dismissing = Task { [sleep] in
            repeat {
                try? await sleep(AppConfig.holdCheck)
                if Task.isCancelled { return }
            } while pointerIsOver()
            self.schedule()
        }
    }

    private func schedule() {
        dismissing?.cancel()
        guard let shown = current else { return }
        // An Undo that was refused while writes were held waits for the release, however long that takes.
        if shown.title == NotesModel.busyTitle, shown.undo != nil { return }
        // Said once, so it stays until it is closed.
        if !shown.files.isEmpty { return }
        let number = showing
        let wait = AppConfig.messageTime(shown)
        dismissing = Task { [sleep] in
            try? await sleep(wait)
            guard !Task.isCancelled, self.showing == number else { return }
            // A newer message can arrive under a resting pointer without any "pointer entered".
            if self.pointerIsOver?() == true { self.watch() } else { self.current = nil }
        }
    }
}
