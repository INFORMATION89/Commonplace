import Foundation

/// A place in the list: the first note in view and how far past the top of the view it starts.
struct ListAnchor: Equatable {
    let id: String
    let offset: CGFloat
}

/// Where the list's top edge is when the header above it changes height after the list was placed (the system sets the inset
/// only once the header has its size, and a search scope row or another place's header makes it taller or shorter).
enum ListTop {
    /// Whether `origin`, the clip view's top, is the list's top under an inset of `inset`.
    static func isAtTop(origin: CGFloat, inset: CGFloat) -> Bool { abs(origin + inset) < 1 }

    /// The clip view's top after the inset becomes `newInset`: a list at its top stays at its top, one further down keeps its
    /// place.
    static func origin(_ origin: CGFloat, wasAtTop: Bool, newInset: CGFloat) -> CGFloat { wasAtTop ? -newInset : origin }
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
