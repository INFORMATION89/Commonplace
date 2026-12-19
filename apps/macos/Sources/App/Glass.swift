import AppKit

/// A rounded container of the system's glass (`NSGlassEffectView`, macOS 26) around a native view, or the standard
/// material before. It is the one place the palette and the message capsule get their surface from.
@MainActor enum Glass {
  /// `fitsContent`: the container takes the size the content asks for (a message). Otherwise it is sized by its parent (a panel).
  static func shell(around content: NSView, corner: CGFloat, fitsContent: Bool, tint: CGFloat? = nil) -> NSView {
    content.translatesAutoresizingMaskIntoConstraints = false
    if #available(macOS 26, *) {
      let glass = NSGlassEffectView()
      glass.cornerRadius = corner
      glass.style = .regular
      if let tint { glass.tintColor = NSColor.windowBackgroundColor.withAlphaComponent(tint) }
      glass.contentView = content
      glass.translatesAutoresizingMaskIntoConstraints = !fitsContent
      if fitsContent {
        NSLayoutConstraint.activate([glass.widthAnchor.constraint(equalTo: content.widthAnchor), glass.heightAnchor.constraint(equalTo: content.heightAnchor)])
      } else {
        content.translatesAutoresizingMaskIntoConstraints = true
        content.autoresizingMask = [.width, .height]
      }
      return glass
    }
    let material = NSVisualEffectView()
    material.material = .popover
    material.state = .active
    material.blendingMode = .behindWindow
    material.wantsLayer = true
    material.layer?.cornerRadius = corner
    material.layer?.cornerCurve = .continuous
    material.layer?.masksToBounds = true
    material.translatesAutoresizingMaskIntoConstraints = !fitsContent
    material.addSubview(content)
    if fitsContent {
      NSLayoutConstraint.activate([
        content.leadingAnchor.constraint(equalTo: material.leadingAnchor), content.trailingAnchor.constraint(equalTo: material.trailingAnchor),
        content.topAnchor.constraint(equalTo: material.topAnchor), content.bottomAnchor.constraint(equalTo: material.bottomAnchor),
      ])
    } else {
      content.translatesAutoresizingMaskIntoConstraints = true
      content.autoresizingMask = [.width, .height]
      content.frame = material.bounds
    }
    return material
  }
}
