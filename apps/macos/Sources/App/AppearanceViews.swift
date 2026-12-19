import SwiftUI

struct AppearancePane: View {
  let model: EditorModel
  @State private var scope = Scope.document
  var body: some View {
    AppearanceControls(model: model, scope: scope) {
      HStack {
        Picker("Change", selection: $scope) {
          ForEach(Scope.allCases) { Text($0.label).tag($0).disabled($0 == .section && model.appearance.section == nil) }
        }
        // The same trailing slot as the value rows below, so every menu ends on one right edge.
        ResetButton(shown: false) {}
      }
      .rowTrailing()
      if scope == .section, let section = model.appearance.section { LabeledContent("Section", value: section) }
      Text(explanation).font(.callout).foregroundStyle(.secondary)
    }
  }
  private var explanation: String {
    switch scope {
    case .application: "The starting point for every note."
    case .notebook: "Every practice note in this window."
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
  @ViewBuilder let header: Header
  @State private var role = "body"
  @State private var saving = false
  @State private var presetName = ""

  private var look: Appearance { model.appearance }
  /// Sections and paragraphs change type only.
  private var whole: Bool { [.application, .notebook, .document].contains(scope) }

  var body: some View {
    Form {
      Section { header }
      Section("Typography") {
        HStack {
          Picker("Style", selection: setting("preset")) {
            ForEach(look.presets) { Text($0.label).tag($0.id) }
          }
          reset("preset")
        }
        .rowTrailing()
        HStack {
          Picker("Text", selection: $role) { ForEach(model.catalogue.roles) { Text($0.label).tag($0.id) } }
          // Nothing to reset here, but the same slot as its neighbours, so the pop-ups line up.
          ResetButton(shown: false) {}
        }
        .rowTrailing()
        FontRow(model: model, value: value("family").value.string ?? "", own: owned("family")) { model.style(scope, role: role, "family", $0) }
        ForEach(model.catalogue.typography.filter { $0 != "family" }, id: \.self) { name in
          if let options = model.catalogue.choices[name] {
            if options.roles?.contains(role) ?? true {
              HStack {
                Picker(options.label, selection: roleChoice(name)) { ForEach(options.options) { Text($0.label).tag($0.id) } }
                ResetButton(shown: owned(name)) { model.style(scope, role: role, name, .none) }
              }
              .rowTrailing()
            }
          } else if let property = model.catalogue.properties[name], let current = value(name).value.double {
            // A size is shown as a percentage of the body text.
            NumberRow(label: property.label, value: current * 100, range: (property.min ?? 0) * 100...(property.max ?? 1) * 100, step: (property.step ?? 0.05) * 100, own: owned(name)) { model.style(scope, role: role, name, $0.scaled(0.01)) }
          }
        }
        if whole { Button("Save as Style…") { presetName = ""; saving = true } }
      }
      if whole {
        Section("Layout") {
          if let size = look.settings["bodySize"]?.value.double {
            NumberRow(label: "Text Size", value: size, range: model.catalogue.bodySize.min...model.catalogue.bodySize.max, step: model.catalogue.bodySize.step, own: owns("bodySize")) { model.style(scope, "bodySize", $0) }
          }
          LookSliders(model: model, scope: scope)
        }
        Section("Color") {
          ThreeStops(label: "Color Use", options: model.catalogue.treatments, selection: look.settings["treatment"]?.value.string ?? "", own: owns("treatment"),
            change: { model.style(scope, "treatment", .text($0)) }, reset: { model.style(scope, "treatment", .none) })
          PaletteRow(model: model, scope: scope)
          Text("Text colors are adjusted where needed so they stay readable in light and dark.").font(.callout).foregroundStyle(.secondary)
        }
      } else {
        Text("Size and spacing for the whole page, and color, belong to the note.").font(.callout).foregroundStyle(.secondary)
      }
      Section {
        Button("Reset \(scope.label)") { model.send("styleReset", ["scope": scope.rawValue]) }
      }
    }
    .formStyle(.grouped)
    .scrollContentBackground(.hidden)
    .alert("Save as Style", isPresented: $saving) {
      TextField("Name", text: $presetName)
      Button("Save") { model.send("savePreset", ["label": presetName]) }
      Button("Cancel", role: .cancel) {}
    } message: { Text("Keeps this note’s typography as a style you can reuse until you quit.") }
  }

  private func value(_ property: String) -> Appearance.RoleValue {
    look.roles[role]?[property] ?? .init(value: .none, from: nil, own: false)
  }
  private func owned(_ property: String) -> Bool { value(property).own && value(property).from == scope.rawValue }
  private func owns(_ name: String) -> Bool { scope != .application && look.settings[name]?.from == scope.rawValue }
  private func setting(_ name: String) -> Binding<String> {
    Binding(get: { look.settings[name]?.value.string ?? "" }, set: { model.style(scope, name, .text($0)) })
  }
  private func roleChoice(_ name: String) -> Binding<String> {
    Binding(get: { value(name).value.string ?? "regular" }, set: { model.style(scope, role: role, name, .text($0)) })
  }
  private func choice(_ label: String, _ name: String, _ choices: [Choice]) -> some View {
    HStack {
      Picker(label, selection: setting(name)) { ForEach(choices) { Text($0.label).tag($0.id) } }
      reset(name)
    }
    .rowTrailing()
  }
  @ViewBuilder private func reset(_ name: String) -> some View {
    ResetButton(shown: owns(name)) { model.style(scope, name, .none) }
  }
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
    Button(action: action) { Image(systemName: "arrow.uturn.backward.circle") }
      .buttonStyle(.borderless).help("Use the inherited value").accessibilityLabel("Use the inherited value")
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
  let value: String
  let own: Bool
  let change: (Plain) -> Void
  var body: some View {
    // The same shape as the pop-up rows beside it: a plain value and a chevron.
    LabeledContent("Font") {
      HStack {
        Button { model.fontMenu = true } label: {
          // What a pop-up beside it draws: the value in the primary colour and a round chevron badge.
          HStack(spacing: Metric.popUpGap) {
            FontName(model: model, id: value, size: NSFont.systemFontSize, rowSized: true)
              .foregroundStyle(.primary).lineLimit(1).truncationMode(.tail)
              .frame(maxWidth: .infinity, alignment: .trailing)
            Image(systemName: "chevron.up.chevron.down").font(.system(size: Metric.popUpGlyph, weight: .bold)).foregroundStyle(.primary)
              .frame(width: Metric.popUpBadge, height: Metric.popUpBadge).background(.quaternary, in: Circle())
          }
          .padding(.trailing, Metric.popUpInset).frame(height: Metric.popUpHeight)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Font").accessibilityValue(model.catalogue.families.first { $0.id == value }?.label ?? value)
        ResetButton(shown: own) { change(.none) }
      }
      .rowTrailing()
    }
    // Anchored to the whole row, so it stays put whatever the name or the arrow beside it does.
    .popover(isPresented: $model.fontMenu, arrowEdge: .leading) {
      FontList(model: model, original: value, own: own, change: change) { model.fontMenu = false }
    }
  }
}

/// The name of a family, drawn in that family.
private struct FontName: View {
  let model: EditorModel
  let id: String
  let size: CGFloat
  var rowSized = false
  var body: some View {
    let label = model.catalogue.families.first { $0.id == id }?.label ?? id
    if rowSized, let image = model.nameImages[id] {
      // The name alone at a pop-up's size, cut off at the row's edge when it does not fit.
      Image(nsImage: image).renderingMode(.template)
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipped()
        .accessibilityLabel(label)
    } else if let image = model.fontImages[id] {
      // The page's picture holds name and sample; the name is its top line.
      Image(nsImage: image).renderingMode(.template).resizable().aspectRatio(contentMode: .fill)
        .frame(width: image.size.width, height: model.fontPreview.nameHeight, alignment: .topLeading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipped()
        .accessibilityLabel(label)
    } else {
      Text(label).font(PreviewFont.font(id, size)).lineLimit(1).truncationMode(.tail)
    }
  }
}

private struct FontList: View {
  let model: EditorModel
  let original: String
  let own: Bool
  let change: (Plain) -> Void
  let close: () -> Void
  @State private var current: String?
  @State private var chosen = false
  /// The font when the list opened. The values passed in follow the previews.
  @State private var opened: (font: String, own: Bool)?
  /// Opening the list must not count as a change of font.
  @State private var touched = false
  @State private var filter = ""
  /// Where the pointer last chose a row: rows that slide under it do not count.
  @State private var pointer = NSEvent.mouseLocation
  private static let installed = NSFontManager.shared.availableFontFamilies.filter { !$0.hasPrefix(".") }

  var body: some View {
    let bundled = model.catalogue.families.map(\.id).filter(matches), installed = Self.installed.filter(matches)
    let shown = bundled + installed
    VStack(spacing: 0) {
      SearchField(prompt: "Find a Font", text: $filter, focus: 1,
        onMove: { move($0, in: shown) }, onReturn: { _ in choose(shown.contains(current ?? "") ? current : shown.first) },
        onCancel: { if filter.isEmpty { restore(); close() } else { filter = "" } })
        .padding(Metric.gap)
      ScrollViewReader { scroll in
        List(selection: $current) {
          if !bundled.isEmpty { Section("Fonts in Commonplace") { ForEach(bundled, id: \.self) { row($0) } } }
          // Installed fonts stay on this Mac. Another device uses its own.
          if !installed.isEmpty { Section("Installed on This Mac") { ForEach(installed, id: \.self) { row($0) } } }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .overlay { if shown.isEmpty { Text("No matching fonts").foregroundStyle(.secondary) } }
        .onAppear {
          if opened == nil { opened = (original, own) }
          current = original
          DispatchQueue.main.async { scroll.scrollTo(original, anchor: .center) }
        }
        .onChange(of: current) { _, id in if let id { scroll.scrollTo(id) } }
      }
    }
    .frame(width: Metric.fontList.width, height: Metric.fontList.height)
    // The pointer leaving the list ends the preview at once: the font is back, not after a delay.
    .onContinuousHover { phase in
      guard case .ended = phase, !chosen, touched, let opened else { return }
      restore()
      touched = false
      current = opened.font
    }
    .onChange(of: current) { _, id in if let id, !chosen, id != opened?.font || touched { touched = true; change(.text(id)) } }
    .onKeyPress(.return) { choose(current); return .handled }
    .onExitCommand { restore(); close() }
    .onDisappear { if !chosen { restore() } }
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
    return VStack(alignment: .leading, spacing: 2) {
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
    chosen = true
    change(.text(id))
    close()
  }
  private func restore() {
    guard touched, let opened else { return }
    change(opened.own ? .text(opened.font) : .none)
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
        ResetButton(shown: own) { change(.none) }
      }
      // The stepper is the trailing control, so the reset keeps its slot here; it never covers it.
      .frame(maxWidth: .infinity, alignment: .trailing)
    }
  }
}

/// Column, line spacing and paragraph spacing: a slider with three stops, the
/// same wherever it appears. Everything comes from the catalogue.
struct LookSliders: View {
  let model: EditorModel
  let scope: Scope
  var body: some View {
    ForEach(model.catalogue.layout, id: \.self) { name in
      if let choice = model.catalogue.choices[name], !choice.options.isEmpty {
        let current = model.appearance.settings[name]?.value.string
        ThreeStops(label: choice.label, options: choice.options, selection: current ?? "regular",
          own: scope != .application && model.appearance.settings[name]?.from == scope.rawValue,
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
  let change: (String) -> Void
  let reset: () -> Void
  @State private var stops: StopTracker?
  var body: some View {
    let index = options.firstIndex { $0.id == selection } ?? 0
    VStack(alignment: .leading, spacing: Metric.gap / 2) {
      HStack {
        Text(label)
        Spacer()
        Text(options[index].label).foregroundStyle(.secondary)
        ResetButton(shown: own, action: reset)
      }
      Slider(value: Binding(get: { Double(index) }, set: {
        // Compared with the stop last chosen, not the one shown: that only catches up after the change has travelled.
        var tracker = stops ?? StopTracker(shown: index)
        if let next = tracker.choose(Int($0.rounded())) { change(options[next].id) }
        stops = tracker
      }), in: 0...Double(options.count - 1), step: 1)
      .labelsHidden().accessibilityLabel(label).accessibilityValue(options[index].label)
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
    let look = model.appearance, current = model.palette(look.palette)
    LabeledContent("Palette") {
      HStack {
        Button { choosing = true } label: {
          HStack { Swatches(colors: current?.colors ?? []); Text(look.automatic ? "Automatic" : current?.name ?? "").lineLimit(1) }
        }
        .accessibilityLabel("Palette").accessibilityValue(current?.name ?? "")
        .popover(isPresented: $choosing) { PalettePicker(model: model, scope: scope).frame(width: Metric.popover.width, height: Metric.popover.height) }
        if scope == .document {
          Button { model.send("regenerate") } label: { Image(systemName: "arrow.triangle.2.circlepath") }
            .buttonStyle(.borderless).help("Choose another automatic palette").accessibilityLabel("Choose another automatic palette")
        }
      }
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

  var body: some View {
    let look = model.appearance, automatic = Set(model.catalogue.automatic), favorites = Set(look.favorites)
    let all = (look.palettes + model.catalogue.palettes).filter(matches)
    VStack(spacing: 0) {
      HStack {
        SearchField(prompt: "Color or Number", text: $filter)
        Button { making = true } label: { Image(systemName: "plus") }.help("Make a palette").accessibilityLabel("Make a palette")
      }
      .padding(Metric.gap)
      List {
        if scope != .application && scope != .notebook {
          Section {
            Button { model.style(scope, "palette", .text("auto")) } label: { Label("Automatic for This Note", systemImage: look.automatic ? "checkmark" : "sparkles") }
            Button { model.send("regenerate") } label: { Label("Choose Another", systemImage: "arrow.triangle.2.circlepath") }
          }
        }
        group("Favorites", all.filter { favorites.contains($0.id) })
        group("My Palettes", look.palettes.filter(matches))
        group("Suggested", all.filter { automatic.contains($0.id) })
        group("All Combinations", all.filter { $0.id.hasPrefix("wada-") })
      }
      .scrollContentBackground(.hidden)
      .buttonStyle(.plain)
      Text("From Sanzo Wada’s A Dictionary of Color Combinations").font(.caption).foregroundStyle(.secondary).padding(Metric.gap)
    }
    .sheet(isPresented: $making) { PaletteMaker(model: model) { making = false } }
  }
  private func matches(_ palette: Palette) -> Bool {
    filter.isEmpty || palette.name.localizedCaseInsensitiveContains(filter) || palette.colors.contains { $0.name.localizedCaseInsensitiveContains(filter) }
  }
  @ViewBuilder private func group(_ title: String, _ palettes: [Palette]) -> some View {
    if !palettes.isEmpty {
      Section(title) {
        ForEach(palettes) { palette in
          let chosen = palette.id == model.appearance.palette, favorite = model.appearance.favorites.contains(palette.id)
          HStack {
            Button { model.style(scope, "palette", .text(palette.id)) } label: {
              HStack {
                Swatches(colors: palette.colors)
                VStack(alignment: .leading) {
                  Text(palette.name)
                  Text(palette.colors.map(\.name).joined(separator: ", ")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if chosen { Image(systemName: "checkmark") }
              }
              .contentShape(.rect)
            }
            .accessibilityAddTraits(chosen ? .isSelected : [])
            Button { model.send("favorite", ["id": palette.id]) } label: { Image(systemName: favorite ? "star.fill" : "star") }
              .help(favorite ? "Remove from favorites" : "Add to favorites").accessibilityLabel(favorite ? "Remove \(palette.name) from favorites" : "Add \(palette.name) to favorites")
          }
        }
      }
    }
  }
}

private struct PaletteMaker: View {
  let model: EditorModel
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
          if colors.count > 1 { Button { colors.remove(at: index) } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless).accessibilityLabel("Remove color \(index + 1)") }
        }
      }
      if colors.count < limit { Button("Add Color") { colors.append(.gray) } }
      Toggle("Choose the main color for dark appearance", isOn: $adjustsDark)
      if adjustsDark { ColorPicker("Dark Main Color", selection: $dark, supportsOpacity: false) }
      HStack {
        Spacer()
        Button("Cancel", role: .cancel, action: close).keyboardShortcut(.cancelAction)
        Button("Use Palette") {
          var value: [String: Any] = ["name": name, "colors": colors.compactMap { NSColor($0).hex }]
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
    Binding(get: { model.appearance.settings[name]?.value.string ?? "" }, set: { model.style(.document, name, .text($0)) })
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
        SearchField(prompt: "Find a Style", text: $filter, focus: 1, onMove: move, onReturn: { _ in choose(shown.indices.contains(index) ? shown[index] : nil) }, onCancel: close)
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
                if group != groups.last { Divider().padding(.vertical, 4) }
              }
            }
          }
          .padding(4)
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
      .padding(.horizontal, Metric.gap).padding(.vertical, 5)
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
