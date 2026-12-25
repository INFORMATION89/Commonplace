//! Looks and attachments: the two files a library keeps besides notes.

use std::fs;

use commonplace_core::{config::*, Error, LooksSave, Vault};

fn vault() -> (tempfile::TempDir, Vault) {
    let folder = tempfile::tempdir().unwrap();
    let vault = Vault::open(&folder.path().join("Library"), &folder.path().join("State")).unwrap();
    (folder, vault)
}

fn saved(result: LooksSave) -> commonplace_core::LooksFile {
    match result {
        LooksSave::Saved { file } => file,
        LooksSave::Changed { .. } => panic!("expected saved"),
    }
}

#[test]
fn looks_start_empty_and_round_trip() {
    let (_folder, vault) = vault();
    let empty = vault.read_looks().unwrap();
    assert_eq!(empty.text, "");
    let first = saved(vault.save_looks("{\"format\":1}", &empty.hash).unwrap());
    assert_eq!(first.text, "{\"format\":1}");
    assert_eq!(vault.read_looks().unwrap(), first);
    // The same text again changes nothing.
    assert_eq!(
        saved(vault.save_looks("{\"format\":1}", &first.hash).unwrap()),
        first
    );
}

#[test]
fn looks_never_overwrite_a_version_they_have_not_seen() {
    let (folder, vault) = vault();
    let empty = vault.read_looks().unwrap();
    let first = saved(vault.save_looks("one", &empty.hash).unwrap());
    // Someone else writes the file.
    fs::write(
        folder
            .path()
            .join("Library")
            .join(APP_FOLDER)
            .join(LOOKS_FILE),
        "elsewhere",
    )
    .unwrap();
    let LooksSave::Changed { file } = vault.save_looks("two", &first.hash).unwrap() else {
        panic!("expected changed");
    };
    assert_eq!(file.text, "elsewhere");
    assert_eq!(
        fs::read_to_string(
            folder
                .path()
                .join("Library")
                .join(APP_FOLDER)
                .join(LOOKS_FILE)
        )
        .unwrap(),
        "elsewhere"
    );
}

#[test]
fn looks_written_elsewhere_are_kept_before_they_are_replaced_and_our_own_are_not() {
    let (folder, vault) = vault();
    let path = folder
        .path()
        .join("Library")
        .join(APP_FOLDER)
        .join(LOOKS_FILE);
    fs::create_dir_all(path.parent().unwrap()).unwrap();
    fs::write(&path, [0xff, 0xfe, 0x00, 0x41]).unwrap(); // not text
    let unreadable = vault.read_looks().unwrap();
    assert_eq!(unreadable.text, "", "bytes that are not text read as empty");
    let first = saved(vault.save_looks("mine", &unreadable.hash).unwrap());
    let kept = folder
        .path()
        .join("State")
        .join(RECOVERED_FOLDER)
        .join(LOOKS_RECOVERED_FOLDER);
    let files: Vec<_> = fs::read_dir(&kept)
        .unwrap()
        .map(|entry| fs::read(entry.unwrap().path()).unwrap())
        .collect();
    assert_eq!(files, vec![vec![0xff, 0xfe, 0x00, 0x41]]);
    saved(vault.save_looks("mine too", &first.hash).unwrap());
    assert_eq!(
        fs::read_dir(&kept).unwrap().count(),
        1,
        "this app's own earlier version is not kept"
    );
}

#[test]
fn looks_have_a_size_limit_and_are_not_notes() {
    let (_folder, vault) = vault();
    let empty = vault.read_looks().unwrap();
    assert!(matches!(
        vault.save_looks(&"x".repeat(MAX_LOOKS_BYTES + 1), &empty.hash),
        Err(Error::TooLarge { .. })
    ));
    saved(vault.save_looks("{}", &empty.hash).unwrap());
    assert!(vault.list_notes().unwrap().is_empty());
}

#[test]
fn attachments_get_readable_names_and_never_replace() {
    let (folder, vault) = vault();
    let note = vault.create_note(Some("Trip")).unwrap();
    let first = vault
        .add_attachment("My Photo.PNG", b"one", &note.meta.id)
        .unwrap();
    assert_eq!(first.path, "attachments/My Photo.png");
    assert_eq!(first.link, "attachments/My%20Photo.png");
    let second = vault
        .add_attachment("my photo.png", b"two", &note.meta.id)
        .unwrap();
    assert_eq!(
        second.path, "attachments/my photo 2.png",
        "a taken name (any letter case) gets a number"
    );
    assert_eq!(vault.read_attachment(&first.path).unwrap(), b"one");
    assert_eq!(vault.read_attachment(&second.path).unwrap(), b"two");
    assert!(
        vault.list_notes().unwrap().len() == 1,
        "attachments are not notes"
    );
    assert_eq!(
        fs::read_dir(folder.path().join("Library").join(ATTACHMENTS_FOLDER))
            .unwrap()
            .count(),
        2
    );
}

#[test]
fn an_attachment_link_is_relative_to_the_notes_own_folder() {
    let (folder, vault) = vault();
    fs::create_dir_all(folder.path().join("Library/Deep/Er")).unwrap();
    fs::write(
        folder.path().join("Library/Deep/Er/Nested.md"),
        "---\nid: 11111111-1111-4111-8111-111111111111\n---\n",
    )
    .unwrap();
    let attachment = vault
        .add_attachment("ü (1).jpg", b"x", "11111111-1111-4111-8111-111111111111")
        .unwrap();
    assert_eq!(attachment.path, "attachments/ü (1).jpg");
    assert_eq!(attachment.link, "../../attachments/ü%20%281%29.jpg");
}

#[test]
fn attachment_names_and_limits_are_checked() {
    let (_folder, vault) = vault();
    let note = vault.create_note(None).unwrap();
    let id = &note.meta.id;
    for bad in [
        "run.exe",
        "script.sh",
        "noextension",
        "x.png.app",
        ".png.dmg",
        "",
    ] {
        assert!(
            matches!(
                vault.add_attachment(bad, b"x", id),
                Err(Error::InvalidName { .. })
            ),
            "{bad}"
        );
    }
    // A path in the name is only a name.
    assert_eq!(
        vault
            .add_attachment("../../etc/evil.png", b"x", id)
            .unwrap()
            .path,
        "attachments/evil.png"
    );
    assert_eq!(
        vault.add_attachment("...png", b"x", id).unwrap().path,
        "attachments/Attachment.png"
    );
    assert!(matches!(
        vault.add_attachment("big.png", &vec![0; MAX_ATTACHMENT_BYTES + 1], id),
        Err(Error::TooLarge { .. })
    ));
    assert!(matches!(
        vault.add_attachment("a.png", b"x", "no-such-note"),
        Err(Error::NotFound)
    ));
}

#[test]
fn reading_an_attachment_cannot_leave_the_folder() {
    let (folder, vault) = vault();
    let note = vault.create_note(None).unwrap();
    vault.add_attachment("a.png", b"x", &note.meta.id).unwrap();
    fs::write(folder.path().join("Library/secret.png"), "secret").unwrap();
    for bad in [
        "attachments/../secret.png",
        "../secret.png",
        "/etc/passwd",
        "secret.png",
        "attachments",
        "attachments/",
        "attachments//a.png",
        "attachments/./a.png",
        "attachments\\..\\secret.png",
        "Untitled.md",
        "attachments/a.exe",
    ] {
        assert!(vault.read_attachment(bad).is_err(), "{bad}");
    }
    assert!(matches!(
        vault.read_attachment("attachments/missing.png"),
        Err(Error::NotFound)
    ));
    // A different letter case names the same file on a disk that ignores case and no file on one that does not.
    // Either way it can only ever give this folder's own file.
    if let Ok(bytes) = vault.read_attachment("Attachments/a.png") {
        assert_eq!(bytes, b"x");
    }
}

#[cfg(unix)]
#[test]
fn links_are_never_followed() {
    use std::os::unix::fs::symlink;
    let (folder, vault) = vault();
    let note = vault.create_note(None).unwrap();
    let library = folder.path().join("Library");
    fs::write(folder.path().join("outside.png"), "outside").unwrap();
    fs::create_dir_all(library.join(ATTACHMENTS_FOLDER)).unwrap();
    symlink(
        folder.path().join("outside.png"),
        library.join("attachments/link.png"),
    )
    .unwrap();
    assert!(matches!(
        vault.read_attachment("attachments/link.png"),
        Err(Error::UnsafePath)
    ));
    // The folder itself a link: nothing is written through it.
    fs::remove_dir_all(library.join(ATTACHMENTS_FOLDER)).unwrap();
    fs::create_dir(folder.path().join("elsewhere")).unwrap();
    symlink(
        folder.path().join("elsewhere"),
        library.join(ATTACHMENTS_FOLDER),
    )
    .unwrap();
    assert!(matches!(
        vault.add_attachment("a.png", b"x", &note.meta.id),
        Err(Error::UnsafePath)
    ));
    assert_eq!(
        fs::read_dir(folder.path().join("elsewhere"))
            .unwrap()
            .count(),
        0
    );
}

#[test]
fn library_details_follow_the_looks_rules_in_their_own_file() {
    let (folder, vault) = vault();
    let empty = vault.read_library().unwrap();
    assert_eq!(empty.text, "");
    let first = saved(vault.save_library("{\"format\":1}", &empty.hash).unwrap());
    assert_eq!(vault.read_library().unwrap(), first);
    assert_eq!(vault.read_looks().unwrap().text, "");
    let path = folder
        .path()
        .join("Library")
        .join(APP_FOLDER)
        .join(LIBRARY_FILE);
    fs::write(&path, "elsewhere").unwrap();
    let LooksSave::Changed { file } = vault.save_library("two", &first.hash).unwrap() else {
        panic!("expected changed");
    };
    assert_eq!(file.text, "elsewhere");
    assert_eq!(fs::read_to_string(&path).unwrap(), "elsewhere");
}

#[test]
fn a_damaged_library_file_is_an_error_and_is_left_alone() {
    let (folder, vault) = vault();
    let path = folder
        .path()
        .join("Library")
        .join(APP_FOLDER)
        .join(LIBRARY_FILE);
    let empty = vault.read_library().unwrap();
    fs::create_dir_all(path.parent().unwrap()).unwrap();
    fs::write(&path, [0xff, 0xfe, 0x00, 0x41]).unwrap();
    assert!(matches!(vault.read_library(), Err(Error::NotText)));
    assert!(matches!(
        vault.save_library("{\"format\":1}", &empty.hash),
        Err(Error::NotText)
    ));
    assert_eq!(fs::read(&path).unwrap(), [0xff, 0xfe, 0x00, 0x41]);
    // A zero-byte file is new; whitespace comes back as it is, for the app to refuse.
    fs::write(&path, "").unwrap();
    assert_eq!(vault.read_library().unwrap(), empty);
    fs::write(&path, " \n").unwrap();
    assert_eq!(vault.read_library().unwrap().text, " \n");
}

#[test]
fn a_note_is_made_in_an_existing_folder_and_nowhere_else() {
    let (folder, vault) = vault();
    let library = folder.path().join("Library");
    fs::create_dir_all(library.join("Travel/Japan")).unwrap();
    let note = vault.create_note_in(Some("Plan"), "Travel/Japan").unwrap();
    assert_eq!(note.meta.path, "Travel/Japan/Plan.md");
    assert_eq!(
        vault
            .create_note_in(Some("Plan"), "Travel/Japan/")
            .unwrap()
            .meta
            .path,
        "Travel/Japan/Plan 2.md"
    );
    for bad in ["Gone", "../Outside", ".commonplace", "attachments"] {
        assert!(vault.create_note_in(Some("Lost"), bad).is_err(), "{bad}");
    }
    assert!(!library.join("Gone").exists() && !library.join("Lost.md").exists());
}

#[test]
fn a_new_note_records_when_it_was_made_and_keeps_it() {
    let (folder, vault) = vault();
    let note = vault.create_note(Some("Dated")).unwrap();
    let made = note.meta.created_ms.unwrap();
    assert!(note.text.contains("\ncreated: "));
    let renamed = vault.rename_note(&note.meta.id, "Renamed").unwrap();
    assert_eq!(renamed.created_ms, Some(made));
    fs::write(folder.path().join("Library/Old.md"), "text\n").unwrap();
    let old = vault
        .list_notes()
        .unwrap()
        .into_iter()
        .find(|meta| meta.title == "Old")
        .unwrap();
    assert_eq!(old.created_ms, None);
}
