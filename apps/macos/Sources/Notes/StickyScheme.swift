import Foundation

/// The paper a sticky follows when no Sticky Color was chosen: the writing palette its note inherits, read from
/// the looks file in the page's own order (the note, then the wider scopes). Nil means the fallback paper:
/// an Automatic scheme (D-043's stable colour does not exist yet), an unknown or colourless palette, or looks this
/// app does not read. Only for drawing; nothing is written.
struct StickyScheme {
    /// The looks format this reads (`library.looksFormat` in the editor's config).
    private static let format = 1
    /// Below this chroma a colour is a grey, as in the page's own paper tones.
    private static let colourful = 0.02

    private let file: [String: Any]
    private let palettes: [String: [UInt32]]

    /// Parses the looks once, so one pass can ask about many notes.
    init(looks: String, palettes: [String: [UInt32]]) {
        self.palettes = palettes
        let parsed = (try? JSONSerialization.jsonObject(with: Data(looks.utf8))) as? [String: Any]
        let version = parsed?["format"] as? Int
        file = version.map { $0 <= Self.format } == true ? parsed ?? [:] : [:]
    }

    func paper(note id: String?) -> UInt32? {
        let app = file["app"] as? [String: Any] ?? [:]
        let note = id.flatMap { (file["notes"] as? [String: Any])?[$0] as? [String: Any] }
        let scopes = [note?["document"], app["notebook"], app["application"]]
        guard let palette = scopes.lazy.compactMap({ ($0 as? [String: Any])?["palette"] as? String }).first,
            palette != "auto"
        else { return nil }
        let custom = (app["palettes"] as? [[String: Any]] ?? []).first { $0["id"] as? String == palette }
        let colours = palettes[palette] ?? (custom?["colors"] as? [String])?.compactMap(Self.hex) ?? []
        return colours.map { (hex: $0, tone: Self.tone($0)) }.filter { $0.tone.chroma > Self.colourful }
            .max { $0.tone.lightness < $1.tone.lightness }?.hex
    }

    static func hex(_ text: String) -> UInt32? {
        text.count == 7 && text.hasPrefix("#") ? UInt32(text.dropFirst(), radix: 16) : nil
    }

    /// OKLab lightness and chroma (Björn Ottosson's published matrices).
    private static func tone(_ hex: UInt32) -> (lightness: Double, chroma: Double) {
        func linear(_ shift: UInt32) -> Double {
            let v = Double((hex >> shift) & 0xff) / 255
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        let (r, g, b) = (linear(16), linear(8), linear(0))
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        let a = 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s
        let y = 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s
        return (0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s, hypot(a, y))
    }
}
