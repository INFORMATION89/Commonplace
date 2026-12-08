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
    Ok(true)
}

/// Writes a new file. Fails with `AlreadyExists` instead of replacing anything.
pub fn create(target: &Path, bytes: &[u8]) -> io::Result<()> {
    prepare(target, |file| file.write_all(bytes))?
        .persist_noclobber(target)
        .map_err(|error| error.error)?;
    Ok(())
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
    fn create_never_replaces() {
        let folder = tempfile::tempdir().unwrap();
        let target = folder.path().join("note.md");
        fs::write(&target, "original").unwrap();

        let error = create(&target, b"new").unwrap_err();
        assert_eq!(error.kind(), io::ErrorKind::AlreadyExists);
        assert_eq!(fs::read_to_string(&target).unwrap(), "original");
    }
}
