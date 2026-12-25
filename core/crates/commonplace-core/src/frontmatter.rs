//! The only frontmatter Commonplace reads or writes is the top-level `id:` and
//! `created:` keys. `created:` is written once, when a note is made.
//! Edits are text splices: every other byte is left exactly as it was.
//! No YAML library is needed for one top-level scalar.

use std::ops::Range;
use uuid::Uuid;

#[derive(Debug, PartialEq, Eq)]
pub enum IdState {
    /// An `id:` holding a UUID. The range covers the value inside `text`.
    Uuid(String, Range<usize>),
    /// An `id:` key owned by something else. It is never changed or duplicated.
    Foreign,
    /// No `id:` key, and one can be added safely.
    Missing,
    /// The opening block is not a plain key/value mapping; leave it alone.
    Unsupported,
}

struct Block<'a> {
    /// Offset in `text` where the first line inside the block starts.
    start: usize,
    /// The lines between the two `---` markers.
    body: &'a str,
    newline: &'static str,
}

fn find_block(text: &str) -> Option<Block<'_>> {
    let (newline, start) = if text.starts_with("---\r\n") {
        ("\r\n", 5)
    } else if text.starts_with("---\n") {
        ("\n", 4)
    } else {
        return None;
    };
    let mut offset = start;
    for line in text[start..].split_inclusive('\n') {
        let content = line.trim_end_matches(['\n', '\r']);
        if content == "---" || content == "..." {
            return Some(Block {
                start,
                body: &text[start..offset],
                newline,
            });
        }
        offset += line.len();
    }
    None
}

fn is_mapping(body: &str) -> bool {
    let first = body
        .lines()
        .find(|line| !line.trim().is_empty() && !line.trim_start().starts_with('#'));
    match first {
        None => true,
        Some(line) => {
            !line.starts_with([' ', '\t', '{', '[', '-', '?', '|', '>'])
                && (line.contains(": ") || line.trim_end().ends_with(':') || line.contains(":\t"))
        }
    }
}

/// Whether the text opens a front matter block (`---` on the first line) that is never closed. Adding an `id:` there would
/// stack a second block on top of text the person may have meant as a rule or a heading underline, so it is refused.
pub fn has_unclosed_block(text: &str) -> bool {
    (text.starts_with("---\r\n") || text.starts_with("---\n")) && find_block(text).is_none()
}

pub fn read_id(text: &str) -> IdState {
    let Some(block) = find_block(text) else {
        return IdState::Missing;
    };
    if !is_mapping(block.body) {
        return IdState::Unsupported;
    }
    let mut offset = block.start;
    for line in block.body.split_inclusive('\n') {
        let content = line.trim_end_matches(['\n', '\r']);
        let rest = ["id:", "\"id\":", "'id':"]
            .iter()
            .find_map(|key| content.strip_prefix(key));
        if let Some(rest) = rest {
            if rest.is_empty() || rest.starts_with([' ', '\t']) {
                return parse_value(rest, offset + content.len() - rest.len());
            }
        }
        offset += line.len();
    }
    IdState::Missing
}

fn parse_value(rest: &str, rest_start: usize) -> IdState {
    let without_comment = match rest.find(" #") {
        Some(index) => &rest[..index],
        None => rest,
    };
    let trimmed = without_comment.trim();
    let unquoted = ['"', '\'']
        .iter()
        .find_map(|&q| trimmed.strip_prefix(q).and_then(|v| v.strip_suffix(q)))
        .unwrap_or(trimmed);
    if Uuid::try_parse(unquoted).is_err() {
        return IdState::Foreign;
    }
    // `unquoted` is a sub-slice of `rest`, so its position is its pointer offset.
    let start = rest_start + (unquoted.as_ptr() as usize - rest.as_ptr() as usize);
    IdState::Uuid(unquoted.to_ascii_lowercase(), start..start + unquoted.len())
}

/// The note's `created:` time in milliseconds. Missing, repeated or anything but
/// `YYYY-MM-DDTHH:MM:SSZ` is `None`; the bytes are never touched.
pub fn read_created(text: &str) -> Option<i64> {
    let block = find_block(text).filter(|block| is_mapping(block.body))?;
    let mut values = block.body.lines().filter_map(|line| {
        ["created:", "\"created\":", "'created':"]
            .iter()
            .find_map(|key| line.strip_prefix(key))
            .filter(|rest| rest.is_empty() || rest.starts_with([' ', '\t']))
    });
    let (value, None) = (values.next()?, values.next()) else {
        return None;
    };
    let value = value.split(" #").next()?.trim();
    let unquoted = ['"', '\'']
        .iter()
        .find_map(|&q| value.strip_prefix(q).and_then(|v| v.strip_suffix(q)))
        .unwrap_or(value);
    crate::time::parse_utc(unquoted)
}

/// Returns `text` with an `id:` line added, or `None` if the note already has an
/// `id:` key or its opening block must not be touched.
pub fn insert_id(text: &str, id: &str) -> Option<String> {
    if read_id(text) != IdState::Missing {
        return None;
    }
    Some(match find_block(text) {
        Some(block) => format!(
            "{}id: {id}{}{}",
            &text[..block.start],
            block.newline,
            &text[block.start..]
        ),
        None => {
            let newline = if text.contains("\r\n") { "\r\n" } else { "\n" };
            format!("---{newline}id: {id}{newline}---{newline}{text}")
        }
    })
}

/// Returns `text` whose Commonplace identity is `id`: the UUID is replaced, or
/// added when there is none. Used for conflict copies, which are new notes.
pub fn with_id(text: &str, id: &str) -> Option<String> {
    match read_id(text) {
        IdState::Uuid(_, range) => {
            let mut out = text.to_owned();
            out.replace_range(range, id);
            Some(out)
        }
        _ => insert_id(text, id),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const ID: &str = "0193a1b2-0000-7000-8000-000000000001";

    #[test]
    fn reads_plain_quoted_and_commented_ids() {
        for line in [
            format!("id: {ID}"),
            format!("id: \"{ID}\""),
            format!("id: '{ID}'  # note"),
        ] {
            let text = format!("---\n{line}\n---\nbody\n");
            match read_id(&text) {
                IdState::Uuid(value, range) => {
                    assert_eq!(value, ID);
                    assert_eq!(&text[range], ID);
                }
                other => panic!("{line}: {other:?}"),
            }
        }
    }

    #[test]
    fn insert_adds_one_line_and_keeps_everything_else() {
        let text = "---\r\n# comment\r\nzeta: 1\r\n---\r\nbody\r\n";
        let out = insert_id(text, ID).unwrap();
        assert_eq!(
            out,
            text.replacen("---\r\n", &format!("---\r\nid: {ID}\r\n"), 1)
        );
    }

    #[test]
    fn insert_creates_a_block_when_there_is_none() {
        assert_eq!(
            insert_id("# Title\n", ID).unwrap(),
            format!("---\nid: {ID}\n---\n# Title\n")
        );
    }

    #[test]
    fn never_duplicates_or_breaks_existing_blocks() {
        assert_eq!(read_id("---\nid: 42\n---\n"), IdState::Foreign);
        assert_eq!(insert_id("---\nid: 42\n---\n", ID), None);
        assert_eq!(insert_id("---\n{a: 1}\n---\n", ID), None);
        assert_eq!(insert_id("---\njust a rule\n---\n", ID), None);
    }

    #[test]
    fn created_is_read_only_when_it_is_unambiguous() {
        let note = |lines: &str| format!("---\n{lines}\n---\nbody\n");
        let at = Some(1_709_251_199_000);
        assert_eq!(read_created(&note("created: 2024-02-29T23:59:59Z")), at);
        assert_eq!(
            read_created(&note("id: x\ncreated: \"2024-02-29T23:59:59Z\" # c")),
            at
        );
        for bad in [
            "created: 2024-02-29",
            "created: 2023-02-29T00:00:00Z",
            "created: 2024-02-29T23:59:59+01:00",
            "created: 2024-02-29T23:59:59Z\ncreated: 2024-02-29T23:59:59Z",
            "meta:\n  created: 2024-02-29T23:59:59Z",
        ] {
            assert_eq!(read_created(&note(bad)), None, "{bad}");
        }
        assert_eq!(read_created("created: 2024-02-29T23:59:59Z\n"), None);
    }

    #[test]
    fn nested_id_is_not_the_note_id() {
        let text = "---\nauthor:\n  id: 5\n---\n";
        assert_eq!(read_id(text), IdState::Missing);
    }
}
