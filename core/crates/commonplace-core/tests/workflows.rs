//! The user's workflows against a real temporary library, with synthetic notes.

use std::fs;
use std::path::PathBuf;

use commonplace_core::{Error, NoteContent, SaveResult, Vault};

struct Library {
    // Under the build folder, so the Recycle Bin test uses an ordinary volume.
    // Android has no Recycle Bin, and a device has no build folder.
    folder: tempfile::TempDir,
}

impl Library {
    fn new() -> Library {
        Library {
            folder: if cfg!(target_os = "android") {
                tempfile::tempdir().unwrap()
            } else {
                tempfile::tempdir_in(env!("CARGO_TARGET_TMPDIR")).unwrap()
            },
        }
    }
    fn root(&self) -> PathBuf {
        self.folder.path().join("Library")
    }
    fn state(&self) -> PathBuf {
        self.folder.path().join("State")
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

fn saved(result: SaveResult) -> NoteContent {
    match result {
        SaveResult::Saved { note } => note,
        other => panic!("expected Saved, got {other:?}"),
    }
}

fn conflict(result: SaveResult) -> NoteContent {
    match result {
        SaveResult::Conflict { copy } => copy,
        other => panic!("expected Conflict, got {other:?}"),
    }
}

#[test]
fn create_edit_save_reopen_gives_exact_bytes() {
    let library = Library::new();
    let vault = library.open();
    let note = vault.create_note(Some("Groceries")).unwrap();
    assert_eq!(note.meta.path, "Groceries.md");
    let lines: Vec<&str> = note.text.lines().collect();
    assert_eq!(lines.len(), 4);
    assert_eq!(lines[1], format!("id: {}", note.meta.id));
    assert!(lines[2].starts_with("created: ") && note.meta.created_ms.is_some());

    let text = format!("{}# Milk\n- [ ] eggs\t \n", note.text);
    let after = saved(vault.save_note(&note.meta.id, &text, &note.hash).unwrap());
    assert_eq!(after.text, text);
    drop(vault);

    let reopened = library.open();
    let listed = reopened.list_notes().unwrap();
    assert_eq!(listed.len(), 1);
    assert_eq!(listed[0].id, note.meta.id);
    assert_eq!(reopened.read_note(&note.meta.id).unwrap().text, text);
    assert_eq!(library.bytes("Groceries.md"), text.as_bytes());
}

#[test]
fn untitled_notes_are_numbered_and_never_replace() {
    let library = Library::new();
    library.write("untitled.md", b"mine");
    let vault = library.open();
    assert_eq!(vault.create_note(None).unwrap().meta.title, "Untitled 2");
    assert_eq!(vault.create_note(None).unwrap().meta.title, "Untitled 3");
    assert_eq!(library.bytes("untitled.md"), b"mine");
}

#[test]
fn rename_keeps_id_and_bytes() {
    let library = Library::new();
    let vault = library.open();
    let note = vault.create_note(Some("Old")).unwrap();
    let before = library.bytes("Old.md");

    let meta = vault.rename_note(&note.meta.id, "New: plan?").unwrap();
    assert_eq!(meta.title, "New- plan");
    assert_eq!(meta.id, note.meta.id);
    assert_eq!(library.bytes("New- plan.md"), before);
    assert_eq!(library.files(), ["New- plan.md"]);

    let meta = vault.rename_note(&note.meta.id, "NEW- PLAN").unwrap();
    assert_eq!(meta.title, "NEW- PLAN");
    assert_eq!(library.files(), ["NEW- PLAN.md"]);
}

#[test]
fn rename_refuses_a_taken_name_in_any_letter_case() {
    let library = Library::new();
    library.write("Taken.md", b"other");
    let vault = library.open();
    let note = vault.create_note(Some("Mine")).unwrap();
    assert!(matches!(
        vault.rename_note(&note.meta.id, "taken"),
        Err(Error::AlreadyExists)
    ));
    assert!(matches!(
        vault.rename_note(&note.meta.id, " .. "),
        Err(Error::InvalidName { .. })
    ));
    assert_eq!(library.bytes("Taken.md"), b"other");
    assert_eq!(library.files(), ["Mine.md", "Taken.md"]);
}

#[test]
fn a_title_cannot_leave_the_library() {
    let library = Library::new();
    let vault = library.open();
    let note = vault.create_note(Some("..\\..\\escape")).unwrap();
    assert!(!note.meta.path.contains(['/', '\\']));
    assert!(library.root().join(&note.meta.path).is_file());
}

#[test]
fn opening_and_listing_never_modify_a_file_without_an_id() {
    let library = Library::new();
    let original = b"# No id here\r\n";
    library.write("Plain.md", original);
    let vault = library.open();
    let meta = vault.list_notes().unwrap().remove(0);
    assert!(!meta.has_stable_id);
    let note = vault.read_note(&meta.id).unwrap();
    assert_eq!(library.bytes("Plain.md"), original);

    // Saving unchanged text is not an edit.
    saved(vault.save_note(&meta.id, &note.text, &note.hash).unwrap());
    assert_eq!(library.bytes("Plain.md"), original);
}

#[test]
fn identity_survives_rename_then_the_first_edit_writes_it() {
    let library = Library::new();
    library.write("Plain.md", b"# Body\r\n");
    let vault = library.open();
    let id = vault.list_notes().unwrap().remove(0).id;

    vault.rename_note(&id, "Renamed").unwrap();
    assert_eq!(library.bytes("Renamed.md"), b"# Body\r\n");
    assert_eq!(vault.list_notes().unwrap()[0].id, id);

    let note = vault.read_note(&id).unwrap();
    let edited = format!("{}more\r\n", note.text);
    let after = saved(vault.save_note(&id, &edited, &note.hash).unwrap());
    let expected = format!("---\r\nid: {id}\r\n---\r\n{edited}");
    assert_eq!(after.text, expected);
    assert!(after.meta.has_stable_id);
    assert_eq!(library.bytes("Renamed.md"), expected.as_bytes());
    assert_eq!(library.open().list_notes().unwrap()[0].id, id);
}

#[test]
fn unknown_frontmatter_bom_and_line_endings_survive_editing() {
    let library = Library::new();
    let original = "\u{FEFF}---\r\n# keep me\r\nzeta: [1,  2]\r\nalpha: 'two'   # trailing\r\n---\r\n\r\n<div>\r\n==odd== [[link|x]] %%c%%\r\n</div>\n mixed\r\n";
    library.write("Odd.md", original.as_bytes());
    let vault = library.open();
    let id = vault.list_notes().unwrap().remove(0).id;
    let note = vault.read_note(&id).unwrap();
    assert!(!note.text.starts_with('\u{FEFF}'));

    let edited = format!("{}added", note.text);
    saved(vault.save_note(&id, &edited, &note.hash).unwrap());
    let expected =
        format!("{original}added").replacen("---\r\n", &format!("---\r\nid: {id}\r\n"), 1);
    assert_eq!(library.bytes("Odd.md"), expected.as_bytes());
}

#[test]
fn a_foreign_id_is_never_changed() {
    let library = Library::new();
    library.write("Theirs.md", b"---\nid: 42\n---\n");
    let vault = library.open();
    let id = vault.list_notes().unwrap().remove(0).id;
    let note = vault.read_note(&id).unwrap();
    saved(
        vault
            .save_note(&id, "---\nid: 42\n---\nx", &note.hash)
            .unwrap(),
    );
    assert_eq!(library.bytes("Theirs.md"), b"---\nid: 42\n---\nx");
}

#[test]
fn a_stale_save_keeps_both_texts() {
    let library = Library::new();
    let vault = library.open();
    let note = vault.create_note(Some("Shared")).unwrap();
    let theirs = format!("{}their words\n", note.text);
    let mine = format!("{}my words\n", note.text);
    library.write("Shared.md", theirs.as_bytes());

    let copy = conflict(vault.save_note(&note.meta.id, &mine, &note.hash).unwrap());

    assert_eq!(library.bytes("Shared.md"), theirs.as_bytes());
    assert!(copy.meta.title.starts_with("Shared (conflict "));
    assert_ne!(copy.meta.id, note.meta.id);
    assert_eq!(copy.text, mine.replace(&note.meta.id, &copy.meta.id));
    assert_eq!(library.bytes(&copy.meta.path), copy.text.as_bytes());

    // Both stay separate notes, and further typing lands in the copy.
    assert_eq!(vault.list_notes().unwrap().len(), 2);
    assert_eq!(vault.read_note(&note.meta.id).unwrap().text, theirs);
    let more = format!("{}more\n", copy.text);
    let after = saved(vault.save_note(&copy.meta.id, &more, &copy.hash).unwrap());
    assert_eq!(after.meta.path, copy.meta.path);
}

#[test]
fn repeated_conflicts_never_overwrite_each_other() {
    let library = Library::new();
    let vault = library.open();
    let note = vault.create_note(Some("Busy")).unwrap();
    library.write("Busy.md", b"external");
    let first = conflict(vault.save_note(&note.meta.id, "one", &note.hash).unwrap());
    let second = conflict(vault.save_note(&note.meta.id, "two", &note.hash).unwrap());
    assert_ne!(first.meta.path, second.meta.path);
    assert!(first.text.ends_with("one"));
    assert!(second.text.ends_with("two"));
}

#[test]
fn an_external_change_is_visible_on_refresh() {
    let library = Library::new();
    let vault = library.open();
    let note = vault.create_note(Some("Watched")).unwrap();
    library.write("Watched.md", b"changed elsewhere");
    let now = vault.read_note(&note.meta.id);
    // The id left with the old content, so the note is found again by listing.
    let id = vault.list_notes().unwrap().remove(0).id;
    let fresh = vault.read_note(&id).unwrap();
    assert_eq!(fresh.text, "changed elsewhere");
    assert_ne!(fresh.hash, note.hash);
    assert_eq!(id, note.meta.id);
    assert_eq!(now.unwrap().text, "changed elsewhere");
}

#[test]
fn a_note_deleted_elsewhere_is_not_lost_on_save() {
    let library = Library::new();
    let vault = library.open();
    let note = vault.create_note(Some("Gone")).unwrap();
    fs::remove_file(library.root().join("Gone.md")).unwrap();
    vault.list_notes().unwrap();
    let copy = conflict(
        vault
            .save_note(&note.meta.id, "keep me", &note.hash)
            .unwrap(),
    );
    assert!(copy.text.ends_with("keep me"));
    assert_eq!(library.files(), [copy.meta.path]);
}

#[test]
fn a_file_replaced_by_another_note_is_not_overwritten() {
    let library = Library::new();
    let vault = library.open();
    let note = vault.create_note(Some("Swap")).unwrap();
    let other = b"---\nid: 0193a1b2-0000-7000-8000-00000000000a\n---\nother note\n";
    library.write("Swap.md", other);
    let copy = conflict(vault.save_note(&note.meta.id, "mine", &note.hash).unwrap());
    assert_eq!(library.bytes("Swap.md"), other);
    assert!(copy.text.ends_with("mine"));
}

#[test]
fn a_rename_outside_the_app_is_followed_by_id() {
    let library = Library::new();
    let vault = library.open();
    let note = vault.create_note(Some("Before")).unwrap();
    fs::rename(
        library.root().join("Before.md"),
        library.root().join("After.md"),
    )
    .unwrap();
    assert_eq!(
        vault.read_note(&note.meta.id).unwrap().meta.path,
        "After.md"
    );
}

#[test]
fn a_copied_file_gets_its_own_identity_and_the_original_keeps_the_id() {
    let library = Library::new();
    let vault = library.open();
    let note = vault.create_note(Some("Original")).unwrap();
    // Sorts before the original, so ordering alone would pick the wrong one.
    library.write("A copy.md", &library.bytes("Original.md"));
    let notes = vault.list_notes().unwrap();
    let copy = notes.iter().find(|n| n.title == "A copy").unwrap();
    assert_ne!(copy.id, note.meta.id);
    assert_eq!(
        vault.read_note(&note.meta.id).unwrap().meta.title,
        "Original"
    );

    let read = vault.read_note(&copy.id).unwrap();
    let text = format!("{}copy edit", read.text);
    let after = saved(vault.save_note(&copy.id, &text, &read.hash).unwrap());
    assert_eq!(after.meta.id, copy.id);
    assert_eq!(after.meta.title, "A copy");
    assert_eq!(
        vault.read_note(&note.meta.id).unwrap().meta.title,
        "Original"
    );
}

#[test]
fn nested_notes_are_listed_and_hidden_or_other_files_are_not() {
    let library = Library::new();
    library.write("Book/Section/Page.md", b"x");
    library.write(".obsidian/skip.md", b"x");
    library.write("attachments/skip.md", b"x");
    library.write("picture.png", b"x");
    library.write(".hidden.md", b"x");
    library.write("Upper.MD", b"x");
    let vault = library.open();
    let mut paths: Vec<_> = vault
        .list_notes()
        .unwrap()
        .into_iter()
        .map(|n| n.path)
        .collect();
    paths.sort();
    assert_eq!(paths, ["Book/Section/Page.md", "Upper.MD"]);
}

#[test]
fn a_non_utf8_file_is_listed_but_never_opened_or_changed() {
    let library = Library::new();
    library.write("Latin1.md", b"caf\xe9");
    let vault = library.open();
    let id = vault.list_notes().unwrap().remove(0).id;
    assert!(matches!(vault.read_note(&id), Err(Error::NotText)));
    assert_eq!(library.bytes("Latin1.md"), b"caf\xe9");
}

#[test]
fn links_out_of_the_library_are_ignored() {
    let library = Library::new();
    let outside = library.folder.path().join("Outside");
    fs::create_dir_all(&outside).unwrap();
    fs::write(outside.join("secret.md"), "outside").unwrap();
    fs::create_dir_all(library.root()).unwrap();
    let link = library.root().join("Linked");
    #[cfg(windows)]
    {
        // A junction needs no administrator rights.
        let status = std::process::Command::new("cmd")
            .args(["/C", "mklink", "/J"])
            // `cmd` reads a forward slash as the start of a switch.
            .arg(link.components().collect::<PathBuf>())
            .arg(outside.components().collect::<PathBuf>())
            .stdout(std::process::Stdio::null())
            .status()
            .unwrap();
        assert!(status.success());
    }
    #[cfg(unix)]
    std::os::unix::fs::symlink(&outside, &link).unwrap();
    assert!(library.open().list_notes().unwrap().is_empty());
}

#[test]
fn state_inside_the_library_is_refused() {
    let library = Library::new();
    assert!(matches!(
        Vault::open(&library.root(), &library.root().join("State")),
        Err(Error::UnsafePath)
    ));
}

#[cfg(windows)]
#[test]
fn a_blocked_write_leaves_the_original_intact() {
    let library = Library::new();
    let vault = library.open();
    let note = vault.create_note(Some("Locked")).unwrap();
    let path = library.root().join("Locked.md");
    let mut permissions = fs::metadata(&path).unwrap().permissions();
    permissions.set_readonly(true);
    fs::set_permissions(&path, permissions.clone()).unwrap();

    let result = vault.save_note(&note.meta.id, "new text", &note.hash);

    assert!(matches!(result, Err(Error::Io { .. })), "{result:?}");
    assert_eq!(fs::read_to_string(&path).unwrap(), note.text);
    assert_eq!(library.files(), ["Locked.md"]);
    #[allow(clippy::permissions_set_readonly_false)]
    permissions.set_readonly(false);
    fs::set_permissions(&path, permissions).unwrap();
}

#[test]
fn previous_versions_are_kept_outside_the_library() {
    let library = Library::new();
    let vault = library.open();
    let note = vault.create_note(Some("History")).unwrap();
    let text = format!("{}second", note.text);
    saved(vault.save_note(&note.meta.id, &text, &note.hash).unwrap());

    let folder = library.state().join("history").join(&note.meta.id);
    let versions: Vec<_> = fs::read_dir(folder).unwrap().collect();
    assert_eq!(versions.len(), 1);
    let kept = fs::read_to_string(versions[0].as_ref().unwrap().path()).unwrap();
    assert_eq!(kept, note.text);
    assert_eq!(library.files(), ["History.md"]);
}

#[test]
fn a_version_written_outside_the_app_is_always_kept() {
    let library = Library::new();
    let vault = library.open();
    let note = vault.create_note(Some("History")).unwrap();
    let first = format!("{}first", note.text);
    let first = saved(vault.save_note(&note.meta.id, &first, &note.hash).unwrap());
    let own = format!("{}second", note.text);
    let own = saved(vault.save_note(&note.meta.id, &own, &first.hash).unwrap());
    let folder = library.state().join("history").join(&note.meta.id);
    // The app's own quick saves are thinned out.
    assert_eq!(fs::read_dir(&folder).unwrap().count(), 1);

    let outside = format!("{}from outside", own.text);
    fs::write(library.root().join("History.md"), &outside).unwrap();
    let seen = vault.read_note(&note.meta.id).unwrap();
    saved(
        vault
            .save_note(&note.meta.id, &format!("{outside} and mine"), &seen.hash)
            .unwrap(),
    );

    let kept: Vec<String> = fs::read_dir(&folder)
        .unwrap()
        .map(|entry| fs::read_to_string(entry.unwrap().path()).unwrap())
        .collect();
    assert_eq!(kept.len(), 2);
    assert!(kept.contains(&outside));
}

#[test]
fn a_temporary_file_left_by_a_crash_is_moved_out_of_the_library() {
    let library = Library::new();
    library.write(".cp-tmp-abc123", b"half saved");
    library.open();
    assert!(library.files().is_empty());
    let recovered = library.state().join("recovered").join(".cp-tmp-abc123");
    assert_eq!(fs::read(recovered).unwrap(), b"half saved");
}

#[cfg(any(windows, target_os = "linux"))]
#[test]
fn a_deleted_note_can_be_restored_from_the_recycle_bin() {
    let library = Library::new();
    let vault = library.open();
    // A unique title, so only this run's item is restored.
    let title = format!("Delete me {}", std::process::id());
    let note = vault.create_note(Some(&title)).unwrap();
    let before = library.bytes(&note.meta.path);

    vault.trash_note(&note.meta.id).unwrap();
    assert!(library.files().is_empty());
    assert!(matches!(
        vault.read_note(&note.meta.id),
        Err(Error::NotFound)
    ));
    assert_eq!(
        fs::read_dir(library.state().join("deleted"))
            .unwrap()
            .count(),
        1
    );

    let items: Vec<_> = trash::os_limited::list()
        .unwrap()
        .into_iter()
        .filter(|item| item.name.to_string_lossy().starts_with(&title))
        .collect();
    assert_eq!(items.len(), 1);
    trash::os_limited::restore_all(items).unwrap();
    assert_eq!(library.bytes(&note.meta.path), before);
}

// ---- search and list rows (D-050) -----------------------------------------

/// Every file under `dir` with its bytes, so a before/after comparison proves
/// nothing was written, renamed, created or removed.
fn snapshot(dir: &std::path::Path) -> Vec<(PathBuf, Vec<u8>)> {
    fn walk(dir: &std::path::Path, out: &mut Vec<(PathBuf, Vec<u8>)>) {
        for entry in fs::read_dir(dir).unwrap() {
            let path = entry.unwrap().path();
            if path.is_dir() {
                walk(&path, out);
            } else {
                let bytes = fs::read(&path).unwrap();
                out.push((path, bytes));
            }
        }
    }
    let mut out = Vec::new();
    walk(dir, &mut out);
    out.sort();
    out
}

#[test]
fn search_finds_notes_by_title_or_text_in_any_case_newest_first() {
    let library = Library::new();
    library.write("Garden.md", b"Plant TOMATOES along the fence\n");
    library.write("Tomato soup.md", b"# Soup\nboil water\n");
    library.write("Other.md", b"nothing here\n");
    let vault = library.open();

    let hits = vault.search_notes("tomato").unwrap();
    let mut titles: Vec<&str> = hits.iter().map(|h| h.meta.title.as_str()).collect();
    titles.sort();
    assert_eq!(titles, ["Garden", "Tomato soup"]);
    let garden = hits.iter().find(|h| h.meta.title == "Garden").unwrap();
    assert_eq!(garden.preview, "Plant TOMATOES along the fence");
    assert!(hits
        .windows(2)
        .all(|pair| pair[0].meta.modified_ms >= pair[1].meta.modified_ms));
    assert!(vault.search_notes("zebra").unwrap().is_empty());
}

#[test]
fn an_empty_query_lists_every_note_like_the_list() {
    let library = Library::new();
    library.write("A.md", b"# Heading\nfirst line\n");
    library.write("sub/B.md", b"\xEF\xBB\xBFbody\n");
    let vault = library.open();
    let listed: Vec<String> = vault
        .list_notes()
        .unwrap()
        .into_iter()
        .map(|m| m.path)
        .collect();
    let searched: Vec<String> = vault
        .search_notes("  ")
        .unwrap()
        .into_iter()
        .map(|h| h.meta.path)
        .collect();
    assert_eq!(listed, searched);
}

#[test]
fn search_handles_unicode_and_never_reads_the_id_block() {
    let library = Library::new();
    library.write(
        "Café.md",
        "Ärger mit der STRASSE\nΕλλάδα 日本語\n".as_bytes(),
    );
    let vault = library.open();
    let note = vault.create_note(Some("Withid")).unwrap();
    assert_eq!(vault.search_notes("ärger strasse").unwrap().len(), 1);
    assert_eq!(vault.search_notes("ελλάδα").unwrap().len(), 1);
    assert_eq!(vault.search_notes("日本語").unwrap().len(), 1);
    assert_eq!(vault.search_notes("CAFÉ").unwrap().len(), 1);
    assert!(vault.search_notes(&note.meta.id).unwrap().is_empty());
}

#[test]
fn search_copes_with_a_large_note_and_a_file_that_is_not_text() {
    let library = Library::new();
    let mut big = "filler words go here\n".repeat(200_000);
    big.push_str("needle at the very end\n");
    library.write("Big.md", big.as_bytes());
    library.write("Binary.md", &[0xFF, 0xFE, 0x00, 0x80]);
    let vault = library.open();
    let hits = vault.search_notes("needle").unwrap();
    assert_eq!(hits.len(), 1);
    assert_eq!(hits[0].preview, "filler words go here");
    assert!(vault.search_notes("").unwrap().len() == 1);
}

#[test]
fn searching_writes_nothing_anywhere() {
    let library = Library::new();
    library.write("No id.md", b"plain text, no id yet\n");
    library.write(
        "Has id.md",
        b"---\nid: 123e4567-e89b-42d3-a456-426614174000\n---\nbody text\n",
    );
    let vault = library.open();
    let before = (snapshot(&library.root()), snapshot(&library.state()));
    for query in ["", "text", "no match at all", "ID"] {
        vault.search_notes(query).unwrap();
    }
    assert_eq!(
        before,
        (snapshot(&library.root()), snapshot(&library.state()))
    );
}

#[cfg(unix)]
#[test]
fn search_skips_a_note_that_cannot_be_read_without_failing_or_leaking_text() {
    let library = Library::new();
    library.write("Good.md", b"readable secret-ish words\n");
    // A link to a file that is gone reads like a note deleted during the search.
    std::os::unix::fs::symlink(
        library.root().join("missing-target.md"),
        library.root().join("Gone.md"),
    )
    .unwrap();
    let vault = library.open();
    let hits = vault.search_notes("words").unwrap();
    assert_eq!(hits.len(), 1);
    assert_eq!(hits[0].meta.title, "Good");
}

#[test]
fn a_bad_text_file_error_never_contains_note_text() {
    let library = Library::new();
    library.write("Bad.md", b"hidden words \xFF\xFE");
    let vault = library.open();
    assert!(vault.search_notes("hidden").unwrap().is_empty());
}
