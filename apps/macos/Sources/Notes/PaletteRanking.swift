import CommonplaceCore
import Foundation

/// One thing the command palette can run. It is read from a menu item, so the name, the shortcut and whether it can be used
/// right now are the menu's own; nothing is listed by hand.
struct PaletteCommand: Equatable, Identifiable {
    /// Unique among the commands (the menu path and the title).
    let id: String
    var title: String
    /// The menu it lives in ("File", "View › Focus"), shown beside the name and searched too.
    var menu: String
    var shortcut: String
    var symbol: String?
    /// What the menu's own check says. A command that cannot be used is never shown.
    var isEnabled: Bool
}

/// A row of the palette.
enum PaletteItem: Equatable, Identifiable {
    case note(NoteHit)
    case command(PaletteCommand)

    var id: String {
        switch self {
        case .note(let hit): "note." + hit.meta.id
        case .command(let command): "command." + command.id
        }
    }
}

struct PaletteSection: Equatable, Identifiable {
    let title: String
    let items: [PaletteItem]
    var id: String { title }
}

/// Ranking and grouping for the palette. Pure, so it is tested without a window.
enum PaletteRanking {
    /// The commands that can be used now, in menu order.
    static func available(_ commands: [PaletteCommand]) -> [PaletteCommand] {
        commands.filter(\.isEnabled)
    }

    /// Words and accents and case do not matter.
    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    static func words(_ query: String) -> [String] {
        fold(query).split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// How well `text` fits every word typed: 0 is the same text, then starts with it, then a word starts with it, then it
    /// is inside. Nil when a word is missing.
    static func score(_ query: [String], in text: String) -> Int? {
        guard !query.isEmpty else { return nil }
        let folded = fold(text)
        guard query.allSatisfy({ folded.contains($0) }) else { return nil }
        let joined = query.joined(separator: " ")
        if folded == joined { return 0 }
        if folded.hasPrefix(joined) { return 1 }
        let starts = folded.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        if query.allSatisfy({ word in starts.contains { $0.hasPrefix(word) } }) { return 2 }
        return 3
    }

    /// Below every title match: a note that holds the words only in its text.
    static let bodyScore = 10
    /// A command found only through its menu's name.
    static let menuScore = 5

    /// Notes by how well their name fits (the core's own order, newest first, inside one level), then the ones found only
    /// in their text. `notes` are the core's search hits for the same words.
    static func rankNotes(_ query: String, _ notes: [NoteHit]) -> [(hit: NoteHit, score: Int)] {
        let typed = words(query)
        let scored = notes.enumerated().map { index, hit -> (hit: NoteHit, score: Int, index: Int) in
            (hit, score(typed, in: hit.meta.title) ?? bodyScore, index)
        }
        return scored.sorted { ($0.score, $0.index) < ($1.score, $1.index) }.map { ($0.hit, $0.score) }
    }

    static func rankCommands(_ query: String, _ commands: [PaletteCommand]) -> [(
        command: PaletteCommand, score: Int
    )] {
        let typed = words(query)
        let scored = available(commands).enumerated().compactMap {
            index, command -> (command: PaletteCommand, score: Int, index: Int)? in
            if let own = score(typed, in: command.title) { return (command, own, index) }
            if score(typed, in: command.menu + " " + command.title) != nil {
                return (command, menuScore, index)
            }
            return nil
        }
        return scored.sorted { ($0.score, $0.index) < ($1.score, $1.index) }.map { ($0.command, $0.score) }
    }

    /// What typing shows: Notes and Commands, the section holding the best match first, so the first row is the best match.
    static func results(
        query: String, notes: [NoteHit], commands: [PaletteCommand], noteLimit: Int, commandLimit: Int
    )
        -> [PaletteSection]
    {
        let foundNotes = rankNotes(query, notes).prefix(noteLimit)
        let foundCommands = rankCommands(query, commands).prefix(commandLimit)
        var sections: [(best: Int, order: Int, section: PaletteSection)] = []
        if let best = foundNotes.first?.score {
            sections.append(
                (best, 0, PaletteSection(title: "Notes", items: foundNotes.map { .note($0.hit) })))
        }
        if let best = foundCommands.first?.score {
            sections.append(
                (
                    best, 1,
                    PaletteSection(title: "Commands", items: foundCommands.map { .command($0.command) })
                ))
        }
        return sections.sorted { ($0.best, $0.order) < ($1.best, $1.order) }.map(\.section)
    }

    /// What an empty field shows: the notes last opened, then the commands that fit now (the first ones in menu order).
    static func suggestions(recent: [NoteHit], commands: [PaletteCommand], commandLimit: Int)
        -> [PaletteSection]
    {
        var sections: [PaletteSection] = []
        if !recent.isEmpty {
            sections.append(PaletteSection(title: "Recent", items: recent.map { .note($0) }))
        }
        let fit = available(commands).prefix(commandLimit)
        if !fit.isEmpty {
            sections.append(PaletteSection(title: "Suggested", items: fit.map { .command($0) }))
        }
        return sections
    }
}

/// The notes opened lately, newest first. Kept in memory for this run only: the person's reading history is never written.
struct RecentNotes: Equatable {
    private(set) var ids: [String] = []
    /// How many are shown. A few more are remembered, so notes that are deleted do not empty the list.
    let limit: Int

    init(limit: Int) { self.limit = limit }

    mutating func opened(_ id: String) {
        guard ids.first != id else { return }
        ids.removeAll { $0 == id }
        ids.insert(id, at: 0)
        if ids.count > 4 * limit { ids.removeLast(ids.count - 4 * limit) }
    }

    mutating func forget(_ id: String) { ids.removeAll { $0 == id } }

    /// The notes opened, newest first, that still exist; the newest notes of the library fill what is left (so the list is
    /// useful on the first run, before anything was opened).
    func hits(in notes: [NoteHit]) -> [NoteHit] {
        let byID = Dictionary(notes.map { ($0.meta.id, $0) }, uniquingKeysWith: { first, _ in first })
        var shown = ids.compactMap { byID[$0] }.prefix(limit).map { $0 }
        for hit in notes where shown.count < limit && !shown.contains(where: { $0.meta.id == hit.meta.id }) {
            shown.append(hit)
        }
        return shown
    }
}
