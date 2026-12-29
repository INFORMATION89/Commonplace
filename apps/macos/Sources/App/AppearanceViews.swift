import SwiftUI

struct AppearancePane: View {
  let model: EditorModel
  @State private var scope = Scope.document
  @State private var helping = false
  /// Section and paragraph looks stay stored, but are not edited here (D-109).
  private let scopes: [Scope] = [.application, .notebook, .document]
  var body: some View {
    AppearanceControls(model: model, scope: scope) {
      HStack {
        Picker("Change", selection: $scope) {
          ForEach(scopes) { Text($0.label).tag($0) }
        }
        .help(explanation)
        HelpLink { helping.toggle() }
          .controlSize(.small)
          .accessibilityLabel("About these settings")
          .popover(isPresented: $helping) {
            Text([explanation,
              scope == .application ? nil : "Values not set here follow the wider scope. The arrow beside one resets just that value.",
              "Other scopes keep their own appearance, and the note’s words are untouched.",
              "Text colors are adjusted where needed so they stay readable in light and dark."].compactMap { $0 }.joined(separator: "\n\n"))
              .font(.callout).frame(width: Metric.popover.width, alignment: .leading).fixedSize(horizontal: false, vertical: true).padding()
          }
      }
    }
  }
  private var explanation: String {
    switch scope {
    case .application: "The starting point for every note."
    case .notebook: "Every note in this library. Wins over All Notes."
    case .document: "Only “\(model.note.title)”."
    case .section: "The heading at the caret and everything under it."
    case .paragraph: "The paragraph at the caret."
    }
  }
}

/// The full set of appearance controls for one scope. Used by the inspector
/// and by Settings, so both always offer the same choices.
struct AppearanceControls<Header: View>: View {
  let model: EditorModel
  let scope: Scope
  /// Rows in the inspector; the grid in Settings (D-109 addendum).
  var styleLayout = StyleLayout.rows
  @ViewBuilder let header: Header
  @State private var saving = false
  @State private var presetName = ""

  private var look: Appearance { model.appearance(for: scope) }
  /// Sections and paragraphs change type only.
  private var whole: Bool { [.application, .notebook, .document].contains(scope) }

  var body: some View {
    Form {
      Section { header }
      Section("Style") {
        if scope != .application { inheritedRow.arrives() }
        StyleCards(model: model, presets: look.presets, chosen: scope != .application && !owns("preset") ? "" : look.settings["preset"]?.value.string ?? "", layout: styleLayout) { model.style(scope, "preset", .text($0)) }
      }
      Section("Typography") {
        FontRow(model: model, scope: scope, inspector: styleLayout == .rows, value: bodyFont, own: bodyFontOwned) { model.style(scope, role: "body", "family", $0) }
        if whole, let size = look.settings["bodySize"]?.value.double {
          NumberRow(label: "Text Size", value: size, range: model.catalogue.bodySize.min...model.catalogue.bodySize.max, step: model.catalogue.bodySize.step, own: owns("bodySize") && size != look.settings["bodySize"]?.preset?.double) { model.style(scope, "bodySize", $0) }
            .arrives()
        }
      }
      if whole {
        Section("Layout") {
          LookSliders(model: model, scope: scope).arrives()
        }
        Section("Color") {
          ThreeStops(label: "Color Use", options: model.catalogue.treatments, selection: look.settings["treatment"]?.value.string ?? "", own: owns("treatment"),
            change: { model.style(scope, "treatment", .text($0)) }, reset: { model.style(scope, "treatment", .none) })
          PaletteRow(model: model, scope: scope)
            .help("Text colors are adjusted where needed so they stay readable in light and dark.")
        }
        // A saved style is applied to the open note, so it is offered only where that is the scope.
        if scope == .document { Button("Save as Style…") { presetName = ""; saving = true }.arrives() }
      } else {
        Text("Size and spacing for the whole page, and color, belong to the note.").font(.callout).foregroundStyle(.secondary).arrives()
      }
      Section {
        let reset = scope == .application ? "Reset All Notes" : scope == .notebook ? "Reset This Library" : "Reset This Note"
        Button(reset) { model.send("styleReset", ["scope": scope.rawValue]) }
          .help("Clears every appearance choice at this scope. Other scopes keep theirs, and the note’s words are untouched.")
      }
    }
    .formStyle(.grouped)
    .animation(Motion.still ? nil : .easeIn(duration: Timing.arrive), value: scope)
    .contentMargins(.bottom, Metric.gap, for: .scrollContent)
    .scrollContentBackground(.hidden)
    .alert("Save as Style", isPresented: $saving) {
      TextField("Name", text: $presetName)
      Button("Save") { model.send("savePreset", ["label": presetName]) }
      Button("Cancel", role: .cancel) {}
    } message: { Text("Keeps this note’s type and spacing as a style you can reuse in this library.") }
  }

  /// The style this scope would have with no choice of its own, and where it comes from.
  private var inheritedRow: some View {
    let setting = look.settings["preset"], selected = !owns("preset")
    let id = (selected ? setting?.value : setting?.preset)?.string ?? ""
    let parent: Scope = scope == .notebook ? .application : .notebook
    let source = model.appearance(for: parent).settings["preset"]?.from.flatMap(Scope.init(rawValue:)) ?? .application
    let detail = [look.presets.first { $0.id == id }?.label, source.label].compactMap { $0 }.joined(separator: " · ")
    return Button { if !selected { model.style(scope, "preset", .none) } } label: {
      HStack(spacing: Metric.gap) {
        Text("Inherited")
        Spacer()
        Text(detail).foregroundStyle(.secondary).lineLimit(1)
      }
      .styleSelection(selected)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  private var bodyFont: String { look.roles["body"]?["family"]?.value.string ?? "" }
  private var bodyFontOwned: Bool {
    let value = look.roles["body"]?["family"]
    return value?.own == true && value?.from == scope.rawValue
  }
  private func owns(_ name: String) -> Bool { scope != .application && look.settings[name]?.from == scope.rawValue }
}

/// How style choices are arranged: compact rows in the inspector, where the
/// controls around them matter most, and a grid in Settings, where the
/// previews have room to be compared side by side (D-109 addendum).
enum StyleLayout { case rows, grid }

/// The four styles (and any saved ones), each named in its real body typeface.
/// Rows add a short description; the Settings cards add "Aa" as the page draws it.
private struct StyleCards: View {
  let model: EditorModel
  let presets: [Appearance.Preset]
  let chosen: String
  var layout = StyleLayout.rows
  let choose: (String) -> Void

  var body: some View {
    switch layout {
    case .rows:
      VStack(spacing: 0) {
        ForEach(Array(presets.enumerated()), id: \.element.id) { index, preset in
          if index > 0 { Divider() }
          row(preset)
        }
      }
    case .grid:
      // Two even columns: the four styles read as one balanced 2×2 block at every pane width.
      LazyVGrid(columns: [GridItem(.flexible(), spacing: Metric.gap), GridItem(.flexible(), spacing: Metric.gap)], spacing: Metric.gap) {
        ForEach(presets) { preset in
          card(preset)
        }
      }
    }
  }

  private func row(_ preset: Appearance.Preset) -> some View {
    let selected = preset.id == chosen
    return Button { choose(preset.id) } label: {
      name(preset).lineLimit(1).truncationMode(.tail).styleSelection(selected)
    }
    .buttonStyle(.plain)
    .accessibilityLabel("\(preset.label) style")
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  private func name(_ preset: Appearance.Preset) -> Text {
    let family = preset.family ?? "system", size = NSFont.systemFontSize
    return Text(preset.label).font(BundledFace.font(family, size) ?? PreviewFont.font(family, size))
  }

  private func card(_ preset: Appearance.Preset) -> some View {
    let selected = preset.id == chosen
    return Button { choose(preset.id) } label: {
      VStack(alignment: .leading, spacing: Metric.gap / 2) {
        HStack(spacing: Metric.gap) {
          preview(preset)
          Spacer(minLength: 0)
          checkmark(selected)
        }
        .frame(height: Metric.styleRow.aa)
        // Two lines keep longer saved names readable without shrinking the text.
        name(preset)
          .lineLimit(2)
          .multilineTextAlignment(.leading)
          .frame(maxWidth: .infinity, minHeight: Metric.styleCard.name, alignment: .topLeading)
      }
      .padding(Metric.gap)
      .frame(maxWidth: .infinity, minHeight: Metric.styleCard.height, alignment: .topLeading)
      .background(selected ? Color.accentColor.opacity(Metric.styleRow.tint) : Color(nsColor: .controlBackgroundColor), in: .rect(cornerRadius: Metric.corner))
      .overlay(RoundedRectangle(cornerRadius: Metric.corner).strokeBorder(selected ? Color.accentColor : Color(nsColor: .separatorColor)))
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .help(preset.label)
    .accessibilityLabel("\(preset.label) style")
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  @ViewBuilder private func preview(_ preset: Appearance.Preset) -> some View {
    if let image = model.presetImages[preset.id] {
      Image(nsImage: image).renderingMode(.template).resizable().aspectRatio(contentMode: .fit)
        .frame(height: Metric.styleRow.aa)
        .accessibilityHidden(true)
    } else {
      Text("Aa").font(.title3).accessibilityHidden(true)
    }
  }

  /// The same mark and reserved place in both arrangements; the selected trait
  /// says the same thing to VoiceOver, so colour is never the only signal.
  private func checkmark(_ selected: Bool) -> some View {
    Image(systemName: "checkmark")
      .font(.body.weight(.semibold))
      .foregroundStyle(.tint)
      .frame(minWidth: Metric.styleRow.check, alignment: .trailing)
      .opacity(selected ? 1 : 0)
      .accessibilityHidden(true)
  }
}

/// A quiet fill marks the chosen style row, with an outline when the Mac asks for more contrast.
private struct StyleSelection: ViewModifier {
  let selected: Bool
  @Environment(\.colorSchemeContrast) private var contrast
  func body(content: Content) -> some View {
    content
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.vertical, Metric.styleRow.padding)
      .padding(.horizontal, Metric.gap)
      .background(selected ? Color.accentColor.opacity(Metric.styleRow.tint) : Color.clear, in: .rect(cornerRadius: Metric.corner))
      .overlay { if selected && contrast == .increased { RoundedRectangle(cornerRadius: Metric.corner).strokeBorder(Color.accentColor) } }
      .contentShape(.rect)
  }
}

private extension View {
  func styleSelection(_ selected: Bool) -> some View { modifier(StyleSelection(selected: selected)) }
}

extension EditorModel {
  func palette(_ id: String) -> Palette? { appearance.palettes.first { $0.id == id } ?? catalogue.palettes.first { $0.id == id } }
}

/// Shown only where this scope has its own value.
/// It always takes its place, so the controls beside it never move; it fades in and out.
private struct ResetButton: View {
  var shown: Bool
  let action: () -> Void
  @Environment(\.accessibilityReduceMotion) private var still
  var body: some View {
    SymbolButton(symbol: "arrow.uturn.backward.circle.fill", action: action)
      .buttonStyle(.borderless).tint(.accentColor).help("Reset to the inherited value").accessibilityLabel("Reset to the inherited value")
      .opacity(shown ? 1 : 0).allowsHitTesting(shown).accessibilityHidden(!shown)
      .animation(still ? nil : .easeInOut(duration: Timing.reset), value: shown)
  }
}

private extension View {
  /// The value and its reset slot at the row's trailing edge: every row in the pane ends on
  /// the same right edge, and the reserved slot never pushes the value inward.
  func rowTrailing() -> some View { frame(maxWidth: .infinity, alignment: .trailing) }
}

/// A font menu that shows every typeface in itself and previews it in the
/// note on hover or arrow keys. Leaving without choosing restores the font.
private struct FontRow: View {
  @Bindable var model: EditorModel
  let scope: Scope
  /// The inspector's list can be opened from outside, through the model. Any other row keeps its own state, so two
  /// rows never open together.
  let inspector: Bool
  @State private var ownList = false
  /// The list is waiting for the page before it opens.
  @State private var waiting = false
  private var listOpen: Binding<Bool> {
    Binding(get: { inspector ? model.fontMenu : ownList }, set: { if inspector { model.fontMenu = $0 } else { ownList = $0 } })
  }
  let value: String
  let own: Bool
  let change: (Plain) -> Void
  var body: some View {
    // The same shape as the pop-up rows beside it: a plain value and a chevron.
    // The name is drawn in the standard font so every row keeps one height and one baseline;
    // the typeface previews live in the list the button opens.
    let label = model.catalogue.families.first { $0.id == value }?.label ?? value
    LabeledContent("Font") {
      // A list closed a moment ago may not have reached the page: the new one starts from its choice.
      Button {
        waiting = true
        Task {
          await model.stylesSent()
          waiting = false
          listOpen.wrappedValue = true
        }
      } label: {
        // What a pop-up beside it draws: the value in the primary colour and a round chevron badge.
        HStack(spacing: Metric.popUpGap) {
          Text(label).lineLimit(1).truncationMode(.tail).frame(maxWidth: .infinity, alignment: .trailing)
          Image(systemName: "chevron.up.chevron.down").font(.system(size: Metric.popUpGlyph, weight: .bold)).foregroundStyle(.primary)
            .frame(width: Metric.popUpBadge, height: Metric.popUpBadge).background(.quaternary, in: Circle())
        }
        .padding(.trailing, Metric.popUpInset).frame(height: Metric.popUpHeight)
      }
      .buttonStyle(.plain)
      .disabled(waiting)
      .accessibilityLabel("Font").accessibilityValue(label)
    }
    // Anchored to the whole row, so it stays put whatever the name or the arrow beside it does.
    .popover(isPresented: listOpen, arrowEdge: .leading) {
      FontList(model: model, scope: scope, original: value, own: own, change: change) { listOpen.wrappedValue = false }
    }
  }
}

private struct FontList: View {
  let model: EditorModel
  let scope: Scope
  let original: String
  let own: Bool
  let change: (Plain) -> Void
  let close: () -> Void
  @State private var current: String?
  @State private var chosen = false
  /// The font when the list opened. The values passed in follow the previews.
  @State private var opened: (font: String, own: Bool)?
  /// The note the list opened on: a font is never put back into another one.
  @State private var session: String?
  /// This list's preview: it ends and restores only that one.
  @State private var preview: Int?
  /// Opening the list must not count as a change of font.
  @State private var touched = false
  @State private var filter = ""
  @State private var moreFonts = false
  /// Where the pointer last chose a row: rows that slide under it do not count.
  @State private var pointer = NSEvent.mouseLocation
  private static let installed = NSFontManager.shared.availableFontFamilies.filter { !$0.hasPrefix(".") }

  var body: some View {
    let bundled = model.catalogue.families.map(\.id).filter(matches), installed = Self.installed.filter(matches)
    let shown = moreFonts ? installed : bundled
    VStack(spacing: 0) {
      SearchField(prompt: "Find a font", text: $filter, focus: 1,
        onMove: { move($0, in: shown) }, onReturn: { _ in choose(shown.contains(current ?? "") ? current : shown.first) },
        onCancel: { if filter.isEmpty { restore(); close() } else { filter = "" } })
        .padding(Metric.gap)
      ScrollViewReader { scroll in
        List(selection: $current) {
          // The font belongs to a scope that overrides its parent's: the inherited one is offered
          // here as well, because the row itself has no room for a separate reset control.
          if own {
            Section {
              Button("Use Inherited Value") {
                commit(.none)
              }
              .buttonStyle(.plain)
              .accessibilityIdentifier("fontUseInherited")
            }
          }
          if moreFonts {
            Section {
              ForEach(installed, id: \.self) { row($0) }
            } header: {
              HStack {
                Text("Installed on This Mac")
                Spacer()
                Button("Back") { moreFonts = false }
                  .buttonStyle(.plain)
                  .accessibilityIdentifier("fontBack")
              }
            }
          } else {
            Section("Fonts in Commonplace") { ForEach(bundled, id: \.self) { row($0) } }
            Button("More Fonts…") { moreFonts = true }
          }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .overlay { if shown.isEmpty && moreFonts { Text("No matching fonts").foregroundStyle(.secondary).allowsHitTesting(false) } }
        .onAppear {
          if opened == nil {
            let started = model.beginPreview(scope: scope, role: "body", font: original, own: own)
            (preview, opened, touched, session) = (started.id, (started.font, started.own), started.changed, started.target.session)
          }
          let font = opened?.font ?? original
          current = font
          DispatchQueue.main.async { scroll.scrollTo(font, anchor: .center) }
        }
        .onChange(of: current) { _, id in if let id { scroll.scrollTo(id) } }
      }
    }
    .frame(width: Metric.fontList.width, height: Metric.fontList.height)
    // The pointer leaving the list ends the preview at once: the font is back, not after a delay.
    .onContinuousHover { phase in
      guard case .ended = phase, !chosen, touched, let opened, session == model.openSession() else { return }
      restore()
      touched = false
      current = opened.font
    }
    .onChange(of: current) { _, id in if let id, !chosen, session == model.openSession(), id != opened?.font || touched { touched = true; model.previewFont(preview) { change(.text(id)) } } }
    .onKeyPress(.return) { choose(current); return .handled }
    .onExitCommand { restore(); close() }
    .onDisappear {
      if !chosen { restore() }
      model.endPreview(preview)
    }
  }
  /// By family or by the name this Mac shows for it.
  private func matches(_ id: String) -> Bool {
    guard !filter.isEmpty else { return true }
    let label = model.catalogue.families.first { $0.id == id }?.label ?? NSFontManager.shared.localizedName(forFamily: id, face: nil)
    return id.localizedCaseInsensitiveContains(filter) || label.localizedCaseInsensitiveContains(filter)
  }
  private func move(_ step: Int, in shown: [String]) {
    guard !shown.isEmpty else { return }
    let index = shown.firstIndex(of: current ?? "") ?? (step > 0 ? -1 : shown.count)
    current = shown[min(shown.count - 1, max(0, index + step))]
  }
  private func row(_ id: String) -> some View {
    let label = model.catalogue.families.first { $0.id == id }?.label ?? id
    return VStack(alignment: .leading, spacing: Metric.rowGap) {
      if let image = model.fontImages[id] {
        Image(nsImage: image).renderingMode(.template).resizable().aspectRatio(contentMode: .fit).frame(width: image.size.width, alignment: .leading)
      } else {
        Text(label).font(PreviewFont.font(id, model.fontPreview.nameSize)).fontWeight(.semibold).lineLimit(1).truncationMode(.tail)
        Text(model.fontPreview.sample).font(PreviewFont.font(id, model.fontPreview.sampleSize)).foregroundStyle(.secondary).lineLimit(1)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .clipped()
    .frame(height: model.fontPreview.size.height + Metric.gap / 2, alignment: .leading)
    .contentShape(Rectangle())
    .tag(id)
    .id(id)
    .onContinuousHover { phase in
      guard case .active = phase, !chosen, NSEvent.mouseLocation != pointer else { return }
      pointer = NSEvent.mouseLocation
      current = id
    }
    .onTapGesture { choose(id) }
    .accessibilityElement(children: .ignore).accessibilityLabel(label).accessibilityAddTraits(id == current ? .isSelected : [])
  }
  private func choose(_ id: String?) {
    guard let id else { return }
    commit(.text(id))
  }
  /// Keeps `value` as this scope's font, or `.none` for the inherited one, and closes the list.
  private func commit(_ value: Plain) {
    chosen = true
    // Another list has taken over: the choice still counts, so this one takes the preview back to send it.
    if !model.isPreviewing(preview) {
      preview = model.beginPreview(scope: scope, role: "body", font: opened?.font ?? original, own: opened?.own ?? own).id
    }
    model.previewFont(preview) { change(value) }
    // Now, not when the list has finished closing: quitting in between would lose the choice.
    model.endPreview(preview)
    close()
  }
  private func restore() {
    guard !chosen, touched, let opened, session == model.openSession() else { return }
    model.previewFont(preview) { change(opened.own ? .text(opened.font) : .none) }
  }
}

/// A value in steps, shown as a percentage, adjusted with a stepper.
private struct NumberRow: View {
  let label: String
  let value: Double
  let range: ClosedRange<Double>
  let step: Double
  let own: Bool
  let change: (Plain) -> Void
  var body: some View {
    LabeledContent(label) {
      HStack {
        Text("\(Int(value.rounded()))%").monospacedDigit().frame(minWidth: Metric.percentField, alignment: .trailing)
        Stepper(label, value: Binding(get: { value }, set: { change(.number(($0 / step).rounded() * step)) }), in: range, step: step).labelsHidden()
        // A stepper has no menu to hold a reset item, so the arrow keeps its slot here.
        ResetButton(shown: own) { change(.none) }
      }
      .rowTrailing()
    }
  }
}

/// Column, line spacing and paragraph spacing: a slider with three stops, the
/// same wherever it appears. Everything comes from the catalogue.
struct LookSliders: View {
  let model: EditorModel
  let scope: Scope
  /// Paragraph spacing now comes from the style (D-109). Its stored value is left untouched.
  private var names: [String] { model.catalogue.layout.filter { $0 != "paragraphSpacing" } }
  var body: some View {
    ForEach(names, id: \.self) { name in
      if let choice = model.catalogue.choices[name], !choice.options.isEmpty {
        let current = model.appearance(for: scope).settings[name]?.value.string
        // The catalogue's name is shared with the editor; the Mac panel says what the choice changes.
        ThreeStops(label: name == "column" ? "Column Width" : choice.label, options: choice.options, selection: current ?? "regular",
          own: model.appearance(for: scope).settings[name]?.from == scope.rawValue,
          // With nothing inherited the page draws the regular stop.
          preset: model.appearance(for: scope).settings[name]?.preset?.string ?? "regular",
          change: { model.style(scope, name, .text($0)) }, reset: { model.style(scope, name, .none) })
      }
    }
  }
}
private struct ThreeStops: View {
  let label: String
  let options: [Choice]
  let selection: String
  let own: Bool
  /// The current style's default for this control, when it has one.
  var preset: String?
  let change: (String) -> Void
  let reset: () -> Void
  @State private var stops: StopTracker?
  var body: some View {
    let index = options.firstIndex { $0.id == selection } ?? 0
    VStack(alignment: .leading, spacing: Metric.gap / 2) {
      // The chosen stop is named once, under the slider.
      HStack {
        Text(label)
        Spacer()
        ResetButton(shown: own && selection != preset, action: reset)
      }
      Slider(value: Binding(get: { Double(index) }, set: {
        // Compared with the stop last chosen, not the one shown: that only catches up after the change has travelled.
        var tracker = stops ?? StopTracker(shown: index)
        // Only the slider's own action clears a choice back to the style's default:
        // loading a note or switching styles keeps an explicit choice, even one equal to it.
        if let next = tracker.choose(Int($0.rounded())) {
          if options[next].id == preset { reset() } else { change(options[next].id) }
        }
        stops = tracker
      }), in: 0...Double(options.count - 1), step: 1)
      .labelsHidden().accessibilityLabel(label).accessibilityValue(options[index].label)
      // The three stops, named: the slider alone gives no hint of what lies between its ends.
      HStack {
        ForEach(options) { option in
          Text(option.label).font(.caption2).fontWeight(option.id == selection ? .semibold : .regular).foregroundStyle(option.id == selection ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary))
          if option.id != options.last?.id { Spacer() }
        }
      }
      .accessibilityHidden(true)
    }
    .onChange(of: index) { _, shown in
      var tracker = stops ?? StopTracker(shown: shown)
      tracker.shown(shown)
      stops = tracker
    }
  }
}

// MARK: Palettes

/// The palette in use, opening the full list; favorites come first there.
private struct PaletteRow: View {
  let model: EditorModel
  let scope: Scope
  @State private var choosing = false
  var body: some View {
    let look = model.appearance(for: scope), current = model.palette(look.palette)
    LabeledContent("Palette") {
      HStack {
        Button { choosing = true } label: {
          HStack { Swatches(colors: current?.colors ?? []); Text(look.automatic ? "Automatic" : current?.name ?? "").lineLimit(1) }
        }
        .accessibilityLabel("Palette").accessibilityValue(current?.name ?? "")
        .popover(isPresented: $choosing) { PalettePicker(model: model, scope: scope).frame(width: Metric.popover.width, height: Metric.popover.height) }
        if scope == .document, look.automatic {
          SymbolButton(symbol: "arrow.triangle.2.circlepath") { model.send("regenerate") }
            .buttonStyle(.borderless).help("Choose another automatic palette").accessibilityLabel("Choose another automatic palette").arrives()
        }
      }
      .animation(Motion.still ? nil : .easeIn(duration: Timing.arrive), value: look.automatic)
    }
  }
}

struct Swatches: View {
  let colors: [PaletteColor]
  var size = Metric.swatch
  var body: some View {
    HStack(spacing: 0) {
      ForEach(Array(colors.enumerated()), id: \.offset) { Color(nsColor: NSColor(hex: $1.hex) ?? .clear).frame(width: size, height: size) }
    }
    .clipShape(.rect(cornerRadius: Metric.corner))
    .overlay(RoundedRectangle(cornerRadius: Metric.corner).strokeBorder(.separator))
    .accessibilityHidden(true)
  }
}

struct PalettePicker: View {
  let model: EditorModel
  let scope: Scope
  @State private var filter = ""
  @State private var making = false
  @State private var makerScope = Scope.document

  var body: some View {
    let look = model.appearance(for: scope), automatic = Set(model.catalogue.automatic), favorites = Set(look.favorites)
    let all = (look.palettes + model.catalogue.palettes).filter(matches)
    VStack(spacing: 0) {
      HStack {
        SearchField(prompt: "Color or Number", text: $filter)
        Button { makerScope = scope; making = true } label: { Label("New", systemImage: "plus") }
          .buttonStyle(.bordered).help("Make a palette").accessibilityLabel("Make a palette")
      }
      .padding(Metric.gap)
      List {
        Section {
          if scope == .application {
            // The automatic colour is the default here; nothing wider exists to inherit from.
            Button { model.style(scope, "palette", .text("auto")) } label: { Label("Use Automatic Color", systemImage: look.automatic ? "checkmark" : "sparkles") }
          } else if scope != .notebook {
            Button { model.style(scope, "palette", .text("auto")) } label: { Label("Automatic for This Note", systemImage: look.automatic ? "checkmark" : "sparkles") }
            // Choosing another only means something while the automatic palette is the one in use.
            if look.automatic { Button { model.send("regenerate") } label: { Label("Choose Another", systemImage: "arrow.triangle.2.circlepath") } }
          }
          // Back to the wider scope's colour, leaving the rest of this scope's appearance alone.
          if scope != .application, look.settings["palette"]?.from == scope.rawValue {
            Button { model.style(scope, "palette", .none) } label: { Label("Use Inherited Color", systemImage: "arrow.up") }
          }
        }
        group("Favorites", all.filter { favorites.contains($0.id) }, chosen: look.palette, favorites: favorites)
        group("My Palettes", look.palettes.filter(matches), chosen: look.palette, favorites: favorites)
        group("Suggested", all.filter { automatic.contains($0.id) }, chosen: look.palette, favorites: favorites)
        group("All Combinations", all.filter { $0.id.hasPrefix("wada-") }, chosen: look.palette, favorites: favorites)
      }
      .scrollContentBackground(.hidden)
      .buttonStyle(.plain)
      Text("From Sanzo Wada’s A Dictionary of Color Combinations").font(.caption).foregroundStyle(.secondary).padding(Metric.gap)
    }
    .sheet(isPresented: $making) { PaletteMaker(model: model, scope: makerScope) { making = false } }
  }
  private func matches(_ palette: Palette) -> Bool {
    filter.isEmpty || palette.name.localizedCaseInsensitiveContains(filter) || palette.colors.contains { $0.name.localizedCaseInsensitiveContains(filter) }
  }
  @ViewBuilder private func group(_ title: String, _ palettes: [Palette], chosen chosenId: String?, favorites: Set<String>) -> some View {
    if !palettes.isEmpty {
      Section(title) {
        ForEach(palettes) { palette in
          let chosen = palette.id == chosenId, favorite = favorites.contains(palette.id)
          HStack {
            Button { model.style(scope, "palette", .text(palette.id)) } label: {
              HStack(spacing: Metric.gap) {
                Swatches(colors: palette.colors)
                VStack(alignment: .leading, spacing: Metric.rowGap) {
                  Text(palette.name).fontWeight(chosen ? .semibold : .regular)
                  Text(palette.colors.map(\.name).joined(separator: " · ")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                // One unmistakable mark: the filled check in the accent colour, plus the selected trait.
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint).opacity(chosen ? 1 : 0)
              }
              .contentShape(.rect)
            }
            .accessibilityAddTraits(chosen ? .isSelected : [])
            .listRowBackground(chosen ? Color.accentColor.opacity(Metric.currentRow) : nil)
            SymbolButton(symbol: favorite ? "star.fill" : "star") { model.send("favorite", ["id": palette.id]) }
              .help(favorite ? "Remove from favorites" : "Add to favorites").accessibilityLabel(favorite ? "Remove \(palette.name) from favorites" : "Add \(palette.name) to favorites")
          }
        }
      }
    }
  }
}

private struct PaletteMaker: View {
  let model: EditorModel
  let scope: Scope
  let close: () -> Void
  @State private var name = ""
  @State private var colors = [Color.accentColor, Color.orange]
  @State private var adjustsDark = false
  @State private var dark = Color.accentColor
  private let limit = 4

  var body: some View {
    Form {
      TextField("Name", text: $name, prompt: Text("My Palette"))
      ForEach(colors.indices, id: \.self) { index in
        HStack {
          ColorPicker(index == 0 ? "Main Color" : "Color \(index + 1)", selection: $colors[index], supportsOpacity: false)
          if colors.count > 1 { SymbolButton(symbol: "minus.circle") { colors.remove(at: index) }.buttonStyle(.borderless).help("Remove color \(index + 1)").accessibilityLabel("Remove color \(index + 1)") }
        }
      }
      if colors.count < limit { Button("Add Color") { colors.append(.gray) } }
      Toggle("Choose the main color for dark appearance", isOn: $adjustsDark)
      if adjustsDark { ColorPicker("Dark Main Color", selection: $dark, supportsOpacity: false) }
      HStack {
        Spacer()
        Button("Cancel", role: .cancel, action: close).keyboardShortcut(.cancelAction)
        Button("Use Palette") {
          var value: [String: Any] = ["name": name, "colors": colors.compactMap { NSColor($0).hex }, "scope": scope.rawValue]
          if adjustsDark { value["dark"] = NSColor(dark).hex }
          model.send("savePalette", value)
          close()
        }
        .keyboardShortcut(.defaultAction)
      }
    }
    .padding()
    .frame(width: Metric.popover.width)
  }
}

// MARK: Toolbar popovers

/// Everyday appearance, one step from the toolbar.
struct QuickAppearance: View {
  let model: EditorModel
  let more: () -> Void
  var body: some View {
    let look = model.appearance
    Form {
      Picker("Style", selection: setting("preset")) { ForEach(look.presets) { Text($0.label).tag($0.id) } }
      LabeledContent("Text Size") {
        let size = look.settings["bodySize"]?.value.double ?? 100
        HStack {
          Text("\(Int(size))%").monospacedDigit().frame(minWidth: Metric.percentField, alignment: .trailing)
          Stepper("Text Size", value: Binding(get: { size }, set: { model.style(.document, "bodySize", .number($0)) }),
            in: model.catalogue.bodySize.min...model.catalogue.bodySize.max, step: model.catalogue.bodySize.step).labelsHidden()
        }
      }
      LookSliders(model: model, scope: .document)
      ThreeStops(label: "Color Use", options: model.catalogue.treatments, selection: look.settings["treatment"]?.value.string ?? "", own: false,
        change: { model.style(.document, "treatment", .text($0)) }, reset: {})
      PaletteRow(model: model, scope: .document)
      Button("All Appearance Options…", action: more)
    }
    .padding()
    .frame(width: Metric.popover.width)
  }
  private func setting(_ name: String) -> Binding<String> {
    Binding(get: { model.appearance(for: .document).settings[name]?.value.string ?? "" }, set: { model.style(.document, name, .text($0)) })
  }
}

/// The searchable text-style popover behind the Aa button.
struct FormatPopover: View {
  let model: EditorModel
  let close: () -> Void
  @State private var filter = ""
  @State private var matches: [String]?
  @State private var index = 0
  private let inline = ["bold", "italic", "strikethrough", "code", "link"]
  private let groups = [["paragraph", "heading1", "heading2", "heading3", "heading4", "heading5", "heading6"], ["bullet", "number", "task", "quote"], ["indent", "outdent"]]

  var body: some View {
    VStack(spacing: 0) {
      VStack(spacing: Metric.gap) {
        SearchField(prompt: "Find a style", text: $filter, focus: 1, onMove: move, onReturn: { _ in choose(shown.indices.contains(index) ? shown[index] : nil) }, onCancel: close)
          .onChange(of: filter) { _, text in update(text) }
        if matches == nil {
          HStack { ForEach(inline, id: \.self) { CommandButton(model: model, id: $0) } }.controlSize(.large)
        }
      }
      .padding(Metric.gap)
      Divider()
      ScrollViewReader { scroll in
        ScrollView {
          VStack(alignment: .leading, spacing: 0) {
            if let matches {
              if matches.isEmpty { Text("No matching styles").foregroundStyle(.secondary).padding() }
              ForEach(Array(matches.enumerated()), id: \.element) { row($1, highlighted: $0 == index) }
            } else {
              ForEach(groups, id: \.self) { group in
                ForEach(group, id: \.self) { row($0, highlighted: false) }
                if group != groups.last { Divider().padding(.vertical, Metric.gap / 2) }
              }
            }
          }
          .padding(Metric.gap / 2)
        }
        .onChange(of: index) { _, index in if shown.indices.contains(index) { scroll.scrollTo(shown[index]) } }
      }
    }
    .frame(width: Metric.popover.width, height: Metric.popover.height)
  }
  private var shown: [String] { matches ?? [] }
  private func move(_ step: Int) { if !shown.isEmpty { index = (index + step + shown.count) % shown.count } }
  private func update(_ text: String) {
    index = 0
    guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { matches = nil; return }
    Task {
      let found = await model.call("filter", ["text": text, "available": true]) as? [String] ?? []
      guard text == filter else { return }
      matches = found.filter { ["Format", "Paragraph", "Insert"].contains(model.command($0)?.category) }
    }
  }
  private func choose(_ id: String?) {
    guard let id else { return }
    close()
    model.run(id)
  }
  private func row(_ id: String, highlighted: Bool) -> some View {
    let state = model.state(id)
    return Button { filter.isEmpty ? model.run(id) : choose(id) } label: {
      HStack {
        Image(systemName: state.isMixed ? "minus" : "checkmark").opacity(state.isOn || state.isMixed ? 1 : 0).frame(width: Metric.swatch)
        preview(id)
        Spacer()
        Text(model.shortcut(id)).foregroundStyle(.secondary)
      }
      .padding(.horizontal, Metric.gap).padding(.vertical, Metric.styleRow.padding)
      .background(highlighted ? Color.accentColor.opacity(Metric.currentRow) : .clear, in: .rect(cornerRadius: Metric.corner))
      .contentShape(.rect)
    }
    .buttonStyle(.plain).disabled(!state.enabled).foregroundStyle(state.enabled ? .primary : .tertiary)
    .accessibilityAddTraits(state.isOn ? .isSelected : [])
    .id(id)
  }
  /// Show the style as it looks in this note.
  @ViewBuilder private func preview(_ id: String) -> some View {
    let name = model.command(id)?.name ?? id
    let role = id == "paragraph" ? "body" : id.hasPrefix("heading") ? "h" + id.dropFirst(7) : nil
    if let role, let look = model.appearance.roles[role] {
      let size = min(Metric.largestPreview, NSFont.systemFontSize * (look["size"]?.value.double ?? 1)), weight = look["weight"]?.value.double ?? 400
      Text(name).font(PreviewFont.font(look["family"]?.value.string ?? "system", size)).fontWeight(weight >= 700 ? .bold : weight >= 600 ? .semibold : .regular)
    } else {
      Label(name, systemImage: Symbol.names[id] ?? "circle")
    }
  }
}

/// Bundled families live inside the page, so the menu previews them with the
/// nearest system design instead of loading each file twice.
enum PreviewFont {
  static func font(_ family: String, _ size: CGFloat) -> Font {
    switch family {
    case "system", "sourceSans", "plexSans": .system(size: size)
    case "systemSerif", "sourceSerif", "plexSerif": .system(size: size, design: .serif)
    case "systemMono", "plexMono": .system(size: size, design: .monospaced)
    default: .custom(family, size: size)
    }
  }
}

/// The page's bundled fonts, read from the page file itself (the one place they
/// ship), so a native label can use the real typeface. Nothing is installed.
@MainActor enum BundledFace {
  private static let names = ["sourceSans": "Source Sans 3", "sourceSerif": "Source Serif 4",
    "plexSans": "IBM Plex Sans", "plexSerif": "IBM Plex Serif", "plexMono": "IBM Plex Mono"]
  private static let faces: [String: CTFontDescriptor] = load()

  static func font(_ family: String, _ size: CGFloat) -> Font? {
    faces[family].map { Font(CTFontCreateWithFontDescriptor($0, size, nil)) }
  }

  /// The upright, regular-weight face of each family in the page's `@font-face` rules.
  private static func load() -> [String: CTFontDescriptor] {
    guard let url = Bundle.main.url(forResource: "index", withExtension: "html"),
      // Bytes, not a String: searching the page's few megabytes as text held the main thread for half a second.
      let page = try? Data(contentsOf: url) else { return [:] }
    var found: [String: CTFontDescriptor] = [:]
    for (id, name) in names {
      for weight in ["400", "200 900"] {
        let rule = "@font-face{font-family:\"\(name)\";font-weight:\(weight);font-style:normal;"
        guard let head = page.range(of: Data(rule.utf8)),
          let start = page.range(of: Data("base64,".utf8), in: head.upperBound..<page.endIndex),
          let end = page.range(of: Data(")".utf8), in: start.upperBound..<page.endIndex),
          let data = Data(base64Encoded: page[start.upperBound..<end.lowerBound]),
          var face = CTFontManagerCreateFontDescriptorFromData(data as CFData) else { continue }
        // A variable font opens at its lightest weight: ask for regular.
        if weight != "400" { face = CTFontDescriptorCreateCopyWithVariation(face, NSNumber(value: 0x7767_6874), 400) }
        found[id] = face
      }
    }
    return found
  }
}
