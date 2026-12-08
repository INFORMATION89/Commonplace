# Core API (private alpha)

The Rust core (`core/crates/commonplace-core`) owns every read and write of note
files. Apps reach it through `core/crates/commonplace-ffi` (UniFFI 0.29.4). The
core makes no network calls, writes no logs and knows nothing about PSC.

Changing anything here needs owner approval (AGENTS.md).

## Folders

| Folder | Holds |
|---|---|
| Library | The notes: `.md` files, possibly in subfolders. Nothing private is written here, apart from short-lived `.cp-tmp-*` files during a save. |
| State | Private recovery copies: `history/<id>/`, `deleted/`, `recovered/`. |

`Vault::open(library, state)` creates both and refuses them if either is inside
the other.

## What counts as a note

Every `.md` file under the library, at any depth. Skipped: names starting with
`.`, links and other reparse points, and the top-level `attachments` folder.

- **Title** is the file name without `.md`.
- **Id** is the top-level `id:` UUID in the frontmatter. A file without one gets
  an in-memory id that lasts for the session (`has_stable_id = false`); the line
  is written on the first real edit. An `id:` that is not a UUID is never
  changed.
- If two files carry the same id (a copied file), one keeps it and the other gets
  its own in-memory identity.

## Operations

| Operation | Behaviour |
|---|---|
| `list_notes()` | All notes, newest first. Changes nothing. |
| `read_note(id)` | `meta`, `text` (without a byte-order mark; line endings untouched) and `hash` (BLAKE3 of the file's bytes). |
| `create_note(title?)` | New note in the library root containing only its id. A taken title gets a number. |
| `save_note(id, text, base_hash)` | See below. |
| `rename_note(id, new_title)` | Renames the file; its bytes are not touched. Refuses a taken name, ignoring letter case, and never replaces a file. |
| `trash_note(id)` | Keeps a copy in `State\deleted`, then moves the file to the Recycle Bin. |

### Saving

1. If the file still has `base_hash`, the previous version goes to history and
   the file is replaced atomically. A version this app wrote itself is kept at
   most once every 2 minutes; any other version is always kept. History holds 50
   versions for 30 days.
2. If the file changed or disappeared, nothing is overwritten: `text` is written
   next to it as `<title> (conflict <UTC time>).md` with a new id, and
   `SaveResult::Conflict { copy }` is returned.
3. If `text` already equals the file, nothing is written.

The core writes `text` as given, keeps the file's byte-order mark, and never
re-serialises Markdown or frontmatter. The one thing it adds is the `id:` line.

## Errors

`NotFound`, `AlreadyExists`, `InvalidName { reason }`, `NotText`, `UnsafePath`,
`Io { message }`. Messages never contain note text. Across the FFI `Io` carries
`detail` instead of `message`.

## Title to file name

`: / \ |` become `-`; `"` becomes `'`; `< >` become `( )`; `? *` and invisible
direction marks are dropped; control characters become spaces. Leading and
trailing dots and spaces are trimmed. Windows device names such as `CON` get a
`_`. Titles are cut to 120 characters / 200 bytes.

## Rules for apps

- Send every write through one place, so a sync library can coordinate with it
  (`NoteStore` on Windows).
- Run one app instance per data folder.
- A text control that rewrites line endings must restore them before saving
  (`LineEndings` on Windows), and open a note read-only if it cannot.
