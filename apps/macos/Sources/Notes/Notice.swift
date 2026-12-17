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

    init(kind: Kind, title: String, message: String, undo: Undo? = nil) {
        self.kind = kind
        self.title = title
        self.message = message
        self.undo = undo
    }

    enum Undo: Equatable {
        case delete(deletionId: String)
    }
}

enum SaveState: Equatable {
    case none
    case saved
    case saving
    case failed
    case conflict
}
