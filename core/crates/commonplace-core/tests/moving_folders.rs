//! Moving or renaming a folder keeps every note's bytes and id, never replaces anything,
//! and refuses a cycle, a link or a taken name.

use std::fs;

use commonplace_core::{Error, Vault};

fn vault(folder: &tempfile::TempDir) -> Vault {
    let root = folder.path().join("Library");
    fs::create_dir_all(&root).unwrap();
    Vault::open(&root, &folder.path().join("State")).unwrap()
}

fn root(folder: &tempfile::TempDir) -> std::path::PathBuf {
    folder.path().join("Library")
}

/// A note in a folder that is made first, as the app does.
fn note_in(
    folder: &tempfile::TempDir,
    vault: &Vault,
    title: &str,
    at: &str,
) -> commonplace_core::NoteContent {
    fs::create_dir_all(root(folder).join(at)).unwrap();
    vault.create_note_in(Some(title), at).unwrap()
}

#[test]
fn a_populated_folder_moves_with_its_notes_bytes_and_ids() {
    let folder = tempfile::tempdir().unwrap();
    let vault = vault(&folder);
    let note = note_in(&folder, &vault, "Packing list", "Travel/Japan");
    let bytes = fs::read(root(&folder).join(&note.meta.path)).unwrap();
    fs::create_dir_all(root(&folder).join("Work")).unwrap();

    let moved = vault.move_folder("Travel/Japan", "Work", "Japan").unwrap();
    assert_eq!(moved.new_path, "Work/Japan");
    let now = vault.read_note(&note.meta.id).unwrap();
    assert_eq!(now.meta.path, "Work/Japan/Packing list.md");
    assert_eq!(fs::read(root(&folder).join(&now.meta.path)).unwrap(), bytes);
    assert!(!root(&folder).join("Travel/Japan").exists());
}

#[test]
fn renaming_is_a_move_within_the_parent() {
    let folder = tempfile::tempdir().unwrap();
    let vault = vault(&folder);
    let note = note_in(&folder, &vault, "A", "Trips");
    let moved = vault.move_folder("Trips", "", "Travel").unwrap();
    assert_eq!(moved.new_path, "Travel");
    assert_eq!(
        vault.read_note(&note.meta.id).unwrap().meta.path,
        "Travel/A.md"
    );
}

#[test]
fn a_taken_name_is_refused_and_nothing_changes() {
    let folder = tempfile::tempdir().unwrap();
    let vault = vault(&folder);
    let a = note_in(&folder, &vault, "A", "One");
    let b = note_in(&folder, &vault, "B", "Two");
    assert!(matches!(
        vault.move_folder("One", "", "Two"),
        Err(Error::AlreadyExists)
    ));
    // Even a name differing only in capitals, or a file's name.
    assert!(matches!(
        vault.move_folder("One", "", "two"),
        Err(Error::AlreadyExists)
    ));
    fs::write(root(&folder).join("Plain"), "x").unwrap();
    assert!(matches!(
        vault.move_folder("One", "", "Plain"),
        Err(Error::AlreadyExists)
    ));
    assert_eq!(vault.read_note(&a.meta.id).unwrap().meta.path, "One/A.md");
    assert_eq!(vault.read_note(&b.meta.id).unwrap().meta.path, "Two/B.md");
}

#[test]
fn a_folder_never_goes_into_itself_or_below() {
    let folder = tempfile::tempdir().unwrap();
    let vault = vault(&folder);
    note_in(&folder, &vault, "A", "Trips/Japan");
    for parent in ["Trips", "Trips/Japan", "trips/japan"] {
        assert!(matches!(
            vault.move_folder("Trips", parent, "Trips"),
            Err(Error::InvalidName { .. })
        ));
    }
    assert!(root(&folder).join("Trips/Japan").is_dir());
    assert!(matches!(
        vault.move_folder("", "Trips", "X"),
        Err(Error::InvalidName { .. })
    ));
}

#[test]
fn a_change_of_capitals_on_the_folder_itself_is_allowed() {
    let folder = tempfile::tempdir().unwrap();
    let vault = vault(&folder);
    let note = note_in(&folder, &vault, "A", "work");
    let moved = vault.move_folder("work", "", "Work").unwrap();
    assert_eq!(moved.new_path, "Work");
    assert_eq!(
        vault.read_note(&note.meta.id).unwrap().meta.path,
        "Work/A.md"
    );
    let names: Vec<String> = fs::read_dir(root(&folder))
        .unwrap()
        .map(|e| e.unwrap().file_name().to_string_lossy().into_owned())
        .collect();
    assert!(names.contains(&"Work".to_owned()), "{names:?}");
}

#[test]
fn bad_names_hidden_and_attachment_places_are_refused() {
    let folder = tempfile::tempdir().unwrap();
    let vault = vault(&folder);
    note_in(&folder, &vault, "A", "One");
    for name in ["", " x", ".hidden", "a/b", "a\\b", "..", "attachments"] {
        assert!(
            matches!(
                vault.move_folder("One", "", name),
                Err(Error::InvalidName { .. })
            ),
            "{name:?}"
        );
    }
    assert!(matches!(
        vault.move_folder(".commonplace", "", "X"),
        Err(Error::UnsafePath)
    ));
    assert!(matches!(
        vault.move_folder("One", ".commonplace", "One"),
        Err(Error::UnsafePath)
    ));
}

#[test]
fn a_missing_source_or_parent_is_not_found() {
    let folder = tempfile::tempdir().unwrap();
    let vault = vault(&folder);
    note_in(&folder, &vault, "A", "One");
    assert!(matches!(
        vault.move_folder("Nope", "", "X"),
        Err(Error::NotFound)
    ));
    assert!(matches!(
        vault.move_folder("One", "Nope", "One"),
        Err(Error::NotFound)
    ));
}

#[cfg(unix)]
#[test]
fn a_link_is_never_followed_or_moved_through() {
    let folder = tempfile::tempdir().unwrap();
    let vault = vault(&folder);
    note_in(&folder, &vault, "A", "One");
    let outside = folder.path().join("Outside");
    fs::create_dir_all(&outside).unwrap();
    std::os::unix::fs::symlink(&outside, root(&folder).join("Link")).unwrap();
    assert!(matches!(
        vault.move_folder("Link", "", "X"),
        Err(Error::UnsafePath)
    ));
    assert!(matches!(
        vault.move_folder("One", "Link", "One"),
        Err(Error::UnsafePath)
    ));
    assert!(outside.read_dir().unwrap().next().is_none());
}

#[test]
fn a_folder_changed_outside_the_app_is_found_or_refused_not_guessed() {
    let folder = tempfile::tempdir().unwrap();
    let vault = vault(&folder);
    let note = note_in(&folder, &vault, "A", "One");
    // Taken by another program after the app last looked.
    fs::create_dir_all(root(&folder).join("Two")).unwrap();
    assert!(matches!(
        vault.move_folder("One", "", "Two"),
        Err(Error::AlreadyExists)
    ));
    // Moved away by another program: nothing to move.
    fs::rename(root(&folder).join("One"), root(&folder).join("Gone")).unwrap();
    assert!(matches!(
        vault.move_folder("One", "", "Three"),
        Err(Error::NotFound)
    ));
    // The note is still found by id, wherever it now is.
    assert_eq!(
        vault.read_note(&note.meta.id).unwrap().meta.path,
        "Gone/A.md"
    );
}

#[test]
fn a_note_with_no_id_of_its_own_stays_a_note_after_a_move() {
    let folder = tempfile::tempdir().unwrap();
    let vault = vault(&folder);
    fs::create_dir_all(root(&folder).join("Old")).unwrap();
    fs::write(root(&folder).join("Old/Plain.md"), "just text\n").unwrap();
    vault.move_folder("Old", "", "New").unwrap();
    assert_eq!(
        fs::read(root(&folder).join("New/Plain.md")).unwrap(),
        b"just text\n"
    );
    assert!(vault
        .list_notes()
        .unwrap()
        .iter()
        .any(|n| n.path == "New/Plain.md"));
}
