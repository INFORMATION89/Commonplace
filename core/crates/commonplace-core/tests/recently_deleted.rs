//! Recently Deleted and renaming, against a real temporary library.

use std::fs;
use std::path::PathBuf;

use commonplace_core::{Error, Vault};

struct Library {
    folder: tempfile::TempDir,
}

impl Library {
    fn new() -> Library {
        Library {
            folder: tempfile::tempdir().unwrap(),
        }
    }
    fn root(&self) -> PathBuf {
        self.folder.path().join("Library")
    }
    fn state(&self) -> PathBuf {
        self.folder.path().join("State")
    }
    fn entry(&self, deletion_id: &str) -> PathBuf {
        self.state().join("recently-deleted").join(deletion_id)
    }
    fn open(&self) -> Vault {
        Vault::open(&self.root(), &self.state()).unwrap()
    }
    fn write(&self, relative: &str, bytes: &[u8]) {
        let path = self.root().join(relative);
        fs::create_dir_all(path.parent().unwrap()).unwrap();
        fs::write(path, bytes).unwrap();
    }
    fn bytes(&self, relative: &str) -> Vec<u8> {
        fs::read(self.root().join(relative)).unwrap()
    }
    fn files(&self) -> Vec<String> {
        let mut names: Vec<String> = fs::read_dir(self.root())
            .unwrap()
            .map(|e| e.unwrap().file_name().into_string().unwrap())
            .collect();
        names.sort();
        names
    }
}

/// Bytes the core must hand back untouched.
const AWKWARD: &[&[u8]] = &[
    b"\xEF\xBB\xBFwith a mark\r\n",
    b"windows\r\nlines\r\n",
    b"mixed\r\nand\nand\rlast",
    "caf\u{e9} \u{2615} \u{65e5}\u{672c}\n".as_bytes(),
    b"---\nid: 0192a1b2-0000-7000-8000-0000000000aa\n---\nbody  \t",
    b"",
    b"\xff\xfe not text",
];

#[test]
fn delete_and_restore_give_back_the_exact_bytes() {
    for (index, bytes) in AWKWARD.iter().enumerate() {
        let library = Library::new();
        let name = format!("Book/Caf\u{e9} {index}.md");
        library.write(&name, bytes);
        let vault = library.open();
        let note = vault.list_notes().unwrap().remove(0);

        let gone = vault.delete_note(&note.id).unwrap();
        assert_eq!(gone.path, name);
        assert!(vault.list_notes().unwrap().is_empty());
        let kept = library.entry(&gone.deletion_id).join("note.md");
        assert_eq!(fs::read(kept).unwrap(), *bytes);
        // It survives a restart.
        drop(vault);
        let vault = library.open();
        assert_eq!(vault.list_deleted().unwrap(), vec![gone.clone()]);

        // Even when its folder went away too.
        fs::remove_dir(library.root().join("Book")).unwrap();
        let restored = vault.restore_deleted(&gone.deletion_id).unwrap();
        assert_eq!(restored.path, name);
        assert_eq!(library.bytes(&name), *bytes);
        assert!(vault.list_deleted().unwrap().is_empty());
        assert!(!library.entry(&gone.deletion_id).exists());
    }
}

#[test]
fn undo_keeps_the_note_its_identity() {
    let library = Library::new();
    let vault = library.open();
    let note = vault.create_note(Some("Plan")).unwrap();

    let gone = vault.delete_note(&note.meta.id).unwrap();
    assert!(matches!(
        vault.read_note(&note.meta.id),
        Err(Error::NotFound)
    ));
    let restored = vault.restore_deleted(&gone.deletion_id).unwrap();

    assert_eq!(restored.id, note.meta.id);
    assert_eq!(vault.read_note(&note.meta.id).unwrap().text, note.text);
}

#[test]
fn restore_never_replaces_what_is_there_now() {
    for occupant in ["Plan.md", "plan.md"] {
        let library = Library::new();
        let vault = library.open();
        let note = vault.create_note(Some("Plan")).unwrap();
        let gone = vault.delete_note(&note.meta.id).unwrap();
        library.write(occupant, b"someone else");

        let result = vault.restore_deleted(&gone.deletion_id);

        assert!(matches!(result, Err(Error::Conflict)));
        assert_eq!(library.bytes(occupant), b"someone else");
        assert_eq!(library.files(), vec![occupant.to_owned()]);
        assert_eq!(vault.list_deleted().unwrap(), vec![gone]);
    }
}

#[test]
fn restore_refuses_a_copy_that_no_longer_matches() {
    let library = Library::new();
    let vault = library.open();
    let note = vault.create_note(Some("Plan")).unwrap();
    let gone = vault.delete_note(&note.meta.id).unwrap();
    let kept = library.entry(&gone.deletion_id).join("note.md");
    fs::write(&kept, b"damaged").unwrap();

    assert!(matches!(
        vault.restore_deleted(&gone.deletion_id),
        Err(Error::Io { .. })
    ));
    assert!(library.files().is_empty());
    assert_eq!(fs::read(&kept).unwrap(), b"damaged");
}

#[test]
fn a_record_cannot_restore_outside_the_library() {
    for path in [
        "../outside.md",
        "/outside.md",
        "Book/../../outside.md",
        "script.sh",
    ] {
        let library = Library::new();
        let vault = library.open();
        let note = vault.create_note(Some("Plan")).unwrap();
        let gone = vault.delete_note(&note.meta.id).unwrap();
        let record = library.entry(&gone.deletion_id).join("entry.txt");
        let text = fs::read_to_string(&record).unwrap();
        let changed = text.replace("path=Plan.md", &format!("path={path}"));
        fs::write(&record, changed).unwrap();

        assert!(matches!(
            vault.restore_deleted(&gone.deletion_id),
            Err(Error::UnsafePath)
        ));
        assert!(library.files().is_empty());
        assert!(!library.folder.path().join("outside.md").exists());
    }
}

#[test]
fn purge_removes_only_the_chosen_note() {
    let library = Library::new();
    let vault = library.open();
    let first = vault.create_note(Some("First")).unwrap();
    let second = vault.create_note(Some("Second")).unwrap();
    let first = vault.delete_note(&first.meta.id).unwrap();
    let second = vault.delete_note(&second.meta.id).unwrap();

    vault.purge_deleted(&first.deletion_id).unwrap();

    assert!(!library.entry(&first.deletion_id).exists());
    assert_eq!(vault.list_deleted().unwrap(), vec![second]);
    let gone = first.deletion_id.as_str();
    for id in [gone, "..", "", "not-an-id", "../deleted"] {
        assert!(matches!(vault.purge_deleted(id), Err(Error::NotFound)));
        assert!(matches!(vault.restore_deleted(id), Err(Error::NotFound)));
    }
}

/// A crash can stop a delete, restore or purge between any two steps. Each
/// state it can leave is built here, then the library is opened again.
#[test]
fn an_interruption_never_loses_a_note() {
    let library = Library::new();
    let vault = library.open();
    let note = vault.create_note(Some("Plan")).unwrap();
    let bytes = library.bytes("Plan.md");
    let gone = vault.delete_note(&note.meta.id).unwrap();
    let entry = library.entry(&gone.deletion_id);
    let record = fs::read(entry.join("entry.txt")).unwrap();

    // Delete stopped after the record, before the note was removed; the same
    // state follows a restore stopped before the entry was removed.
    library.write("Plan.md", &bytes);
    let vault = library.open();
    assert_eq!(vault.list_notes().unwrap().len(), 1);
    assert_eq!(vault.list_deleted().unwrap().len(), 1);
    assert!(matches!(
        vault.restore_deleted(&gone.deletion_id),
        Err(Error::Conflict)
    ));
    assert_eq!(library.bytes("Plan.md"), bytes);

    // Delete stopped before the record, or a purge or restore stopped after
    // removing it: not listed, and moved aside rather than thrown away.
    fs::remove_file(entry.join("entry.txt")).unwrap();
    let vault = library.open();
    assert!(vault.list_deleted().unwrap().is_empty());
    let aside = library
        .state()
        .join("recovered")
        .join(format!("recently-deleted-{}", gone.deletion_id));
    assert_eq!(fs::read(aside.join("note.md")).unwrap(), bytes);
    assert!(!entry.exists());

    // A record with no bytes is not a note either.
    fs::create_dir_all(&entry).unwrap();
    fs::write(entry.join("entry.txt"), &record).unwrap();
    fs::remove_dir_all(&aside).unwrap();
    let vault = library.open();
    assert!(vault.list_deleted().unwrap().is_empty());
    assert_eq!(fs::read(aside.join("entry.txt")).unwrap(), record);
}

#[test]
fn an_entry_from_a_newer_version_is_left_in_place() {
    let library = Library::new();
    let vault = library.open();
    let note = vault.create_note(Some("Plan")).unwrap();
    let gone = vault.delete_note(&note.meta.id).unwrap();
    let record = library.entry(&gone.deletion_id).join("entry.txt");
    fs::write(&record, "format=99\n").unwrap();

    let vault = library.open();
    assert!(vault.list_deleted().unwrap().is_empty());
    assert!(library.entry(&gone.deletion_id).join("note.md").exists());
}

/// A delete that cannot finish leaves the note where it was and no phantom.
#[cfg(windows)]
#[test]
fn a_blocked_delete_keeps_the_note_and_lists_nothing() {
    use std::os::windows::fs::OpenOptionsExt;
    const SHARE_READ_AND_WRITE_ONLY: u32 = 0x1 | 0x2;

    let library = Library::new();
    let vault = library.open();
    let note = vault.create_note(Some("Plan")).unwrap();
    let held = fs::OpenOptions::new()
        .read(true)
        .share_mode(SHARE_READ_AND_WRITE_ONLY)
        .open(library.root().join("Plan.md"))
        .unwrap();

    assert!(vault.delete_note(&note.meta.id).is_err());
    drop(held);

    assert_eq!(library.files(), vec!["Plan.md".to_owned()]);
    assert!(vault.list_deleted().unwrap().is_empty());
}

#[test]
fn changing_only_the_letter_case_renames_the_note() {
    let library = Library::new();
    let vault = library.open();
    let note = vault.create_note(Some("plan")).unwrap();

    let renamed = vault.rename_note(&note.meta.id, "PLAN").unwrap();

    assert_eq!(renamed.path, "PLAN.md");
    assert_eq!(library.files(), vec!["PLAN.md".to_owned()]);
    assert_eq!(library.bytes("PLAN.md"), note.text.as_bytes());
}
