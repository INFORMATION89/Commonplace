/// Which font list's preview is current, and what was there before it. A newer list carries the current preview
/// on only when it opened on the same scope, role and note; otherwise the older one is put back first.
struct FontPreviews {
    struct Target: Equatable {
        let scope: String
        let role: String
        /// The open note's session, or nil without a library.
        let session: String?
    }

    struct Preview {
        let id: Int
        let target: Target
        /// The font before any list previewed another, and whether the scope set it itself.
        let font: String
        let own: Bool
        /// A font was sent since, so the page may not show the original.
        fileprivate(set) var changed: Bool
    }

    private(set) var current: Preview?
    private var count = 0
    /// Values waiting for the page, by "preview/scope/role/property". Only the newest of each is kept.
    var pending: [String: [String: Any]] = [:]

    /// Starts a list's preview. `replaced` is the preview it could not carry on, to be put back and ended.
    mutating func begin(_ target: Target, font: String, own: Bool) -> (preview: Preview, replaced: Preview?) {
        count += 1
        var preview = Preview(id: count, target: target, font: font, own: own, changed: false)
        var replaced = current
        // What the preview taken over still has waiting would reach the page after its font was put back.
        if let old = current { pending = pending.filter { !$0.key.hasPrefix("\(old.id)/") } }
        if let old = current, old.target == target {
            preview = Preview(id: count, target: target, font: old.font, own: old.own, changed: old.changed)
            replaced = nil
        }
        current = preview
        return (preview, replaced)
    }

    /// Whether `id` is still the current preview, which may then send a font. It is marked as changed.
    mutating func change(_ id: Int?) -> Bool {
        guard let id, current?.id == id else { return false }
        current?.changed = true
        return true
    }

    /// Ends `id` if it is still the current one: a list ends only its own preview, and ending twice is harmless.
    mutating func end(_ id: Int?) -> Bool {
        guard let id, current?.id == id else { return false }
        current = nil
        return true
    }
}
