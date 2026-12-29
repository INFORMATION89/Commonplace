import SwiftUI

/// A small panel beside the text. It never takes the keyboard, so the
/// selection and typing stay in the note.
final class FloatingPanel: NSPanel {
  private let host: FirstClickHost

  /// The window is the glass plus a clear margin, so the glass edge is whole.
  private let margin = Metric.panelMargin

  init<Content: View>(_ content: Content, shape: some Shape = RoundedRectangle(cornerRadius: Surface.popover.corner, style: .continuous)) {
    host = FirstClickHost(rootView: AnyView(content.modifier(PanelSurface(shape: AnyShape(shape)))))
    super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    isOpaque = false
    backgroundColor = .clear
    // Glass draws its own edge and depth; older systems get the window shadow.
    if #available(macOS 26, *) { hasShadow = false } else { hasShadow = true }
    hidesOnDeactivate = true
    isReleasedWhenClosed = false
    animationBehavior = .none
    contentView = host
  }
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  /// Place beside `rect` (screen coordinates) inside `bounds`, or hide when
  /// it would have to cover the text it belongs to.
  /// `glass` is the visible glass's size when the caller knows it (a list whose height follows its matches); otherwise the
  /// content's own fitting size, which can lag a change made in the same turn.
  func show(beside rect: NSRect, within bounds: NSRect, above: Bool, leading: Bool, over window: NSWindow, glass: NSSize? = nil, eases: Bool = true) {
    host.layoutSubtreeIfNeeded()
    // Placed by the visible glass, not by the window around it.
    let fitting = host.fittingSize
    let size = glass ?? NSSize(width: fitting.width - 2 * margin, height: fitting.height - 2 * margin)
    let full = NSSize(width: size.width + 2 * margin, height: size.height + 2 * margin)
    let spots = [rect.maxY + Metric.gap, rect.minY - Metric.gap - size.height]
    let fits = (above ? spots : spots.reversed()).first { $0 >= bounds.minY && $0 + size.height <= bounds.maxY }
    // A selection taller than the room left has nowhere clear: the panel sits at the top of the visible text.
    let inside = rect.height > size.height ? bounds.maxY - size.height - Metric.gap : nil
    guard let y = fits ?? inside, rect.intersects(bounds) else { return hide() }
    let wanted = leading ? rect.minX : rect.midX - size.width / 2
    let x = max(bounds.minX + Metric.gap, min(wanted, bounds.maxX - Metric.gap - size.width))
    let frame = NSRect(origin: NSPoint(x: x.rounded() - margin, y: y.rounded() - margin), size: full)
    if easesResize, eases, isVisible, !Motion.still, frame != self.frame {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = Timing.panelResize
        context.timingFunction = CAMediaTimingFunction(name: .easeOut)
        animator().setFrame(frame, display: true)
      }
    } else {
      setFrame(frame, display: true)
    }
    hiding += 1
    fading = false
    // Shown again while fading out: back to full, not hidden and shown anew.
    if isVisible { alphaValue = 1; return }
    window.addChildWindow(self, ordered: .above)
    guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
    alphaValue = 0
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Timing.fade
      animator().alphaValue = 1
    }
  }
  /// A panel already on screen eases to its new frame (never with Reduce Motion), so a list that grows or shrinks with its matches does not jump.
  var easesResize = false
  /// Fades out when `fadesOut` (never with Reduce Motion); a new `show` or `hide` in the meantime takes over.
  var fadesOut = false
  private var hiding = 0
  private var fading = false
  /// On screen and not on its way out.
  var isShown: Bool { isVisible && !fading }
  func hide() {
    guard isVisible else { return }
    hiding += 1
    let mine = hiding
    guard fadesOut, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return finishHide(mine) }
    fading = true
    NSAnimationContext.runAnimationGroup({ context in
      context.duration = Timing.toolbarFade
      animator().alphaValue = 0
    }, completionHandler: { [weak self] in MainActor.assumeIsolated { self?.finishHide(mine) } })
  }
  /// Takes the panel away unless it was shown again since this hide began.
  private func finishHide(_ mine: Int) {
    guard hiding == mine else { return }
    fading = false
    parent?.removeChildWindow(self)
    orderOut(nil)
    alphaValue = 1
  }
}

private final class FirstClickHost: NSHostingView<AnyView> {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// A named surface: the system's glass from macOS 26, a material with an edge before.
struct SurfaceStyle: ViewModifier {
  let surface: Surface
  private var shape: AnyShape {
    surface == .glassBar ? AnyShape(.capsule) : AnyShape(RoundedRectangle(cornerRadius: surface.corner, style: .continuous))
  }
  func body(content: Content) -> some View {
    if #available(macOS 26, *) {
      content.glassEffect(.regular, in: shape)
    } else {
      content.background(.thickMaterial, in: shape).overlay(shape.stroke(.separator))
    }
  }
}
extension View { func surface(_ surface: Surface) -> some View { modifier(SurfaceStyle(surface: surface)) } }

private struct PanelSurface: ViewModifier {
  let shape: AnyShape
  func body(content: Content) -> some View {
    // This panel never becomes key, but its buttons always work.
    if #available(macOS 26, *) {
      // The system's own glass, with its own edge. It lets the note show through.
      GlassEffectContainer { content.padding(Metric.panelPadding).glassEffect(.regular, in: shape).padding(Metric.panelMargin) }
        .environment(\.controlActiveState, .key)
    } else {
      // Thick enough to read over a heading or a selection behind it.
      content.padding(Metric.panelPadding).background(.thickMaterial, in: shape).overlay(shape.stroke(.separator)).padding(Metric.panelMargin)
        .environment(\.controlActiveState, .key)
    }
  }
}

/// The bar style that matches the system: plain buttons on glass, the older
/// accessory bar before macOS 26.
private struct BarButtons: ViewModifier {
  func body(content: Content) -> some View {
    if #available(macOS 26, *) { content.buttonStyle(.borderless) } else { content.buttonStyle(.accessoryBar) }
  }
}

/// One shared command as a button with its state and symbol.
struct CommandButton: View {
  let model: EditorModel
  let id: String
  var body: some View {
    let state = model.state(id), name = model.command(id)?.name ?? id
    Toggle(isOn: Binding(get: { state.isOn }, set: { _ in model.run(id) })) {
      Group {
        if let symbol = Symbol.names[id] { Image(systemName: symbol).foregroundStyle(state.enabled ? .primary : .tertiary).frame(minWidth: Metric.barControl) } else { Text(name) }
      }
      // Only part of the selection has it: a dash, so "mixed" never looks like "on".
      .overlay(alignment: .bottom) {
        if state.isMixed { Capsule().frame(width: Metric.swatch / 2, height: Metric.rowGap).offset(y: Metric.rowGap * 2) }
      }
    }
    .toggleStyle(.button)
    .modifier(BarButtons())
    .disabled(!state.enabled)
    // No tooltip here: the floating bar shows no hint under the pointer ("Bold ⌘B"); the menus and the command list teach shortcuts.
    .accessibilityLabel(name)
    .accessibilityValue(state.isMixed ? "Mixed" : state.isOn ? "On" : "Off")
  }
}

/// Appears after a selection is complete, with the most common changes.
struct SelectionTools: View {
  let model: EditorModel
  private let styles = ["paragraph", "heading1", "heading2", "heading3", "heading4", "heading5", "heading6"]
  private let lists = ["bullet", "number", "task", "quote"]

  var body: some View {
    HStack(spacing: Metric.rowGap) {
      // Inside a link its own actions lead, wherever the link sits.
      if model.state("link").isOn && !model.inTable {
        LinkButtons(model: model)
        Divider().frame(height: Metric.swatch)
      }
      if !model.inTable {
        Menu {
          ForEach(styles + lists, id: \.self) { id in
            if id == lists.first { Divider() }
            Toggle(model.command(id)?.name ?? id, isOn: Binding(get: { model.state(id).isOn }, set: { _ in model.run(id) }))
              .disabled(!model.state(id).enabled)
          }
        } label: {
          Text((styles + lists).first { model.state($0).isOn }.flatMap { model.command($0)?.name } ?? "Styles")
        }
        .menuStyle(.button).modifier(BarButtons()).fixedSize()
        Divider().frame(height: Metric.swatch)
      }
      ForEach(["bold", "italic", "strikethrough", "code"], id: \.self) { CommandButton(model: model, id: $0) }
      if !model.inTable { CommandButton(model: model, id: "link") }
    }
    .modifier(BarSize())
    // Room for the first and last control inside the capsule's round ends.
    .padding(.horizontal, Metric.gap)
    .fixedSize()
  }
}

private struct LinkButtons: View {
  let model: EditorModel
  var body: some View {
    ForEach([("Open Link", "arrow.up.forward.square", "open"), ("Copy Link", "doc.on.doc", "copy")], id: \.2) { name, symbol, action in
      Button { model.send("linkAction", ["action": action]) } label: { Image(systemName: symbol).frame(minWidth: Metric.barControl) }
        .modifier(BarButtons())
        .accessibilityLabel(name)
    }
  }
}

/// The size of the window toolbar's own controls, where the system has one.
private struct BarSize: ViewModifier {
  func body(content: Content) -> some View {
    if #available(macOS 26, *) { content.controlSize(.extraLarge).font(.title3).frame(height: Metric.barControl) } else { content }
  }
}

/// Typed slash search. The note keeps the caret; this only shows matches.
@Observable @MainActor final class SlashModel {
  var items: [CommandInfo] = []
  /// Notes to mention, shown instead of commands; nil for the "/" list.
  var notes: [MentionRow]?
  /// What has been typed to narrow them, when it is not in the note.
  var query: String?
  var count: Int { notes.map { max($0.count, 1) + (query == nil ? 0 : 1) } ?? items.count }
  var rowHeight: CGFloat { notes == nil ? Metric.slash.row : Metric.mentionRow }
  var index = 0
  /// Fewer than usual when neither side of the caret has room for them all.
  var rows = Metric.slash.rows
}
struct SlashList: View {
  let model: EditorModel
  let slash: SlashModel
  @State private var pointer = NSEvent.mouseLocation
  @Environment(\.colorSchemeContrast) private var contrast

  /// The visible glass for `rows` rows: the rows and the inset around them, with room for a scroll bar that takes a column.
  @MainActor static func glassSize(rows: Int, row: CGFloat = Metric.slash.row) -> NSSize {
    let legacy = NSScroller.preferredScrollerStyle == .legacy
    let bar = legacy ? NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy) : 0
    return NSSize(width: Metric.slash.width + bar + 2 * Metric.slash.inset, height: CGFloat(rows) * row + 2 * Metric.slash.inset)
  }

  var body: some View {
    // Room for the scroll bar only when the list scrolls: inside the rows when
    // it floats over them, beside them when it takes its own column.
    let style = NSScroller.preferredScrollerStyle, scrolls = slash.count > slash.rows
    let bar = scrolls ? NSScroller.scrollerWidth(for: .regular, scrollerStyle: style) : 0
    ScrollViewReader { scroll in
      ScrollView {
        VStack(spacing: 0) {
          if let notes = slash.notes {
            mentions(notes, bar: style == .overlay ? bar : 0)
          } else {
            ForEach(Array(slash.items.enumerated()), id: \.element.id) { index, command in
              Button { model.send("slashChoose", ["index": index]) } label: {
                HStack {
                  Image(systemName: Symbol.names[command.id] ?? "circle").frame(width: Metric.swatch)
                  Text(command.name).lineLimit(1).truncationMode(.tail).padding(.leading, Metric.rowGap * 2)
                  Spacer(minLength: Metric.gap)
                  Text(model.shortcut(command.id)).foregroundStyle(index == slash.index && contrast == .increased ? AnyShapeStyle(Color(nsColor: .alternateSelectedControlTextColor)) : AnyShapeStyle(.secondary)).fixedSize()
                }
                .padding(.horizontal, Metric.gap + Metric.rowGap)
                // Inside the row, so the highlight runs the full width under a floating bar.
                .padding(.trailing, style == .overlay ? bar : 0)
                .frame(height: Metric.slash.row)
                // A neutral system fill; with Increase Contrast the system's own strong selection, which cannot be missed.
                .foregroundStyle(index == slash.index && contrast == .increased ? AnyShapeStyle(Color(nsColor: .alternateSelectedControlTextColor)) : AnyShapeStyle(.primary))
                .background(index == slash.index ? Color(nsColor: contrast == .increased ? .selectedContentBackgroundColor : .unemphasizedSelectedContentBackgroundColor) : .clear,
                  in: .rect(cornerRadius: Metric.slash.corner - Metric.slash.inset))
                .contentShape(.rect)
              }
              .buttonStyle(.plain)
              // The highlight follows the pointer as well as the arrow keys. Rows sliding under a still pointer do not count.
              .onContinuousHover { phase in
                guard case .active = phase, NSEvent.mouseLocation != pointer else { return }
                pointer = NSEvent.mouseLocation
                if index != slash.index { model.send("slashHover", ["index": index]) }
              }
              .accessibilityAddTraits(index == slash.index ? .isSelected : [])
              .id(index)
            }
          }
        }
      }
      .frame(width: Metric.slash.width + (style == .legacy ? bar : 0), height: CGFloat(min(slash.count, slash.rows)) * slash.rowHeight)
      // The panel already pads by `panelPadding`.
      .padding(Metric.slash.inset - Metric.panelPadding)
      .onChange(of: slash.index) { _, index in scroll.scrollTo(index) }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(slash.notes == nil ? "Insert" : "Notes to mention")
  }

  /// The notes a mention can name: title, then section and notebook, so two with one name can be told apart.
  @ViewBuilder private func mentions(_ notes: [MentionRow], bar: CGFloat) -> some View {
    if let query = slash.query {
      line(Text(query.isEmpty ? "Type to find a note" : query), symbol: "magnifyingglass", bar: bar).id(-1)
    }
    if notes.isEmpty { line(Text("No matching notes"), symbol: nil, bar: bar).id(0) }
    ForEach(Array(notes.enumerated()), id: \.element.id) { index, note in
      let selected = index == slash.index, strong = selected && contrast == .increased
      let ink = strong ? AnyShapeStyle(Color(nsColor: .alternateSelectedControlTextColor)) : AnyShapeStyle(.primary)
      Button { model.send("slashChoose", ["index": index]) } label: {
        HStack {
          Image(systemName: Symbol.note).frame(width: Metric.swatch)
          VStack(alignment: .leading, spacing: 0) {
            Text(note.title).lineLimit(1).truncationMode(.tail)
            Text(note.place).font(.caption).foregroundStyle(strong ? ink : AnyShapeStyle(.secondary)).lineLimit(1).truncationMode(.head)
          }
          .padding(.leading, Metric.rowGap * 2)
          Spacer(minLength: 0)
        }
        .padding(.horizontal, Metric.gap + Metric.rowGap)
        .padding(.trailing, bar)
        .frame(height: Metric.mentionRow)
        .foregroundStyle(ink)
        .background(selected ? Color(nsColor: contrast == .increased ? .selectedContentBackgroundColor : .unemphasizedSelectedContentBackgroundColor) : .clear,
          in: .rect(cornerRadius: Metric.slash.corner - Metric.slash.inset))
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .onContinuousHover { phase in
        guard case .active = phase, NSEvent.mouseLocation != pointer else { return }
        pointer = NSEvent.mouseLocation
        if index != slash.index { model.send("slashHover", ["index": index]) }
      }
      .accessibilityAddTraits(selected ? .isSelected : [])
      .id(index)
    }
  }
  private func line(_ words: Text, symbol: String?, bar: CGFloat) -> some View {
    HStack {
      Image(systemName: symbol ?? "circle").opacity(symbol == nil ? 0 : 1).frame(width: Metric.swatch)
      words.lineLimit(1).truncationMode(.head).foregroundStyle(.secondary).padding(.leading, Metric.rowGap * 2)
      Spacer(minLength: 0)
    }
    .padding(.horizontal, Metric.gap + Metric.rowGap)
    .padding(.trailing, bar)
    .frame(height: Metric.mentionRow)
  }
}

/// A borderless panel of the shared glass that takes the keyboard: the command palette and New Task.
class GlassPanel: NSPanel {
  /// The glass surface, so its appearance and tint can follow the app's own Light/Dark choice.
  private let shell: NSView

  init(content: NSView, size: NSSize, corner: CGFloat) {
    shell = Glass.shell(around: content, corner: corner, fitsContent: false, tint: Metric.paletteTint)
    super.init(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: true)
    isOpaque = false
    backgroundColor = .clear
    if #available(macOS 26, *) { hasShadow = false } else { hasShadow = true }
    isReleasedWhenClosed = false
    isMovable = false
    animationBehavior = .none
    // The glass sits inside a transparent margin: its rounded shadow needs room to draw, or the window's
    // rectangular bounds cut it into a square edge around the corners.
    let container = NSView()
    shell.translatesAutoresizingMaskIntoConstraints = false
    container.addSubview(shell)
    NSLayoutConstraint.activate([
      shell.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: Metric.glassShadow),
      shell.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -Metric.glassShadow),
      shell.topAnchor.constraint(equalTo: container.topAnchor, constant: Metric.glassShadow),
      shell.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -Metric.glassShadow),
    ])
    container.wantsLayer = true
    contentView = container
  }

  /// Fading out: still on screen, but done with.
  private(set) var closing = false

  /// The finished panel, already at its final frame, fades in and springs up to size as one layer, so nothing inside
  /// is laid out again. The keyboard is the panel's from the start. With Reduce Motion it is simply there.
  func comeIn() {
    closing = false
    ignoresMouseEvents = false
    contentView?.layer?.removeAllAnimations()
    guard !Motion.still else { return alphaValue = 1 }
    let spring = CASpringAnimation(perceptualDuration: Timing.paletteIn, bounce: Timing.paletteBounce)
    spring.keyPath = "transform"
    spring.fromValue = scaled(Timing.paletteScale)
    spring.toValue = CATransform3DIdentity
    spring.duration = spring.settlingDuration
    contentView?.layer?.add(spring, forKey: "comeIn")
    alphaValue = 0
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Timing.paletteIn
      animator().alphaValue = 1
    }
  }

  /// It shrinks a little and fades, then is ordered out. The caller has already handed the keyboard back.
  func leave(then done: @escaping @MainActor @Sendable () -> Void = {}) {
    guard !Motion.still else {
      orderOut(nil)
      return done()
    }
    closing = true
    ignoresMouseEvents = true
    let shrink = CABasicAnimation(keyPath: "transform")
    shrink.toValue = scaled(Timing.paletteLeaveScale)
    shrink.duration = Timing.paletteOut
    shrink.fillMode = .forwards
    shrink.isRemovedOnCompletion = false
    contentView?.layer?.add(shrink, forKey: "leave")
    NSAnimationContext.runAnimationGroup({ context in
      context.duration = Timing.paletteOut
      animator().alphaValue = 0
    }, completionHandler: { [weak self] in
      MainActor.assumeIsolated {
        // Opened again while it was fading: it stays.
        guard let self, self.closing else { return }
        self.closing = false
        self.ignoresMouseEvents = false
        self.orderOut(nil)
        self.contentView?.layer?.removeAllAnimations()
        done()
      }
    })
  }

  /// A new frame for a panel on screen, briefly eased. Nothing waits for it: typing goes on meanwhile.
  func resize(to frame: NSRect) {
    guard isVisible, !Motion.still, frame != self.frame else { return setFrame(frame, display: true) }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Timing.panelResize
      context.timingFunction = CAMediaTimingFunction(name: .easeOut)
      animator().setFrame(frame, display: true)
    }
  }

  /// A scale about the panel's centre, whatever point its layer is anchored at.
  private func scaled(_ scale: CGFloat) -> CATransform3D {
    let anchor = contentView?.layer?.anchorPoint ?? .zero
    let x = (0.5 - anchor.x) * frame.width, y = (0.5 - anchor.y) * frame.height
    return CATransform3DTranslate(CATransform3DScale(CATransform3DMakeTranslation(x, y, 0), scale, scale, 1), -x, -y, 0)
  }

  override var canBecomeKey: Bool { true }

  /// The panel follows the app's own Light/Dark/System choice, not the system's alone.
  func dress(like window: NSWindow) {
    let look = window.effectiveAppearance
    appearance = look
    if #available(macOS 26, *), let glass = shell as? NSGlassEffectView {
      glass.appearance = look
      // `windowBackgroundColor` is dynamic, and left alone resolves against the system's appearance.
      var tint = NSColor.windowBackgroundColor.withAlphaComponent(Metric.paletteTint)
      look.performAsCurrentDrawingAppearance {
        tint = NSColor.windowBackgroundColor.withAlphaComponent(Metric.paletteTint).usingColorSpace(.sRGB) ?? tint
      }
      glass.tintColor = tint
    }
  }

  /// Where the glass sits for a panel of this size over `window`, its top a little below the window's.
  func place(glass size: NSSize, over window: NSWindow, top: CGFloat? = nil) -> NSRect {
    let margin = Metric.glassShadow
    let top = top ?? Self.top(over: window, field: size.height)
    return NSRect(
      x: window.frame.midX - size.width / 2 - margin, y: top - size.height - margin,
      width: size.width + 2 * margin, height: size.height + 2 * margin)
  }

  static func top(over window: NSWindow, field: CGFloat) -> CGFloat {
    max(window.frame.minY + field, window.frame.maxY - Metric.panelDrop * window.frame.height)
  }
}
