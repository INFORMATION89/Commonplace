/// The editor works with "\n" only. These keep the file's own line breaks
/// everywhere the user did not type (D-018).
///
/// Everything here works on UTF-8 bytes: Swift's `String` treats "\r\n" as one
/// character and calls differently encoded accents equal.
enum LineEndings {
    private static let cr = UInt8(ascii: "\r")
    private static let lf = UInt8(ascii: "\n")

    /// The text as the editor holds it.
    static func forEditor(_ text: String) -> String {
        guard text.utf8.contains(cr) else { return text }
        return String(decoding: editorBytes(Array(text.utf8)), as: UTF8.self)
    }

    /// The text to save: `original` with only the part the user changed
    /// replaced. Unchanged text keeps its exact bytes.
    static func forFile(original: String, edited: String) -> String {
        if !original.utf8.contains(cr) { return forEditor(edited) }
        let file = Array(original.utf8)
        let before = editorBytes(file)
        let after = editorBytes(Array(edited.utf8))
        if before == after { return original }

        let shortest = min(before.count, after.count)
        var prefix = 0
        while prefix < shortest && before[prefix] == after[prefix] { prefix += 1 }

        var suffix = 0
        while suffix < shortest - prefix
            && before[before.count - 1 - suffix] == after[after.count - 1 - suffix]
        {
            suffix += 1
        }

        let lineBreak = mainBreak(file)
        let inserted = after[prefix..<(after.count - suffix)].flatMap { $0 == lf ? lineBreak : [$0] }
        let head = Array(file[..<originalIndex(file, prefix)])
        let tail = Array(file[originalIndex(file, before.count - suffix)...])
        return String(decoding: join(join(head, inserted), tail), as: UTF8.self)
    }

    private static func editorBytes(_ bytes: [UInt8]) -> [UInt8] {
        var result: [UInt8] = []
        result.reserveCapacity(bytes.count)
        var index = 0
        while index < bytes.count {
            if bytes[index] == cr {
                result.append(lf)
                index += isCrLf(bytes, index) ? 2 : 1
            } else {
                result.append(bytes[index])
                index += 1
            }
        }
        return result
    }

    // A "\r" meeting a "\n" would merge two breaks into one. Adding a "\r"
    // between them keeps both without touching any other break.
    private static func join(_ left: [UInt8], _ right: [UInt8]) -> [UInt8] {
        left.last == cr && right.first == lf ? left + [cr] + right : left + right
    }

    private static func isCrLf(_ bytes: [UInt8], _ index: Int) -> Bool {
        bytes[index] == cr && index + 1 < bytes.count && bytes[index + 1] == lf
    }

    private static func originalIndex(_ original: [UInt8], _ editorIndex: Int) -> Int {
        var index = 0
        for _ in 0..<editorIndex {
            index += isCrLf(original, index) ? 2 : 1
        }
        return index
    }

    private static func mainBreak(_ bytes: [UInt8]) -> [UInt8] {
        var crlfCount = 0
        var lfCount = 0
        var crCount = 0
        var index = 0
        while index < bytes.count {
            if isCrLf(bytes, index) {
                crlfCount += 1
                index += 2
                continue
            }
            if bytes[index] == lf { lfCount += 1 }
            if bytes[index] == cr { crCount += 1 }
            index += 1
        }
        if crlfCount > 0 && crlfCount >= lfCount && crlfCount >= crCount { return [cr, lf] }
        return crCount > lfCount ? [cr] : [lf]
    }
}
