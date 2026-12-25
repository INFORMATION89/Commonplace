//! What a library keeps besides notes: a file of looks, a file of book and sticky
//! details, and attachments.
//! Both reuse the note rules: atomic writes, the base-hash check, safe paths, and
//! nothing replaced that this app did not write itself.

use std::fs;
use std::io;
use std::path::Path;
use std::sync::PoisonError;

use super::{hash, join, Vault};
use crate::config::*;
use crate::names::safe_stem;
use crate::{fsio, Error, Result};

/// The looks file as it is on disk. Missing is empty text, with the hash of nothing.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LooksFile {
    pub text: String,
    /// Pass back to `save_looks` to prove which version was edited.
    pub hash: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum LooksSave {
    /// `file` is what is on disk now.
    Saved { file: LooksFile },
    /// The file is not the version that was edited. Nothing was written; the caller
    /// merges its changes into `file` and tries again.
    Changed { file: LooksFile },
}

/// A kept attachment.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Attachment {
    /// Inside the library, with `/` separators. What `read_attachment` takes.
    pub path: String,
    /// What to write in the note: the path from the note's own folder, with spaces
    /// and other reserved characters percent-encoded.
    pub link: String,
}

impl Vault {
    /// Reads the looks file. The core does not interpret it. Bytes that are not
    /// text read as empty, with the real hash, so the next save keeps them.
    pub fn read_looks(&self) -> Result<LooksFile> {
        self.read_app_file(LOOKS_FILE)
    }

    /// Replaces the looks file if it is still the version `base_hash` names. A file
    /// this app did not write is kept under `State/recovered/looks` first.
    pub fn save_looks(&self, text: &str, base_hash: &str) -> Result<LooksSave> {
        self.save_app_file(LOOKS_FILE, LOOKS_RECOVERED_FOLDER, text, base_hash)
    }

    /// Book and sticky details. Unlike looks, bytes that are not text are an
    /// error, so no new file is started over them.
    pub fn read_library(&self) -> Result<LooksFile> {
        self.read_app_file(LIBRARY_FILE)
    }

    /// As `save_looks`, keeping replaced files under `State/recovered/library`.
    pub fn save_library(&self, text: &str, base_hash: &str) -> Result<LooksSave> {
        self.save_app_file(LIBRARY_FILE, LIBRARY_RECOVERED_FOLDER, text, base_hash)
    }

    fn read_app_file(&self, name: &str) -> Result<LooksFile> {
        let bytes = self.read(&join(APP_FOLDER, name))?.unwrap_or_default();
        let hash = hash(&bytes);
        let text = match String::from_utf8(bytes) {
            Ok(text) => text,
            Err(_) if name == LOOKS_FILE => String::new(),
            Err(_) => return Err(Error::NotText),
        };
        Ok(LooksFile { text, hash })
    }

    fn save_app_file(
        &self,
        name: &str,
        recovered: &str,
        text: &str,
        base_hash: &str,
    ) -> Result<LooksSave> {
        if text.len() > MAX_LOOKS_BYTES {
            return Err(Error::TooLarge {
                limit: MAX_LOOKS_BYTES as u64,
            });
        }
        let relative = join(APP_FOLDER, name);
        let path = self.resolve(&relative)?;
        let disk = self.read(&relative)?;
        let current = disk.clone().unwrap_or_default();
        if hash(&current) != base_hash {
            return Ok(LooksSave::Changed {
                file: self.read_app_file(name)?,
            });
        }
        if current == text.as_bytes() {
            return Ok(LooksSave::Saved {
                file: self.read_app_file(name)?,
            });
        }
        if let Some(previous) = disk.filter(|bytes| !bytes.is_empty()) {
            let own = self
                .written
                .lock()
                .unwrap_or_else(PoisonError::into_inner)
                .get(&relative)
                == Some(&hash(&previous));
            if !own {
                self.keep_app_file(recovered, &previous)?;
            }
        }
        fs::create_dir_all(self.resolve(APP_FOLDER)?)?;
        let expected = base_hash.to_owned();
        let written = fsio::replace(&path, text.as_bytes(), || {
            hash(&fs::read(&path).unwrap_or_default()) == expected
        })?;
        if !written {
            return Ok(LooksSave::Changed {
                file: self.read_app_file(name)?,
            });
        }
        self.written
            .lock()
            .unwrap_or_else(PoisonError::into_inner)
            .insert(relative, hash(text.as_bytes()));
        Ok(LooksSave::Saved {
            file: self.read_app_file(name)?,
        })
    }

    fn keep_app_file(&self, recovered: &str, previous: &[u8]) -> Result<()> {
        let folder = self.state.join(RECOVERED_FOLDER).join(recovered);
        fs::create_dir_all(&folder)?;
        let name = format!("{}.json", hash(previous));
        match fsio::create(&folder.join(name), previous) {
            Ok(()) => Ok(()),
            Err(error) if error.kind() == io::ErrorKind::AlreadyExists => Ok(()),
            Err(error) => Err(error.into()),
        }
    }

    /// Keeps `bytes` in `attachments/` under a readable name. A taken name gets a number;
    /// nothing is replaced. The file is flushed before this returns.
    pub fn add_attachment(&self, name: &str, bytes: &[u8], note_id: &str) -> Result<Attachment> {
        let (stem, extension) = split_name(name)?;
        if bytes.len() > MAX_ATTACHMENT_BYTES {
            return Err(Error::TooLarge {
                limit: MAX_ATTACHMENT_BYTES as u64,
            });
        }
        let note_path = {
            let mut ids = self.lock();
            self.locate(&mut ids, note_id)?
        };
        let folder = self.resolve(ATTACHMENTS_FOLDER)?;
        fs::create_dir_all(&folder)?;
        for number in 1u32.. {
            let file = match number {
                1 => format!("{stem}.{extension}"),
                n => format!("{stem} {n}.{extension}"),
            };
            if self.name_taken(ATTACHMENTS_FOLDER, &file, None)? {
                continue;
            }
            let relative = join(ATTACHMENTS_FOLDER, &file);
            match fsio::create(&self.resolve(&relative)?, bytes) {
                Ok(()) => {
                    let up = "../".repeat(note_path.matches('/').count());
                    return Ok(Attachment {
                        link: format!("{up}{}", encode_link(&relative)),
                        path: relative,
                    });
                }
                Err(error) if error.kind() == io::ErrorKind::AlreadyExists => {}
                Err(error) => return Err(error.into()),
            }
        }
        Err(Error::AlreadyExists)
    }

    /// The bytes of a file in `attachments/`. The path is inside the library and
    /// cannot leave it or pass through a link.
    pub fn read_attachment(&self, path: &str) -> Result<Vec<u8>> {
        let parts: Vec<&str> = path.split('/').collect();
        let inside = parts.len() >= 2 && parts[0].eq_ignore_ascii_case(ATTACHMENTS_FOLDER);
        if !inside
            || path.contains('\\')
            || path.contains('\0')
            || parts
                .iter()
                .any(|part| part.is_empty() || *part == "." || *part == "..")
        {
            return Err(Error::UnsafePath);
        }
        let last = parts[parts.len() - 1];
        if !allowed(
            Path::new(last)
                .extension()
                .and_then(|value| value.to_str())
                .unwrap_or_default(),
        ) {
            return Err(Error::InvalidName {
                reason: "that type of file is not kept as an attachment".to_owned(),
            });
        }
        let resolved = self.resolve(path)?;
        let metadata = fs::metadata(&resolved)?;
        if !metadata.is_file() {
            return Err(Error::NotFound);
        }
        if metadata.len() > MAX_ATTACHMENT_BYTES as u64 {
            return Err(Error::TooLarge {
                limit: MAX_ATTACHMENT_BYTES as u64,
            });
        }
        Ok(fs::read(resolved)?)
    }
}

fn allowed(extension: &str) -> bool {
    ATTACHMENT_EXTENSIONS.contains(&extension.to_ascii_lowercase().as_str())
}

/// A file name as a safe stem and a permitted lower-case extension.
fn split_name(name: &str) -> Result<(String, String)> {
    let name = name.rsplit(['/', '\\']).next().unwrap_or_default();
    let (stem, extension) = name.rsplit_once('.').unwrap_or((name, ""));
    if !allowed(extension) {
        return Err(Error::InvalidName {
            reason: "that type of file is not kept as an attachment".to_owned(),
        });
    }
    let stem = match safe_stem(stem) {
        Ok(stem) => stem,
        Err(Error::InvalidName { .. }) => DEFAULT_ATTACHMENT_STEM.to_owned(),
        Err(error) => return Err(error),
    };
    Ok((stem, extension.to_ascii_lowercase()))
}

/// Percent-encodes what would end a Markdown link or be read as something else.
/// Letters of any script stay as they are.
fn encode_link(relative: &str) -> String {
    let mut out = String::with_capacity(relative.len());
    for ch in relative.chars() {
        if !ch.is_ascii() || ch.is_ascii_alphanumeric() || "-_.~/".contains(ch) {
            out.push(ch);
        } else {
            out.push_str(&format!("%{:02X}", ch as u32));
        }
    }
    out
}
