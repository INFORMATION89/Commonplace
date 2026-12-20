import SwiftUI

/// The docked trailing panel, also used as a popover in narrow windows.
struct Inspector: View {
  @Bindable var model: EditorModel
  weak var window: WindowController?

  var body: some View {
    VStack(spacing: 0) {
      // Search has its own field at the top, so the picker steps aside for it.
      if model.pane != .find {
        HStack(spacing: Metric.gap) {
          Picker("Panel", selection: $model.pane) {
            ForEach([Pane.info, .outline, .appearance]) { pane in
              Image(systemName: pane.symbol).accessibilityLabel(pane.label).help(pane.label).tag(pane)
            }
          }
          .pickerStyle(.segmented)
          .labelsHidden()
          // Find in the note, at the right of the pane choices.
          Button { window?.searchInInspector() } label: { Image(systemName: "magnifyingglass") }
            .buttonStyle(.borderless)
            .help("Find in Note")
            .accessibilityLabel("Find in Note")
            .accessibilityIdentifier("inspectorSearchButton")
        }
        .padding(.horizontal).padding(.vertical, Metric.gap)
        Divider()
      }
      switch model.pane {
      case .find: SearchPane(model: model) { window?.closeSearch() }
      case .outline: OutlinePane(model: model)
      case .info: InfoPane(model: model)
      case .appearance: AppearancePane(model: model)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
  }
}

// MARK: Search

struct SearchPane: View {
  @Bindable var model: EditorModel
  let close: () -> Void
  @State private var text = ""
  @State private var replacement = ""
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
        .menuStyle(.button).buttonStyle(.borderless).menuIndicator(.hidden).fixedSize()
        .help("Search options").accessibilityLabel("Search options")
        Spacer()
        Button { model.run("findPrevious") } label: { Image(systemName: "chevron.up") }.help(model.tip("findPrevious")).accessibilityLabel("Previous match")
        Button { model.run("findNext") } label: { Image(systemName: "chevron.down") }.help(model.tip("findNext")).accessibilityLabel("Next match")
      }
      .buttonStyle(.borderless)
      if model.replacing {
        HStack {
          TextField("Replace With", text: $replacement)
          Button("Replace All") {
            let value = replacement
            Task { replaced = await model.call("replace", ["text": value]) as? Int }
          }
          .disabled(search.exact == 0)
          .help("Changes every exact match. Review similar matches one at a time.")
        }
      }
      Text(status(search)).font(.callout).foregroundStyle(.secondary)
    }
    .padding(.horizontal).padding(.vertical, Metric.gap)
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
        Button("Replace") { model.send("replace", ["text": replacement, "index": hit.index]) }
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
        .padding(Metric.gap)
      }
    }
  }
}

// MARK: Info

struct InfoPane: View {
  let model: EditorModel
  var body: some View {
    Form {
      Section("Writing") {
        LabeledContent("Words", value: model.statistics.words.formatted())
        LabeledContent("Characters", value: model.statistics.characters.formatted())
        LabeledContent("Reading time", value: "\(model.statistics.minutes) min")
        LabeledContent("Headings", value: model.outline.count.formatted())
      }
      Section("This Sample") {
        LabeledContent("Location", value: "Practice Notes")
        LabeledContent("Saved", value: "Not saved")
        LabeledContent("Sync", value: "Not connected")
        Text("Everything in this window is invented and disappears when you quit.").font(.callout).foregroundStyle(.secondary)
      }
    }
    .formStyle(.grouped)
    .scrollContentBackground(.hidden)
  }
}
