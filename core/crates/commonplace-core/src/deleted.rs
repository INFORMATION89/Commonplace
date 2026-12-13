//! Recently Deleted: one private folder per deleted note, outside the library.
//!
//! An entry holds the note's exact bytes and a small record of where they came
//! from. The record is written last and removed first, so an entry is only
//! listed while it is complete.

use std::fs;
use std::io;
use std::path::{Path, PathBuf};

use uuid::Uuid;

use crate::config::{RECENTLY_DELETED_FOLDER, RECOVERED_FOLDER};
use crate::{fsio, Error, Result};

const BYTES_FILE: &str = "note.md";
const RECORD_FILE: &str = "entry.txt";
const FORMAT: &str = "1";

#[derive(Debug, Clone, PartialEq, Eq)]
pub(crate) struct Record {
    /// Where the note was, inside the library, with `/` separators.
    pub path: String,
    /// The note's own id, when its file carried one.
    pub id: Option<String>,
    pub deleted_ms: i64,
    /// BLAKE3 of the kept bytes.
    pub hash: String,
}

impl Record {
    fn encode(&self) -> String {
        let mut text = format!("format={FORMAT}\npath={}\n", escape(&self.path));
        if let Some(id) = &self.id {
            text.push_str(&format!("id={}\n", escape(id)));
        }
        text.push_str(&format!(
            "deleted={}\nblake3={}\n",
            self.deleted_ms, self.hash
        ));
        text
    }

    /// `None` for anything this version cannot read completely.
    fn decode(text: &str) -> Option<Record> {
        // A record that was cut short must not pass for a complete one.
        let body = text.strip_suffix('\n')?;
        let (mut format, mut path, mut id, mut deleted, mut hash) = (None, None, None, None, None);
        for line in body.split('\n') {
            let (key, value) = line.split_once('=')?;
            let slot = match key {
                "format" => &mut format,
                "path" => &mut path,
                "id" => &mut id,
                "deleted" => &mut deleted,
                "blake3" => &mut hash,
                _ => return None,
            };
            if slot.replace(unescape(value)?).is_some() {
                return None;
            }
        }
        if format? != FORMAT {
            return None;
        }
        let hash: String = hash?;
        if hash.len() != blake3::OUT_LEN * 2 || !hash.bytes().all(|b| b.is_ascii_hexdigit()) {
            return None;
        }
        Some(Record {
            path: path?,
            id,
            deleted_ms: deleted?.parse().ok()?,
            hash,
        })
    }
}

/// Keeps a value on one line.
fn escape(value: &str) -> String {
    value
        .replace('\\', "\\\\")
        .replace('\n', "\\n")
        .replace('\r', "\\r")
}

fn unescape(value: &str) -> Option<String> {
    let mut out = String::with_capacity(value.len());
    let mut chars = value.chars();
    while let Some(c) = chars.next() {
        out.push(match c {
            '\\' => match chars.next()? {
                '\\' => '\\',
                'n' => '\n',
                'r' => '\r',
                _ => return None,
            },
            '\r' => return None,
            other => other,
        });
    }
    Some(out)
}

/// Writes a complete entry and returns its deletion id.
pub(crate) fn write(state: &Path, record: &Record, bytes: &[u8]) -> Result<String> {
    let deletion_id = Uuid::now_v7().to_string();
    let all = state.join(RECENTLY_DELETED_FOLDER);
    let folder = all.join(&deletion_id);
    fs::create_dir_all(&folder)?;
    // Flush the folders that gained a name.
    fsio::sync_folder(&all);
    fsio::sync_folder(&folder);
    fsio::create(&folder.join(BYTES_FILE), bytes)?;
    fsio::create(&folder.join(RECORD_FILE), record.encode().as_bytes())?;
    Ok(deletion_id)
}

/// Every complete entry, in no particular order.
pub(crate) fn list(state: &Path) -> Result<Vec<(String, Record)>> {
    let mut found = Vec::new();
    for folder in entry_folders(state)? {
        let Some(name) = folder.file_name().and_then(|name| name.to_str()) else {
            continue;
        };
        if let Ok((_, record)) = read_record(state, name) {
            found.push((name.to_owned(), record));
        }
    }
    Ok(found)
}

/// The record and the exact bytes of a complete entry. The bytes are checked
/// against the record, so a damaged copy is never put back.
pub(crate) fn read(state: &Path, deletion_id: &str) -> Result<(Record, Vec<u8>)> {
    let (folder, record) = read_record(state, deletion_id)?;
    let bytes = fs::read(folder.join(BYTES_FILE))?;
    if blake3::hash(&bytes).to_hex().as_str() != record.hash {
        return Err(Error::Io {
            message: "the deleted copy does not match its record, so it was left as it is"
                .to_owned(),
        });
    }
    Ok((record, bytes))
}

/// Removes an entry for good: the record first, so that an interrupted removal
/// is never listed as a note that can still be restored.
pub(crate) fn remove(state: &Path, deletion_id: &str) -> Result<()> {
    let folder = entry_folder(state, deletion_id)?;
    let record = folder.join(RECORD_FILE);
    fs::remove_file(&record)?;
    fsio::sync_folder(&record);
    match fs::remove_file(folder.join(BYTES_FILE)) {
        Err(error) if error.kind() != io::ErrorKind::NotFound => return Err(error.into()),
        _ => {}
    }
    // Anything else in there is not ours to delete; `set_aside_incomplete`
    // moves it out of the way the next time the library is opened.
    if fs::remove_dir(&folder).is_ok() {
        fsio::sync_folder(&folder);
    }
    Ok(())
}

/// A crash can leave an entry without its record or its bytes. Nothing is
/// deleted: the folder is moved next to the other recovered files.
pub(crate) fn set_aside_incomplete(state: &Path) {
    let Ok(folders) = entry_folders(state) else {
        return;
    };
    for folder in folders {
        if folder.join(BYTES_FILE).is_file() && folder.join(RECORD_FILE).is_file() {
            continue;
        }
        let Some(name) = folder.file_name().and_then(|name| name.to_str()) else {
            continue;
        };
        let recovered = state.join(RECOVERED_FOLDER);
        if fs::create_dir_all(&recovered).is_ok() {
            let aside = recovered.join(format!("{RECENTLY_DELETED_FOLDER}-{name}"));
            let _ = fs::rename(&folder, aside);
        }
    }
}

fn entry_folders(state: &Path) -> Result<Vec<PathBuf>> {
    let entries = match fs::read_dir(state.join(RECENTLY_DELETED_FOLDER)) {
        Ok(entries) => entries,
        Err(error) if error.kind() == io::ErrorKind::NotFound => return Ok(Vec::new()),
        Err(error) => return Err(error.into()),
    };
    let mut folders = Vec::new();
    for entry in entries {
        let entry = entry?;
        if entry.file_type()?.is_dir() {
            folders.push(entry.path());
        }
    }
    Ok(folders)
}

/// A deletion id is a UUID and nothing else, so it cannot point elsewhere.
fn entry_folder(state: &Path, deletion_id: &str) -> Result<PathBuf> {
    let id = Uuid::parse_str(deletion_id).map_err(|_| Error::NotFound)?;
    if id.to_string() != deletion_id {
        return Err(Error::NotFound);
    }
    Ok(state.join(RECENTLY_DELETED_FOLDER).join(deletion_id))
}

fn read_record(state: &Path, deletion_id: &str) -> Result<(PathBuf, Record)> {
    let folder = entry_folder(state, deletion_id)?;
    let text = fs::read_to_string(folder.join(RECORD_FILE))?;
    let record = Record::decode(&text).ok_or(Error::NotFound)?;
    if !folder.join(BYTES_FILE).is_file() {
        return Err(Error::NotFound);
    }
    Ok((folder, record))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn record(path: &str) -> Record {
        Record {
            path: path.to_owned(),
            id: Some("0192a1b2-0000-7000-8000-000000000001".to_owned()),
            deleted_ms: 1_765_000_000_000,
            hash: blake3::hash(b"x").to_hex().to_string(),
        }
    }

    #[test]
    fn a_record_survives_awkward_names() {
        for path in [
            "Plain.md",
            "Book/Section/Café ☕ = 1.md",
            "line\nbreak\r.md",
            "back\\slash\\n.md",
            "id=1.md",
        ] {
            let written = record(path);
            assert_eq!(Record::decode(&written.encode()), Some(written));
        }
    }

    #[test]
    fn a_record_cut_short_or_unknown_is_not_read() {
        let full = record("Note.md").encode();
        for end in 0..full.len() {
            assert_eq!(Record::decode(&full[..end]), None, "cut at {end}");
        }
        for other in [
            full.replace("format=1", "format=2"),
            format!("{full}path=Other.md\n"),
            format!("{full}extra=1\n"),
        ] {
            assert_eq!(Record::decode(&other), None);
        }
    }
}
