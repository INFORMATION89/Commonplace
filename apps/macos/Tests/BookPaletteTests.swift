import Foundation
import Testing

#if canImport(CommonplaceNotes)
    @testable import CommonplaceNotes
#endif

struct BookPaletteTests {
    @Test func contrastMatchesTheKnownRatios() {
        #expect(abs(BookColor(white: 0).contrast(with: BookColor(white: 1)) - 21) < 0.001)
        #expect(abs(BookColor(white: 0.5).contrast(with: BookColor(white: 0.5)) - 1) < 0.001)
    }

    @Test func lightnessChangesKeepTheHue() {
        let blue = BookColor(hex: 0x1c4286)
        let lighter = blue.withLightness(0.7)
        #expect(abs(lighter.hsl.hue - blue.hsl.hue) < 0.01)
        #expect(abs(lighter.hsl.lightness - 0.7) < 0.01)
    }

    @Test func theTitleOfEveryPairReadsOnEverySurfaceItSitsOn() {
        for pair in BookAppearance.pairs {
            for dark in [false, true] {
                let paper = dark ? BookPalette.paper.dark : BookPalette.paper.light
                let selected =
                    dark ? BookPalette.unfocusedSelection.dark : BookPalette.unfocusedSelection.light
                let tint = BookPalette.tint(pair, dark: dark)
                let sticky = paper.mixed(with: BookColor(hex: pair.cover), 0.1)
                let surfaces = [paper, selected, tint, sticky]
                let title = BookPalette.title(pair, on: surfaces)
                for surface in surfaces {
                    #expect(
                        title.contrast(with: surface) >= BookPalette.textContrast,
                        "\(pair.name) \(dark ? "dark" : "light")")
                }
            }
        }
    }

    @Test func theCardOfEveryPairStandsOutFromTheSidebar() {
        for pair in BookAppearance.pairs {
            #expect(
                BookPalette.card(pair, dark: false).contrast(with: BookPalette.sidebar.light)
                    >= BookPalette.symbolContrast, "\(pair.name)")
            #expect(
                BookPalette.card(pair, dark: true).contrast(with: BookPalette.sidebar.dark)
                    >= BookPalette.symbolContrast, "\(pair.name)")
        }
    }

    @Test func aCoverThatAlreadyStandsOutKeepsItsColor() {
        let blue = BookAppearance.pairs[0]
        #expect(BookPalette.card(blue, dark: false) == BookColor(hex: blue.cover))
    }

    @Test func aDarkCoverBecomesALighterCardInDarkMode() {
        let green = BookAppearance.pairs[1]
        let dark = BookPalette.card(green, dark: true)
        #expect(dark.hsl.lightness > BookColor(hex: green.cover).hsl.lightness)
        #expect(abs(dark.hsl.hue - BookColor(hex: green.cover).hsl.hue) < 0.01)
    }

    @Test func theTintIsPaleInLightAndNearBlackInDark() {
        for pair in BookAppearance.pairs {
            #expect(BookPalette.tint(pair, dark: false).hsl.lightness > 0.9, "\(pair.name)")
            #expect(BookPalette.tint(pair, dark: true).hsl.lightness < 0.2, "\(pair.name)")
            // Ordinary text stays readable on it: black or white at the system's own strength.
            #expect(
                BookPalette.tint(pair, dark: false).contrast(with: BookColor(white: 0.1)) >= 7, "\(pair.name)"
            )
            #expect(
                BookPalette.tint(pair, dark: true).contrast(with: BookColor(white: 0.9)) >= 7, "\(pair.name)")
        }
    }
}
