import Foundation

/// A color in sRGB, 0 to 1, with the arithmetic the book colors need: contrast, mixing and lightness.
struct BookColor: Equatable {
    var red: Double
    var green: Double
    var blue: Double

    init(red: Double, green: Double, blue: Double) {
        (self.red, self.green, self.blue) = (red, green, blue)
    }

    init(hex: UInt32) {
        self.init(
            red: Double(hex >> 16 & 0xff) / 255, green: Double(hex >> 8 & 0xff) / 255,
            blue: Double(hex & 0xff) / 255)
    }

    init(white: Double) { self.init(red: white, green: white, blue: white) }

    /// WCAG relative luminance.
    var luminance: Double {
        func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// WCAG contrast ratio, 1 to 21.
    func contrast(with other: BookColor) -> Double {
        let a = luminance
        let b = other.luminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// This color with `fraction` of `other` mixed in.
    func mixed(with other: BookColor, _ fraction: Double) -> BookColor {
        BookColor(
            red: red + (other.red - red) * fraction, green: green + (other.green - green) * fraction,
            blue: blue + (other.blue - blue) * fraction)
    }

    /// Hue, saturation and lightness, each 0 to 1 (hue as a turn).
    var hsl: (hue: Double, saturation: Double, lightness: Double) {
        let high = max(red, green, blue)
        let low = min(red, green, blue)
        let lightness = (high + low) / 2
        let span = high - low
        guard span > 0 else { return (0, 0, lightness) }
        let saturation = span / (1 - abs(2 * lightness - 1))
        var hue: Double
        switch high {
        case red: hue = (green - blue) / span + (green < blue ? 6 : 0)
        case green: hue = (blue - red) / span + 2
        default: hue = (red - green) / span + 4
        }
        hue /= 6
        return (hue, saturation, lightness)
    }

    init(hue: Double, saturation: Double, lightness: Double) {
        let chroma = (1 - abs(2 * lightness - 1)) * saturation
        let sector = (hue * 6).truncatingRemainder(dividingBy: 6)
        let x = chroma * (1 - abs(sector.truncatingRemainder(dividingBy: 2) - 1))
        let (r, g, b): (Double, Double, Double)
        switch Int(sector) {
        case 0: (r, g, b) = (chroma, x, 0)
        case 1: (r, g, b) = (x, chroma, 0)
        case 2: (r, g, b) = (0, chroma, x)
        case 3: (r, g, b) = (0, x, chroma)
        case 4: (r, g, b) = (x, 0, chroma)
        default: (r, g, b) = (chroma, 0, x)
        }
        let m = lightness - chroma / 2
        self.init(red: r + m, green: g + m, blue: b + m)
    }

    /// The same hue and saturation at another lightness.
    func withLightness(_ lightness: Double) -> BookColor {
        let c = hsl
        return BookColor(hue: c.hue, saturation: c.saturation, lightness: min(1, max(0, lightness)))
    }

    /// This color, with only its lightness changed, until it reaches `ratio` against every one of `backgrounds`: darker on
    /// light backgrounds, lighter on dark ones. A color that already does is returned as it is.
    func readable(on backgrounds: [BookColor], ratio: Double) -> BookColor {
        func meets(_ color: BookColor) -> Bool {
            backgrounds.allSatisfy { color.contrast(with: $0) >= ratio }
        }
        if meets(self) { return self }
        let towardsWhite = backgrounds.map(\.luminance).max() ?? 1 < 0.2
        let start = hsl.lightness
        var step = 1.0
        while step <= 100 {
            let next = withLightness(start + (towardsWhite ? step : -step) / 100)
            if meets(next) { return next }
            step += 1
        }
        return towardsWhite ? BookColor(white: 1) : BookColor(white: 0)
    }
}

/// How a pair of book colors is drawn: the card, the name and titles, and the tint of an open book's list. The one place
/// that works the values out, so a view only asks. Nothing here is stored; the file keeps the pair's name.
enum BookPalette {
    /// The surfaces the colors must read on, as grays: the sidebar's (what a card stands out from), the list's own
    /// paper (a neutral guess for tests; the app asks with the real paper) and a selected row that is not focused.
    static let sidebar = (light: BookColor(white: 0.93), dark: BookColor(white: 0.18))
    static let paper = (light: BookColor(hex: 0xfbf8f1), dark: BookColor(hex: 0x1b1a18))
    static let unfocusedSelection = (light: BookColor(white: 0.86), dark: BookColor(white: 0.27))
    /// What a symbol or card must stand out from a surface by, and what text must.
    static let symbolContrast = 3.0
    static let textContrast = 4.5
    /// The list under an open book, before the tint: a near-black in dark mode, as the design notes give.
    static let darkList = BookColor(white: 0.11)

    /// The solid card: the cover, moved in lightness only as far as it needs to stand out from the sidebar. In dark mode the
    /// darkest covers become lighter ones.
    static func card(_ pair: BookAppearance.Pair, dark: Bool) -> BookColor {
        BookColor(hex: pair.cover).readable(on: [dark ? sidebar.dark : sidebar.light], ratio: symbolContrast)
    }

    /// The name, and a title in All Notes: the cover's hue, until it reads on every surface in `surfaces`.
    static func title(_ pair: BookAppearance.Pair, on surfaces: [BookColor]) -> BookColor {
        BookColor(hex: pair.cover).readable(on: surfaces, ratio: textContrast)
    }

    /// The pale tint of an open book's list. Light: a little of the pair's lighter color in white (less for a vivid one, so a
    /// yellow page is not a yellow wash). Dark: a little of its darker color in near-black.
    static func tint(_ pair: BookAppearance.Pair, dark: Bool) -> BookColor {
        let cover = BookColor(hex: pair.cover)
        let band = BookColor(hex: pair.band)
        let lighter = cover.luminance >= band.luminance ? cover : band
        let darker = cover.luminance >= band.luminance ? band : cover
        if dark { return darkList.mixed(with: darker, 0.16) }
        let vivid = lighter.hsl.saturation >= 0.85 && (0.4...0.6).contains(lighter.hsl.lightness)
        return BookColor(white: 1).mixed(with: lighter, vivid ? 0.08 : 0.2)
    }
}
