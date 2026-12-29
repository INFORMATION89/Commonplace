import Foundation

/// Where notes live (`library`) and where private app data lives (`state`).
/// Nothing private is ever written into the library.
struct AppPaths: Equatable {
    let root: URL

    enum Failure: Error, Equatable {
        /// The folder is, or is inside, another build's library.
        case otherLibrary
    }

    /// Refuses any folder that is, or lies inside, a folder of another build
    /// (`AppConfig.otherFolderNames`), also through links and in any letter case.
    init(root: URL) throws {
        let resolved = Self.resolved(root)
        let names = Set(AppConfig.otherFolderNames.map { $0.lowercased() })
        guard !resolved.pathComponents.contains(where: { names.contains($0.lowercased()) }),
            !root.standardizedFileURL.pathComponents.contains(where: { names.contains($0.lowercased()) })
        else { throw Failure.otherLibrary }
        self.root = root
    }

    var library: URL { root.appending(path: AppConfig.libraryFolderName, directoryHint: .isDirectory) }
    var state: URL { root.appending(path: AppConfig.stateFolderName, directoryHint: .isDirectory) }

    /// The core also moves unfinished writes here.
    var recovered: URL { state.appending(path: AppConfig.recoveredFolderName, directoryHint: .isDirectory) }

    var drafts: URL { state.appending(path: AppConfig.draftFolderName, directoryHint: .isDirectory) }
    /// PSC's private sync data, and the app's own sync files. Never in the library.
    var pscData: URL { state.appending(path: AppConfig.pscFolderName, directoryHint: .isDirectory) }
    var syncSettings: URL { state.appending(path: AppConfig.syncSettingsFile) }
    var syncDefaults: URL { state.appending(path: AppConfig.syncDefaultsFile) }
    var syncDecisions: URL { state.appending(path: AppConfig.syncDecisionsFile) }
    var syncCopies: URL { state.appending(path: AppConfig.syncCopiesFile) }
    var syncState: URL { state.appending(path: AppConfig.syncStateFile) }
    var syncDatesCache: URL { state.appending(path: AppConfig.syncDatesCacheFile) }
    var syncHistory: URL { state.appending(path: AppConfig.syncHistoryFile) }
    var syncRolesBase: URL { state.appending(path: AppConfig.syncRolesBaseFile) }

    var logs: URL { state.appending(path: AppConfig.logFolderName, directoryHint: .isDirectory) }

    /// The evaluation library, or the folder named by the environment (for tests).
    static func evaluation(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        applicationSupport: URL = .applicationSupportDirectory
    ) throws -> AppPaths {
        if let chosen = environment[AppConfig.dataDirectoryVariable], !chosen.isEmpty {
            return try AppPaths(root: URL(filePath: chosen, directoryHint: .isDirectory))
        }
        return try AppPaths(
            root: applicationSupport.appending(path: AppConfig.dataFolderName, directoryHint: .isDirectory))
    }

    // The folder itself may not exist yet: links are resolved in the part that does.
    private static func resolved(_ url: URL) -> URL {
        var existing = url.standardizedFileURL
        var rest: [String] = []
        while !FileManager.default.fileExists(atPath: existing.path(percentEncoded: false)),
            existing.pathComponents.count > 1
        {
            rest.insert(existing.lastPathComponent, at: 0)
            existing.deleteLastPathComponent()
        }
        return rest.reduce(existing.resolvingSymlinksInPath()) { $0.appending(path: $1) }
    }
}
