import Foundation

/// A place in the list: the first note in view and how far past the top of the view it starts.
struct ListAnchor: Equatable {
    let id: String
    let offset: CGFloat
}

/// A place in the list as the content's distance under the line below the header: 0 at the top, whatever the header's height
/// is. The system sets the header's inset only once the header has its size, and a search scope row or another place's header
/// makes it taller or shorter, so a place is converted to the clip view's origin under the inset the list has now.
enum ListTop {
    /// The place `origin`, the clip view's top, shows under an inset of `inset`.
    static func place(origin: CGFloat, inset: CGFloat) -> CGFloat { origin + inset }

    /// The clip view's top that shows `place` under an inset of `inset`.
    static func origin(place: CGFloat, inset: CGFloat) -> CGFloat { place - inset }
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
    static func after(moved: Bool, openChanged: Bool, openAppeared: Bool, openShown: Bool, saved: Bool)
        -> ListScroll
    {
        if openShown && openChanged { return .follow }
        if saved { return .saved }
        if moved { return .top }
        return openShown && openAppeared ? .follow : .held
    }
}
