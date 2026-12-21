//! Moving one note between library folders keeps its identity and bytes, and
//! never replaces what is already at the destination.

use std::fs;

use commonplace_core::{Error, Vault};

fn vault(folder: &tempfile::TempDir) -> Vault {
    let root = folder.path().join("Library");
    fs::create_dir_all(&root).unwrap();
    Vault::open(&root, &folder.path().join("State")).unwrap()
}

#[test]
fn into_a_new_folder_and_back_keeps_the_note() {
    let folder = tempfile::tempdir().unwrap();
    let vault = vault(&folder);
    let note = vault.create_note(Some("Packing list")).unwrap();
    let original = fs::read(folder.path().join("Library").join(&note.meta.path)).unwrap();

    let moved = vault.move_note(&note.meta.id, "Travel/Japan").unwrap();
    assert_eq!(moved.path, "Travel/Japan/Packing list.md");
    assert_eq!(moved.id, note.meta.id);
    assert_eq!(
        fs::read(folder.path().join("Library").join(&moved.path)).unwrap(),
        original
    );
    // The id still opens it, and the source folder is left in place.
    assert_eq!(
        vault.read_note(&note.meta.id).unwrap().meta.path,
        moved.path
    );
    assert!(folder.path().join("Library/Travel/Japan").is_dir());

    let back = vault.move_note(&note.meta.id, "").unwrap();
    assert_eq!(back.path, "Packing list.md");
    assert!(folder.path().join("Library/Travel/Japan").is_dir());
}

#[test]
fn a_same_named_note_is_never_replaced() {
    let folder = tempfile::tempdir().unwrap();
    let vault = vault(&folder);
    let note = vault.create_note(Some("Packing list")).unwrap();
    let root = folder.path().join("Library");
    fs::create_dir_all(root.join("Travel/Japan")).unwrap();
    fs::write(root.join("Travel/Japan/Packing list.md"), "theirs").unwrap();

    assert!(matches!(
        vault.move_note(&note.meta.id, "Travel/Japan"),
        Err(Error::AlreadyExists)
    ));
    assert_eq!(
        fs::read_to_string(root.join("Travel/Japan/Packing list.md")).unwrap(),
        "theirs"
    );
    assert_eq!(
        vault.read_note(&note.meta.id).unwrap().meta.path,
        note.meta.path
    );
}

#[test]
fn the_attachments_and_hidden_folders_are_refused() {
    let folder = tempfile::tempdir().unwrap();
    let vault = vault(&folder);
    let note = vault.create_note(None).unwrap();

    for destination in ["attachments", "Travel/.hidden", "../outside", "/absolute"] {
        assert!(
            matches!(
                vault.move_note(&note.meta.id, destination),
                Err(Error::UnsafePath)
            ),
            "{destination}"
        );
    }
    assert_eq!(
        vault.read_note(&note.meta.id).unwrap().meta.path,
        note.meta.path
    );
}
