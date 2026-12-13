//! Whatever text is saved is exactly what is on disk and read back.

use std::fs;

use commonplace_core::{SaveResult, Vault};
use proptest::prelude::*;

fn fragment() -> impl Strategy<Value = String> {
    prop_oneof![
        any::<String>(),
        prop::sample::select(vec![
            "---\n",
            "---\r\n",
            "...\n",
            "id: 42\n",
            "key: value\r\n",
            "# h\n",
            "\r\n",
            "\n",
            "\r",
            "\t",
            "\u{FEFF}",
            "🌸",
            "[[link]]",
            "```\n",
        ])
        .prop_map(str::to_owned),
    ]
}

fn markdown() -> impl Strategy<Value = String> {
    prop::collection::vec(fragment(), 0..12).prop_map(|parts| parts.concat())
}

proptest! {
    #![proptest_config(ProptestConfig::with_cases(128))]

    #[test]
    fn saved_text_is_stored_byte_for_byte(original in markdown(), edit in markdown()) {
        let folder = tempfile::tempdir().unwrap();
        let root = folder.path().join("Library");
        fs::create_dir_all(&root).unwrap();
        fs::write(root.join("Note.md"), &original).unwrap();
        let vault = Vault::open(&root, &folder.path().join("State")).unwrap();

        let id = vault.list_notes().unwrap().remove(0).id;
        let note = vault.read_note(&id).unwrap();
        prop_assert_eq!(fs::read(root.join("Note.md")).unwrap(), original.as_bytes());

        let SaveResult::Saved { note: after } =
            vault.save_note(&note.meta.id, &edit, &note.hash).unwrap()
        else {
            return Err(TestCaseError::fail("unexpected conflict"));
        };

        let disk = fs::read_to_string(root.join("Note.md")).unwrap();
        let disk = disk.strip_prefix('\u{FEFF}').unwrap_or(&disk);
        prop_assert_eq!(disk, after.text.as_str());

        // The only permitted difference is one inserted id line or block.
        let wanted = edit.strip_prefix('\u{FEFF}').unwrap_or(&edit);
        if after.text != wanted && wanted != note.text {
            let id_line = format!("id: {}", after.meta.id);
            let removed = ["\n", "\r\n"].iter().any(|eol| {
                after.text == format!("---{eol}{id_line}{eol}---{eol}{wanted}")
                    || after.text.replacen(&format!("{id_line}{eol}"), "", 1) == wanted
            });
            prop_assert!(removed, "{:?} became {:?}", wanted, after.text);
        }
    }
}
