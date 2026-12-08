//! Atomic writes: a temporary file in the same folder, flushed to disk, then
//! moved into place. A failure at any step leaves the existing file untouched.

use std::fs;
use std::io::{self, Write};
use std::path::Path;
use std::thread;

use crate::config::{REPLACE_ATTEMPTS, REPLACE_RETRY_DELAY, TEMP_PREFIX};

/// Replaces `target` with `bytes`. `still_expected` runs after the new content is
/// safely on disk and just before the swap; returning `false` cancels the write.
pub fn replace(target: &Path, bytes: &[u8], still_expected: impl Fn() -> bool) -> io::Result<bool> {
    let mut temp = prepare(target, |file| file.write_all(bytes))?;
    for attempt in 1.. {
        if !still_expected() {
            return Ok(false);
        }
        match temp.persist(target) {
            Ok(_) => break,
            Err(error) if attempt < REPLACE_ATTEMPTS && is_transient(&error.error) => {
                temp = error.file;
                thread::sleep(REPLACE_RETRY_DELAY);
            }
            Err(error) => return Err(error.error),
        }
    }
    sync_folder(target);
    Ok(true)
}

/// Writes a new file. Fails with `AlreadyExists` instead of replacing anything.
pub fn create(target: &Path, bytes: &[u8]) -> io::Result<()> {
    prepare(target, |file| file.write_all(bytes))?
        .persist_noclobber(target)
        .map_err(|error| error.error)?;
    sync_folder(target);
    Ok(())
}

/// Gives a file a new name in the same folder. Fails with `AlreadyExists` instead
/// of replacing anything, which `fs::rename` would do.
pub fn rename_new(from: &Path, to: &Path) -> io::Result<()> {
    // A second name for the same file can only be made if the name is free.
    fs::hard_link(from, to)?;
    if let Err(error) = fs::remove_file(from) {
        // Undo, so that the note does not end up listed twice.
        let _ = fs::remove_file(to);
        return Err(error);
    }
    sync_folder(to);
    Ok(())
}

/// Makes a new or changed name in `target`'s folder survive a power cut. Unix
/// needs the folder flushed too; Windows does not. Best effort: the change has
/// already happened, so reporting a failure here would be misleading.
pub fn sync_folder(target: &Path) {
    #[cfg(unix)]
    if let Some(folder) = target.parent() {
        let _ = fs::File::open(folder).and_then(|folder| folder.sync_all());
    }
    #[cfg(not(unix))]
    let _ = target;
}

fn prepare(
    target: &Path,
    write: impl FnOnce(&mut fs::File) -> io::Result<()>,
) -> io::Result<tempfile::NamedTempFile> {
    let folder = target.parent().ok_or(io::ErrorKind::InvalidInput)?;
    // Dropping the temporary file on any error deletes it.
    let mut temp = tempfile::Builder::new()
        .prefix(TEMP_PREFIX)
        .tempfile_in(folder)?;
    write(temp.as_file_mut())?;
    temp.as_file().sync_all()?;
    Ok(temp)
}

fn is_transient(error: &io::Error) -> bool {
    error.kind() == io::ErrorKind::PermissionDenied
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_write_that_fails_midway_leaves_the_original_and_no_litter() {
        let folder = tempfile::tempdir().unwrap();
        let target = folder.path().join("note.md");
        fs::write(&target, "original").unwrap();

        let result = prepare(&target, |file| {
            file.write_all(b"half of the new te")?;
            Err(io::Error::other("disk full"))
        });

        assert!(result.is_err());
        assert_eq!(fs::read_to_string(&target).unwrap(), "original");
        assert_eq!(fs::read_dir(folder.path()).unwrap().count(), 1);
    }

    #[test]
    fn a_cancelled_replace_changes_nothing() {
        let folder = tempfile::tempdir().unwrap();
        let target = folder.path().join("note.md");
        fs::write(&target, "original").unwrap();

        assert!(!replace(&target, b"new", || false).unwrap());
        assert_eq!(fs::read_to_string(&target).unwrap(), "original");
        assert_eq!(fs::read_dir(folder.path()).unwrap().count(), 1);
    }

    #[test]
    fn rename_new_never_replaces() {
        let folder = tempfile::tempdir().unwrap();
        let from = folder.path().join("mine.md");
        let to = folder.path().join("theirs.md");
        fs::write(&from, "mine").unwrap();
        fs::write(&to, "theirs").unwrap();

        let error = rename_new(&from, &to).unwrap_err();
        assert_eq!(error.kind(), io::ErrorKind::AlreadyExists);
        assert_eq!(fs::read_to_string(&from).unwrap(), "mine");
        assert_eq!(fs::read_to_string(&to).unwrap(), "theirs");
    }

    #[test]
    fn rename_new_moves_the_file() {
        let folder = tempfile::tempdir().unwrap();
        let from = folder.path().join("old.md");
        let to = folder.path().join("new.md");
        fs::write(&from, "text").unwrap();

        rename_new(&from, &to).unwrap();
        assert_eq!(fs::read_to_string(&to).unwrap(), "text");
        assert_eq!(fs::read_dir(folder.path()).unwrap().count(), 1);
    }

    /// A rename that cannot finish must not leave the note under two names.
    #[cfg(windows)]
    #[test]
    fn a_blocked_rename_leaves_only_the_original() {
        use std::os::windows::fs::OpenOptionsExt;
        const SHARE_READ_AND_WRITE_ONLY: u32 = 0x1 | 0x2;

        let folder = tempfile::tempdir().unwrap();
        let from = folder.path().join("old.md");
        let to = folder.path().join("new.md");
        fs::write(&from, "text").unwrap();

        let held = fs::OpenOptions::new()
            .read(true)
            .share_mode(SHARE_READ_AND_WRITE_ONLY)
            .open(&from)
            .unwrap();
        assert!(rename_new(&from, &to).is_err());
        drop(held);

        assert_eq!(fs::read_to_string(&from).unwrap(), "text");
        assert_eq!(fs::read_dir(folder.path()).unwrap().count(), 1);
    }

    #[test]
    fn a_read_only_note_is_renamed_or_left_alone() {
        let folder = tempfile::tempdir().unwrap();
        let from = folder.path().join("old.md");
        let to = folder.path().join("new.md");
        fs::write(&from, "text").unwrap();
        let mut permissions = fs::metadata(&from).unwrap().permissions();
        permissions.set_readonly(true);
        fs::set_permissions(&from, permissions).unwrap();

        let renamed = rename_new(&from, &to).is_ok();

        let kept = if renamed { &to } else { &from };
        assert_eq!(fs::read_to_string(kept).unwrap(), "text");
        assert_eq!(fs::read_dir(folder.path()).unwrap().count(), 1);
        let mut permissions = fs::metadata(kept).unwrap().permissions();
        #[allow(clippy::permissions_set_readonly_false)]
        permissions.set_readonly(false);
        fs::set_permissions(kept, permissions).unwrap();
    }

    #[test]
    fn create_never_replaces() {
        let folder = tempfile::tempdir().unwrap();
        let target = folder.path().join("note.md");
        fs::write(&target, "original").unwrap();

        let error = create(&target, b"new").unwrap_err();
        assert_eq!(error.kind(), io::ErrorKind::AlreadyExists);
        assert_eq!(fs::read_to_string(&target).unwrap(), "original");
    }
}
