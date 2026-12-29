import AppKit
import WebKit

/// Plain values from the page. They are created and read on the main actor.
private struct Reply: @unchecked Sendable { let value: Any? }

/// What the page reports, and the one way to ask it for anything.
@Observable @MainActor
final class EditorModel {
  private(set) var commands: [CommandInfo] = []
  private(set) var languages: [Language] = []
  private(set) var catalogue = Catalogue()
  private(set) var bindings: [String: KeyBinding] = [:]
  private(set) var note = NoteInfo(id: "", title: "")
  private(set) var statistics = Statistics()
  private(set) var flags = Flags()
  private(set) var outline: [OutlineItem] = []
  private(set) var section = -1
  private(set) var states: [String: CommandState] = [:]
  private(set) var inTable = false
  private(set) var search = SearchState()
  private(set) var link: String?
  private(set) var appearance = Appearance()
  private(set) var appearanceScopes: [String: Appearance] = [:]
  func appearance(for scope: Scope) -> Appearance { appearanceScopes[scope.rawValue] ?? appearance }
  private(set) var colors: Colors?
  private(set) var context = ContextTarget()
  private(set) var ready = false
  /// The page's own pictures of its bundled typefaces, keyed by family.
  private(set) var fontImages: [String: NSImage] = [:]
  /// "Aa" drawn in each style's real body font, keyed by style.
  private(set) var presetImages: [String: NSImage] = [:]
  /// Each family's name alone, drawn in it at the size of a pop-up's value.
  /// Sizes and sample sentence of the font pictures, as the page drew them.
  private(set) var fontPreview = FontPreview()

  var pane = Pane.info {
    didSet {
      if pane != .find { lastPane = pane }
      // Highlights must not outlive the panel that can clear them.
      if oldValue == .find, pane != .find { send("endSearch") }
    }
  }
  /// The pane to return to after search.
  private(set) var lastPane = Pane.info
  /// Whether the font menu in the Appearance panel is open.
  var fontMenu = false
  /// The default shape of new link names; the labels already in notes are never rewritten.
  var linkDisplay = UserDefaults.standard.string(forKey: AppConfig.linkDisplayKey).flatMap(LinkText.init) ?? .title {
    didSet {
      UserDefaults.standard.set(linkDisplay.rawValue, forKey: AppConfig.linkDisplayKey)
      sendLinkDisplay()
    }
  }
  private func sendLinkDisplay() { send("linkDisplay", ["display": linkDisplay.rawValue]) }
  /// Whether the toolbar shows the word count; remembered on this Mac.
  var showDetails = UserDefaults.standard.bool(forKey: AppConfig.wordCountKey) {
    didSet {
      UserDefaults.standard.set(showDetails, forKey: AppConfig.wordCountKey)
      stateChanged()
    }
  }
  /// Raised to move focus into the search field, even when already visible.
  var searchFocus = 0
  var replacing = false
  /// Kept here so switching tabs does not lose it.
  var replacement = ""

  @ObservationIgnored weak var web: WKWebView?
  /// How much of the top of the page the toolbar lies over, in points (EDITOR_HOST.md, `covered`). A page that loads is
  /// told before it is given a note, so a saved reading place lands below the toolbar.
  @ObservationIgnored var coveredTop: CGFloat = 0 { didSet { if coveredTop != oldValue { sendCovered() } } }
  /// The same for the sides: the web view reaches under the sidebar and note list, and under a sliding inspector.
  @ObservationIgnored var coveredLeft: CGFloat = 0 { didSet { if coveredLeft != oldValue { sendCovered() } } }
  @ObservationIgnored private(set) var coveredRight: CGFloat = 0
  private var covered: [String: Any] { ["top": Double(coveredTop), "left": Double(coveredLeft), "right": Double(coveredRight)] }
  private func sendCovered() { send("covered", covered) }
  /// Covers the right and waits until the page has eased to it.
  func cover(right: CGFloat) async {
    coveredRight = right
    _ = await call("covered", covered)
  }
  /// Callers waiting for the page to say it is ready.
  @ObservationIgnored private var waitingForReady: [CheckedContinuation<Void, Never>] = []
  @ObservationIgnored var received: (Request) -> Void = { _ in }
  @ObservationIgnored var stateChanged: () -> Void = {}
  @ObservationIgnored private let decoder = JSONDecoder()

  /// Page requests that need a window, menu or panel.
  enum Request {
    case ready, tools(ClientRect?), slash([CommandInfo], Int, ClientRect?), link(LinkDraft), languages(Int, String, ClientRect), sizes(Int, Int?, [SizeChoice], ClientRect)
    case copy(String), paste(String), preview(String), stored(String, Data), asset([String], Int), open(URL), notice(String), present(String)
    case bindings
    /// The open mention list, drawn where the "/" list is. `query` is set when the typing is not in the note.
    case mentionList([MentionRow], Int, String?, ClientRect?), mention(MentionRequest)
    /// The page has nothing left to close and Escape should leave the note for the list.
    case leave
    /// The notes contract (docs/specs/EDITOR_HOST.md): what the page reports about the open note.
    case changed(session: String, revision: Int), titled(session: String), looks(session: String), attach(AttachRequest)
    /// The person checked a repeating task's box; the line is unchanged and the app completes it.
    case complete(session: String, revision: Int, line: Int, text: String, request: String)
    /// The person pressed a task's chip; the app opens that field's choices beside it.
    case chip(session: String, line: Int, text: String, field: TaskChoiceField, rect: ClientRect)
  }

  /// Whether this load of the page has already been given the remembered shortcuts.
  @ObservationIgnored private var restoredKeys = false

  /// Marks the page as not ready: it is being loaded again.
  func reloading() { ready = false; restoredKeys = false }

  /// Replays the shortcuts remembered on this Mac through the page's own assignment commands, so conflict checks and
  /// reserved keys still apply. A shortcut that no longer fits is left at its default.
  private func restoreKeys() {
    guard let stored = UserDefaults.standard.dictionary(forKey: AppConfig.shortcutsKey) as? [String: String] else { return }
    for (id, key) in stored.sorted(by: { $0.key < $1.key }) {
      if key.isEmpty { send("clearKey", ["id": id]) } else { send("assignKey", ["id": id, "key": key]) }
    }
  }

  /// Keeps only the commands the person changed; "" is a shortcut they cleared.
  private func rememberKeys() {
    let custom = bindings.compactMapValues { $0.custom ? ($0.key ?? "") : nil }
    UserDefaults.standard.set(custom, forKey: AppConfig.shortcutsKey)
  }

  /// Returns once the page has said it is ready.
  func untilReady() async {
    if ready { return }
    await withCheckedContinuation { waitingForReady.append($0) }
  }

  func command(_ id: String) -> CommandInfo? { commands.first { $0.id == id } }
  func state(_ id: String) -> CommandState { states[id] ?? CommandState() }
  func shortcut(_ id: String) -> String { bindings[id]?.label ?? "" }
  func tip(_ id: String) -> String {
    let key = shortcut(id)
    return (command(id)?.name ?? id) + (key.isEmpty ? "" : " (\(key))")
  }

  @discardableResult
  func call(_ name: String, _ value: [String: Any] = [:]) async -> Any? {
    guard let web else { return nil }
    let reply: Reply = await withCheckedContinuation { done in
      web.callAsyncJavaScript("return window.commonplace.call(name, value)", arguments: ["name": name, "value": value], in: nil, in: .page) { result in
        guard case let .success(value) = result else { return done.resume(returning: Reply(value: nil)) }
        done.resume(returning: Reply(value: value))
      }
    }
    return reply.value is NSNull ? nil : reply.value
  }
  func send(_ name: String, _ value: [String: Any] = [:]) { Task { _ = await call(name, value) } }

  /// Run a shared command. Shortcuts are taught by tooltips, menus and command search, not by a message.
  func run(_ id: String, args: [String: Any] = [:]) {
    send("run", ["id": id, "args": args])
  }
  /// A style change for one property goes to the page one at a time and only its newest value is kept while one is running:
  /// hovering over many fonts must not queue work the page then does one by one before the font goes back.
  func style(_ scope: Scope, role: String? = nil, _ property: String, _ value: Plain) {
    // Per preview, so a call still running never goes on to send a later preview's value before its hold.
    let preview = looksHold
    let key = "\(previews.current?.id ?? 0)/\(scope.rawValue)/\(role ?? "")/\(property)"
    previews.pending[key] = ["scope": scope.rawValue, "role": role ?? NSNull(), "property": property, "value": value.object]
    guard !styleBusy.contains(key) else { return }
    styleBusy.insert(key)
    styleTasks[key] = Task {
      // A preview must not reach the page before what is already there has been saved.
      await preview?.held.value
      while let next = previews.pending.removeValue(forKey: key) { _ = await call("style", next) }
      styleBusy.remove(key)
      styleTasks[key] = nil
    }
  }
  /// Saves and then holds the looks file while looks are previewed, and lets it be written again.
  var holdLooks: () -> NotesModel.LooksPreview? = { nil }
  var releaseLooks: (_ preview: Int, _ sent: @escaping () async -> Void) -> Void = { _, _ in }
  var openSession: () -> String? = { nil }
  /// Starts a font list's preview. It works without a library too, where there are no looks to hold.
  func beginPreview(scope: Scope, role: String, font: String, own: Bool) -> FontPreviews.Preview {
    let begun = previews.begin(.init(scope: scope.rawValue, role: role, session: openSession()), font: font, own: own)
    if let old = begun.replaced {
      // A list on another row or note: its font goes back first. After a note switch the page no longer shows it.
      if old.changed, old.target.session == openSession(), let scope = Scope(rawValue: old.target.scope) {
        style(scope, role: old.target.role, "family", old.own ? .text(old.font) : .none)
      }
      release()
    }
    looksHold = holdLooks()
    return begun.preview
  }
  /// Sends a font the list is previewing, unless another list has taken over.
  func previewFont(_ id: Int?, _ send: () -> Void) {
    if previews.change(id) { send() }
  }
  func isPreviewing(_ id: Int?) -> Bool { id != nil && previews.current?.id == id }
  /// Called after the chosen or restored look was sent: it is written once the page has it.
  func endPreview(_ id: Int?) {
    if previews.end(id) { release() }
  }
  private func release() {
    guard let hold = looksHold else { return }
    let sent = Array(styleTasks.values)
    looksHold = nil
    releaseLooks(hold.id) { for task in sent { await task.value } }
  }
  /// Returns once the page has every style asked of it, and so reports the current values.
  func stylesSent() async {
    for task in Array(styleTasks.values) { await task.value }
  }
  @ObservationIgnored private var looksHold: NotesModel.LooksPreview?
  @ObservationIgnored private var previews = FontPreviews()
  @ObservationIgnored private var styleTasks: [String: Task<Void, Never>] = [:]
  @ObservationIgnored private var styleBusy: Set<String> = []

  private(set) var taskLine: (session: String, line: Int, text: String)?

  func receive(_ body: Any) {
    guard let body = body as? [String: Any], let type = body["type"] as? String else { return }
    let rect = read(ClientRect.self, body["rect"])
    switch type {
    case "ready":
      commands = read([CommandInfo].self, body["commands"]) ?? []
      languages = read([Language].self, body["languages"]) ?? []
      catalogue = read(Catalogue.self, body["appearance"]) ?? Catalogue()
      ready = true
      sendLinkDisplay()
      sendCovered()
      received(.ready)
      for waiter in waitingForReady { waiter.resume() }
      waitingForReady = []
    case "fontPreviews":
      let size = NSSize(width: body["width"] as? Double ?? 0, height: body["height"] as? Double ?? 0)
      let number = { (name: String) in CGFloat(body[name] as? Double ?? 0) }
      fontPreview = FontPreview(size: size, nameSize: number("nameSize"), sampleSize: number("sampleSize"), nameHeight: number("nameHeight"), sample: body["sample"] as? String ?? "")
      fontImages = (body["images"] as? [String: String] ?? [:]).compactMapValues { text in
        guard let data = Data(base64Encoded: text), let image = NSImage(data: data) else { return nil }
        image.size = size
        image.isTemplate = true
        return image
      }
      let presetSize = NSSize(width: body["presetWidth"] as? Double ?? 0, height: body["presetHeight"] as? Double ?? 0)
      presetImages = (body["presetImages"] as? [String: String] ?? [:]).compactMapValues { text in
        guard let data = Data(base64Encoded: text), let image = NSImage(data: data) else { return nil }
        image.size = presetSize
        image.isTemplate = true
        return image
      }
    case "bindings":
      bindings = read([String: KeyBinding].self, body["keys"]) ?? [:]
      // The page keeps the shortcuts in memory, so the first report after a load restores this Mac's changes; later
      // reports (an assignment, a reset, Reset All) are what gets remembered.
      if !restoredKeys { restoredKeys = true; restoreKeys() } else { rememberKeys() }
      received(.bindings)
    case "state": apply(body["state"] as? [String: Any] ?? [:])
    case "changed":
      if let session = body["session"] as? String, let revision = body["revision"] as? Int { received(.changed(session: session, revision: revision)) }
    case "task":
      // The checkbox line the caret is on, for Set Due Date and Set Reminder once writing them is allowed.
      if let line = body["line"] as? Int, let text = body["text"] as? String, let session = body["session"] as? String {
        taskLine = (session, line, text)
      } else { taskLine = nil }
    case "complete":
      // The person checked a repeating task's box in the page, which leaves the line for the app to change.
      if let session = body["session"] as? String, let revision = body["revision"] as? Int,
        let line = body["line"] as? Int, let text = body["text"] as? String, let request = body["request"] as? String {
        received(.complete(session: session, revision: revision, line: line, text: text, request: request))
      }
    case "chip":
      if let session = body["session"] as? String, let line = body["line"] as? Int, let text = body["text"] as? String,
        let field = (body["field"] as? String).flatMap(TaskChoiceField.init), let rect {
        received(.chip(session: session, line: line, text: text, field: field, rect: rect))
      }
    case "title":
      if let session = body["session"] as? String { received(.titled(session: session)) }
    case "looks": if let session = body["session"] as? String { received(.looks(session: session)) }
    case "attach":
      if let session = body["session"] as? String, let request = body["request"] as? Int, let name = body["name"] as? String,
        let data = Data(base64Encoded: body["data"] as? String ?? "") {
        received(.attach(AttachRequest(session: session, request: request, name: name, data: data)))
      }
    case "context": context = read(ContextTarget.self, body) ?? ContextTarget()
    case "tools": received(.tools(rect))
    case "slash" where body["mention"] as? Bool == true:
      received(.mentionList(read([MentionRow].self, body["items"]) ?? [], body["index"] as? Int ?? 0, body["query"] as? String, rect))
    case "find", "mention", "titles", "openNote":
      if let request = Self.mentionRequest(type, body) { received(.mention(request)) }
    case "slash":
      received(.slash((body["items"] as? [String] ?? []).compactMap(command), body["index"] as? Int ?? 0, rect))
    case "link": if let draft = read(LinkDraft.self, body["draft"]) { received(.link(draft)) }
    case "sizes": if let rect {
      let choices = (body["choices"] as? [[String: Any]] ?? []).map { SizeChoice(label: $0["label"] as? String ?? "", width: $0["width"] as? Int) }
      received(.sizes(body["position"] as? Int ?? 0, body["width"] as? Int, choices, rect))
    }
    case "languages": if let rect { received(.languages(body["position"] as? Int ?? 0, body["language"] as? String ?? "", rect)) }
    case "copy": received(.copy(body["text"] as? String ?? ""))
    case "paste": received(.paste(body["command"] as? String ?? ""))
    case "preview": received(.preview(body["source"] as? String ?? ""))
    case "stored":
      if let data = Data(base64Encoded: body["data"] as? String ?? "") { received(.stored(body["source"] as? String ?? "", data)) }
    case "asset": received(.asset(body["extensions"] as? [String] ?? [], body["maxBytes"] as? Int ?? 0))
    case "open": if let url = URL(string: body["url"] as? String ?? "") { received(.open(url)) }
    case "notice": received(.notice(body["text"] as? String ?? ""))
    case "present": received(.present(body["id"] as? String ?? ""))
    case "leave": received(.leave)
    default: break
    }
  }

  private static func mentionRequest(_ type: String, _ body: [String: Any]) -> MentionRequest? {
    guard let session = body["session"] as? String else { return nil }
    let request = body["request"] as? Int, id = body["id"] as? String
    switch type {
    case "find": return request.map { .find(session: session, request: $0, query: body["query"] as? String ?? "") }
    case "mention": if let request, let id { return .mention(session: session, request: request, id: id) }
    case "titles": return (body["ids"] as? [String]).map { .titles(session: session, ids: $0) }
    default:
      if let id { return .open(session: session, id: id) }
      if let name = body["name"] as? String { return .openNamed(session: session, name: name) }
    }
    return nil
  }

  private func read<T: Decodable>(_ type: T.Type, _ value: Any?) -> T? {
    guard let value, !(value is NSNull) else { return nil }
    do {
      return try decoder.decode(type, from: JSONSerialization.data(withJSONObject: value, options: .fragmentsAllowed))
    } catch {
      // Never print the value. It can contain the note's words.
      assertionFailure("Unexpected \(type) from the editor")
      return nil
    }
  }
  private func apply(_ parts: [String: Any]) {
    for (name, value) in parts {
      switch name {
      case "note": if let next = read(NoteInfo.self, value) { note = next }
      case "statistics": statistics = read(Statistics.self, value) ?? statistics
      case "flags": flags = read(Flags.self, value) ?? flags
      case "outline": outline = read([OutlineItem].self, value) ?? []
      case "section": section = value as? Int ?? -1
      case "commands": states = read([String: CommandState].self, value) ?? states
      case "table": inTable = value as? Bool ?? false
      case "search": search = read(SearchState.self, value) ?? search
      case "link": link = value as? String
      case "appearanceScopes": appearanceScopes = read([String: Appearance].self, value) ?? appearanceScopes
      case "appearance": appearance = read(Appearance.self, value) ?? appearance
      case "colors": colors = read(Colors.self, value)
      default: break
      }
    }
    stateChanged()
  }
}
