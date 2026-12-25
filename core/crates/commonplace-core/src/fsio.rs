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
    #[cfg(test)]
    if tests::FORCE_COPY.get() {
        return copy_then_remove(from, to, || {}, |path| fs::remove_file(path));
    }
    move_new(from, to)?;
    sync_folder(to);
    Ok(())
}

/// Gives a folder a new place or name in one rename that refuses to replace anything,
/// even an empty folder made by another program a moment ago (Linux, Android and
/// macOS). Where the file system reports the flag as unsupported (`EOPNOTSUPP` on
/// Linux and Android; macOS reports `ENOTSUP`, which is not caught, so there the
/// rename is refused, which is safe), or on other platforms, a plain rename is used
/// only on the paths that reach it, after the caller's check under the vault lock.
/// `case_only` is a change of capitals on one folder: the platform would call the
/// destination taken, but it is the same folder.
pub fn rename_folder_new(from: &Path, to: &Path, case_only: bool) -> io::Result<()> {
    if !case_only {
        #[cfg(any(target_os = "linux", target_os = "android", target_os = "macos"))]
        {
            use rustix::fs::{renameat_with, RenameFlags, CWD};
            use rustix::io::Errno;
            match renameat_with(CWD, from, CWD, to, RenameFlags::NOREPLACE) {
                Ok(()) => {
                    sync_folder(from);
                    sync_folder(to);
                    return Ok(());
                }
                Err(Errno::INVAL | Errno::NOSYS | Errno::OPNOTSUPP) => {}
                Err(error) => return Err(error.into()),
            }
        }
        // A plain rename replaces an empty folder, so look first. A folder made
        // between the look and the rename is still replaced, with nothing in it.
        match to.symlink_metadata() {
            Ok(_) => return Err(io::ErrorKind::AlreadyExists.into()),
            Err(error) if error.kind() == io::ErrorKind::NotFound => {}
            Err(error) => return Err(error),
        }
    }
    fs::rename(from, to)?;
    sync_folder(from);
    sync_folder(to);
    Ok(())
}

/// Android does not let an app make hard links, so ask the kernel for a rename
/// that refuses to replace.
#[cfg(any(target_os = "linux", target_os = "android"))]
fn move_new(from: &Path, to: &Path) -> io::Result<()> {
    use rustix::fs::{renameat_with, RenameFlags, CWD};
    use rustix::io::Errno;

    match renameat_with(CWD, from, CWD, to, RenameFlags::NOREPLACE) {
        Ok(()) => Ok(()),
        // The kernel or filesystem cannot do that kind of rename.
        Err(Errno::INVAL | Errno::NOSYS | Errno::OPNOTSUPP) => {
            copy_then_remove(from, to, || {}, |path| fs::remove_file(path))
        }
        Err(error) => Err(error.into()),
    }
}

#[cfg(not(any(target_os = "linux", target_os = "android")))]
fn move_new(from: &Path, to: &Path) -> io::Result<()> {
    // A second name for the same file can only be made if the name is free.
    fs::hard_link(from, to)?;
    if let Err(error) = fs::remove_file(from) {
        // Undo, so that the note does not end up listed twice.
        let _ = fs::remove_file(to);
        return Err(error);
    }
    Ok(())
}

/// A rename made of a verified copy followed by removing the original. At every
/// point at least one complete file exists. `meanwhile` and `remove` let tests
/// interfere.
#[cfg(any(target_os = "linux", target_os = "android", test))]
fn copy_then_remove(
    from: &Path,
    to: &Path,
    meanwhile: impl FnOnce(),
    remove: impl FnOnce(&Path) -> io::Result<()>,
) -> io::Result<()> {
    let bytes = fs::read(from)?;
    let mut copy = fs::OpenOptions::new()
        .write(true)
        .create_new(true)
        .open(to)?;
    let written = copy.write_all(&bytes).and_then(|()| copy.sync_all());
    drop(copy);
    if let Err(error) = written {
        let _ = fs::remove_file(to);
        return Err(error);
    }
    sync_folder(to);
    if fs::read(to)? != bytes {
        return Err(io::Error::other(
            "the new copy could not be verified, so both files were kept",
        ));
    }

    meanwhile();
    // If the original cannot be read, the copy may be all that is left.
    if fs::read(from)? != bytes {
        // The original is newer than the copy, so the copy is the one to drop.
        let _ = fs::remove_file(to);
        return Err(io::Error::other(
            "the note changed while it was being renamed, so it was not renamed",
        ));
    }
    match remove(from) {
        Err(error) if error.kind() != io::ErrorKind::NotFound => Err(io::Error::other(format!(
            "the note was copied to its new name but the old file could not be removed, \
             so both were kept: {error}"
        ))),
        _ => {
            sync_folder(to);
            Ok(())
        }
    }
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
    use std::cell::Cell;
    use std::path::PathBuf;

    thread_local! {
        /// Makes `rename_new` take the copy path on any platform.
        pub(super) static FORCE_COPY: Cell<bool> = const { Cell::new(false) };
    }

    fn pair(folder: &Path) -> (PathBuf, PathBuf) {
        let from = folder.join("old.md");
        fs::write(&from, "text").unwrap();
        (from, folder.join("new.md"))
    }

    fn remove(path: &Path) -> io::Result<()> {
        fs::remove_file(path)
    }

    #[test]
    fn the_copy_fallback_moves_the_file() {
        let folder = tempfile::tempdir().unwrap();
        let (from, to) = pair(folder.path());

        FORCE_COPY.set(true);
        let result = rename_new(&from, &to);
        FORCE_COPY.set(false);

        result.unwrap();
        assert_eq!(fs::read_to_string(&to).unwrap(), "text");
        assert_eq!(fs::read_dir(folder.path()).unwrap().count(), 1);
    }

    #[test]
    fn the_copy_fallback_never_replaces() {
        let folder = tempfile::tempdir().unwrap();
        let (from, to) = pair(folder.path());
        fs::write(&to, "theirs").unwrap();

        let error = copy_then_remove(&from, &to, || {}, remove).unwrap_err();

        assert_eq!(error.kind(), io::ErrorKind::AlreadyExists);
        assert_eq!(fs::read_to_string(&from).unwrap(), "text");
        assert_eq!(fs::read_to_string(&to).unwrap(), "theirs");
    }

    #[test]
    fn the_copy_fallback_keeps_a_source_that_changed() {
        let folder = tempfile::tempdir().unwrap();
        let (from, to) = pair(folder.path());

        let change = || fs::write(&from, "newer").unwrap();
        assert!(copy_then_remove(&from, &to, change, remove).is_err());

        assert_eq!(fs::read_to_string(&from).unwrap(), "newer");
        assert!(!to.exists());
    }

    #[test]
    fn the_copy_fallback_keeps_the_copy_if_the_source_vanishes() {
        let folder = tempfile::tempdir().unwrap();
        let (from, to) = pair(folder.path());

        let vanish = || fs::remove_file(&from).unwrap();
        assert!(copy_then_remove(&from, &to, vanish, remove).is_err());

        assert_eq!(fs::read_to_string(&to).unwrap(), "text");
    }

    #[test]
    fn the_copy_fallback_keeps_both_when_removal_fails() {
        let folder = tempfile::tempdir().unwrap();
        let (from, to) = pair(folder.path());

        let refuse = |_: &Path| Err(io::Error::from(io::ErrorKind::PermissionDenied));
        let error = copy_then_remove(&from, &to, || {}, refuse).unwrap_err();

        assert!(error.to_string().contains("both were kept"));
        assert_eq!(fs::read_to_string(&from).unwrap(), "text");
        assert_eq!(fs::read_to_string(&to).unwrap(), "text");
    }

    #[test]
    fn the_copy_fallback_interrupted_after_the_copy_loses_nothing() {
        let folder = tempfile::tempdir().unwrap();
        let (from, to) = pair(folder.path());

        let interrupted = std::panic::catch_unwind(|| {
            let stop = || panic!("interrupted");
            copy_then_remove(&from, &to, stop, remove)
        });
        assert!(interrupted.is_err());
        assert_eq!(fs::read_to_string(&from).unwrap(), "text");
        assert_eq!(fs::read_to_string(&to).unwrap(), "text");

        // Trying again does not overwrite the copy.
        let again = copy_then_remove(&from, &to, || {}, remove).unwrap_err();
        assert_eq!(again.kind(), io::ErrorKind::AlreadyExists);
    }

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
    fn rename_folder_new_refuses_an_existing_empty_folder() {
        let folder = tempfile::tempdir().unwrap();
        let from = folder.path().join("mine");
        let to = folder.path().join("theirs");
        fs::create_dir(&from).unwrap();
        fs::write(from.join("note.md"), "mine").unwrap();
        fs::create_dir(&to).unwrap();

        let error = rename_folder_new(&from, &to, false).unwrap_err();
        assert_eq!(error.kind(), io::ErrorKind::AlreadyExists);
        assert_eq!(fs::read_to_string(from.join("note.md")).unwrap(), "mine");
        assert_eq!(fs::read_dir(&to).unwrap().count(), 0);
    }

    #[test]
    fn rename_folder_new_moves_a_folder_and_allows_a_change_of_capitals() {
        let folder = tempfile::tempdir().unwrap();
        let from = folder.path().join("work");
        fs::create_dir(&from).unwrap();
        fs::write(from.join("note.md"), "x").unwrap();
        let to = folder.path().join("Work");
        rename_folder_new(&from, &to, true).unwrap();
        let names: Vec<String> = fs::read_dir(folder.path())
            .unwrap()
            .map(|e| e.unwrap().file_name().to_string_lossy().into_owned())
            .collect();
        assert_eq!(names, ["Work"]);
        let elsewhere = folder.path().join("Archive");
        rename_folder_new(&to, &elsewhere, false).unwrap();
        assert_eq!(fs::read_to_string(elsewhere.join("note.md")).unwrap(), "x");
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
