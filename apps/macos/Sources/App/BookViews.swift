import SwiftUI

extension Sticky.Paper {
  var nsColor: NSColor {
    NSColor(
      srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255,
      blue: CGFloat(hex & 0xff) / 255, alpha: 1)
  }
}

extension BookAppearance {
  /// The ink, lightened or darkened until it reads on the current background. Nil for Automatic.
  var nsColor: NSColor? { ink.map(Self.color(of:)) }

  static func color(of ink: Ink) -> NSColor {
    let base = NSColor(
      srgbRed: CGFloat(ink.hex >> 16 & 0xff) / 255, green: CGFloat(ink.hex >> 8 & 0xff) / 255,
      blue: CGFloat(ink.hex & 0xff) / 255, alpha: 1)
    return NSColor(name: nil) { appearance in
      let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
      return NSColor(white: dark ? Metric.bookInk.dark : Metric.bookInk.light, alpha: 1)
        .readable(base, towards: dark ? .white : .black)
    }
  }

  /// A small picture of the symbol in its color, for menus, which would otherwise draw it plain.
  static func swatch(_ systemName: String, _ color: NSColor?) -> NSImage {
    let image = NSImage(systemSymbolName: systemName, accessibilityDescription: nil) ?? NSImage()
    guard let color else { return image }
    return image.withSymbolConfiguration(.init(paletteColors: [color])) ?? image
  }
}

extension NSColor {
  /// `ink`, mixed towards `end` until it stands out from this background as a symbol must (3 to 1).
  fileprivate func readable(_ ink: NSColor, towards end: NSColor) -> NSColor {
    func luminance(_ color: NSColor) -> CGFloat {
      guard let c = color.usingColorSpace(.sRGB) else { return 0 }
      func linear(_ v: CGFloat) -> CGFloat { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
      return 0.2126 * linear(c.redComponent) + 0.7152 * linear(c.greenComponent) + 0.0722 * linear(c.blueComponent)
    }
    let background = luminance(self)
    for step in 0...10 {
      let mixed = ink.blended(withFraction: CGFloat(step) / 10, of: end) ?? ink
      let other = luminance(mixed)
      if (max(background, other) + 0.05) / (min(background, other) + 0.05) >= 3 { return mixed }
    }
    return end
  }
}

/// A book's symbol in its color. On a selected row it takes the row's text color.
struct BookIcon: View {
  let look: BookAppearance
  @Environment(\.backgroundProminence) private var prominence

  var body: some View {
    let image = Image(systemName: look.systemName)
    if prominence != .increased, let color = look.nsColor {
      image.foregroundStyle(Color(nsColor: color))
    } else {
      image
    }
  }
}

/// Symbol above Color, the same in New Book and Book Info.
struct BookAppearancePickers: View {
  @Binding var look: BookAppearance

  var body: some View {
    Picker("Symbol", selection: $look.symbol) {
      ForEach(BookAppearance.symbols) { symbol in
        Label(symbol.name, systemImage: symbol.systemName).tag(symbol.id)
      }
      // A symbol from another version stays chosen until another is picked.
      if !BookAppearance.symbols.contains(where: { $0.id == look.symbol }) {
        Text("Other").tag(look.symbol)
      }
    }
    Picker("Color", selection: $look.color) {
      Text("Automatic").tag(String?.none)
      ForEach(BookAppearance.inks) { ink in
        Label {
          Text(ink.name)
        } icon: {
          Image(nsImage: BookAppearance.swatch("circle.fill", BookAppearance.color(of: ink)))
        }
        .tag(String?.some(ink.id))
      }
      if let color = look.color, look.ink == nil { Text("Other").tag(String?.some(color)) }
    }
  }
}

/// A book's name, place, symbol, color and note count. Nothing is kept until Done; Escape discards.
struct BookInfoSheet: View {
  let notes: NotesModel
  let path: String
  let close: () -> Void
  @State private var look = BookAppearance()
  @State private var count = 0
  @State private var saving = false

  var body: some View {
    let parts = path.split(separator: "/").map(String.init)
    VStack(alignment: .leading, spacing: Metric.gap) {
      Text("Book Info").font(.headline)
      Form {
        LabeledContent("Name") {
          Label { Text(parts.last ?? path) } icon: { BookIcon(look: look) }
        }
        LabeledContent("In") {
          Text(parts.count > 1 ? parts.dropLast().joined(separator: " › ") : "Library")
        }
        BookAppearancePickers(look: $look)
        LabeledContent("Notes") { Text("\(count)") }
      }
      if saving, let notice = notes.notice {
        Text(notice.title).font(.callout).foregroundStyle(.secondary)
      }
      HStack {
        Spacer()
        Button("Cancel", role: .cancel, action: close).keyboardShortcut(.cancelAction)
        Button("Done") {
          guard look != notes.details[path] else { return close() }
          saving = true
          Task {
            if await notes.setAppearance(look, book: path) { close() }
          }
        }
        .keyboardShortcut(.defaultAction)
      }
    }
    .padding(Metric.gap * 2)
    .frame(width: Metric.moveSheet.width)
    .onExitCommand(perform: close)
    .onAppear {
      look = notes.details[path]
      count = notes.noteCount(in: path)
    }
  }
}
