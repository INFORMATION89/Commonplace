//! `ensure_id` gives a note without an id its id line, and changes nothing else (D-006: asked for, never on open).

use std::fs;
use std::path::PathBuf;

use commonplace_core::{Error, Vault};

struct Library {
    folder: tempfile::TempDir,
}

impl Library {
    fn new() -> Library {
        let library = Library {
            folder: tempfile::tempdir().unwrap(),
        };
        fs::create_dir_all(library.root()).unwrap();
        library
    }
    fn root(&self) -> PathBuf {
        self.folder.path().join("Library")
    }
    fn open(&self) -> Vault {
        Vault::open(&self.root(), &self.folder.path().join("State")).unwrap()
    }
    fn write(&self, name: &str, bytes: &[u8]) {
        fs::write(self.root().join(name), bytes).unwrap();
    }
    fn bytes(&self, name: &str) -> Vec<u8> {
        fs::read(self.root().join(name)).unwrap()
    }
}

/// The only note in a library that has `bytes`, with its id and the hash it was read at.
fn only_note(library: &Library, bytes: &[u8]) -> (Vault, String, String) {
    library.write("Note.md", bytes);
    let vault = library.open();
    let meta = vault.list_notes().unwrap().remove(0);
    assert!(!meta.has_stable_id || bytes.windows(3).any(|w| w == b"id:"));
    let note = vault.read_note(&meta.id).unwrap();
    (vault, meta.id, note.hash)
}

fn with_id(id: &str, front: &str, newline: &str) -> Vec<u8> {
    format!("---{newline}id: {id}{newline}{front}").into_bytes()
}

#[test]
fn a_note_without_front_matter_gets_a_block_and_keeps_every_other_byte() {
    for (newline, body) in [
        ("\n", "# Hi\nbody\n"),
        ("\r\n", "# Hi\r\nbody\r\n"),
        ("\n", "no trailing newline"),
    ] {
        let library = Library::new();
        let (vault, id, hash) = only_note(&library, body.as_bytes());
        let note = vault.ensure_id(&id, &hash).unwrap();
        assert!(note.meta.has_stable_id);
        assert_eq!(note.meta.id, id);
        let expected = [
            format!("---{newline}id: {id}{newline}---{newline}").as_bytes(),
            body.as_bytes(),
        ]
        .concat();
        assert_eq!(library.bytes("Note.md"), expected);
        assert_eq!(vault.list_notes().unwrap()[0].id, id);
    }
}

#[test]
fn a_byte_order_mark_stays_first() {
    let library = Library::new();
    let original = "\u{FEFF}# Hi\r\n".as_bytes();
    let (vault, id, hash) = only_note(&library, original);
    vault.ensure_id(&id, &hash).unwrap();
    let expected = [
        "\u{FEFF}".as_bytes(),
        format!("---\r\nid: {id}\r\n---\r\n").as_bytes(),
        b"# Hi\r\n",
    ]
    .concat();
    assert_eq!(library.bytes("Note.md"), expected);
}

#[test]
fn an_empty_file_gets_only_the_block() {
    let library = Library::new();
    let (vault, id, hash) = only_note(&library, b"");
    vault.ensure_id(&id, &hash).unwrap();
    assert_eq!(
        library.bytes("Note.md"),
        format!("---\nid: {id}\n---\n").into_bytes()
    );
}

#[test]
fn front_matter_without_an_id_keeps_its_keys_order_and_comments() {
    let library = Library::new();
    let original =
        "---\r\n# keep me\r\nzeta: [1,  2]\r\nalpha: 'two'   # trailing\r\n---\r\nText\r\n";
    let (vault, id, hash) = only_note(&library, original.as_bytes());
    vault.ensure_id(&id, &hash).unwrap();
    let expected = format!("---\r\nid: {id}\r\n# keep me\r\nzeta: [1,  2]\r\nalpha: 'two'   # trailing\r\n---\r\nText\r\n");
    assert_eq!(library.bytes("Note.md"), expected.into_bytes());
}

#[test]
fn damaged_front_matter_is_refused_and_nothing_changes() {
    for original in [
        "---\nunclosed: true\nText\n",
        "---\n- a\n- b\n---\nText\n",
        "---\nid: not-a-uuid\n---\nText\n",
    ] {
        let library = Library::new();
        let (vault, id, hash) = only_note(&library, original.as_bytes());
        let error = vault.ensure_id(&id, &hash).unwrap_err();
        assert!(
            matches!(error, Error::InvalidName { .. }),
            "{original:?}: {error:?}"
        );
        assert_eq!(library.bytes("Note.md"), original.as_bytes());
    }
}

#[test]
fn a_note_that_has_an_id_is_not_written() {
    let library = Library::new();
    let original = with_id("01a28700-0000-7000-8000-000000000001", "---\nText\n", "\n");
    let (vault, id, hash) = only_note(&library, &original);
    let note = vault.ensure_id(&id, &hash).unwrap();
    assert_eq!(note.hash, hash);
    assert_eq!(library.bytes("Note.md"), original);
}

#[test]
fn a_change_made_elsewhere_stops_it_and_changes_nothing() {
    let library = Library::new();
    let (vault, id, hash) = only_note(&library, b"# Mine\n");
    library.write("Note.md", b"# Theirs\n");
    let error = vault.ensure_id(&id, &hash).unwrap_err();
    assert!(matches!(error, Error::Conflict), "{error:?}");
    assert_eq!(library.bytes("Note.md"), b"# Theirs\n");
    assert!(
        fs::read_dir(library.root()).unwrap().count() == 1,
        "no conflict copy is made"
    );
}

#[test]
fn a_missing_note_is_not_found() {
    let library = Library::new();
    let (vault, id, hash) = only_note(&library, b"# Gone\n");
    fs::remove_file(library.root().join("Note.md")).unwrap();
    let error = vault.ensure_id(&id, &hash).unwrap_err();
    assert!(matches!(error, Error::NotFound), "{error:?}");
}

#[cfg(unix)]
#[test]
fn a_read_only_file_is_not_changed() {
    use std::os::unix::fs::PermissionsExt;
    let library = Library::new();
    let (vault, id, hash) = only_note(&library, b"# Mine\n");
    let path = library.root().join("Note.md");
    // The core replaces files through their folder, so the folder is what must refuse.
    let folder = library.root();
    fs::set_permissions(&folder, fs::Permissions::from_mode(0o555)).unwrap();
    // A user who may write anyway (root) cannot show a refusal.
    let writable = fs::write(folder.join("probe"), b"").is_ok();
    let result = vault.ensure_id(&id, &hash);
    fs::set_permissions(&folder, fs::Permissions::from_mode(0o755)).unwrap();
    if writable {
        return;
    }
    let error = result.unwrap_err();
    assert!(matches!(error, Error::Io { .. }), "{error:?}");
    assert_eq!(fs::read(&path).unwrap(), b"# Mine\n");
}

#[test]
fn pinning_works_after_the_id_is_written() {
    let library = Library::new();
    let (vault, id, hash) = only_note(&library, b"# Mine\n");
    assert!(vault.pin(&id).is_err());
    vault.ensure_id(&id, &hash).unwrap();
    vault.pin(&id).unwrap();
    assert_eq!(vault.list_pinned().unwrap(), vec![id]);
}

#[test]
fn a_conflict_copy_does_not_take_its_notes_id_when_nothing_is_remembered() {
    let library = Library::new();
    let id = "0b6f4f4e-6f4c-4a53-9d2e-1f7a3f0c9a11";
    let text = format!("---\nid: {id}\n---\nbody\n");
    library.write("Note.md", text.as_bytes());
    library.write("Note (conflict 2026-12-26 101500).md", text.as_bytes());
    let notes = library.open().list_notes().unwrap();
    let owner = notes.iter().find(|note| note.id == id).unwrap();
    assert_eq!(owner.path, "Note.md");
    assert_eq!(notes.len(), 2);
}
