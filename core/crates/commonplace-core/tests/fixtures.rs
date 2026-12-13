//! The shared synthetic vault: opening changes nothing, and a first edit adds
//! at most the id line or block.

use std::fs;
use std::path::PathBuf;

use commonplace_core::{SaveResult, Vault};

fn fixtures() -> PathBuf {
    // Set when the test binary runs on a device that has no copy of the repository.
    std::env::var_os("COMMONPLACE_FIXTURES").map_or_else(
        || PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../fixtures/vaults/edge-cases"),
        PathBuf::from,
    )
}

#[test]
fn fixtures_survive_open_and_first_edit() {
    let folder = tempfile::tempdir().unwrap();
    let root = folder.path().join("Library");
    fs::create_dir_all(&root).unwrap();
    let mut originals = Vec::new();
    for entry in fs::read_dir(fixtures()).unwrap() {
        let entry = entry.unwrap();
        fs::copy(entry.path(), root.join(entry.file_name())).unwrap();
        originals.push((entry.file_name(), fs::read(entry.path()).unwrap()));
    }
    assert!(originals.len() >= 5);

    let vault = Vault::open(&root, &folder.path().join("State")).unwrap();
    for meta in vault.list_notes().unwrap() {
        let note = vault.read_note(&meta.id).unwrap();
        let (name, original) = originals
            .iter()
            .find(|(name, _)| name.to_str() == Some(&meta.path))
            .unwrap();
        assert_eq!(&fs::read(root.join(name)).unwrap(), original, "{name:?}");

        let edited = format!("{}\nedit", note.text);
        let result = vault.save_note(&meta.id, &edited, &note.hash).unwrap();
        assert!(matches!(result, SaveResult::Saved { .. }), "{name:?}");

        let after = String::from_utf8(fs::read(root.join(name)).unwrap()).unwrap();
        let expected = format!("{}\nedit", String::from_utf8(original.clone()).unwrap());
        let id_line = format!("id: {}", meta.id);
        let restored = [
            format!("---\r\n{id_line}\r\n---\r\n"),
            format!("---\n{id_line}\n---\n"),
            format!("{id_line}\r\n"),
            format!("{id_line}\n"),
        ]
        .iter()
        .find(|added| after.contains(added.as_str()))
        .map_or_else(|| after.clone(), |added| after.replacen(added, "", 1));
        assert_eq!(restored, expected, "{name:?}");
    }
}
