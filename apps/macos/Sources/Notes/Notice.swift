/// Something the user needs to be told.
struct Notice: Equatable {
    enum Kind {
        case warning
        case error
    }

    let kind: Kind
    let title: String
    let message: String
}

enum SaveState {
    case none
    case saved
    case saving
    case failed
    case conflict
}

enum SaveOutcome {
    /// There was nothing to save.
    case clean
    case saved
    /// The file had changed elsewhere; the text went into a copy.
    case conflict
    case failed
}
