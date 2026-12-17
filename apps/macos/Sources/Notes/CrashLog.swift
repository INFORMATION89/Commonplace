import Foundation

/// Records where the app failed. Error messages and exception reasons are left
/// out because they can contain note titles or text.
enum CrashLog {
    static func write(_ paths: AppPaths, kind: String, stack: [String]) throws {
        try FileManager.default.createDirectory(at: paths.logs, withIntermediateDirectories: true)
        let report = ([kind] + stack).joined(separator: "\n") + "\n"
        let file = paths.logs.appending(path: "crash-\(UUID().uuidString).txt")
        try Data(report.utf8).write(to: file, options: .withoutOverwriting)
    }
}
