import CryptoKit
import Foundation

enum Digest {
    static func hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

/// The app's own small sync files: JSON, replaced atomically.
enum SyncFile {
    static func load<Value: Decodable>(_ type: Value.Type, from url: URL) -> Value? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    static func store(_ value: some Encodable, to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: url, options: .atomic)
    }
}

/// Where these notes sync to. Holds no secret.
struct SyncSettings: Codable, Equatable {
    var owner = ""
    var repository = ""
    var branch = ""
    var clientId = ""
    var deviceLabel = AppConfig.defaultDeviceLabel
    /// A shared folder in place of GitHub.
    var sharedFolder: String?
    var lastSync: Date?
    /// Sync automatically, on unless turned off. This device only.
    var automatic: Bool?
    var lastResult: String?

    var isComplete: Bool {
        !deviceLabel.trimmingCharacters(in: .whitespaces).isEmpty
            && (sharedFolder != nil || (!owner.isEmpty && !repository.isEmpty && !clientId.isEmpty))
    }

    func trimmed() -> SyncSettings {
        func trim(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
        var copy = self
        (copy.owner, copy.repository, copy.branch) = (trim(owner), trim(repository), trim(branch))
        (copy.clientId, copy.deviceLabel) = (trim(clientId), trim(deviceLabel))
        copy.sharedFolder = sharedFolder.map(trim).flatMap { $0.isEmpty ? nil : $0 }
        return copy
    }
}
