import Foundation

/// The app's side of the page, over the web view: the calls of docs/specs/EDITOR_HOST.md.
/// A call that is not answered in time returns nil, which the notes model treats as a page that has stopped.
@MainActor final class WebTransport: EditorPage {
  private let model: EditorModel
  /// Starts the page again; set once the window exists.
  var reload: () -> Void
  init(model: EditorModel, reload: @escaping () -> Void) {
    self.model = model
    self.reload = reload
  }

  /// The call's reply, or nil if there was none within `AppConfig.pageAnswer`. A reply that comes later is dropped.
  /// Where a call's time to answer starts: at the call (quit, saving, closing: these never wait longer than `pageAnswer`
  /// in all, ready page or not) or, for opening a note, when the page has loaded (a slow start is not a silent page).
  private enum Patience { case fromCall, fromReady }
  private func call(_ name: String, _ value: [String: Any], patience: Patience = .fromCall) async -> Any? {
    let model = model
    let reply: Reply = await withCheckedContinuation { done in
      let once = Once(done)
      Task { @MainActor in
        await model.untilReady()
        once.finish(Reply(value: await model.call(name, value)))
      }
      Task { @MainActor in
        if patience == .fromReady { await model.untilReady() }
        try? await Task.sleep(for: AppConfig.pageAnswer)
        once.finish(Reply(value: nil))
      }
      // A page that never loads is given up on after `pageLoad` even for a call that waits for it.
      if patience == .fromReady {
        Task { @MainActor in
          try? await Task.sleep(for: AppConfig.pageLoad)
          once.finish(Reply(value: nil))
        }
      }
    }
    return reply.value
  }
  private struct Reply: @unchecked Sendable { let value: Any? }

  /// Answers a continuation the first time it is asked to, and ignores everything after.
  @MainActor private final class Once {
    private var done: CheckedContinuation<Reply, Never>?
    init(_ done: CheckedContinuation<Reply, Never>) { self.done = done }
    func finish(_ reply: Reply) {
      done?.resume(returning: reply)
      done = nil
    }
  }

  private func object(_ place: Place?) -> Any {
    guard let place else { return NSNull() }
    var plain: [String: Any] = ["head": place.head]
    if let top = place.top { plain["top"] = ["from": top.from, "offset": top.offset] }
    return plain
  }

  private func object(_ leaving: Leaving?) -> Any {
    guard let leaving else { return NSNull() }
    return ["session": leaving.session, "revision": leaving.revision, "title": leaving.title]
  }

  private func object(_ notebook: NotebookColors?) -> Any {
    guard let notebook else { return NSNull() }
    return ["cover": notebook.cover, "band": notebook.band]
  }

  private func answer(_ reply: Any?, session: String, opened: Bool) -> PageAnswer {
    guard let reply = reply as? [String: Any] else { return reply as? Bool == true && !opened ? .ready : .silent }
    if reply["behind"] as? Bool == true { return .behind }
    return reply["session"] as? String == session && reply["revision"] as? Int == 0 ? .ready : .silent
  }

  func open(_ request: OpenRequest) async -> PageAnswer {
    let reply = await call("open", ["session": request.session, "id": request.id, "title": request.title, "text": request.text,
      "hash": request.hash, "looks": request.looks, "place": object(request.place), "leaving": object(request.leaving),
      // This app completes repeating tasks itself, so the page asks instead of checking the box (EDITOR_HOST.md).
      "completes": true, "tasks": true, "paper": request.paper ?? NSNull(), "strong": request.strong,
      "notebook": object(request.notebook), "mentions": request.mentions],
      patience: .fromReady)
    return answer(reply, session: request.session, opened: true)
  }

  func take(session: String) async -> Taken? {
    guard let reply = await call("take", ["session": session]) as? [String: Any], reply["session"] as? String == session,
      let revision = reply["revision"] as? Int, let text = reply["text"] as? String
    else { return nil }
    var place: Place?
    if let at = reply["place"] as? [String: Any], let head = at["head"] as? Int {
      let top = (at["top"] as? [String: Any]).flatMap { top in
        (top["from"] as? Int).flatMap { from in (top["offset"] as? Double).map { Place.Anchor(from: from, offset: $0) } }
      }
      place = Place(head: head, top: top)
    }
    return Taken(revision: revision, text: text, looks: reply["looks"] as? String, place: place, title: reply["title"] as? String)
  }

  func saved(session: String, revision: Int, id: String, hash: String, text: String?) async {
    var value: [String: Any] = ["session": session, "revision": revision, "id": id, "hash": hash]
    if let text { value["text"] = text }
    _ = await call("saved", value)
  }

  func adopt(session: String, id: String, title: String, hash: String) async {
    _ = await call("adopt", ["session": session, "id": id, "title": title, "hash": hash])
  }

  func found(session: String, request: Int, notes: [MentionHit]) async {
    _ = await call("found", ["session": session, "request": request,
      "notes": notes.map { ["id": $0.id, "title": $0.title, "where": $0.place] }])
  }
  func mentioned(session: String, request: Int, id: String, title: String) async {
    _ = await call("mentioned", ["session": session, "request": request, "id": id, "title": title])
  }
  func titles(session: String, titles: [String: String?]) async {
    _ = await call("titles", ["session": session, "titles": titles.mapValues { $0.map { $0 as Any } ?? NSNull() }])
  }

  func close(session: String, leaving: Leaving?) async -> PageAnswer {
    answer(await call("close", ["session": session, "leaving": object(leaving)]), session: session, opened: false)
  }

  func attached(request: Int, link: String?, message: String?) async {
    _ = await call("attached", ["request": request, "link": link ?? NSNull(), "message": message ?? NSNull()])
  }

  func focusTitle() async { _ = await call("focusTitle", [:]) }

  func revealTask(session: String, line: Int, text: String) async -> Bool {
    await call("revealTask", ["session": session, "line": line, "text": text]) as? String == "shown"
  }

  func setPaper(session: String, paper: String?, strong: Bool) async {
    _ = await call("paper", ["session": session, "paper": paper ?? NSNull(), "strong": strong])
  }

  func setNotebook(session: String, notebook: NotebookColors?) async {
    _ = await call("notebook", ["session": session, "notebook": object(notebook)])
  }

  func setTaskLine(
    session: String, revision: Int, line: Int, text: String, replacement: String, undo: Bool, request: String?
  ) async -> TaskEdit {
    var value: [String: Any] = [
      "session": session, "revision": revision, "line": line, "text": text, "replacement": replacement, "undo": undo,
    ]
    if let request { value["request"] = request }
    switch await call("setTaskLine", value) {
    case is [String: Any]: return .changed
    case let answer as String: return answer == "expired" ? .expired : .refused
    default: return .unanswered
    }
  }

  func restart() { reload() }
}
