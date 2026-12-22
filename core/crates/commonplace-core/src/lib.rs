//! Commonplace note storage: plain Markdown files in a folder.
//!
//! The files are the truth. This crate never re-serializes Markdown, never
//! overwrites a note it has not seen, makes no network calls and logs nothing.
//! The contract is written down in `docs/specs/CORE_API.md`.

pub mod config;
mod deleted;
mod error;
mod frontmatter;
mod fsio;
pub mod names;
mod search;
mod time;
mod vault;

pub use error::{Error, Result};
pub use vault::{
    group_hits, Attachment, DeletedNote, FolderMoved, GroupKind, LooksFile, LooksSave, NoteContent,
    NoteGroup, NoteHit, NoteMeta, SaveResult, Vault,
};
