import Foundation

/// The note that was open, and where in it, kept on this Mac only.
struct LastPlace: Codable, Equatable, Sendable {
    var id: String
    var place: Place?
}

@MainActor
protocol LastPlaceStoring: AnyObject {
    func load() -> LastPlace?
    func save(_ place: LastPlace?)
    /// The roles of deleted binders and books, so a note restored later brings its binder or book back.
    func removedRoles() -> [String: LibraryRoles.Role]
    func saveRemovedRoles(_ roles: [String: LibraryRoles.Role])
}

/// Kept in the app's own preferences, never in the library.
@MainActor
final class DefaultsLastPlace: LastPlaceStoring {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func load() -> LastPlace? {
        defaults.data(forKey: AppConfig.lastPlaceKey).flatMap {
            try? JSONDecoder().decode(LastPlace.self, from: $0)
        }
    }

    func save(_ place: LastPlace?) {
        if let place, let data = try? JSONEncoder().encode(place) {
            defaults.set(data, forKey: AppConfig.lastPlaceKey)
        } else {
            defaults.removeObject(forKey: AppConfig.lastPlaceKey)
        }
    }

    func removedRoles() -> [String: LibraryRoles.Role] {
        defaults.data(forKey: AppConfig.removedRolesKey).flatMap {
            try? JSONDecoder().decode([String: LibraryRoles.Role].self, from: $0)
        } ?? [:]
    }

    func saveRemovedRoles(_ roles: [String: LibraryRoles.Role]) {
        if let data = try? JSONEncoder().encode(roles) {
            defaults.set(data, forKey: AppConfig.removedRolesKey)
        }
    }
}
