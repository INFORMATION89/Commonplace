//! Turns a title into a file name that is safe on Windows, Android and macOS.
//! The mapping is deterministic, so every platform names a note the same way.

use crate::config::{MAX_TITLE_BYTES, MAX_TITLE_CHARS};
use crate::{Error, Result};

const RESERVED: &[&str] = &[
    "CON", "PRN", "AUX", "NUL", "CONIN$", "CONOUT$", "COM0", "COM1", "COM2", "COM3", "COM4",
    "COM5", "COM6", "COM7", "COM8", "COM9", "COM¹", "COM²", "COM³", "LPT0", "LPT1", "LPT2", "LPT3",
    "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9", "LPT¹", "LPT²", "LPT³",
];

/// The file stem (no extension) for `title`.
///
/// Errors only when nothing usable is left, such as a title of dots and spaces.
pub fn safe_stem(title: &str) -> Result<String> {
    let mapped: String = title
        .chars()
        .filter_map(|c| match c {
            ':' | '/' | '\\' | '|' => Some('-'),
            '"' => Some('\''),
            '<' => Some('('),
            '>' => Some(')'),
            '?' | '*' => None,
            c if c.is_control() => Some(' '),
            // Invisible characters that can make a name read differently than it is.
            '\u{200E}' | '\u{200F}' | '\u{202A}'..='\u{202E}' | '\u{2066}'..='\u{2069}' => None,
            c => Some(c),
        })
        .collect();

    let mut stem = trim(&mapped).to_owned();
    stem = escape_reserved(&stem);
    stem = truncate(&stem);

    if stem.is_empty() {
        return Err(Error::InvalidName {
            reason: "type at least one letter or number".into(),
        });
    }
    Ok(stem)
}

/// Windows drops trailing dots and spaces; a leading dot would hide the note.
fn trim(value: &str) -> &str {
    value
        .trim_start_matches(|c: char| c == '.' || c.is_whitespace())
        .trim_end_matches(|c: char| c == '.' || c.is_whitespace())
}

/// `CON`, `con.txt` and `NUL .notes` all name devices on Windows.
fn escape_reserved(stem: &str) -> String {
    let base_end = stem.find('.').unwrap_or(stem.len());
    let base = stem[..base_end].trim_end();
    if RESERVED.contains(&base.to_uppercase().as_str()) {
        format!("{base}_{}", &stem[base_end..])
    } else {
        stem.to_owned()
    }
}

fn truncate(stem: &str) -> String {
    let mut out = String::new();
    for (count, c) in stem.chars().enumerate() {
        if count == MAX_TITLE_CHARS || out.len() + c.len_utf8() > MAX_TITLE_BYTES {
            break;
        }
        out.push(c);
    }
    trim(&out).to_owned()
}

/// How file names are compared: Windows and macOS ignore letter case.
pub fn collision_key(name: &str) -> String {
    name.to_lowercase()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn stem(title: &str) -> String {
        safe_stem(title).unwrap()
    }

    #[test]
    fn keeps_expressive_titles() {
        assert_eq!(stem("Café — 京都 plan (v2) 🌸"), "Café — 京都 plan (v2) 🌸");
    }

    #[test]
    fn maps_characters_windows_refuses() {
        assert_eq!(stem("a/b\\c:d|e"), "a-b-c-d-e");
        assert_eq!(stem("<\"x\">?*"), "('x')");
        assert_eq!(stem("tab\there"), "tab here");
    }

    #[test]
    fn escapes_device_names_with_any_extension() {
        assert_eq!(stem("CON"), "CON_");
        assert_eq!(stem("nul.txt"), "nul_.txt");
        assert_eq!(stem("Com9 .a.b"), "Com9_.a.b");
        assert_eq!(stem("lpt1"), "lpt1_");
        assert_eq!(stem("Console"), "Console");
    }

    #[test]
    fn strips_traversal_and_trailing_dots() {
        assert_eq!(stem("../../secret"), "-..-secret");
        assert_eq!(stem("C:\\x"), "C--x");
        assert_eq!(stem("  .hidden. . "), "hidden");
    }

    #[test]
    fn refuses_when_nothing_is_left() {
        for title in ["", "   ", ".", "..", "???", ". . ."] {
            assert!(
                matches!(safe_stem(title), Err(Error::InvalidName { .. })),
                "{title:?}"
            );
        }
    }

    #[test]
    fn limits_length_in_characters_and_bytes() {
        assert_eq!(stem(&"a".repeat(500)).len(), MAX_TITLE_CHARS);
        let wide = stem(&"🌸".repeat(500));
        assert!(wide.len() <= MAX_TITLE_BYTES);
        assert!(wide.chars().all(|c| c == '🌸'));
    }
}
