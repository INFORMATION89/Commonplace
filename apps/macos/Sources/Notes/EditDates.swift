import Darwin
import Foundation

/// Carries notes' last edited dates through sync (contract 9.12, D-145). A date belongs to a note's exact bytes. Each
/// device writes its own file of dates and reads everyone's. No note's text is ever touched.
///
/// Both steps run inside the sync's hold, off the main thread, each under one lease from
/// `LibraryGate.writeInHold`. Nothing here may fail a sync: whatever cannot be read is left alone.
struct EditDates: Sendable {
    let paths: AppPaths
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

    /// A file's size and date: while both are the same, its bytes are taken to be the same.
    struct Stamp: Codable, Equatable {
        var size: Int
        var modified: Double
    }

    private struct Cached: Codable {
        var stamp: Stamp
        let hash: String
    }

    /// This Mac's memory of the last sync. Losing it only costs time.
    private struct Cache: Codable {
        var notes: [String: Cached] = [:]
        var dates: [String: Stamp] = [:]
        /// Every note had a date and showed it: until a file changes, there is nothing to do.
        var settled = false
    }

    /// What is on the disk, from listing alone. No file is opened.
    private struct Look {
        let paths: [String]
        let notes: [String: Stamp]
        let cache: Cache
        let unchanged: Bool
    }

    nonisolated static func isDatesFile(_ path: String) -> Bool {
        path.hasPrefix(AppConfig.syncDatesFolder + "/")
    }

    /// The dates files here, by name.
    func stamps() -> [String: Stamp] {
        var found: [String: Stamp] = [:]
        for name in names() {
            found[name] = stamp("\(AppConfig.syncDatesFolder)/\(name)")
        }
        return found
    }

    /// Before a sync: a note whose bytes have no date anywhere gets this file's date, in this device's own file.
    /// True when that file was written, so this sync has it to send.
    @discardableResult func publish() -> Bool {
        guard let look = look(), !look.unchanged else { return false }
        joinCopies()
        let (cache, complete) = scan(look)
        store(cache)
        let known = shared()
        var added: [String: Date] = [:]
        for note in cache.notes.values where known[note.hash] == nil {
            let date = Date(timeIntervalSinceReferenceDate: note.stamp.modified)
            if date <= now { added[note.hash] = min(date, added[note.hash] ?? date) }
        }
        guard !added.isEmpty else { return false }
        let name = "\(device).json"
        var own: [String: Date] = [:]
        var damaged = false
        switch load(name) {
        case .keep: return false
        case .dates(let dates): own = dates
        case .damaged: damaged = true
        case .missing: break
        }
        // Old entries go only now, and only when every note could be read.
        if complete {
            let here = Set(cache.notes.values.map(\.hash))
            own = own.filter { here.contains($0.key) }
        }
        // A rebuilt file may come out as it was last sent, so it is not counted as one to send.
        return write(own.merging(added, uniquingKeysWith: min), to: name) && !damaged
    }

    /// After a sync: a note whose bytes have a date gets that date. False when nothing had changed. It is not
    /// marked done until every date is set, so a sync that was stopped, or a quit, is made up by the next one.
    @discardableResult func apply() -> Bool {
        guard let look = look(), !look.unchanged else { return false }
        joinCopies()
        let known = shared()
        var (cache, complete) = scan(look)
        var settled = complete
        for (path, note) in cache.notes {
            guard let date = known[note.hash] else {
                settled = false
                continue
            }
            let current = Date(timeIntervalSinceReferenceDate: note.stamp.modified)
            guard Self.seconds(current) != Self.seconds(date) else { continue }
            if (try? NoteStore.setFileDate(path, in: paths.library, date, ifHash: note.hash)) == true,
                let set = stamp(path)
            {
                cache.notes[path]?.stamp = set
            } else {
                settled = false
            }
        }
        cache.dates = stamps()
        cache.settled = settled && !cache.dates.keys.contains { $0.contains(AppConfig.syncCopyMark) }
        store(cache)
        return true
    }

    // MARK: The dates files

    private func names() -> [String] {
        guard NoteStore.isPlain(AppConfig.syncDatesFolder, in: paths.library) else { return [] }
        let folder = paths.library.appending(path: AppConfig.syncDatesFolder)
        let listed = try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))
        return (listed ?? []).filter { $0.hasSuffix(".json") && !$0.hasPrefix(".") }.sorted()
    }

    private func load(_ name: String) -> Loaded {
        let path = "\(AppConfig.syncDatesFolder)/\(name)"
        guard NoteStore.isPlain(path, in: paths.library) else { return .keep }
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

    @discardableResult private func write(_ dates: [String: Date], to name: String) -> Bool {
        let contents = Contents(
            format: AppConfig.syncDatesFormat,
            edited: dates.mapValues { Date(timeIntervalSince1970: Double(Self.seconds($0))).ISO8601Format() })
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(contents) else { return false }
        let path = "\(AppConfig.syncDatesFolder)/\(name)"
        return (try? NoteStore.writeSyncFile(path, in: paths.library, data)) != nil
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
            // The copy goes only once every date in it is in the original.
            guard case .dates(let written) = load(original),
                written.mapValues(Self.seconds) == joined.mapValues(Self.seconds)
            else { continue }
            try? NoteStore.removeSyncFile("\(AppConfig.syncDatesFolder)/\(name)", in: paths.library)
        }
    }

    // MARK: The notes

    private func stamp(_ path: String) -> Stamp? {
        // `lstat` on a plain string: the URL and attribute calls take many times longer over thousands of notes.
        var found = Darwin.stat()
        guard lstat(paths.library.path(percentEncoded: false) + "/" + path, &found) == 0 else { return nil }
        let time = found.st_mtimespec
        let modified = Double(time.tv_sec) + Double(time.tv_nsec) / 1_000_000_000
        return Stamp(
            size: Int(found.st_size), modified: modified - Date.timeIntervalBetween1970AndReferenceDate)
    }

    private func look() -> Look? {
        guard let files = try? NoteStore.noteFiles(in: paths.library) else { return nil }
        let cache = SyncFile.load(Cache.self, from: paths.syncDatesCache) ?? Cache()
        var notes: [String: Stamp] = [:]
        for path in files { notes[path] = stamp(path) }
        let unchanged =
            cache.settled && notes.count == files.count && notes == cache.notes.mapValues(\.stamp)
            && stamps() == cache.dates
        return Look(paths: files, notes: notes, cache: cache, unchanged: unchanged)
    }

    /// Every note file with its stamp and the hash of its bytes, and whether all could be read. A file whose size
    /// and date are as last seen is not read again.
    private func scan(_ look: Look) -> (Cache, complete: Bool) {
        var cache = Cache()
        for (path, stamp) in look.notes {
            if let before = look.cache.notes[path], before.stamp == stamp {
                cache.notes[path] = before
            } else if let data = try? Data(contentsOf: paths.library.appending(path: path)) {
                cache.notes[path] = Cached(stamp: stamp, hash: Digest.hex(data))
            }
        }
        cache.dates = stamps()
        return (cache, cache.notes.count == look.paths.count)
    }

    private func store(_ cache: Cache) { try? SyncFile.store(cache, to: paths.syncDatesCache) }

    private static func seconds(_ date: Date) -> Int { Int(date.timeIntervalSince1970.rounded(.down)) }
}
