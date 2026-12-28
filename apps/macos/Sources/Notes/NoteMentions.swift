// Note mentions: the app's side of the page's "find", "mention", "titles" and "openNote" (docs/specs/EDITOR_HOST.md).
// Finding, showing and opening write nothing. The one write is the target's id line, before a mention is inserted.
import CommonplaceCore
import Foundation

/// One note the list of a mention offers.
struct MentionHit: Equatable, Sendable {
    let id: String
    let title: String
    /// Its section and notebook, so notes with one name can be told apart.
    let place: String
}

/// One row of the page's open list, which the app draws.
struct MentionRow: Decodable, Equatable, Sendable {
    let id: String
    let title: String
    let place: String
    enum CodingKeys: String, CodingKey {
        case id, title
        case place = "where"
    }
}

/// What the page asks about mentions. Every case names the session it came from.
enum MentionRequest: Equatable, Sendable {
    case find(session: String, request: Int, query: String)
    case mention(session: String, request: Int, id: String)
    case titles(session: String, ids: [String])
    case open(session: String, id: String)
    case openNamed(session: String, name: String)
}

/// What the open page has been told about the notes it mentions.
struct MentionState {
    /// The library's listing while a list of matches is being narrowed.
    var listed: [NoteHit]?
    /// The note the ids were asked for. A new note starts again.
    var session: String?
    var asked: Set<String> = []
    var told: [String: String?] = [:]
}

extension NotesModel {
    static let looseNotes = "Loose Notes"

    func pageMention(_ request: MentionRequest) {
        Task { await answerMention(request) }
    }

    func answerMention(_ request: MentionRequest) async {
        // Choosing a note can write its id line, so it goes ahead of an automatic sync (contract 9.4).
        if case .mention = request { await goFirst() }
        await enqueue {
            switch request {
            case .find(let session, let request, let query):
                await self.findMentions(session: session, request: request, query: query)
            case .mention(let session, let request, let id):
                await self.insertMention(session: session, request: request, id: id)
            case .titles(let session, let ids):
                guard self.openSession == session else { return }
                if self.mentions.session != session {
                    self.mentions = MentionState(session: session)
                }
                // The id is text from a note: only a UUID, and only ever compared with the notes there are.
                self.mentions.asked.formUnion(ids.filter { UUID(uuidString: $0) != nil })
                for id in ids { self.mentions.told[id] = nil }
                await self.tellMentionTitles()
            case .open, .openNamed: break
            }
        }
        // Opening is a jump of its own, so Back returns to the place left.
        switch request {
        case .open(let session, let id):
            await openMention(session: session) { $0.filter { self.sameID($0.meta.id, id) } }
        case .openNamed(let session, let name):
            await openMention(session: session, named: name) {
                $0.filter { $0.meta.title.compare(name, options: [.caseInsensitive]) == .orderedSame }
            }
        default: break
        }
    }

    private func sameID(_ a: String, _ b: String) -> Bool {
        UUID(uuidString: a).map { $0 == UUID(uuidString: b) } ?? false
    }

    private func openMention(
        session: String, named name: String? = nil, _ pick: @escaping ([NoteHit]) -> [NoteHit]
    ) async {
        guard openSession == session, let listed = try? store.search("") else { return }
        let found = pick(listed)
        guard let hit = found.first, name == nil || found.count == 1 else {
            let title =
                name.map {
                    found.isEmpty ? "No note is named “\($0)”" : "More than one note is named “\($0)”"
                }
                ?? "That note is not in your library"
            notice = Notice(kind: .info, title: title, message: "")
            return
        }
        guard hit.meta.id != openID else { return }
        await jumpToNote(hit.meta.id)
    }

    private func findMentions(session: String, request: Int, query: String) async {
        guard openSession == session else { return }
        // Read once as the list opens, not at each letter.
        if query.isEmpty || mentions.listed == nil { mentions.listed = try? store.search("") }
        guard let listed = mentions.listed else { return }
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        let matches = listed.filter { hit in
            hit.meta.id != openID && words.allSatisfy { hit.meta.title.localizedStandardContains($0) }
        }
        let starts = { (hit: NoteHit) in
            hit.meta.title.range(of: query, options: [.anchored, .caseInsensitive, .diacriticInsensitive])
                != nil
        }
        let notes = (matches.filter(starts) + matches.filter { !starts($0) })
            .prefix(AppConfig.mentionMatches)
            .map {
                let place = NoteFolders(path: $0.meta.path).line
                return MentionHit(
                    id: $0.meta.id, title: $0.meta.title,
                    place: place.isEmpty ? Self.looseNotes : place)
            }
        await page.found(session: session, request: request, notes: notes)
    }

    /// The target gets its id first; the page is told to insert only when it has one and the note asking is still open.
    private func insertMention(session: String, request: Int, id: String) async {
        guard openSession == session, let listed = try? store.search(""),
            let meta = listed.first(where: { sameID($0.meta.id, id) })?.meta, meta.id != openID
        else { return }
        if !meta.hasStableId {
            guard !refusedWhileHeld(), await writeID(of: meta.id, for: .mention) else { return }
        }
        guard openSession == session else { return }
        await page.mentioned(session: session, request: request, id: meta.id, title: meta.title)
    }

    /// Sends the titles that changed since the page last heard. Display only: nothing is written.
    func tellMentionTitles() async {
        guard let session = openSession, mentions.session == session, !mentions.asked.isEmpty,
            let listed = try? store.search("")
        else { return }
        var changed: [String: String?] = [:]
        for id in mentions.asked {
            let title = listed.first { sameID($0.meta.id, id) }?.meta.title
            if mentions.told[id] != .some(title) {
                mentions.told[id] = .some(title)
                changed[id] = title
            }
        }
        if !changed.isEmpty { await page.titles(session: session, titles: changed) }
    }
}

/// What lists, task rows and stickies show for a mention: the words saved in it, never the address.
enum MentionWords {
    static func shown(_ text: String) -> String {
        guard text.contains("](commonplace:note/") else { return text }
        // A preview can be cut off inside the address.
        return String(text.replacing(link) { plain($0.output.1) })
    }

    private static var link: Regex<(Substring, Substring)> {
        #/\[((?:\\.|[^\\\]])*)\]\(commonplace:note/[0-9a-fA-F-]*(?:\)|…?$)/#
    }

    /// `typed` with the link put back round each mention of `source` that it still holds. A mention in the unchanged
    /// start or end keeps its place. One in the changed middle keeps its link only if its words are there exactly once
    /// in the whole title, before and after, and in the middle both times. Anything else stays as the plain words typed, so a link never moves to another occurrence.
    static func restored(_ typed: String, from source: String) -> String {
        let shownSource = shown(source)
        guard shownSource != source else { return typed }
        // Whole characters, so an emoji or an accent is never split.
        let old = Array(shownSource)
        let new = Array(typed)
        var mentions: [(at: Range<Int>, link: Substring)] = []
        var from = source.startIndex
        var before = ""
        for found in source.matches(of: Self.link) {
            before += shown(String(source[from..<found.range.lowerBound]))
            from = found.range.upperBound
            let label = plain(found.output.1)
            let start = before.count
            before += label
            guard before.count <= old.count, start <= before.count, String(old[start..<before.count]) == label
            else { continue }
            mentions.append((start..<before.count, source[found.range]))
        }
        // Where one edit starts and ends can be read two ways when text repeats ("Ana Ana" to "Ana"). Both are
        // tried, and a link stays only where they agree.
        let spans = mentions.map(\.at)
        let first = places(spans, old, new)
        let second = places(spans.map { mirrored($0, old.count) }, old.reversed(), new.reversed())
            .map { $0.map { mirrored($0, new.count) } }
        var result = new.map(String.init)
        var end = new.count
        // From the end, so the earlier places still hold.
        for index in mentions.indices.reversed() {
            guard let at = first[index], at == second[index], at.upperBound <= end else { continue }
            result.replaceSubrange(at, with: [String(mentions[index].link)])
            end = at.lowerBound
        }
        return result.joined()
    }

    private static func mirrored(_ range: Range<Int>, _ count: Int) -> Range<Int> {
        count - range.upperBound..<count - range.lowerBound
    }

    /// Where each of `spans` in `old` stands in `new`, taking the unchanged start as long as it goes and then the end.
    private static func places(_ spans: [Range<Int>], _ old: [Character], _ new: [Character]) -> [Range<Int>?]
    {
        let limit = min(old.count, new.count)
        var start = 0
        while start < limit, old[start] == new[start] { start += 1 }
        // Neither boundary cuts through a mention.
        for span in spans where span.lowerBound < start && start < span.upperBound { start = span.lowerBound }
        var tail = 0
        while tail < limit - start, old[old.count - 1 - tail] == new[new.count - 1 - tail] { tail += 1 }
        for span in spans where span.lowerBound < old.count - tail && old.count - tail < span.upperBound {
            tail = old.count - span.upperBound
        }
        let typed = start..<new.count - tail
        return spans.map { span in
            if span.upperBound <= start { return span }
            if span.lowerBound >= old.count - tail {
                return span.lowerBound + new.count - old.count..<span.upperBound + new.count - old.count
            }
            let words = old[span]
            let found = { (text: [Character]) in
                text.indices.filter { $0 + words.count <= text.count && text[$0..<$0 + words.count] == words }
            }
            // Once in the whole title, not only in the middle: else it could move onto a twin just outside it.
            let now = found(new)
            guard found(old).count == 1, now.count == 1, typed.contains(now[0]),
                typed.upperBound >= now[0] + words.count
            else { return nil }
            let at = now[0]..<now[0] + words.count
            // No letter may touch it that did not before.
            let joins = { (next: Character?, was: Character?) in
                next.map { ($0.isLetter || $0.isNumber) && $0 != was } ?? false
            }
            if joins(new[..<at.lowerBound].last, old[..<span.lowerBound].last) { return nil }
            if joins(new[at.upperBound...].first, old[span.upperBound...].first) { return nil }
            return at
        }
    }

    /// The label without its backslashes, and with the task marks it saves as numbers written out again.
    private static func plain(_ label: Substring) -> String {
        var words = String(label)
        for mark in ["📅", "⏰", "🔁", "✅"] {
            words = words.replacingOccurrences(of: "&#\(mark.unicodeScalars.first!.value);", with: mark)
        }
        return words.replacing(#/\\([!-\/:-@\[-`{-~])/#) { String($0.output.1) }
    }
}
