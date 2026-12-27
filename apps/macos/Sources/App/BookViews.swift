import SwiftUI

extension Sticky.Paper {
  var nsColor: NSColor {
    NSColor(
      srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255,
      blue: CGFloat(hex & 0xff) / 255, alpha: 1)
  }
}

extension NSColor {
  convenience init(_ color: BookColor) {
    self.init(srgbRed: CGFloat(color.red), green: CGFloat(color.green), blue: CGFloat(color.blue), alpha: 1)
  }

  /// This color as it is in `appearance`.
  func palette(in appearance: NSAppearance) -> BookColor {
    var resolved = BookColor(white: 0)
    appearance.performAsCurrentDrawingAppearance {
      if let c = self.usingColorSpace(.sRGB) {
        resolved = BookColor(red: Double(c.redComponent), green: Double(c.greenComponent), blue: Double(c.blueComponent))
      }
    }
    return resolved
  }
}

extension BookAppearance {
  /// The card of a book with a pair: a flat one-color rectangle (no spine, band, outline or shadow), lighter in dark mode where
  /// the cover would fade into the sidebar. A motif other than the plain book is cut out of it. `dark` fixes the look for a
  /// view that knows its scheme; without it the card follows the appearance it is drawn in. Nil without a pair.
  func cardImage(height: CGFloat, dark: Bool? = nil) -> NSImage? {
    guard let pair else { return nil }
    let size = NSSize(width: (height * Metric.bookCard.ratio).rounded(), height: height)
    let motif = systemName == BookAppearance.symbols[0].systemName ? nil
      : NSImage(systemSymbolName: systemName, accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: height * Metric.bookCard.motif, weight: .bold))
    return NSImage(size: size, flipped: false) { rect in
      let isDark = dark ?? (NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)
      NSColor(BookPalette.card(pair, dark: isDark)).setFill()
      NSBezierPath(roundedRect: rect, xRadius: Metric.bookCard.corner, yRadius: Metric.bookCard.corner).fill()
      if let motif {
        let scale = min(rect.width * 0.7 / motif.size.width, rect.height * 0.7 / motif.size.height, 1)
        let drawn = NSSize(width: motif.size.width * scale, height: motif.size.height * scale)
        motif.draw(in: NSRect(x: rect.midX - drawn.width / 2, y: rect.midY - drawn.height / 2, width: drawn.width, height: drawn.height),
          from: .zero, operation: .destinationOut, fraction: 1)
      }
      return true
    }
  }

  /// The name's color in a list tinted for this book, and a title's in All Notes: nil without a pair. It follows the
  /// appearance, and reads on `surface` (the list's own paper) and on a selected row that is not focused.
  @MainActor func titleColor(paper: NSColor?) -> NSColor? {
    guard let pair else { return nil }
    return NSColor(name: nil) { appearance in
      let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
      let base = (paper ?? .windowBackgroundColor).palette(in: appearance)
      let selected = dark ? BookPalette.unfocusedSelection.dark : BookPalette.unfocusedSelection.light
      return NSColor(BookPalette.title(pair, on: [base, selected]))
    }
  }

  /// The tint of an open book's list: a pale wash over the whole list, nil without a pair. One color per pair, so the same
  /// pair is always the same object: the list compares its paper to see whether anything changed.
  @MainActor var listTint: NSColor? {
    guard let pair else { return nil }
    if let known = Self.tints[pair.id] { return known }
    let tint = NSColor(name: nil) { appearance in
      NSColor(BookPalette.tint(pair, dark: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua))
    }
    Self.tints[pair.id] = tint
    return tint
  }

  @MainActor private static var tints: [String: NSColor] = [:]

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

  /// The book as drawn in lists and trees, so a chosen motif still reads as a book (binders are folders): the plain
  /// book glyph, or a closed book with the motif cut out of its cover. A template image: the view tints it.
  func image(pointSize: CGFloat = NSFont.systemFontSize) -> NSImage {
    func glyph(_ name: String, _ weight: NSFont.Weight) -> NSImage? {
      NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: pointSize, weight: weight))
    }
    if let card = cardImage(height: pointSize) { return card }
    let plain = BookAppearance.symbols[0].systemName
    guard systemName != plain, let cover = glyph("book.closed.fill", .regular), let motif = glyph(systemName, .bold)
    else { return glyph(plain, .regular) ?? NSImage() }
    let image = NSImage(size: cover.size, flipped: false) { rect in
      cover.draw(in: rect)
      // The cover's face: right of the spine and above the pages.
      let face = NSRect(
        x: rect.width * 0.22, y: rect.height * 0.32, width: rect.width * 0.64, height: rect.height * 0.52)
      let scale = min(face.width / motif.size.width, face.height / motif.size.height)
      let size = NSSize(width: motif.size.width * scale, height: motif.size.height * scale)
      motif.draw(
        in: NSRect(x: face.midX - size.width / 2, y: face.midY - size.height / 2, width: size.width, height: size.height),
        from: .zero, operation: .destinationOut, fraction: 1)
      return true
    }
    image.isTemplate = true
    return image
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

/// A book's card, or its symbol in an ink picked earlier. An ink takes the row's text color on a selected row; a card keeps its own.
struct BookIcon: View {
  let look: BookAppearance
  /// The card's height; the text's size without one.
  var height: CGFloat?
  @Environment(\.backgroundProminence) private var prominence
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    if let card = look.cardImage(height: height ?? NSFont.systemFontSize, dark: scheme == .dark) {
      Image(nsImage: card)
    } else {
      symbol
    }
  }

  @ViewBuilder private var symbol: some View {
    let image = Image(nsImage: look.image()).renderingMode(.template)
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
      ForEach(BookAppearance.pairs) { pair in
        Label {
          Text(pair.name)
        } icon: {
          Image(nsImage: BookAppearance(color: pair.id).cardImage(height: Metric.bookCard.picker) ?? NSImage())
        }
        .tag(String?.some(pair.id))
      }
      // A color picked before pairs stays chosen and drawn as it was, shown as the current choice until another is picked.
      if let ink = look.ink {
        Label {
          Text(ink.name)
        } icon: {
          Image(nsImage: BookAppearance.swatch("circle.fill", BookAppearance.color(of: ink)))
        }
        .tag(String?.some(ink.id))
      } else if let color = look.color, look.pair == nil { Text("Other").tag(String?.some(color)) }
    }
  }
}

/// A book's name, place, symbol, color and note count. Nothing is kept until Done; Escape discards.
struct BookInfoSheet: View {
  let notes: NotesModel
  let path: String
  let close: () -> Void
  @State private var look = BookAppearance()
  /// What the sheet opened with: Done writes only what differs from it.
  @State private var loaded = BookAppearance()
  @State private var count = 0
  @State private var saving = false

  var body: some View {
    let parts = path.split(separator: "/").map(String.init)
    VStack(alignment: .leading, spacing: Metric.gap) {
      Text("Notebook Info").font(.headline)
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
          guard look != loaded else { return close() }
          saving = true
          Task {
            if await notes.setAppearance(look, was: loaded, book: path) { close() }
          }
        }
        .keyboardShortcut(.defaultAction)
      }
    }
    .padding(Metric.gap * 2)
    .frame(width: Metric.moveSheet.width)
    .onExitCommand(perform: close)
    .onAppear {
      loaded = notes.details[path]
      look = loaded
      count = notes.noteCount(in: path)
    }
  }
}

extension BookAppearance {
  /// A binder's stored color name as a color; nil is Automatic or a name this version does not know.
  static func binderColor(_ name: String?) -> NSColor? { inks.first { $0.id == name }.map(color(of:)) }
}

/// A folder symbol in the binder's color. On a selected row it takes the row's text color.
struct BinderIcon: View {
  let color: String?
  @Environment(\.backgroundProminence) private var prominence

  var body: some View {
    let image = Image(systemName: "folder")
    if prominence != .increased, let color = BookAppearance.binderColor(color) {
      image.foregroundStyle(Color(nsColor: color))
    } else {
      image
    }
  }
}

/// A binder's name, place, color and contents. Nothing is kept until Done; Escape discards. The color is the binder's
/// own: it never changes the writing palette or any note.
struct BinderInfoSheet: View {
  let notes: NotesModel
  let path: String
  let close: () -> Void
  @State private var color: String?
  @State private var saving = false

  var body: some View {
    let parts = path.split(separator: "/").map(String.init)
    let below = notes.roles.folders.filter { $0.hasPrefix(path + "/") }
    VStack(alignment: .leading, spacing: Metric.gap) {
      Text("Section Info").font(.headline)
      Form {
        LabeledContent("Name") { Label { Text(parts.last ?? path) } icon: { BinderIcon(color: color) } }
        LabeledContent("In") { Text(parts.count > 1 ? parts.dropLast().joined(separator: " › ") : "Library") }
        Picker("Color", selection: $color) {
          Text("Automatic").tag(String?.none)
          ForEach(BookAppearance.inks) { ink in
            Label {
              Text(ink.name)
            } icon: {
              Image(nsImage: BookAppearance.swatch("circle.fill", BookAppearance.color(of: ink)))
            }
            .tag(String?.some(ink.id))
          }
        }
        LabeledContent("Notebooks") { Text("\(below.filter { notes.roles.isBook($0) }.count)") }
        LabeledContent("Notes") { Text("\(notes.noteCount(in: path))") }
      }
      if saving, let notice = notes.notice {
        Text(notice.title).font(.callout).foregroundStyle(.secondary)
      }
      HStack {
        Spacer()
        Button("Cancel", role: .cancel, action: close).keyboardShortcut(.cancelAction)
        Button("Done") {
          guard color != notes.details.binderColors[path] else { return close() }
          saving = true
          Task { if await notes.setBinderColor(color, binder: path) { close() } }
        }
        .keyboardShortcut(.defaultAction)
      }
    }
    .padding(Metric.gap * 2)
    .frame(width: Metric.moveSheet.width)
    .onExitCommand(perform: close)
    .onAppear { color = notes.details.binderColors[path] }
  }
}
