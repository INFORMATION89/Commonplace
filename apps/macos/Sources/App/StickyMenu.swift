import AppKit

/// The sticky commands for one note, the same in its row menu and in Note Options. A note with no id of its own yet
/// cannot be marked; the command is shown greyed with what to do (saving gives it an id).
@MainActor enum StickyMenu {
  static func items(_ id: String, stable: Bool, _ notes: NotesModel) -> [NSMenuItem] {
    guard stable else {
      let item = ActionItem("Make Sticky — Edit the Note First") {}
      item.available = { false }
      item.isEnabled = false
      return [item]
    }
    guard let sticky = notes.details.stickies[id] else {
      return [ActionItem("Make Sticky") { Task { await notes.setSticky(id, true) } }]
    }
    let color = NSMenuItem(title: "Sticky Color", action: nil, keyEquivalent: "")
    color.submenu = NSMenu(title: "Sticky Color")
    let inherit = ActionItem("Use Inherited") { Task { await notes.setTint(nil, of: id) } }
    inherit.checked = { notes.details.stickies[id]?.tint == nil }
    inherit.state = sticky.tint == nil ? .on : .off
    color.submenu?.addItem(inherit)
    color.submenu?.addItem(.separator())
    for paper in Sticky.papers {
      let item = ActionItem(paper.name) { Task { await notes.setTint(paper.id, of: id) } }
      item.checked = { notes.details.stickies[id].map { $0.tint != nil && $0.paper == paper } ?? false }
      item.state = sticky.tint != nil && paper == sticky.paper ? .on : .off
      item.image = swatch(paper)
      color.submenu?.addItem(item)
    }
    return [ActionItem("Convert to Note") { Task { await notes.setSticky(id, false) } }, color]
  }

  static func swatch(_ paper: Sticky.Paper) -> NSImage {
    NSImage(size: NSSize(width: Metric.swatch, height: Metric.swatch), flipped: false) { rect in
      paper.nsColor.setFill()
      let shape = NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5))
      shape.fill()
      NSColor.secondaryLabelColor.setStroke()
      shape.stroke()
      return true
    }
  }
}
