import Foundation

/// Carries notes' last edited dates through sync (contract 9.12, D-145). A date belongs to a note's exact bytes. Each
/// device writes its own file of dates and reads everyone's. No note's text is ever touched.
///
/// Both steps run inside the sync's hold, and nothing here may fail a sync: whatever cannot be read is left alone.
@MainActor struct EditDates {
    let paths: AppPaths
    let store: NoteStore
    /// Names this device's own file. Not the device's name.
    let device: String
    private var now: Date { Date() }

    private struct Contents: Codable {
        var format: Int
        var edited: [String: String]
    }

    private enum Loaded {
        case missing
        case dates([String: Date])
        case damaged
        /// A newer format, or a file that cannot be read: never rewritten.
        case keep
    }

    private struct Cached: Codable, Equatable {
        let size: Int
        let modified: Double
        let hash: String
    }

    private struct Note {
        let path: String
        let date: Date
        let hash: String
    }

    nonisolated static func isDatesFile(_ path: String) -> Bool {
        path.hasPrefix(AppConfig.syncDatesFolder + "/")
    }

    /// Before a sync: a note whose bytes have no date anywhere gets this file's date, in this device's own file.
    func publish() {
        joinCopies()
        guard let (notes, complete) = scan() else { return }
        let known = shared()
        var added: [String: Date] = [:]
        for note in notes where known[note.hash] == nil && note.date <= now {
            added[note.hash] = min(note.date, added[note.hash] ?? note.date)
        }
        guard !added.isEmpty else { return }
        let name = "\(device).json"
        var own: [String: Date] = [:]
        switch load(name) {
        case .keep: return
        case .dates(let dates): own = dates
        case .missing, .damaged: break
        }
        // Old entries go only now, and only when every note could be read.
        if complete {
            let here = Set(notes.map(\.hash))
            own = own.filter { here.contains($0.key) }
        }
        write(own.merging(added, uniquingKeysWith: min), to: name)
    }

    /// After a sync: a note whose bytes have a date gets that date.
    func apply() {
        joinCopies()
        let known = shared()
        guard !known.isEmpty, let (notes, _) = scan() else { return }
        for note in notes {
            guard let date = known[note.hash], Self.seconds(note.date) != Self.seconds(date) else { continue }
            try? store.setFileDate(note.path, date, ifHash: note.hash)
        }
    }

    // MARK: The dates files

    private var folder: URL { paths.library.appending(path: AppConfig.syncDatesFolder) }

    private func names() -> [String] {
        guard store.isPlain(AppConfig.syncDatesFolder) else { return [] }
        let listed = try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))
        return (listed ?? []).filter { $0.hasSuffix(".json") && !$0.hasPrefix(".") }.sorted()
    }

    private func load(_ name: String) -> Loaded {
        let path = "\(AppConfig.syncDatesFolder)/\(name)"
        guard store.isPlain(path) else { return .keep }
        let file = paths.library.appending(path: path)
        guard FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) else {
            return .missing
        }
        guard let data = try? Data(contentsOf: file) else { return .keep }
        struct Head: Decodable { let format: Int }
        if let head = try? JSONDecoder().decode(Head.self, from: data),
            head.format > AppConfig.syncDatesFormat
        {
            return .keep
        }
        guard let contents = try? JSONDecoder().decode(Contents.self, from: data),
            contents.format == AppConfig.syncDatesFormat
        else { return .damaged }
        return .dates(contents.edited.compactMapValues { try? Date($0, strategy: .iso8601) })
    }

    /// Every device's dates together: the earlier of two, and none from the future.
    private func shared() -> [String: Date] {
        var all: [String: Date] = [:]
        for name in names() {
            guard case .dates(let dates) = load(name) else { continue }
            all.merge(dates.filter { $0.value <= now }, uniquingKeysWith: min)
        }
        return all
    }

    private func write(_ dates: [String: Date], to name: String) {
        let contents = Contents(
            format: AppConfig.syncDatesFormat,
            edited: dates.mapValues { Date(timeIntervalSince1970: Double(Self.seconds($0))).ISO8601Format() })
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(contents) else { return }
        try? store.writeSyncFile("\(AppConfig.syncDatesFolder)/\(name)", data)
    }

    /// Only a copied Mac or a restored backup makes two writers of one file. Both are joined and the copy goes.
    private func joinCopies() {
        for name in names() {
            guard let mark = name.range(of: AppConfig.syncCopyMark), case .dates(let copied) = load(name)
            else {
                continue
            }
            let original = String(name[..<mark.lowerBound]) + ".json"
            var joined = copied
            switch load(original) {
            case .dates(let dates): joined.merge(dates, uniquingKeysWith: min)
            case .missing: break
            case .damaged, .keep: continue
            }
            write(joined, to: original)
            // The copy goes only once everything in it is in the original.
            guard case .dates(let written) = load(original), written.count == joined.count else { continue }
            try? store.removeSyncFile("\(AppConfig.syncDatesFolder)/\(name)")
        }
    }

    // MARK: The notes

    /// Every note file with its date and the hash of its bytes, and whether all could be read. A file whose size and
    /// date are as last seen is not read again. Losing the cache only costs time.
    private func scan() -> ([Note], complete: Bool)? {
        guard let files = try? store.noteFiles() else { return nil }
        let before = SyncFile.load([String: Cached].self, from: paths.syncDatesCache) ?? [:]
        var after: [String: Cached] = [:]
        var notes: [Note] = []
        for path in files {
            let file = paths.library.appending(path: path)
            guard
                let found = try? FileManager.default.attributesOfItem(
                    atPath: file.path(percentEncoded: false)),
                let size = found[.size] as? Int, let date = found[.modificationDate] as? Date
            else { continue }
            let modified = date.timeIntervalSinceReferenceDate
            var entry = before[path]
            if entry?.size != size || entry?.modified != modified {
                guard let data = try? Data(contentsOf: file) else { continue }
                entry = Cached(size: size, modified: modified, hash: Digest.hex(data))
            }
            guard let entry else { continue }
            after[path] = entry
            notes.append(Note(path: path, date: date, hash: entry.hash))
        }
        if after != before { try? SyncFile.store(after, to: paths.syncDatesCache) }
        return (notes, notes.count == files.count)
    }

    private static func seconds(_ date: Date) -> Int { Int(date.timeIntervalSince1970.rounded(.down)) }
}
