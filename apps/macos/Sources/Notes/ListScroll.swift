import Foundation

/// A place in the list: the first note in view and how far past the top of the view it starts.
struct ListAnchor: Equatable {
    let id: String
    let offset: CGFloat
}

/// Where the list goes after it changes.
enum ListScroll: Equatable {
    /// To the newly opened note.
    case follow
    /// To the position remembered for this place.
    case saved
    case top
    /// Where the person was looking.
    case held

    /// `moved` is another place or search, `saved` a remembered position still to be restored.
    static func after(moved: Bool, openChanged: Bool, openAppeared: Bool, openShown: Bool, saved: Bool) -> ListScroll {
        if openShown && openChanged { return .follow }
        if saved { return .saved }
        if moved { return .top }
        return openShown && openAppeared ? .follow : .held
    }
}
