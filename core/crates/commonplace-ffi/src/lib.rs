//! UniFFI surface over `commonplace-core`. Types are mirrored one to one and no
//! logic lives here. A panic becomes an exception in the host, never a crash.

use std::path::Path;

use commonplace_core as core;

uniffi::setup_scaffolding!();

#[derive(uniffi::Record)]
pub struct NoteMeta {
    pub id: String,
    pub path: String,
    pub title: String,
    pub modified_ms: i64,
    pub has_stable_id: bool,
}

#[derive(uniffi::Record)]
pub struct NoteHit {
    pub meta: NoteMeta,
    pub preview: String,
}

#[derive(uniffi::Record)]
pub struct NoteContent {
    pub meta: NoteMeta,
    pub text: String,
    pub hash: String,
}

#[derive(uniffi::Enum)]
pub enum SaveResult {
    Saved { note: NoteContent },
    Conflict { copy: NoteContent },
}

#[derive(uniffi::Record)]
pub struct DeletedNote {
    pub deletion_id: String,
    pub path: String,
    pub title: String,
    pub deleted_ms: i64,
}

#[derive(Debug, thiserror::Error, uniffi::Error)]
pub enum VaultError {
    #[error("the note could not be found")]
    NotFound,
    #[error("a note or folder with that name already exists")]
    AlreadyExists,
    #[error("a file is already where this note was, so nothing was changed")]
    Conflict,
    #[error("that name cannot be used: {reason}")]
    InvalidName { reason: String },
    #[error("the file is not UTF-8 text")]
    NotText,
    #[error("the path leaves the library or goes through a link")]
    UnsafePath,
    // Not named `message`: that clashes with `Exception.Message` in C#.
    #[error("file operation failed: {detail}")]
    Io { detail: String },
}

impl From<core::Error> for VaultError {
    fn from(error: core::Error) -> Self {
        match error {
            core::Error::NotFound => Self::NotFound,
            core::Error::AlreadyExists => Self::AlreadyExists,
            core::Error::Conflict => Self::Conflict,
            core::Error::InvalidName { reason } => Self::InvalidName { reason },
            core::Error::NotText => Self::NotText,
            core::Error::UnsafePath => Self::UnsafePath,
            core::Error::Io { message } => Self::Io { detail: message },
        }
    }
}

impl From<core::NoteMeta> for NoteMeta {
    fn from(meta: core::NoteMeta) -> Self {
        Self {
            id: meta.id,
            path: meta.path,
            title: meta.title,
            modified_ms: meta.modified_ms,
            has_stable_id: meta.has_stable_id,
        }
    }
}

impl From<core::NoteHit> for NoteHit {
    fn from(hit: core::NoteHit) -> Self {
        Self {
            meta: hit.meta.into(),
            preview: hit.preview,
        }
    }
}

impl From<core::NoteContent> for NoteContent {
    fn from(note: core::NoteContent) -> Self {
        Self {
            meta: note.meta.into(),
            text: note.text,
            hash: note.hash,
        }
    }
}

impl From<core::SaveResult> for SaveResult {
    fn from(result: core::SaveResult) -> Self {
        match result {
            core::SaveResult::Saved { note } => Self::Saved { note: note.into() },
            core::SaveResult::Conflict { copy } => Self::Conflict { copy: copy.into() },
        }
    }
}

impl From<core::DeletedNote> for DeletedNote {
    fn from(note: core::DeletedNote) -> Self {
        Self {
            deletion_id: note.deletion_id,
            path: note.path,
            title: note.title,
            deleted_ms: note.deleted_ms,
        }
    }
}

#[derive(uniffi::Object)]
pub struct Vault(core::Vault);

#[uniffi::export]
impl Vault {
    #[uniffi::constructor]
    pub fn open(library_dir: String, state_dir: String) -> Result<Self, VaultError> {
        Ok(Self(core::Vault::open(
            Path::new(&library_dir),
            Path::new(&state_dir),
        )?))
    }

    pub fn list_notes(&self) -> Result<Vec<NoteMeta>, VaultError> {
        Ok(self.0.list_notes()?.into_iter().map(Into::into).collect())
    }

    /// Read-only. Notes containing every word of `query`, newest first, with a
    /// preview. An empty query lists every note.
    pub fn search_notes(&self, query: String) -> Result<Vec<NoteHit>, VaultError> {
        Ok(self
            .0
            .search_notes(&query)?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    pub fn read_note(&self, id: String) -> Result<NoteContent, VaultError> {
        Ok(self.0.read_note(&id)?.into())
    }

    pub fn create_note(&self, title: Option<String>) -> Result<NoteContent, VaultError> {
        Ok(self.0.create_note(title.as_deref())?.into())
    }

    pub fn save_note(
        &self,
        id: String,
        text: String,
        base_hash: String,
    ) -> Result<SaveResult, VaultError> {
        Ok(self.0.save_note(&id, &text, &base_hash)?.into())
    }

    pub fn rename_note(&self, id: String, new_title: String) -> Result<NoteMeta, VaultError> {
        Ok(self.0.rename_note(&id, &new_title)?.into())
    }

    pub fn delete_note(&self, id: String) -> Result<DeletedNote, VaultError> {
        Ok(self.0.delete_note(&id)?.into())
    }

    pub fn list_deleted(&self) -> Result<Vec<DeletedNote>, VaultError> {
        Ok(self.0.list_deleted()?.into_iter().map(Into::into).collect())
    }

    pub fn restore_deleted(&self, deletion_id: String) -> Result<NoteMeta, VaultError> {
        Ok(self.0.restore_deleted(&deletion_id)?.into())
    }

    pub fn purge_deleted(&self, deletion_id: String) -> Result<(), VaultError> {
        Ok(self.0.purge_deleted(&deletion_id)?)
    }
}

// A block of its own: Android has no system Recycle Bin.
#[cfg(not(target_os = "android"))]
#[uniffi::export]
impl Vault {
    pub fn trash_note(&self, id: String) -> Result<(), VaultError> {
        Ok(self.0.trash_note(&id)?)
    }
}
