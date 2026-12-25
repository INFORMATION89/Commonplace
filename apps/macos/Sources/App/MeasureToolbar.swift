#if SELF_TEST
  import AppKit
  import WebKit

  /// The note toolbar, judged by the pixels of a real capture: the strip the toolbar covers and the page below it.
  @MainActor enum MeasureToolbar {
    private static var controller: WindowController { Measure.controller }

    /// One pixel row of a narrow strip: its mean gray level, and how much it varies across the strip.
    private struct Row { let mean: Double; let spread: Double }

    private static func rows(_ image: CGImage, x: Int, width: Int, height: Int) -> [Row] {
      guard width > 0, height > 0, let cropped = image.cropping(to: CGRect(x: x, y: 0, width: width, height: height)) else { return [] }
      var bytes = [UInt8](repeating: 0, count: cropped.width * cropped.height)
      bytes.withUnsafeMutableBytes { pointer in
        CGContext(data: pointer.baseAddress, width: cropped.width, height: cropped.height, bitsPerComponent: 8, bytesPerRow: cropped.width,
          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)?
          .draw(cropped, in: CGRect(x: 0, y: 0, width: cropped.width, height: cropped.height))
      }
      return (0..<cropped.height).map { y in
        let row = bytes[y * cropped.width..<(y + 1) * cropped.width].map(Double.init)
        let mean = row.reduce(0, +) / Double(row.count)
        return Row(mean: mean, spread: (row.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(row.count)).squareRoot())
      }
    }

    private static func average(_ rows: ArraySlice<Row>, _ value: (Row) -> Double) -> Double {
      rows.isEmpty ? 0 : rows.map(value).reduce(0, +) / Double(rows.count)
    }

    /// The capture's pixels per point and the editor column in them.
    private static func column(_ image: CGImage) -> (scale: CGFloat, left: CGFloat, right: CGFloat, bar: CGFloat) {
      let window = Measure.window, view = controller.editor.view
      let scale = CGFloat(image.width) / window.frame.width
      let box = view.convert(view.bounds, to: nil)
      // The part of the pane a sidebar or inspector does not cover; the toolbar's own height (a safe area can hold more).
      let free = view.safeAreaInsets
      return (scale, (box.minX + free.left) * scale, (box.maxX - free.right) * scale, (window.frame.height - window.contentLayoutRect.maxY) * scale)
    }

    /// Reads down the left margin of the note, where there is no text.
    private static func boundary(_ what: String) async {
      await Measure.pause(600)
      guard let image = Measure.grab() else { return Measure.skip("\(what): the window could not be photographed") }
      Measure.write(image, Measure.folder("").appending(path: what + ".png"))
      let c = column(image), bar = Int(c.bar)
      let found = rows(image, x: Int(c.left + 6 * c.scale), width: Int(44 * c.scale), height: bar + Int(60 * c.scale))
      guard found.count > bar + 8 else { return Measure.failures.append("\(what): no pixels to read") }
      // The bar's lower part, clear of its controls, and the page well below the boundary.
      let above = found[(bar - Int(10 * c.scale))..<(bar - 4)], below = found[(bar + Int(20 * c.scale))..<found.count]
      let near = found[(bar - Int(4 * c.scale))..<(bar + Int(4 * c.scale))]
      let barMean = average(above, \.mean), pageMean = average(below, \.mean)
      let line = near.map { min(abs($0.mean - barMean), abs($0.mean - pageMean)) }.max() ?? 0
      let barGrain = average(above, \.spread), pageGrain = average(below, \.spread)
      Measure.record(what, ["bar": barMean, "page": pageMean, "line": line, "barGrain": barGrain, "pageGrain": pageGrain],
        String(format: "bar %.1f, page %.1f, line %.1f, grain %.2f above %.2f below", barMean, pageMean, line, barGrain, pageGrain))
      Measure.check(line < 2.5, "\(what): no line between the toolbar and the page")
      Measure.check(abs(barMean - pageMean) < 1.5, "\(what): the toolbar area and the page are one color")
      Measure.check(barGrain >= pageGrain * 0.5, "\(what): the toolbar area has the page's grain")
    }

    /// Side bands: low on the page, under the last line, every part of the note's column has the same grain and color.
    private static func bands(_ image: CGImage) -> (flat: Int, off: Double) {
      let c = column(image)
      let top = image.height - Int(60 * c.scale), block = Int(20 * c.scale)
      guard let strip = image.cropping(to: CGRect(x: 0, y: top, width: image.width, height: Int(40 * c.scale))) else { return (0, 0) }
      var seen: [Row] = []
      var x = Int(c.left) + 2
      while x + block < Int(c.right) - 2 {
        let part = rows(strip, x: x, width: block, height: strip.height)
        // The middle row of the block, so a line of text crossing the strip does not count.
        seen.append(Row(mean: part.map(\.mean).sorted()[part.count / 2], spread: part.map(\.spread).sorted()[part.count / 2]))
        x += block
      }
      guard !seen.isEmpty else { return (0, 0) }
      let grain = seen.map(\.spread).max() ?? 0, middle = seen.map(\.mean).sorted()[seen.count / 2]
      return (grain > 0.8 ? seen.filter { $0.spread < grain * 0.4 }.count : 0, seen.map { abs($0.mean - middle) }.max() ?? 0)
    }

    private static func inspectorFrames(_ what: String, _ action: () -> Void) async {
      var worst = (flat: 0, off: 0.0), frames: [(label: String, image: CGImage)] = []
      action()
      let start = CACurrentMediaTime()
      while CACurrentMediaTime() - start < 0.5, frames.count < 30 {
        await Measure.pause(4)
        guard let image = Measure.grab() else { continue }
        let found = bands(image)
        worst = (max(worst.flat, found.flat), max(worst.off, found.off))
        frames.append(("\(Int((CACurrentMediaTime() - start) * 1000)) ms, flat \(found.flat)", image))
      }
      Measure.sheet(what, frames)
      Measure.record(what, ["flat": worst.flat, "off": worst.off, "frames": frames.count],
        String(format: "%d frames, at most %d flat blocks, color differs by %.1f", frames.count, worst.flat, worst.off))
      Measure.check(frames.count >= 4 && worst.flat == 0 && worst.off < 2.5, "\(what): no side bands in any frame")
    }

    /// Where each toolbar item is, left to right.
    private static func layout() -> [String] {
      guard let frame = Measure.window.contentView?.superview else { return [] }
      func viewers(_ view: NSView) -> [NSView] {
        if String(describing: type(of: view)).contains("ToolbarItemViewer") { return [view] }
        return view.subviews.flatMap(viewers)
      }
      let found = viewers(frame).filter { !$0.isHiddenOrHasHiddenAncestor }
        .map { view -> (CGRect, String) in
          let item = (view.value(forKey: "item") as? NSToolbarItem)?.itemIdentifier.rawValue ?? "?"
          return (view.convert(view.bounds, to: nil), item)
        }.sorted { $0.0.minX < $1.0.minX }
      return found.map { "\($0.1.replacingOccurrences(of: "NSToolbar", with: "")) \(Int($0.0.minX))-\(Int($0.0.maxX))" }
    }

    private static func scroll(_ points: Int) async {
      let web = controller.editor.web!
      _ = try? await web.evaluateJavaScript("""
        (() => { const box = [document.scrollingElement, document.querySelector('.cm-scroller'), document.querySelector('main')]
          .find(e => e && e.scrollHeight > e.clientHeight + 40); if (box) box.scrollTop = \(points); return box ? box.scrollTop : -1 })()
        """)
    }

    private static func style(_ property: String, _ value: Any) async {
      await controller.model.call("style", ["scope": "document", "property": property, "value": value])
      await Measure.pause(600)
    }

    private static func openLongNote() async {
      guard let long = Measure.notes.notes.first(where: { $0.meta.title == "Long walk" }) else { return Measure.failures.append("there is no long note") }
      await Measure.notes.openNote(long.meta.id)
      await Measure.pause(800)
    }

    private static func pages(_ check: (String) async -> Void) async {
      await openLongNote()
      await check("grained")
      let palettes = controller.model.catalogue.palettes
      if palettes.count > 3 {
        await style("palette", palettes[3].id)
        await style("treatment", "tinted")
        await check("colored")
        await style("palette", NSNull())
        await style("treatment", NSNull())
      }
    }

    static func line() async {
      await pages { page in
        await scroll(0)
        await boundary("\(page)-top")
        await scroll(300)
        await boundary("\(page)-scrolled")
        await scroll(0)
      }
    }

    static func inspector() async {
      await pages { page in
        controller.closeInspector()
        await Measure.pause(600)
        await inspectorFrames("\(page)-opening") { controller.show(.info) }
        await Measure.pause(400)
        await inspectorFrames("\(page)-closing") { controller.closeInspector() }
      }
    }

  /// The same buttons in the same order, each edge within the few points the system pads a button group differently.
  /// Spacers and the inspector's marker are not buttons.
  private static func sameButtons(_ a: [String], _ b: [String]) -> Bool {
    func buttons(_ rows: [String]) -> [(name: String, edges: [Int])] {
      rows.compactMap { row in
        let parts = row.split(separator: " "), name = String(parts.first ?? "")
        guard parts.count == 2, !name.contains("Space"), name != "inspectorDivider" else { return nil }
        return (name, parts[1].split(separator: "-").compactMap { Int($0) })
      }
    }
    let x = buttons(a), y = buttons(b)
    return !x.isEmpty && x.count == y.count && zip(x, y).allSatisfy { one, two in
      one.name == two.name && zip(one.edges, two.edges).allSatisfy { abs($0 - $1) <= 4 }
    }
  }

    /// Full screen is not entered: this runs what the window does when it is about to, then reads the toolbar's layout.
    static func fullScreenLayout() async {
      await openLongNote()
      for hidden in [false, true] {
        controller.sidebar?.isCollapsed = hidden
        for open in [false, true] {
          if open { controller.show(.info) } else { controller.closeInspector() }
          let name = "sidebar \(hidden ? "hidden" : "shown"), inspector \(open ? "open" : "closed")"
          await Measure.pause(900)
          let windowed = layout()
          await Measure.shoot("windowed-\(hidden ? "nosidebar" : "sidebar")-\(open ? "open" : "closed")")
          let note = Notification(name: NSWindow.willEnterFullScreenNotification, object: Measure.window)
          controller.windowWillEnterFullScreen(note)
          await Measure.pause(900)
          let full = layout()
          await Measure.shoot("fullscreen-settings-\(hidden ? "nosidebar" : "sidebar")-\(open ? "open" : "closed")")
          controller.windowDidFailToEnterFullScreen(Measure.window)
          print("  \(name)\n    windowed    \(windowed.joined(separator: " | "))\n    full screen \(full.joined(separator: " | "))")
          Measure.check(sameButtons(windowed, full), "\(name): the toolbar buttons are where they are windowed")
        }
      }
      controller.sidebar?.isCollapsed = false
    }
  }
#endif
