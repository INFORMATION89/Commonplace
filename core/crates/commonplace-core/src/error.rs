use std::io;

/// Typed errors. Messages never contain note text.
#[derive(Debug, thiserror::Error)]
pub enum Error {
    #[error("the note could not be found")]
    NotFound,
    #[error("a note or folder with that name already exists")]
    AlreadyExists,
    #[error("a file is already where this note was, so nothing was changed")]
    Conflict,
    #[error("that name cannot be used: {reason}")]
    InvalidName { reason: String },
    #[error("the file is not UTF-8 text, so Commonplace will not open or change it")]
    NotText,
    #[error("the path leaves the library or goes through a link")]
    UnsafePath,
    #[error("the file is larger than the {limit} byte limit")]
    TooLarge { limit: u64 },
    #[error("file operation failed: {message}")]
    Io { message: String },
}

impl From<io::Error> for Error {
    fn from(error: io::Error) -> Self {
        match error.kind() {
            io::ErrorKind::NotFound => Error::NotFound,
            io::ErrorKind::AlreadyExists => Error::AlreadyExists,
            _ => Error::Io {
                message: error.to_string(),
            },
        }
    }
}

pub type Result<T> = std::result::Result<T, Error>;
