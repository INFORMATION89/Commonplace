//! Pins and the list's date groups, against a real temporary library.

use std::fs;
use std::path::PathBuf;
use std::time::{Duration, UNIX_EPOCH};

use commonplace_core::{Error, GroupKind, Vault};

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
    fn pins_file(&self) -> PathBuf {
        self.root().join(".commonplace").join("pins.txt")
    }
    /// A note with an id of its own in its file, changed `ms` after the epoch.
    fn note(&self, name: &str, ms: u64) {
        let path = self.root().join(format!("{name}.md"));
        let tag: String = name.bytes().map(|byte| format!("{byte:02x}")).collect();
        let id = format!("01a28700-0000-7000-8000-{tag:0>12}");
        fs::write(&path, format!("---\nid: {id}\n---\nWords of {name}.\n")).unwrap();
        let file = fs::File::options().write(true).open(&path).unwrap();
        file.set_modified(UNIX_EPOCH + Duration::from_millis(ms))
            .unwrap();
    }
}

fn id(vault: &Vault, title: &str) -> String {
    vault
        .list_notes()
        .unwrap()
        .into_iter()
        .find(|meta| meta.title == title)
        .unwrap()
        .id
}

const DAY_MS: u64 = 86_400_000;
/// 2026-12-17 12:00 UTC.
const NOW: u64 = 20_804 * DAY_MS + 12 * 3_600_000;

#[test]
fn nothing_is_pinned_when_there_is_no_file() {
    let library = Library::new();
    library.note("One", NOW);
    let vault = library.open();
    assert!(vault.list_pinned().unwrap().is_empty());
    assert!(
        !library.pins_file().exists(),
        "reading must not create the file"
    );
}

#[test]
fn pins_keep_their_order_and_survive_reopening() {
    let library = Library::new();
    for (name, at) in [("A", 3), ("B", 2), ("C", 1)] {
        library.note(name, NOW - at * DAY_MS);
    }
    let vault = library.open();
    let (a, b, c) = (id(&vault, "A"), id(&vault, "B"), id(&vault, "C"));
    vault.pin(&c).unwrap();
    vault.pin(&a).unwrap();
    vault.pin(&b).unwrap();
    vault.pin(&a).unwrap(); // already pinned: nothing changes
    assert_eq!(
        vault.list_pinned().unwrap(),
        [c.clone(), a.clone(), b.clone()]
    );
    assert_eq!(
        library.open().list_pinned().unwrap(),
        [c.clone(), a.clone(), b.clone()]
    );
    vault.unpin(&a).unwrap();
    assert_eq!(vault.list_pinned().unwrap(), [c, b]);
    vault.unpin(&a).unwrap(); // not pinned: not an error
}

#[test]
fn a_damaged_file_means_nothing_is_pinned_and_notes_still_open() {
    let library = Library::new();
    library.note("One", NOW);
    let vault = library.open();
    let one = id(&vault, "One");
    fs::create_dir_all(library.pins_file().parent().unwrap()).unwrap();
    fs::write(library.pins_file(), [0xff, 0xfe, 0x00, 0x80]).unwrap();
    assert!(vault.list_pinned().unwrap().is_empty());
    assert!(vault.read_note(&one).is_ok());
    // Pinning over a damaged file works and leaves a good one.
    vault.pin(&one).unwrap();
    assert_eq!(vault.list_pinned().unwrap(), [one]);
}

#[test]
fn a_file_larger_than_the_limit_is_never_read_and_means_nothing_pinned() {
    let library = Library::new();
    library.note("One", NOW);
    let vault = library.open();
    let one = id(&vault, "One");
    fs::create_dir_all(library.pins_file().parent().unwrap()).unwrap();
    // A valid first line followed by far more than the limit.
    let mut text = format!("{one}\n").into_bytes();
    text.resize(commonplace_core::config::MAX_PINS_BYTES + 1000, b'\n');
    fs::write(library.pins_file(), text).unwrap();
    assert!(vault.list_pinned().unwrap().is_empty());
    assert!(vault.read_note(&one).is_ok());
}

#[test]
fn a_partial_file_keeps_what_is_good() {
    let library = Library::new();
    library.note("One", NOW);
    library.note("Two", NOW);
    let vault = library.open();
    let (one, two) = (id(&vault, "One"), id(&vault, "Two"));
    fs::create_dir_all(library.pins_file().parent().unwrap()).unwrap();
    // Blank lines, a repeated id, an id with a space in it and a cut-off last line.
    let text = format!(
        "\n{two}\n{one}\nnot an id\n{two}\n{}",
        &one[..one.len() / 2]
    );
    fs::write(library.pins_file(), text).unwrap();
    assert_eq!(vault.list_pinned().unwrap(), [two, one]);
}

#[test]
fn a_note_without_an_id_of_its_own_is_refused_and_not_rewritten() {
    let library = Library::new();
    fs::write(library.root().join("Plain.md"), "No id line here.\n").unwrap();
    let vault = library.open();
    let plain = id(&vault, "Plain");
    assert!(vault.pin(&plain).is_err());
    assert_eq!(
        fs::read(library.root().join("Plain.md")).unwrap(),
        b"No id line here.\n"
    );
    assert!(!library.pins_file().exists());
}

#[test]
fn pinning_what_does_not_exist_is_refused() {
    let library = Library::new();
    let vault = library.open();
    assert!(matches!(vault.pin("no-such-note"), Err(Error::NotFound)));
    assert!(!library.pins_file().exists());
}

#[test]
fn a_note_deleted_outside_the_app_drops_out_of_the_pins() {
    let library = Library::new();
    library.note("Keep", NOW);
    library.note("Gone", NOW);
    let vault = library.open();
    let (keep, gone) = (id(&vault, "Keep"), id(&vault, "Gone"));
    vault.pin(&gone).unwrap();
    vault.pin(&keep).unwrap();
    fs::remove_file(library.root().join("Gone.md")).unwrap();
    assert_eq!(vault.list_pinned().unwrap(), std::slice::from_ref(&keep));
    // The next change writes the cleaned list.
    vault.unpin("nothing").unwrap();
    vault.pin(&keep).unwrap();
    vault.unpin(&keep).unwrap();
    assert!(vault.list_pinned().unwrap().is_empty());
}

#[test]
fn a_rename_keeps_the_pin() {
    let library = Library::new();
    library.note("Before", NOW);
    let vault = library.open();
    let before = id(&vault, "Before");
    vault.pin(&before).unwrap();
    vault.rename_note(&before, "After").unwrap();
    assert_eq!(vault.list_pinned().unwrap(), std::slice::from_ref(&before));
    assert_eq!(id(&vault, "After"), before);
}

#[test]
fn groups_follow_the_calendar_and_pins_come_first() {
    let library = Library::new();
    // Today 12:00 UTC; each note is placed relative to it.
    for (name, back_days) in [
        ("Now", 0),
        ("Yday", 1),
        ("Three", 3),
        ("Eight", 8),
        ("Forty", 40),
        ("Long", 400),
    ] {
        library.note(name, NOW - back_days * DAY_MS);
    }
    let vault = library.open();
    vault.pin(&id(&vault, "Three")).unwrap();
    let groups = vault.grouped_notes("", NOW as i64, 0).unwrap();
    let shape: Vec<(GroupKind, Vec<String>)> = groups
        .iter()
        .map(|group| {
            (
                group.kind,
                group
                    .notes
                    .iter()
                    .map(|hit| hit.meta.title.clone())
                    .collect(),
            )
        })
        .collect();
    assert_eq!(
        shape,
        [
            (GroupKind::Pinned, vec!["Three".to_owned()]),
            (GroupKind::Today, vec!["Now".to_owned()]),
            (GroupKind::Yesterday, vec!["Yday".to_owned()]),
            (GroupKind::Previous30Days, vec!["Eight".to_owned()]),
            (GroupKind::Month, vec!["Forty".to_owned()]),
            (GroupKind::Month, vec!["Long".to_owned()]),
        ]
    );
    // 40 days before 2026-12-17 is 2026-11-07; 400 days before is 2025-11-12.
    assert_eq!((groups[4].year, groups[4].month), (2026, 11));
    assert_eq!((groups[5].year, groups[5].month), (2025, 11));
}

#[test]
fn the_persons_time_zone_decides_today() {
    let library = Library::new();
    // 23:30 UTC yesterday evening.
    library.note("Late", NOW - 12 * 3_600_000 - 30 * 60_000);
    let vault = library.open();
    let utc = vault.grouped_notes("", NOW as i64, 0).unwrap();
    assert_eq!(utc[0].kind, GroupKind::Yesterday);
    // An hour and a half east of UTC the same moment is after midnight: today.
    let east = vault.grouped_notes("", NOW as i64, 5400).unwrap();
    assert_eq!(east[0].kind, GroupKind::Today);
}

#[test]
fn a_search_is_one_group_without_pins() {
    let library = Library::new();
    library.note("Alpha", NOW);
    library.note("Beta", NOW - DAY_MS);
    let vault = library.open();
    vault.pin(&id(&vault, "Alpha")).unwrap();
    let found = vault.grouped_notes("words", NOW as i64, 0).unwrap();
    assert_eq!(found.len(), 1);
    assert_eq!(found[0].kind, GroupKind::Results);
    assert_eq!(found[0].notes.len(), 2);
    assert!(vault
        .grouped_notes("nothing like this", NOW as i64, 0)
        .unwrap()
        .is_empty());
}

#[test]
fn a_pin_follows_a_moved_note_and_drops_a_replaced_or_gone_one() {
    let library = Library::new();
    library.note("Moved", NOW);
    library.note("Swap", NOW);
    library.note("Gone", NOW);
    library.note("Other", NOW);
    let vault = library.open();
    let [moved, replaced, gone] = ["Moved", "Swap", "Gone"].map(|title| id(&vault, title));
    for note in [&moved, &replaced, &gone] {
        vault.pin(note).unwrap();
    }

    let root = library.root();
    fs::create_dir_all(root.join("Box")).unwrap();
    fs::rename(root.join("Moved.md"), root.join("Box/Moved.md")).unwrap();
    fs::write(
        root.join("Swap.md"),
        "---\nid: 01a28700-0000-7000-8000-00000000ffff\n---\nAnother.\n",
    )
    .unwrap();
    fs::remove_file(root.join("Gone.md")).unwrap();

    assert_eq!(vault.list_pinned().unwrap(), std::slice::from_ref(&moved));
    // A fresh session, which remembers no paths, agrees.
    assert_eq!(library.open().list_pinned().unwrap(), [moved]);
}

#[test]
fn search_keeps_ids_and_order_and_leaves_out_only_what_it_cannot_read_as_text() {
    let library = Library::new();
    library.note("Old", NOW - DAY_MS);
    library.note("New", NOW);
    fs::write(library.root().join("Broken.md"), [0xff, 0xfe, 0x00]).unwrap();
    fs::write(library.root().join("Plain.md"), "No id here.\n").unwrap();
    let vault = library.open();

    let listed = vault.list_notes().unwrap();
    let hits = vault.search_notes("").unwrap();
    let expected: Vec<_> = listed
        .iter()
        .filter(|note| note.title != "Broken")
        .collect();
    assert_eq!(listed.len(), 4);
    assert_eq!(
        hits.iter().map(|hit| &hit.meta).collect::<Vec<_>>(),
        expected
    );
    assert_eq!(
        hits.iter()
            .find(|hit| hit.meta.title == "New")
            .unwrap()
            .preview,
        "Words of New."
    );
}
