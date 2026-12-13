//! Read-only text helpers behind the note list and search (decision D-042).
//!
//! Nothing here touches the disk, keeps state or logs. The functions take text
//! and return text; display changes never reach the file.

use crate::config::{PREVIEW_MAX_CHARS, PREVIEW_MAX_LINES};

/// The note text without a byte-order mark and without its opening `---` block.
/// A block that never closes is not front matter, so the text is kept whole.
pub fn body(text: &str) -> &str {
    let text = text.strip_prefix('\u{FEFF}').unwrap_or(text);
    if !(text.starts_with("---\n") || text.starts_with("---\r\n")) {
        return text;
    }
    let mut offset = text.find('\n').map_or(text.len(), |i| i + 1);
    for line in text[offset..].split_inclusive('\n') {
        offset += line.len();
        let content = line.trim_end_matches(['\n', '\r']);
        if content == "---" || content == "..." {
            return &text[offset..];
        }
    }
    text
}

/// Every whitespace-separated word of `query` must appear in the title or the
/// body, ignoring case. An empty query matches everything.
pub fn matches(title: &str, text: &str, query: &str) -> bool {
    let words: Vec<String> = query.split_whitespace().map(str::to_lowercase).collect();
    if words.is_empty() {
        return true;
    }
    let haystack = format!("{}\n{}", title.to_lowercase(), body(text).to_lowercase());
    words.iter().all(|word| haystack.contains(word.as_str()))
}

/// The first line of the body that is not blank, a heading or a rule or fence,
/// with Markdown marks removed for display only.
pub fn preview(text: &str) -> String {
    for line in body(text).lines().take(PREVIEW_MAX_LINES) {
        let line = line.trim();
        if line.is_empty() || line.starts_with('#') || is_rule_or_fence(line) {
            continue;
        }
        let plain = plain(line);
        let plain = plain.trim();
        if !plain.is_empty() {
            return plain.chars().take(PREVIEW_MAX_CHARS).collect();
        }
    }
    String::new()
}

fn is_rule_or_fence(line: &str) -> bool {
    line.starts_with("```")
        || line.starts_with("~~~")
        || (line.len() >= 3
            && ['-', '*', '_']
                .iter()
                .any(|&c| line.chars().all(|x| x == c || x == ' ')))
}

fn plain(line: &str) -> String {
    let mut rest = line;
    loop {
        let before = rest;
        rest = rest.trim_start();
        if let Some(r) = rest.strip_prefix('>') {
            rest = r;
        }
        if let Some(r) = ["- ", "* ", "+ "]
            .iter()
            .find_map(|marker| rest.strip_prefix(marker))
        {
            rest = r;
        }
        let digits = rest.chars().take_while(char::is_ascii_digit).count();
        if digits > 0 {
            if let Some(r) = rest[digits..].strip_prefix(". ") {
                rest = r;
            }
        }
        for task in ["[ ] ", "[x] ", "[X] "] {
            if let Some(r) = rest.strip_prefix(task) {
                rest = r;
            }
        }
        if rest == before {
            break;
        }
    }
    let mut out = String::with_capacity(rest.len());
    let chars: Vec<char> = rest.chars().collect();
    let mut i = 0;
    while i < chars.len() {
        let c = chars[i];
        // [text](url) and ![alt](url) keep only the visible words.
        if c == '[' || (c == '!' && chars.get(i + 1) == Some(&'[')) {
            let open = if c == '!' { i + 1 } else { i };
            if let Some(close) = chars[open..].iter().position(|&x| x == ']') {
                let close = open + close;
                if chars.get(close + 1) == Some(&'(') {
                    if let Some(end) = chars[close..].iter().position(|&x| x == ')') {
                        out.extend(&chars[open + 1..close]);
                        i = close + end + 1;
                        continue;
                    }
                }
            }
        }
        if !matches!(c, '*' | '_' | '`' | '~') {
            out.push(c);
        }
        i += 1;
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn body_skips_the_id_block_only() {
        assert_eq!(body("---\nid: x\n---\nHello"), "Hello");
        assert_eq!(body("\u{FEFF}---\r\nid: x\r\n---\r\nHi"), "Hi");
        assert_eq!(body("---\nnever closed\nHello"), "---\nnever closed\nHello");
        assert_eq!(body("Plain"), "Plain");
    }

    #[test]
    fn matching_ignores_case_and_needs_every_word() {
        assert!(matches("Garden", "plant TOMATOES", "tomatoes garden"));
        assert!(!matches("Garden", "plant tomatoes", "tomatoes carrots"));
        assert!(matches("x", "y", "   "));
        assert!(matches("Ärger", "ÖL und STRASSE", "ärger öl"));
        assert!(matches("a", "Ünïcödé Ελλάδα", "ελλάδα"));
    }

    #[test]
    fn the_id_block_is_not_searchable() {
        assert!(!matches("Note", "---\nid: 1234abcd\n---\nbody", "1234abcd"));
        assert!(matches("Note", "---\nid: 1234abcd\n---\nbody", "body"));
    }

    #[test]
    fn preview_is_the_first_plain_line() {
        let text = "---\nid: x\n---\n# Title\n\n---\n- [ ] **Buy** _milk_ and `eggs`\nlater";
        assert_eq!(preview(text), "Buy milk and eggs");
        assert_eq!(
            preview("> 1. See [the site](http://a.b) ![pic](c.png)"),
            "See the site pic"
        );
        assert_eq!(preview("# only a heading"), "");
        assert_eq!(preview(""), "");
    }

    #[test]
    fn preview_is_limited_and_cuts_on_characters() {
        let long = "é".repeat(PREVIEW_MAX_CHARS + 50);
        assert_eq!(preview(&long).chars().count(), PREVIEW_MAX_CHARS);
    }

    #[test]
    fn preview_of_a_huge_note_reads_only_the_start() {
        let text = format!("{}word", "\n".repeat(PREVIEW_MAX_LINES + 5));
        assert_eq!(preview(&text), "");
    }
}
