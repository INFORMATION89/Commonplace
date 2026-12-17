import Foundation
import XCTest

final class LineEndingsTests: XCTestCase {
    private func forFile(_ original: String, _ edited: String) -> [UInt8] {
        Array(LineEndings.forFile(original: original, edited: edited).utf8)
    }

    func testUnchangedTextKeepsItsExactBytes() {
        for original in ["a\r\nb\r\nc\r\n", "a\nb\r\nc\rd", "", "e\u{301}\r\n"] {
            XCTAssertEqual(forFile(original, LineEndings.forEditor(original)), Array(original.utf8))
        }
    }

    func testOnlyTheEditedPartChanges() {
        let cases = [
            ("a\r\nb\r\n", "a\nbee\n", "a\r\nbee\r\n"),
            ("a\nb\n", "a\nb\nc\n", "a\nb\nc\n"),
            ("a\r\nb\nc\r\nd", "a\nb\ncc\nd", "a\r\nb\ncc\r\nd"),
            ("", "one\ntwo", "one\ntwo"),
            ("x\r\ny", "x\n\ny", "x\r\n\r\ny"),
            ("a\r\nb", "ab", "ab"),
            ("a\rX\nb\r\nc\nd", "a\n\nb\nc\nd", "a\r\r\nb\r\nc\nd"),
            // The same letter encoded differently is an edit.
            ("\u{e9}\r\n", "e\u{301}\n", "e\u{301}\r\n"),
        ]
        for (original, edited, expected) in cases {
            XCTAssertEqual(forFile(original, edited), Array(expected.utf8), "\(Array(original.utf8))")
        }
    }

    func testTheSavedTextAlwaysShowsAsWhatWasTyped() {
        var generator = SeededGenerator(state: 1)
        let alphabet: [Character] = ["a", "b", "\r", "\n"]
        func next() -> String {
            var text = String.UnicodeScalarView()
            for _ in 0..<Int.random(in: 0..<10, using: &generator) {
                text.append(contentsOf: alphabet.randomElement(using: &generator)!.unicodeScalars)
            }
            return String(text)
        }

        for run in 0..<5000 {
            let original = next()
            let edited = LineEndings.forEditor(next())
            let saved = LineEndings.forFile(original: original, edited: edited)
            XCTAssertEqual(Array(LineEndings.forEditor(saved).utf8), Array(edited.utf8), "run \(run)")
        }
    }
}

private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
