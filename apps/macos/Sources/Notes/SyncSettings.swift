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
        // Pasted text can hold characters that look right and are refused.
        func visible(_ text: String) -> String {
            let noBreak: Set<Unicode.Scalar> = ["\u{00A0}", "\u{2007}", "\u{202F}"]
            let kept = text.unicodeScalars.filter {
                $0.properties.generalCategory != .format && !noBreak.contains($0)
            }
            return trim(String(String.UnicodeScalarView(kept)))
        }
        // GitHub names and client IDs only ever hold the plain hyphen.
        func plain(_ text: String) -> String {
            String(
                visible(text).map { character in
                    "\u{2010}\u{2011}\u{2012}\u{2013}\u{2014}\u{2015}\u{2043}\u{2212}\u{FE58}\u{FE63}\u{FF0D}"
                        .contains(character) ? "-" : character
                })
        }
        var copy = self
        (copy.owner, copy.repository, copy.branch) = (plain(owner), plain(repository), visible(branch))
        (copy.clientId, copy.deviceLabel) = (plain(clientId), trim(deviceLabel))
        copy.sharedFolder = sharedFolder.map(trim).flatMap { $0.isEmpty ? nil : $0 }
        return copy
    }
}
