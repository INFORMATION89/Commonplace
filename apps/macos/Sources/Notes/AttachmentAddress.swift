import Foundation
import UniformTypeIdentifiers

/// The private address the page draws pictures from. It can name only files in the
/// attachments folder, whatever the page asks for.
enum AttachmentAddress {
    /// The library path the address names, or nil if it is not a plain path inside the attachments folder.
    static func path(for url: URL) -> String? {
        guard url.scheme == AppConfig.attachmentScheme, url.host() == AppConfig.attachmentHost else {
            return nil
        }
        // Decoded before it is split, so an encoded slash or dot cannot hide a "..".
        var parts = url.path(percentEncoded: false).split(separator: "/", omittingEmptySubsequences: false)
            .map(String.init)
        guard parts.first == "" else { return nil }
        parts.removeFirst()
        guard parts.count >= 2, parts[0].lowercased() == AppConfig.attachmentFolder,
            parts.allSatisfy({
                !$0.isEmpty && $0 != "." && $0 != ".." && !$0.contains("\\") && !$0.contains("\0")
            })
        else { return nil }
        return parts.joined(separator: "/")
    }

    static func mimeType(for path: String) -> String {
        UTType(filenameExtension: (path as NSString).pathExtension)?.preferredMIMEType
            ?? "application/octet-stream"
    }
}
