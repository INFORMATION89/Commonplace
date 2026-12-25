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
    #[uniffi(default = None)]
    pub created_ms: Option<i64>,
    pub has_stable_id: bool,
}

#[derive(uniffi::Record)]
pub struct NoteHit {
    pub meta: NoteMeta,
    pub preview: String,
}

/// Which heading a group of notes sits under.
#[derive(uniffi::Enum)]
pub enum GroupKind {
    Pinned,
    Today,
    Yesterday,
    Previous7Days,
    Previous30Days,
    Month,
    Results,
}

#[derive(uniffi::Record)]
pub struct NoteGroup {
    pub kind: GroupKind,
    pub year: i32,
    pub month: u32,
    pub notes: Vec<NoteHit>,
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
pub struct FolderMoved {
    pub old_path: String,
    pub new_path: String,
}

#[derive(uniffi::Record)]
pub struct DeletedNote {
    pub deletion_id: String,
    pub path: String,
    pub title: String,
    pub deleted_ms: i64,
}

#[derive(uniffi::Record)]
pub struct LooksFile {
    pub text: String,
    pub hash: String,
}

#[derive(uniffi::Enum)]
pub enum LooksSave {
    Saved { file: LooksFile },
    Changed { file: LooksFile },
}

#[derive(uniffi::Record)]
pub struct Attachment {
    pub path: String,
    pub link: String,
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
    #[error("the file is larger than the {limit} byte limit")]
    TooLarge { limit: u64 },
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
            core::Error::TooLarge { limit } => Self::TooLarge { limit },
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
            created_ms: meta.created_ms,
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

/// The list as it is shown: Pinned (in pin order), then by when each was last changed. Pure; nothing is read.
#[uniffi::export]
pub fn group_notes(
    notes: Vec<NoteHit>,
    pinned: Vec<String>,
    now_ms: i64,
    utc_offset_seconds: i64,
) -> Vec<NoteGroup> {
    let hits = notes.into_iter().map(core::NoteHit::from).collect();
    core::group_hits(hits, &pinned, now_ms, utc_offset_seconds)
        .into_iter()
        .map(Into::into)
        .collect()
}

impl From<core::GroupKind> for GroupKind {
    fn from(kind: core::GroupKind) -> Self {
        match kind {
            core::GroupKind::Pinned => Self::Pinned,
            core::GroupKind::Today => Self::Today,
            core::GroupKind::Yesterday => Self::Yesterday,
            core::GroupKind::Previous7Days => Self::Previous7Days,
            core::GroupKind::Previous30Days => Self::Previous30Days,
            core::GroupKind::Month => Self::Month,
            core::GroupKind::Results => Self::Results,
        }
    }
}

impl From<core::NoteGroup> for NoteGroup {
    fn from(group: core::NoteGroup) -> Self {
        Self {
            kind: group.kind.into(),
            year: group.year,
            month: group.month,
            notes: group.notes.into_iter().map(Into::into).collect(),
        }
    }
}

impl From<NoteMeta> for core::NoteMeta {
    fn from(meta: NoteMeta) -> Self {
        Self {
            id: meta.id,
            path: meta.path,
            title: meta.title,
            modified_ms: meta.modified_ms,
            created_ms: meta.created_ms,
            has_stable_id: meta.has_stable_id,
        }
    }
}

impl From<NoteHit> for core::NoteHit {
    fn from(hit: NoteHit) -> Self {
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

impl From<core::LooksFile> for LooksFile {
    fn from(file: core::LooksFile) -> Self {
        Self {
            text: file.text,
            hash: file.hash,
        }
    }
}

impl From<core::LooksSave> for LooksSave {
    fn from(result: core::LooksSave) -> Self {
        match result {
            core::LooksSave::Saved { file } => Self::Saved { file: file.into() },
            core::LooksSave::Changed { file } => Self::Changed { file: file.into() },
        }
    }
}

impl From<core::Attachment> for Attachment {
    fn from(attachment: core::Attachment) -> Self {
        Self {
            path: attachment.path,
            link: attachment.link,
        }
    }
}

impl From<core::FolderMoved> for FolderMoved {
    fn from(moved: core::FolderMoved) -> Self {
        Self {
            old_path: moved.old_path,
            new_path: moved.new_path,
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

    #[uniffi::method(default(folder = None))]
    pub fn create_note(
        &self,
        title: Option<String>,
        folder: Option<String>,
    ) -> Result<NoteContent, VaultError> {
        let folder = folder.unwrap_or_default();
        Ok(self.0.create_note_in(title.as_deref(), &folder)?.into())
    }

    pub fn save_note(
        &self,
        id: String,
        text: String,
        base_hash: String,
    ) -> Result<SaveResult, VaultError> {
        Ok(self.0.save_note(&id, &text, &base_hash)?.into())
    }

    /// Writes the note's id line when its file has none, so it can be pinned. Nothing else in the file changes. `base_hash` is the
    /// version the caller last read; a file that is not that version is left alone (`Conflict`). A note that has an id is returned
    /// as it is. Front matter that is not plain, or not closed, is refused with `InvalidName`.
    pub fn ensure_id(&self, id: String, base_hash: String) -> Result<NoteContent, VaultError> {
        Ok(self.0.ensure_id(&id, &base_hash)?.into())
    }

    pub fn rename_note(&self, id: String, new_title: String) -> Result<NoteMeta, VaultError> {
        Ok(self.0.rename_note(&id, &new_title)?.into())
    }

    /// Moves the note into a folder inside the library ("" is the root). The
    /// folder is made if missing; an existing file with the same name is never
    /// replaced. The note's bytes and id stay the same.
    pub fn move_note(&self, id: String, destination: String) -> Result<NoteMeta, VaultError> {
        Ok(self.0.move_note(&id, &destination)?.into())
    }

    /// Moves or renames a folder with everything in it: `to_parent` ("" is the library) and `new_name`.
    /// One rename of the folder; nothing is replaced and the notes keep their bytes and ids. The caller
    /// then updates what refers to the old path.
    pub fn move_folder(
        &self,
        from: String,
        to_parent: String,
        new_name: String,
    ) -> Result<FolderMoved, VaultError> {
        Ok(self.0.move_folder(&from, &to_parent, &new_name)?.into())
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

    pub fn list_pinned(&self) -> Result<Vec<String>, VaultError> {
        Ok(self.0.list_pinned()?)
    }

    pub fn pin(&self, id: String) -> Result<(), VaultError> {
        Ok(self.0.pin(&id)?)
    }

    pub fn unpin(&self, id: String) -> Result<(), VaultError> {
        Ok(self.0.unpin(&id)?)
    }

    pub fn grouped_notes(
        &self,
        query: String,
        now_ms: i64,
        utc_offset_seconds: i64,
    ) -> Result<Vec<NoteGroup>, VaultError> {
        Ok(self
            .0
            .grouped_notes(&query, now_ms, utc_offset_seconds)?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    pub fn read_looks(&self) -> Result<LooksFile, VaultError> {
        Ok(self.0.read_looks()?.into())
    }

    pub fn save_looks(&self, text: String, base_hash: String) -> Result<LooksSave, VaultError> {
        Ok(self.0.save_looks(&text, &base_hash)?.into())
    }

    pub fn read_library(&self) -> Result<LooksFile, VaultError> {
        Ok(self.0.read_library()?.into())
    }

    pub fn save_library(&self, text: String, base_hash: String) -> Result<LooksSave, VaultError> {
        Ok(self.0.save_library(&text, &base_hash)?.into())
    }

    pub fn add_attachment(
        &self,
        name: String,
        bytes: Vec<u8>,
        note_id: String,
    ) -> Result<Attachment, VaultError> {
        Ok(self.0.add_attachment(&name, &bytes, &note_id)?.into())
    }

    pub fn read_attachment(&self, path: String) -> Result<Vec<u8>, VaultError> {
        Ok(self.0.read_attachment(&path)?)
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
