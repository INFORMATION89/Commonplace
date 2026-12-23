import SwiftUI

/// The docked trailing panel, also used as a popover in narrow windows.
struct Inspector: View {
  @Bindable var model: EditorModel
  var notes: NotesModel?
  weak var window: WindowController?

  var body: some View {
    VStack(spacing: 0) {
      // The tabs stay in place in every pane, search included, so the system can slide the selection between them.
      tabs
        .padding(.horizontal, PaneLayout.margin).padding(.vertical, Metric.gap)
      Divider()
      // One stack, not a Group: the frame and fade below apply to the pane as a whole. A Group gives them to each
      // of its parts, and a pane of two parts (Search) then splits the height between them.
      VStack(spacing: 0) {
        switch model.pane {
        case .find: SearchPane(model: model) { window?.closeSearch() }
        case .outline: OutlinePane(model: model)
        case .info: InfoPane(model: model, notes: notes)
        case .appearance: AppearancePane(model: model)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
      .arriving(model.pane)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
  }

  /// From macOS 26 the system's larger capsule segmented control, evenly filling the width; before, today's control.
  @ViewBuilder private var tabs: some View {
    if #available(macOS 26, *) {
      InspectorTabs(panes: Self.panes, selection: model.pane) { pane in show(pane) }
    } else {
      // Keep the explicit closure: Swift 6.3 (CI's Xcode) crashes compiling `set: show`.
      Picker("Panel", selection: Binding(get: { model.pane }, set: { show($0) })) {
        ForEach(Self.panes) { pane in
          Image(systemName: pane.symbol).accessibilityLabel(pane.label).help(pane.label).tag(pane)
        }
      }
      .pickerStyle(.segmented)
      .labelsHidden()
    }
  }
  private static let panes: [Pane] = [.info, .outline, .appearance, .find]

  private func show(_ pane: Pane) {
    if pane == .find { window?.searchInInspector(); return }
    // Leaving search while typing in it: the field goes away, so the keyboard returns to the writing place.
    let typing = model.pane == .find && NSApp.keyWindow?.firstResponder is NSText
    model.pane = pane
    if typing { window?.editor.focus() }
  }
}

/// The one side margin of the panes, matching the system's grouped forms.
private enum PaneLayout {
  static let margin: CGFloat = 20
}

// MARK: Search

struct SearchPane: View {
  @Bindable var model: EditorModel
  let close: () -> Void
  @State private var text = ""
  @State private var replaced: Int?

  var body: some View {
    let search = model.search
    VStack(alignment: .leading, spacing: Metric.gap) {
      HStack(spacing: Metric.gap) {
        SearchField(prompt: "Search This Note", text: $text, focus: model.searchFocus,
          onMove: { model.run($0 > 0 ? "findNext" : "findPrevious") }, onReturn: { model.run($0 ? "findPrevious" : "findNext") }, onCancel: close)
          .onChange(of: text) { _, value in
            guard value != model.search.query.text else { return }
            replaced = nil
            model.send("search", ["text": value])
          }
          // "Use Selection for Find" also changes the field.
          .onChange(of: search.query.text, initial: true) { _, value in if value != text { text = value } }
          // The last words stay in the field, so their matches come back too.
          .onAppear { if !search.query.text.isEmpty { model.send("search", ["text": search.query.text]) } }
        Button("Done", action: close)
      }
      HStack {
        Picker("Matching", selection: option("fuzzy", \.fuzzy)) {
          Text("Similar").tag(true)
          Text("Exact").tag(false)
        }
        .pickerStyle(.segmented).labelsHidden().fixedSize()
        Menu {
          Toggle("Match Case", isOn: option("matchCase", \.matchCase))
          Toggle("Match Accents", isOn: option("matchAccents", \.matchAccents))
          Toggle("Whole Words", isOn: option("wholeWord", \.wholeWord))
          Divider()
          Toggle("Show Replace", isOn: $model.replacing)
        } label: { Image(systemName: "line.3.horizontal.decrease.circle") }
        .menuStyle(.button).buttonStyle(.borderless).menuIndicator(.visible).fixedSize()
        .help("Search options").accessibilityLabel("Search options")
        Spacer()
        // With nothing to move through the arrows step back rather than looking live.
        Button { model.run("findPrevious") } label: { Image(systemName: "chevron.up") }.help(model.tip("findPrevious")).accessibilityLabel("Previous match").disabled(search.count == 0)
        Button { model.run("findNext") } label: { Image(systemName: "chevron.down") }.help(model.tip("findNext")).accessibilityLabel("Next match").disabled(search.count == 0)
      }
      .buttonStyle(.borderless)
      if model.replacing {
        HStack {
          TextField("Replace With", text: $model.replacement)
          Button("Replace All") {
            let value = model.replacement
            Task { replaced = await model.call("replace", ["text": value]) as? Int }
          }
          .disabled(search.exact == 0)
          .help("Changes every exact match. Review similar matches one at a time.")
        }
      }
      Text(status(search)).font(.callout).foregroundStyle(.secondary)
    }
    .padding(.horizontal, PaneLayout.margin).padding(.top, Metric.paneInset).padding(.bottom, Metric.gap)
    ScrollViewReader { scroll in
      List {
        ForEach(search.groups) { group in
          Section(group.heading.isEmpty ? "Beginning" : group.heading) {
            ForEach(group.hits) { hit in row(hit, selected: hit.index == search.hit).id(hit.index) }
          }
        }
      }
      .listStyle(.inset)
      .scrollContentBackground(.hidden)
      .onChange(of: search.hit) { _, hit in scroll.scrollTo(hit) }
    }
  }

  private func row(_ hit: SearchHit, selected: Bool) -> some View {
    HStack(alignment: .firstTextBaseline) {
      Button { model.send("hit", ["index": hit.index]) } label: {
        VStack(alignment: .leading, spacing: 2) {
          Text(excerpt(hit.excerpt)).lineLimit(3).frame(maxWidth: .infinity, alignment: .leading)
          if !hit.exact { Text("Similar").font(.caption).foregroundStyle(.secondary) }
        }
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityAddTraits(selected ? .isSelected : [])
      if model.replacing && hit.replaceable {
        Button("Replace") { model.send("replace", ["text": model.replacement, "index": hit.index]) }
          .controlSize(.small).help("Replace only this match")
      }
    }
    .listRowBackground(selected ? Color.accentColor.opacity(Metric.currentRow) : nil)
  }
  private func option(_ name: String, _ path: KeyPath<SearchQuery, Bool>) -> Binding<Bool> {
    Binding(get: { model.search.query[keyPath: path] }, set: { model.send("search", [name: $0, "text": text]) })
  }
  private func status(_ search: SearchState) -> String {
    if let replaced { return "Replaced \(replaced). Undo with \(model.shortcut("undo"))." }
    if search.query.text.isEmpty { return "Finds similar spellings too. Exact matches come first." }
    guard search.count > 0 else { return "No matches" }
    let similar = search.count - search.exact
    return "\(search.exact) exact" + (similar > 0 ? ", \(similar) similar" : "") + (search.truncated ? ". Showing the first \(search.count)." : "")
  }
  private func excerpt(_ excerpt: SearchHit.Excerpt) -> AttributedString {
    var value = AttributedString(excerpt.text)
    for mark in excerpt.marks where mark.count == 2 {
      let from = String.Index(utf16Offset: mark[0], in: excerpt.text), to = String.Index(utf16Offset: mark[1], in: excerpt.text)
      if from < to, let range = Range(from..<to, in: value) { value[range].inlinePresentationIntent = .stronglyEmphasized }
    }
    return value
  }
}

// MARK: Outline

struct OutlinePane: View {
  let model: EditorModel
  var body: some View {
    if model.outline.isEmpty {
      ContentUnavailableView("No Headings", systemImage: "list.bullet.indent", description: Text("Headings in this note appear here."))
    } else {
      let top = model.outline.map(\.level).min() ?? 1
      ScrollView {
        LazyVStack(spacing: 0) {
          ForEach(Array(model.outline.enumerated()), id: \.offset) { index, item in
            HStack(spacing: 4) {
              Button { model.send("foldAt", ["index": index]) } label: {
                Image(systemName: item.folded ? "chevron.right" : "chevron.down").font(.caption).frame(width: Metric.swatch)
              }
              .buttonStyle(.plain).foregroundStyle(.secondary)
              .help(item.folded ? "Unfold section" : "Fold section")
              .accessibilityLabel(item.folded ? "Unfold \(item.text)" : "Fold \(item.text)")
              Button { model.send("goTo", ["index": index]) } label: {
                Text(item.text).fontWeight(item.level == 1 ? .semibold : .regular).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
              }
              .buttonStyle(.plain)
              .accessibilityHint("Heading level \(item.level)")
              .accessibilityAddTraits(index == model.section ? .isSelected : [])
            }
            .padding(.leading, CGFloat(item.level - top) * 1.5 * Metric.gap)
            .padding(Metric.gap / 2)
            .background(index == model.section ? Color.accentColor.opacity(Metric.currentRow) : .clear, in: .rect(cornerRadius: Metric.corner))
          }
        }
        .padding(.horizontal, PaneLayout.margin - Metric.gap / 2).padding(.top, Metric.paneInset).padding(.bottom, Metric.gap)
      }
    }
  }
}

// MARK: Info

struct InfoPane: View {
  let model: EditorModel
  var notes: NotesModel?
  var body: some View {
    Form {
      // With no note open the page still holds the last one's counts, so none are shown.
      if notes.map({ $0.openID != nil }) ?? true {
        Section("Writing") {
          LabeledContent("Words", value: model.statistics.words.formatted())
          LabeledContent("Characters", value: model.statistics.characters.formatted())
          LabeledContent("Reading time", value: "\(model.statistics.minutes) min")
          LabeledContent("Headings", value: model.outline.count.formatted())
        }
      }
      if let notes {
        Section("Note") {
          LabeledContent("Location", value: location(notes))
          LabeledContent("Status", value: saved(notes))
          LabeledContent("Sync", value: "Off")
            .help("Saved on this Mac in the evaluation library; nothing is synced.")
          if let id = notes.openID, notes.openHasStableID { sticky(id, notes) }
        }
        if let modified = notes.openModified {
          Section("Dates") {
            LabeledContent("Created", value: notes.openCreated?.formatted(date: .long, time: .shortened) ?? "Unknown")
            LabeledContent("Last Edited", value: modified.formatted(date: .long, time: .shortened))
          }
        }
      } else {
        Section("Practice Note") {
          LabeledContent("Location", value: "This window only")
          LabeledContent("Status", value: "Not saved")
          LabeledContent("Sync", value: "Off")
        }
        Text("A made-up practice note: it disappears when you quit.")
          .font(.callout).foregroundStyle(.secondary)
      }
    }
    .formStyle(.grouped)
    .contentMargins(.bottom, Metric.gap, for: .scrollContent)
    .scrollContentBackground(.hidden)
  }
  @ViewBuilder private func sticky(_ id: String, _ notes: NotesModel) -> some View {
    Toggle("Sticky", isOn: Binding(get: { notes.details.stickies[id] != nil },
      set: { on in Task { await notes.setSticky(id, on) } }))
    if let sticky = notes.details.stickies[id] {
      let chosen = sticky.tint == nil ? "" : sticky.paper.id
      Picker("Sticky Color", selection: Binding(get: { chosen }, set: { tint in Task { await notes.setTint(tint.isEmpty ? nil : tint, of: id) } })) {
        Text("Use Inherited").tag("")
        ForEach(Sticky.papers) { paper in
          Label { Text(paper.name) } icon: { Image(nsImage: StickyMenu.swatch(paper)) }.tag(paper.id)
        }
      }
    }
  }
  /// The library and, inside it, the note's folders.
  private func location(_ notes: NotesModel) -> String {
    let library = "Evaluation Library"
    guard let folders = notes.openFolders, !folders.isEmpty else { return library }
    return library + NoteFolders.separator + folders.line
  }
  /// The same words as the toolbar's save state, so the two never disagree.
  private func saved(_ notes: NotesModel) -> String {
    if !notes.stateText.isEmpty { return notes.stateText }
    if notes.openID == nil { return "No note open" }
    return notes.hasUnsavedChanges ? "Not yet saved" : "Saved"
  }
}

/// The inspector's four tabs as the system's own segmented control: capsule border, the large control size and equal
/// segments filling the width. The system draws the track and the glass on the selected segment while it is pressed or
/// dragged; nothing here draws or tracks. Icons only, each with its name for VoiceOver and its tooltip.
@available(macOS 26, *)
private struct InspectorTabs: NSViewRepresentable {
  let panes: [Pane]
  let selection: Pane
  let choose: (Pane) -> Void

  func makeCoordinator() -> Coordinator { Coordinator() }

  final class Coordinator: NSObject {
    var panes: [Pane] = []
    var choose: (Pane) -> Void = { _ in }
    @MainActor @objc func changed(_ sender: NSSegmentedControl) {
      guard panes.indices.contains(sender.selectedSegment) else { return }
      choose(panes[sender.selectedSegment])
    }
  }

  func makeNSView(context: Context) -> NSSegmentedControl {
    let control = NSSegmentedControl()
    control.segmentCount = panes.count
    control.trackingMode = .selectOne
    control.segmentStyle = .automatic
    control.borderShape = .capsule
    control.controlSize = .extraLarge
    control.segmentDistribution = .fillEqually
    for (index, pane) in panes.enumerated() {
      control.setImage(NSImage(systemSymbolName: pane.symbol, accessibilityDescription: pane.label), forSegment: index)
      control.setToolTip(pane.label, forSegment: index)
    }
    control.setContentHuggingPriority(.defaultLow, for: .horizontal)
    control.setAccessibilityLabel("Panel")
    control.target = context.coordinator
    control.action = #selector(Coordinator.changed(_:))
    return control
  }

  func updateNSView(_ control: NSSegmentedControl, context: Context) {
    context.coordinator.panes = panes
    context.coordinator.choose = choose
    if let index = panes.firstIndex(of: selection), control.selectedSegment != index { control.selectedSegment = index }
  }

  func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSSegmentedControl, context: Context) -> CGSize? {
    CGSize(width: proposal.width ?? nsView.intrinsicContentSize.width, height: nsView.intrinsicContentSize.height)
  }
}
