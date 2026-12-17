import Foundation

/// Where notes live (`library`) and where private app data lives (`state`).
/// Nothing private is ever written into the library.
struct AppPaths {
    let root: URL

    var library: URL { root.appending(path: AppConfig.libraryFolderName, directoryHint: .isDirectory) }
    var state: URL { root.appending(path: AppConfig.stateFolderName, directoryHint: .isDirectory) }

    /// The core also moves unfinished writes here.
    var recovered: URL { state.appending(path: AppConfig.recoveredFolderName, directoryHint: .isDirectory) }

    var logs: URL { state.appending(path: AppConfig.logFolderName, directoryHint: .isDirectory) }

    static func fromEnvironment(
        _ environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> AppPaths {
        if let chosen = environment[AppConfig.dataDirectoryVariable], !chosen.isEmpty {
            return AppPaths(root: URL(filePath: chosen, directoryHint: .isDirectory))
        }
        return AppPaths(
            root: URL.applicationSupportDirectory.appending(
                path: AppConfig.dataFolderName, directoryHint: .isDirectory))
    }
}
