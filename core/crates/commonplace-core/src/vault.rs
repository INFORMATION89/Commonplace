use std::collections::{HashMap, HashSet};
use std::fs;
use std::io;
use std::path::{Component, Path, PathBuf};
use std::sync::{Mutex, MutexGuard, PoisonError};
use std::time::{SystemTime, UNIX_EPOCH};

use uuid::Uuid;

use crate::config::*;
use crate::frontmatter::{self, IdState};
use crate::names::{collision_key, safe_stem};
use crate::{deleted, fsio, search, time, Error, Result};

mod library;
mod pins;

pub use library::{Attachment, LooksFile, LooksSave};
pub use pins::{group_hits, GroupKind, NoteGroup};

const BOM: &str = "\u{FEFF}";
/// What a conflict copy's name holds, before its time.
const CONFLICT_MARK: &str = " (conflict ";

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct NoteMeta {
    pub id: String,
    /// Path inside the library, with `/` separators.
    pub path: String,
    /// The file name without its extension (decision D-006).
    pub title: String,
    pub modified_ms: i64,
    /// From the file's `created:` line. `None` is "Unknown"; it is never guessed.
    pub created_ms: Option<i64>,
    /// False while the id lives only in memory: the file has no `id:` yet.
    pub has_stable_id: bool,
}

/// A note as a list row: its details and a short plain-text preview.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct NoteHit {
    pub meta: NoteMeta,
    /// First non-heading line with Markdown marks removed. Display only.
    pub preview: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct NoteContent {
    pub meta: NoteMeta,
    /// The file's text without a byte-order mark. Line endings are untouched.
    pub text: String,
    /// Pass back to `save_note` to prove which version was edited.
    pub hash: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum SaveResult {
    /// `note.text` is what is now on disk. It differs from the text passed in
    /// only when an `id:` line had to be added.
    Saved { note: NoteContent },
    /// The file changed or disappeared since it was read. Nothing was
    /// overwritten; the caller's text is in the new note `copy`.
    Conflict { copy: NoteContent },
}

/// Where a folder was and where it is now, library-relative with `/` separators.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FolderMoved {
    pub old_path: String,
    pub new_path: String,
}

/// A note in Recently Deleted.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DeletedNote {
    /// Names this deletion, not the note.
    pub deletion_id: String,
    /// Where the note was, inside the library, with `/` separators.
    pub path: String,
    pub title: String,
    pub deleted_ms: i64,
}

impl DeletedNote {
    fn new(deletion_id: String, record: &deleted::Record) -> DeletedNote {
        DeletedNote {
            deletion_id,
            path: record.path.clone(),
            title: stem_of(split(&record.path).1).to_owned(),
            deleted_ms: record.deleted_ms,
        }
    }
}

/// A library folder of Markdown notes.
pub struct Vault {
    root: PathBuf,
    state: PathBuf,
    /// Last known id of every path seen in this session. This is what keeps the
    /// identity of a note without an `id:` stable across renames.
    ids: Mutex<HashMap<String, String>>,
    /// Hash of what this vault last wrote for each note id. Anything else found
    /// on disk came from outside and must be kept before it is replaced.
    written: Mutex<HashMap<String, String>>,
}

impl Vault {
    /// Opens (creating if needed) the library at `root`. Recovery history goes in
    /// `state`, which must be outside the library.
    pub fn open(root: &Path, state: &Path) -> Result<Vault> {
        fs::create_dir_all(root)?;
        fs::create_dir_all(state)?;
        let root_full = fs::canonicalize(root)?;
        let state_full = fs::canonicalize(state)?;
        if root_full.starts_with(&state_full) || state_full.starts_with(&root_full) {
            return Err(Error::UnsafePath);
        }
        let vault = Vault {
            root: root.to_path_buf(),
            state: state.to_path_buf(),
            ids: Mutex::default(),
            written: Mutex::default(),
        };
        vault.set_aside_unfinished_writes(&vault.root.clone());
        deleted::set_aside_incomplete(&vault.state);
        Ok(vault)
    }

    /// Every note in the library, newest first. Reads files; changes nothing.
    pub fn list_notes(&self) -> Result<Vec<NoteMeta>> {
        let mut ids = self.lock();
        let notes = self.scan(&mut ids)?;
        Ok(notes.into_iter().map(|(meta, _)| meta).collect())
    }

    /// Notes whose title or text contain every word of `query`, ignoring case,
    /// newest first, each with a preview. An empty query lists every note.
    /// Reads files; writes nothing, keeps nothing and logs nothing (D-050).
    /// Notes that are not valid text or vanish mid-search are left out.
    pub fn search_notes(&self, query: &str) -> Result<Vec<NoteHit>> {
        let mut ids = self.lock();
        let mut hits = Vec::new();
        for (meta, bytes) in self.scan(&mut ids)? {
            let Ok(text) = strip_bom_str(&bytes) else {
                continue;
            };
            if search::matches(&meta.title, text, query) {
                let preview = search::preview(text);
                hits.push(NoteHit { meta, preview });
            }
        }
        Ok(hits)
    }

    pub fn read_note(&self, id: &str) -> Result<NoteContent> {
        let mut ids = self.lock();
        let relative = self.locate(&mut ids, id)?;
        let bytes = self.read(&relative)?.ok_or(Error::NotFound)?;
        self.content(id, &relative, &bytes)
    }

    /// Creates a loose note. A taken title gets a number: `Untitled 2`.
    pub fn create_note(&self, title: Option<&str>) -> Result<NoteContent> {
        self.create_note_in(title, "")
    }

    /// Creates a note in `folder`, which takes the same destinations as `move_note`
    /// but must already exist: a folder that is gone is an error, never replaced or
    /// redirected. A taken title gets a number.
    pub fn create_note_in(&self, title: Option<&str>, folder: &str) -> Result<NoteContent> {
        let mut ids = self.lock();
        let folder = folder.trim_end_matches('/');
        check_destination(folder)?;
        if !folder.is_empty() && !self.resolve(folder)?.is_dir() {
            return Err(Error::NotFound);
        }
        let wanted = match title.map(str::trim) {
            Some(title) if !title.is_empty() => safe_stem(title)?,
            _ => DEFAULT_TITLE.to_owned(),
        };
        let id = new_id();
        let created = time::rfc3339(SystemTime::now());
        let text = format!("---\nid: {id}\ncreated: {created}\n---\n");
        let relative = self.create_unique(folder, &wanted, text.as_bytes())?;
        ids.insert(relative.clone(), id.clone());
        self.remember_written(&id, text.as_bytes());
        self.content(&id, &relative, text.as_bytes())
    }

    /// Saves `text` over the version identified by `base_hash`.
    ///
    /// If the file is no longer that version, it is left alone and `text` is
    /// written next to it as a conflict copy.
    pub fn save_note(&self, id: &str, text: &str, base_hash: &str) -> Result<SaveResult> {
        let mut ids = self.lock();
        let relative = self.locate_or_last_known(&mut ids, id)?;
        let text = text.strip_prefix(BOM).unwrap_or(text);
        let Some(disk) = self.read(&relative)? else {
            return self.save_conflict_copy(&mut ids, &relative, text, false);
        };
        let bom = disk.starts_with(BOM.as_bytes());
        let unchanged_from_disk = encode(text, bom) == disk;

        if hash(&disk) != base_hash {
            return if unchanged_from_disk {
                Ok(SaveResult::Saved {
                    note: self.content(id, &relative, &disk)?,
                })
            } else {
                self.save_conflict_copy(&mut ids, &relative, text, bom)
            };
        }
        if unchanged_from_disk {
            return Ok(SaveResult::Saved {
                note: self.content(id, &relative, &disk)?,
            });
        }

        // The first real edit gives a note its id (decision D-006).
        let with_id = frontmatter::insert_id(text, id);
        let bytes = encode(with_id.as_deref().unwrap_or(text), bom);

        self.keep_history(id, &disk)?;
        let path = self.resolve(&relative)?;
        let written = fsio::replace(&path, &bytes, || {
            fs::read(&path).is_ok_and(|now| hash(&now) == base_hash)
        })?;
        if !written {
            return self.save_conflict_copy(&mut ids, &relative, text, bom);
        }

        // The user may have edited the `id:` line itself. A copy that repeats
        // another note's id keeps its own identity.
        let saved_id = match frontmatter::read_id(strip_bom_str(&bytes)?) {
            IdState::Uuid(value, _) if !self.held_elsewhere(&ids, &value, &relative) => value,
            _ => id.to_owned(),
        };
        ids.insert(relative.clone(), saved_id.clone());
        self.remember_written(&saved_id, &bytes);
        Ok(SaveResult::Saved {
            note: self.content(&saved_id, &relative, &bytes)?,
        })
    }

    /// Gives a note that has no `id:` line of its own the one it already has in memory, so it can be pinned. This is the only
    /// write besides a first edit that adds an id (D-006), and it is asked for, never done on opening, listing or launch.
    ///
    /// `base_hash` is the hash of the version the caller last read. If the file is no longer that version, nothing is written
    /// and `Conflict` is returned. A note that already has an id is returned as it is, with no write. Only the `id:` line is
    /// added (a front matter block is made if there is none): every other byte, including the byte-order mark, the line
    /// endings and the end of the file, stays. Front matter that is not a plain key/value block, an `id:` that is not a UUID,
    /// and a block that is never closed are refused with `InvalidName` and nothing is written.
    pub fn ensure_id(&self, id: &str, base_hash: &str) -> Result<NoteContent> {
        let mut ids = self.lock();
        let relative = self.locate(&mut ids, id)?;
        let disk = self.read(&relative)?.ok_or(Error::NotFound)?;
        if hash(&disk) != base_hash {
            return Err(Error::Conflict);
        }
        let bom = disk.starts_with(BOM.as_bytes());
        let text = strip_bom_str(&disk)?;
        match frontmatter::read_id(text) {
            IdState::Uuid(..) => return self.content(id, &relative, &disk),
            IdState::Foreign => {
                return Err(refused(
                    "the note's own id: line is not an id Commonplace can use",
                ))
            }
            IdState::Unsupported => {
                return Err(refused(
                    "the note's front matter is not a plain list of keys",
                ))
            }
            IdState::Missing => {}
        }
        if frontmatter::has_unclosed_block(text) {
            return Err(refused("the note's front matter is never closed"));
        }
        let Some(with_id) = frontmatter::insert_id(text, id) else {
            return Err(refused("the note's front matter cannot take an id"));
        };
        let bytes = encode(&with_id, bom);
        self.keep_history(id, &disk)?;
        let path = self.resolve(&relative)?;
        let written = fsio::replace(&path, &bytes, || {
            fs::read(&path).is_ok_and(|now| hash(&now) == base_hash)
        })?;
        if !written {
            return Err(Error::Conflict);
        }
        self.remember_written(id, &bytes);
        self.content(id, &relative, &bytes)
    }

    /// Renames the file. Its bytes, including the `id:`, are not touched.
    pub fn rename_note(&self, id: &str, new_title: &str) -> Result<NoteMeta> {
        let mut ids = self.lock();
        let relative = self.locate(&mut ids, id)?;
        let stem = safe_stem(new_title)?;
        let (folder, name) = split(&relative);
        let new_name = format!("{stem}.{NOTE_EXTENSION}");
        let new_relative = join(folder, &new_name);
        if new_relative != relative {
            // Changing only the letter case of a name is not a collision.
            if self.name_taken(folder, &new_name, Some(name))? {
                return Err(Error::AlreadyExists);
            }
            let from = self.resolve(&relative)?;
            let to = self.resolve(&new_relative)?;
            // Where names ignore letter case, the target of a case-only change
            // is the note itself, so it has to be renamed in place.
            let in_place = cfg!(any(windows, target_os = "macos"))
                && collision_key(name) == collision_key(&new_name);
            if in_place {
                fs::rename(&from, &to)?;
                fsio::sync_folder(&to);
            } else {
                fsio::rename_new(&from, &to)?;
            }
            ids.remove(&relative);
            ids.insert(new_relative.clone(), id.to_owned());
        }
        let bytes = self.read(&new_relative)?.ok_or(Error::NotFound)?;
        self.meta(id, &new_relative, &bytes)
    }

    /// Moves the note into `destination`, a folder inside the library ("" is the
    /// root), making the folder if it is missing. The file keeps its name, bytes
    /// and id, and nothing already at the destination is replaced.
    pub fn move_note(&self, id: &str, destination: &str) -> Result<NoteMeta> {
        let mut ids = self.lock();
        let relative = self.locate(&mut ids, id)?;
        let destination = destination.trim_end_matches('/');
        check_destination(destination)?;
        let (folder, name) = split(&relative);
        let bytes = self.read(&relative)?.ok_or(Error::NotFound)?;
        if folder == destination {
            return self.meta(id, &relative, &bytes);
        }
        let target = self.resolve(destination)?;
        fs::create_dir_all(&target).map_err(occupied)?;
        // Again after making it: a link in the new path is still refused.
        self.resolve(destination)?;
        let new_relative = join(destination, name);
        if self.name_taken(destination, name, None)? {
            return Err(Error::AlreadyExists);
        }
        let from = self.resolve(&relative)?;
        let to = self.resolve(&new_relative)?;
        fsio::rename_new(&from, &to)?;
        ids.remove(&relative);
        ids.insert(new_relative.clone(), id.to_owned());
        self.meta(id, &new_relative, &bytes)
    }

    /// Moves a folder, with everything in it, into `to_parent` ("" is the root) under
    /// `new_name`. Renaming is a move within the same parent; moving keeps the name.
    /// One rename of the folder itself: it happens whole or not at all, nothing is
    /// replaced, and the notes inside keep their bytes and ids. Refused when the
    /// folder is the destination or holds it, when the name is taken (a change of
    /// capitals on the folder itself is not taken), or when a link is in the way.
    /// The caller moves what refers to folder paths (roles, looks) afterwards.
    pub fn move_folder(&self, from: &str, to_parent: &str, new_name: &str) -> Result<FolderMoved> {
        let mut ids = self.lock();
        let from = from.trim_end_matches('/');
        let to_parent = to_parent.trim_end_matches('/');
        if from.is_empty() {
            return Err(Error::InvalidName {
                reason: "the library itself cannot be moved".to_owned(),
            });
        }
        check_destination(from)?;
        check_destination(to_parent)?;
        check_folder_name(new_name)?;
        let (old_parent, old_name) = split(from);
        let new_path = join(to_parent, new_name);
        if new_path == from {
            return Ok(FolderMoved {
                old_path: from.to_owned(),
                new_path,
            });
        }
        let inside = |path: &str| {
            let (path, base) = (collision_key(path), collision_key(from));
            path == base || path.starts_with(&format!("{base}/"))
        };
        if inside(to_parent) {
            return Err(Error::InvalidName {
                reason: "a folder cannot go inside itself".to_owned(),
            });
        }
        let source = self.resolve(from)?;
        if !fs::symlink_metadata(&source).map_err(Error::from)?.is_dir() {
            return Err(Error::NotFound);
        }
        let parent = self.resolve(to_parent)?;
        if !fs::metadata(&parent).map_err(Error::from)?.is_dir() {
            return Err(Error::NotFound);
        }
        let target = self.resolve(&new_path)?;
        let same_parent = old_parent == to_parent;
        let case_only = same_parent && collision_key(old_name) == collision_key(new_name);
        if self.name_taken(to_parent, new_name, same_parent.then_some(old_name))? {
            return Err(Error::AlreadyExists);
        }
        fsio::rename_folder_new(&source, &target, case_only)?;
        // The remembered paths follow the folder, so a note stays one note.
        let prefix = format!("{from}/");
        let moved: Vec<(String, String, String)> = ids
            .iter()
            .filter_map(|(path, id)| {
                let rest = path.strip_prefix(&prefix)?;
                Some((path.clone(), format!("{new_path}/{rest}"), id.clone()))
            })
            .collect();
        for (old, new, id) in moved {
            ids.remove(&old);
            ids.insert(new, id);
        }
        Ok(FolderMoved {
            old_path: from.to_owned(),
            new_path,
        })
    }

    /// Moves the note to Recently Deleted. Its exact bytes are safely stored
    /// there before the file leaves the library.
    pub fn delete_note(&self, id: &str) -> Result<DeletedNote> {
        let mut ids = self.lock();
        let relative = self.locate(&mut ids, id)?;
        let path = self.resolve(&relative)?;
        let bytes = self.read(&relative)?.ok_or(Error::NotFound)?;
        let record = deleted::Record {
            path: relative.clone(),
            id: match strip_bom_str(&bytes).map(frontmatter::read_id) {
                Ok(IdState::Uuid(value, _)) => Some(value),
                _ => None,
            },
            deleted_ms: millis(SystemTime::now()),
            hash: hash(&bytes),
        };
        let deletion_id = deleted::write(&self.state, &record, &bytes)?;

        // Another program may have changed the file since it was read. What it
        // wrote is not in the entry, so the file stays.
        let removed = match fs::read(&path) {
            Ok(now) if now == bytes => fs::remove_file(&path).map_err(Error::from),
            Ok(_) => Err(Error::Io {
                message: "the note changed while it was being deleted, so it was kept".to_owned(),
            }),
            Err(error) => Err(error.into()),
        };
        if let Err(error) = removed {
            // The note is still in the library, so the copy would only mislead.
            if path.exists() {
                let _ = deleted::remove(&self.state, &deletion_id);
            }
            return Err(error);
        }
        fsio::sync_folder(&path);
        ids.remove(&relative);
        Ok(DeletedNote::new(deletion_id, &record))
    }

    /// Recently Deleted, newest first.
    pub fn list_deleted(&self) -> Result<Vec<DeletedNote>> {
        let _ids = self.lock();
        let mut notes: Vec<DeletedNote> = deleted::list(&self.state)?
            .into_iter()
            .map(|(deletion_id, record)| DeletedNote::new(deletion_id, &record))
            .collect();
        notes.sort_by(|a, b| (b.deleted_ms, &b.deletion_id).cmp(&(a.deleted_ms, &a.deletion_id)));
        Ok(notes)
    }

    /// Puts a deleted note back where it was. If something else is there now,
    /// nothing changes and the entry stays.
    pub fn restore_deleted(&self, deletion_id: &str) -> Result<NoteMeta> {
        let mut ids = self.lock();
        let (record, bytes) = deleted::read(&self.state, deletion_id)?;
        let relative = record.path.clone();
        let path = self.resolve(&relative)?;
        let (folder, name) = split(&relative);
        if !is_note_name(name) {
            return Err(Error::UnsafePath);
        }
        // The folder may have been removed along with the note.
        fs::create_dir_all(self.resolve(folder)?).map_err(occupied)?;
        if self.name_taken(folder, name, None)? {
            return Err(Error::Conflict);
        }
        fsio::create(&path, &bytes).map_err(occupied)?;
        if fs::read(&path)? != bytes {
            return Err(Error::Io {
                message: "the restored note could not be verified, so the deleted copy was kept"
                    .to_owned(),
            });
        }
        // The note is back. An entry that cannot be removed only stays listed.
        let _ = deleted::remove(&self.state, deletion_id);

        let id = record
            .id
            .filter(|id| !self.held_elsewhere(&ids, id, &relative))
            .unwrap_or_else(new_id);
        ids.insert(relative.clone(), id.clone());
        self.meta(&id, &relative, &bytes)
    }

    /// Removes a deleted note for good. Only ever on the user's request.
    pub fn purge_deleted(&self, deletion_id: &str) -> Result<()> {
        let _ids = self.lock();
        deleted::remove(&self.state, deletion_id)
    }

    /// Moves the note to the system Recycle Bin. A second copy is kept in the
    /// state folder, because a Recycle Bin can be switched off or full.
    /// Android has no such bin; apps there use `delete_note`.
    #[cfg(not(target_os = "android"))]
    pub fn trash_note(&self, id: &str) -> Result<()> {
        let mut ids = self.lock();
        let relative = self.locate(&mut ids, id)?;
        let path = self.resolve(&relative)?;
        let bytes = self.read(&relative)?.ok_or(Error::NotFound)?;
        self.write_snapshot(&self.state.join("deleted"), id, &bytes)?;
        recycle(&path)?;
        ids.remove(&relative);
        Ok(())
    }

    // ---- finding notes ---------------------------------------------------

    fn lock(&self) -> MutexGuard<'_, HashMap<String, String>> {
        // The map is only a cache of ids, so a panic elsewhere cannot corrupt notes.
        self.ids.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// Every readable note, newest first, each with the bytes read for it, so a caller never reads a file twice.
    fn scan(&self, ids: &mut HashMap<String, String>) -> Result<Vec<(NoteMeta, Vec<u8>)>> {
        let mut found = Vec::new();
        self.collect("", &mut found)?;
        found.sort();

        let mut files = Vec::new();
        for relative in found {
            // A file removed or locked mid-scan is simply not listed this time.
            let Ok(Some(bytes)) = self.read(&relative) else {
                continue;
            };
            let own_id = match strip_bom_str(&bytes).map(frontmatter::read_id) {
                Ok(IdState::Uuid(value, _)) => Some(value),
                _ => None,
            };
            files.push((relative, own_id, bytes));
        }

        // Ids written in files win. A copied file keeps the same `id:`; the one
        // already known by that id keeps it, otherwise the first by path that is
        // not a conflict copy, which sorts before the note it was copied from.
        let mut owner: HashMap<&str, &str> = HashMap::new();
        for (relative, own_id, _) in &files {
            if let Some(id) = own_id {
                if ids.get(relative) == Some(id) {
                    owner.insert(id, relative);
                }
            }
        }
        for copy in [false, true] {
            for (relative, own_id, _) in &files {
                if let Some(id) = own_id {
                    if relative.contains(CONFLICT_MARK) == copy {
                        owner.entry(id).or_insert(relative);
                    }
                }
            }
        }

        let mut claimed: HashSet<String> = owner.keys().map(|&id| id.to_owned()).collect();
        let mut metas = Vec::new();
        for (relative, own_id, bytes) in &files {
            let owned = own_id
                .as_deref()
                .filter(|id| owner.get(id) == Some(&relative.as_str()));
            let id = match owned {
                Some(id) => id.to_owned(),
                None => match ids.get(relative).filter(|id| !claimed.contains(*id)) {
                    Some(id) => id.clone(),
                    None => new_id(),
                },
            };
            claimed.insert(id.clone());
            ids.insert(relative.clone(), id.clone());
            metas.push(self.meta(&id, relative, bytes)?);
        }
        // The owners borrow the files, which move into the result.
        drop(owner);
        let mut notes: Vec<_> = metas
            .into_iter()
            .zip(files)
            .map(|(meta, (_, _, bytes))| (meta, bytes))
            .collect();
        notes.sort_by(|(a, _), (b, _)| {
            b.modified_ms
                .cmp(&a.modified_ms)
                .then_with(|| a.path.cmp(&b.path))
        });
        Ok(notes)
    }

    fn collect(&self, folder: &str, found: &mut Vec<String>) -> Result<()> {
        for entry in fs::read_dir(self.root.join(folder))? {
            let entry = entry?;
            let Ok(name) = entry.file_name().into_string() else {
                continue;
            };
            let metadata = fs::symlink_metadata(entry.path())?;
            if name.starts_with('.') || is_link(&metadata) {
                continue;
            }
            let relative = join(folder, &name);
            if metadata.is_dir() {
                if !(folder.is_empty() && name.eq_ignore_ascii_case(ATTACHMENTS_FOLDER)) {
                    self.collect(&relative, found)?;
                }
            } else if is_note_name(&name) {
                found.push(relative);
            }
        }
        Ok(())
    }

    /// The path of a note that exists now.
    fn locate(&self, ids: &mut HashMap<String, String>, id: &str) -> Result<String> {
        if let Some(relative) = self.remembered(ids, id) {
            return Ok(relative);
        }
        // Moved or renamed outside the app, or not listed yet.
        self.scan(ids)?;
        self.remembered(ids, id).ok_or(Error::NotFound)
    }

    /// Like `locate`, but a note that has vanished or been replaced still
    /// resolves to where it was, so unsaved text can be kept beside it.
    fn locate_or_last_known(&self, ids: &mut HashMap<String, String>, id: &str) -> Result<String> {
        // Taken before `locate`, whose rescan may give the path another id.
        let last_known = ids
            .iter()
            .find(|(_, known)| *known == id)
            .map(|(relative, _)| relative.clone());
        match self.locate(ids, id) {
            Err(Error::NotFound) => last_known.ok_or(Error::NotFound),
            other => other,
        }
    }

    /// A remembered path for `id` whose file is present and is still that note.
    fn remembered(&self, ids: &HashMap<String, String>, id: &str) -> Option<String> {
        ids.iter()
            .filter(|(_, known)| *known == id)
            .map(|(relative, _)| relative)
            .find(|relative| {
                let Ok(Some(bytes)) = self.read(relative) else {
                    return false;
                };
                match strip_bom_str(&bytes).map(frontmatter::read_id) {
                    // Another id means another note now lives here, unless this
                    // is a copy of a file that still exists.
                    Ok(IdState::Uuid(value, _)) => {
                        value == id || self.held_elsewhere(ids, &value, relative)
                    }
                    _ => true,
                }
            })
            .cloned()
    }

    /// True when an existing file other than `relative` is known by `id`.
    fn held_elsewhere(&self, ids: &HashMap<String, String>, id: &str, relative: &str) -> bool {
        ids.iter().any(|(other, known)| {
            known == id && other != relative && matches!(self.read(other), Ok(Some(_)))
        })
    }

    // ---- files -----------------------------------------------------------

    /// Turns a library-relative path into a real one, refusing anything that
    /// leaves the library or passes through a link or reparse point.
    fn resolve(&self, relative: &str) -> Result<PathBuf> {
        let mut path = self.root.clone();
        for part in Path::new(relative).components() {
            let Component::Normal(part) = part else {
                return Err(Error::UnsafePath);
            };
            path.push(part);
            match fs::symlink_metadata(&path) {
                Ok(metadata) if is_link(&metadata) => return Err(Error::UnsafePath),
                Ok(_) => {}
                Err(error) if error.kind() == io::ErrorKind::NotFound => {}
                Err(error) => return Err(error.into()),
            }
        }
        Ok(path)
    }

    /// `None` when the file does not exist.
    fn read(&self, relative: &str) -> Result<Option<Vec<u8>>> {
        match fs::read(self.resolve(relative)?) {
            Ok(bytes) => Ok(Some(bytes)),
            Err(error) if error.kind() == io::ErrorKind::NotFound => Ok(None),
            Err(error) => Err(error.into()),
        }
    }

    fn name_taken(&self, folder: &str, name: &str, ignoring: Option<&str>) -> Result<bool> {
        let wanted = collision_key(name);
        for entry in fs::read_dir(self.resolve(folder)?)? {
            let existing = entry?.file_name().to_string_lossy().into_owned();
            if Some(existing.as_str()) != ignoring && collision_key(&existing) == wanted {
                return Ok(true);
            }
        }
        Ok(false)
    }

    /// Creates `stem.md`, or `stem 2.md` and so on, without replacing anything.
    fn create_unique(&self, folder: &str, stem: &str, bytes: &[u8]) -> Result<String> {
        for number in 1u32.. {
            let name = match number {
                1 => format!("{stem}.{NOTE_EXTENSION}"),
                n => format!("{stem} {n}.{NOTE_EXTENSION}"),
            };
            if self.name_taken(folder, &name, None)? {
                continue;
            }
            let relative = join(folder, &name);
            match fsio::create(&self.resolve(&relative)?, bytes) {
                Ok(()) => return Ok(relative),
                Err(error) if error.kind() == io::ErrorKind::AlreadyExists => {}
                Err(error) => return Err(error.into()),
            }
        }
        Err(Error::AlreadyExists)
    }

    fn save_conflict_copy(
        &self,
        ids: &mut HashMap<String, String>,
        relative: &str,
        text: &str,
        bom: bool,
    ) -> Result<SaveResult> {
        let (folder, name) = split(relative);
        let suffix = format!("{CONFLICT_MARK}{})", time::utc_stamp(SystemTime::now()));
        let stem = format!("{}{suffix}", stem_of(name));
        // The folder may have been removed along with the note.
        fs::create_dir_all(self.resolve(folder)?)?;

        // The copy is a new note, so it gets its own id; nothing else changes.
        let id = new_id();
        let copy_text = frontmatter::with_id(text, &id).unwrap_or_else(|| text.to_owned());
        let bytes = encode(&copy_text, bom);
        let copy_relative = self.create_unique(folder, &stem, &bytes)?;
        ids.insert(copy_relative.clone(), id.clone());
        self.remember_written(&id, &bytes);
        Ok(SaveResult::Conflict {
            copy: self.content(&id, &copy_relative, &bytes)?,
        })
    }

    fn meta(&self, id: &str, relative: &str, bytes: &[u8]) -> Result<NoteMeta> {
        let modified_ms = millis(fs::metadata(self.resolve(relative)?)?.modified()?);
        Ok(NoteMeta {
            id: id.to_owned(),
            path: relative.to_owned(),
            title: stem_of(split(relative).1).to_owned(),
            modified_ms,
            created_ms: strip_bom_str(bytes)
                .ok()
                .and_then(frontmatter::read_created),
            has_stable_id: matches!(
                strip_bom_str(bytes).map(frontmatter::read_id),
                Ok(IdState::Uuid(value, _)) if value == id
            ),
        })
    }

    fn content(&self, id: &str, relative: &str, bytes: &[u8]) -> Result<NoteContent> {
        Ok(NoteContent {
            meta: self.meta(id, relative, bytes)?,
            text: strip_bom_str(bytes)?.to_owned(),
            hash: hash(bytes),
        })
    }

    // ---- recovery copies (private, outside the library) -------------------

    fn remember_written(&self, id: &str, bytes: &[u8]) {
        self.written
            .lock()
            .unwrap_or_else(PoisonError::into_inner)
            .insert(id.to_owned(), hash(bytes));
    }

    fn keep_history(&self, id: &str, previous: &[u8]) -> Result<()> {
        let folder = self.state.join("history").join(id);
        let mut versions = snapshots(&folder);
        let now = SystemTime::now();
        let recent = versions.last().is_some_and(|(taken, _)| {
            now.duration_since(*taken)
                .is_ok_and(|age| age < HISTORY_MIN_INTERVAL)
        });
        // Only this app's own typing may be thinned out.
        let own = self
            .written
            .lock()
            .unwrap_or_else(PoisonError::into_inner)
            .get(id)
            == Some(&hash(previous));
        if !(recent && own) {
            self.write_snapshot(&folder, id, previous)?;
            versions = snapshots(&folder);
        }
        let excess = versions.len().saturating_sub(HISTORY_MAX_VERSIONS);
        for (index, (taken, path)) in versions.iter().enumerate() {
            let expired = now
                .duration_since(*taken)
                .is_ok_and(|age| age > HISTORY_MAX_AGE);
            if index < excess || expired {
                // Pruning is housekeeping; failing to prune must not fail a save.
                let _ = fs::remove_file(path);
            }
        }
        Ok(())
    }

    fn write_snapshot(&self, folder: &Path, id: &str, bytes: &[u8]) -> Result<()> {
        fs::create_dir_all(folder)?;
        let millis = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .map_or(0, |elapsed| elapsed.as_millis());
        let name = format!("{millis:020}-{id}-{}.{NOTE_EXTENSION}", Uuid::now_v7());
        fsio::create(&folder.join(name), bytes)?;
        Ok(())
    }

    /// A crash during a save can leave a temporary file holding note text. Move
    /// it out of the library, where it can still be recovered.
    fn set_aside_unfinished_writes(&self, folder: &Path) {
        let Ok(entries) = fs::read_dir(folder) else {
            return;
        };
        for entry in entries.flatten() {
            let path = entry.path();
            let name = entry.file_name().to_string_lossy().into_owned();
            let Ok(metadata) = fs::symlink_metadata(&path) else {
                continue;
            };
            if is_link(&metadata) {
                continue;
            }
            if metadata.is_dir() && !name.starts_with('.') {
                self.set_aside_unfinished_writes(&path);
            } else if metadata.is_file() && name.starts_with(TEMP_PREFIX) {
                let recovered = self.state.join(RECOVERED_FOLDER);
                if fs::create_dir_all(&recovered).is_ok() {
                    let _ = fs::rename(&path, recovered.join(name));
                }
            }
        }
    }
}

/// Recovery copies in a folder, oldest first.
fn snapshots(folder: &Path) -> Vec<(SystemTime, PathBuf)> {
    let Ok(entries) = fs::read_dir(folder) else {
        return Vec::new();
    };
    let mut versions: Vec<_> = entries
        .flatten()
        .filter_map(|entry| {
            let name = entry.file_name().into_string().ok()?;
            let millis: u64 = name.split('-').next()?.parse().ok()?;
            Some((
                UNIX_EPOCH + std::time::Duration::from_millis(millis),
                entry.path(),
            ))
        })
        .collect();
    versions.sort();
    versions
}

/// On a thread of its own: the Windows Recycle Bin code sets up COM there and
/// panics on a caller thread that already chose a different COM mode.
#[cfg(not(target_os = "android"))]
fn recycle(path: &Path) -> Result<()> {
    let failed = |detail: String| Error::Io {
        message: format!("could not move the note to the Recycle Bin: {detail}"),
    };
    std::thread::scope(|scope| scope.spawn(|| trash::delete(path)).join())
        .map_err(|_| failed("the system call stopped unexpectedly".to_owned()))?
        .map_err(|error| failed(error.to_string()))
}

#[cfg(windows)]
fn is_link(metadata: &fs::Metadata) -> bool {
    use std::os::windows::fs::MetadataExt;
    const FILE_ATTRIBUTE_REPARSE_POINT: u32 = 0x400;
    metadata.file_attributes() & FILE_ATTRIBUTE_REPARSE_POINT != 0
}

#[cfg(not(windows))]
fn is_link(metadata: &fs::Metadata) -> bool {
    metadata.file_type().is_symlink()
}

/// Milliseconds since 1970, UTC.
fn millis(time: SystemTime) -> i64 {
    time.duration_since(UNIX_EPOCH)
        .map_or(0, |elapsed| elapsed.as_millis() as i64)
}

/// Whatever is in the way of a restore is a conflict, not a lost note.
fn occupied(error: io::Error) -> Error {
    match error.kind() {
        io::ErrorKind::AlreadyExists => Error::Conflict,
        _ => error.into(),
    }
}

fn new_id() -> String {
    Uuid::now_v7().to_string()
}

fn hash(bytes: &[u8]) -> String {
    blake3::hash(bytes).to_hex().to_string()
}

fn encode(text: &str, bom: bool) -> Vec<u8> {
    if bom {
        [BOM.as_bytes(), text.as_bytes()].concat()
    } else {
        text.as_bytes().to_vec()
    }
}

fn strip_bom_str(bytes: &[u8]) -> Result<&str> {
    let text = std::str::from_utf8(bytes).map_err(|_| Error::NotText)?;
    Ok(text.strip_prefix(BOM).unwrap_or(text))
}

fn split(relative: &str) -> (&str, &str) {
    relative.rsplit_once('/').unwrap_or(("", relative))
}

fn join(folder: &str, name: &str) -> String {
    if folder.is_empty() {
        name.to_owned()
    } else {
        format!("{folder}/{name}")
    }
}

/// A move destination is a visible folder path: the attachments folder and
/// hidden folders would make the note disappear from the list.
fn check_destination(destination: &str) -> Result<()> {
    if destination.is_empty() {
        return Ok(());
    }
    let parts: Vec<&str> = destination.split('/').collect();
    let hidden = parts
        .iter()
        .any(|part| part.is_empty() || part.starts_with('.'));
    if hidden || parts[0].eq_ignore_ascii_case(ATTACHMENTS_FOLDER) {
        return Err(Error::UnsafePath);
    }
    Ok(())
}

/// A folder's own name: one visible part, nothing that reads as a path.
fn check_folder_name(name: &str) -> Result<()> {
    let bad = name.trim() != name
        || name.is_empty()
        || name == "."
        || name == ".."
        || name.starts_with('.')
        || name.contains(['/', '\\', '\0'])
        || name.eq_ignore_ascii_case(ATTACHMENTS_FOLDER);
    if bad {
        return Err(Error::InvalidName {
            reason: "a folder name cannot be empty, hidden or contain a slash".to_owned(),
        });
    }
    Ok(())
}

fn is_note_name(name: &str) -> bool {
    Path::new(name)
        .extension()
        .is_some_and(|ext| ext.eq_ignore_ascii_case(NOTE_EXTENSION))
}

fn stem_of(name: &str) -> &str {
    name.rsplit_once('.').map_or(name, |(stem, _)| stem)
}

fn refused(reason: &str) -> Error {
    Error::InvalidName {
        reason: reason.to_owned(),
    }
}
