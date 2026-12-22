import Foundation

enum ListDensity: String, CaseIterable {
    case standard = "Standard"
    case compact = "Compact"
}

/// How the list is shown. Density and dates are remembered on this Mac; grouping, sorting and nested notes with the
/// library. Only the person's choices change these: a search or a change of place never does.
struct ListPreferences: Equatable {
    var density = ListDensity.standard
    var showDates = true
    private(set) var grouping = ListGrouping.date
    private(set) var sorting = ListSorting.edited
    var reversed = false
    var includeNested = true

    init() {}

    /// Choosing Date grouping goes back to the order dates are about.
    mutating func choose(grouping next: ListGrouping) {
        grouping = next
        if next == .date && sorting != .edited { choose(sorting: .edited) }
    }

    /// An alphabetical list has no date headings, so choosing Title in a list by date stops grouping it.
    mutating func choose(sorting next: ListSorting, inBook: Bool = false) {
        guard next != sorting else { return }
        sorting = next
        reversed = false
        if next == .title && grouping.effective(inBook: inBook) == .date { grouping = .none }
    }

    // MARK: Remembering

    private static func key(_ name: String, _ library: String? = nil) -> String {
        "list." + name + (library.map { "." + $0 } ?? "")
    }

    init(defaults: UserDefaults, library: String) {
        density = defaults.string(forKey: Self.key("density")).flatMap(ListDensity.init) ?? .standard
        showDates = defaults.object(forKey: Self.key("dates")) as? Bool ?? true
        grouping = defaults.string(forKey: Self.key("grouping", library)).flatMap(ListGrouping.init) ?? .date
        sorting = defaults.string(forKey: Self.key("sorting", library)).flatMap(ListSorting.init) ?? .edited
        reversed = defaults.bool(forKey: Self.key("reversed", library))
        includeNested = defaults.object(forKey: Self.key("nested", library)) as? Bool ?? true
    }

    func save(to defaults: UserDefaults, library: String) {
        defaults.set(density.rawValue, forKey: Self.key("density"))
        defaults.set(showDates, forKey: Self.key("dates"))
        defaults.set(grouping.rawValue, forKey: Self.key("grouping", library))
        defaults.set(sorting.rawValue, forKey: Self.key("sorting", library))
        defaults.set(reversed, forKey: Self.key("reversed", library))
        defaults.set(includeNested, forKey: Self.key("nested", library))
    }
}
