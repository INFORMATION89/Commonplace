//! Every tunable value in the core.

use std::time::Duration;

/// Longest note title, in characters. Keeps full paths well under the Windows limit.
pub const MAX_TITLE_CHARS: usize = 120;
/// Longest note title, in UTF-8 bytes. Android and Linux allow 255 bytes per file
/// name; the rest is room for `.md` and the conflict-copy suffix.
pub const MAX_TITLE_BYTES: usize = 200;
/// Title of a note created without one.
pub const DEFAULT_TITLE: &str = "Untitled";
/// Extension of note files.
pub const NOTE_EXTENSION: &str = "md";
/// Top-level folder reserved for images (plan §3.1). It holds no notes.
pub const ATTACHMENTS_FOLDER: &str = "attachments";
/// Prefix of the temporary files used for atomic writes.
pub const TEMP_PREFIX: &str = ".cp-tmp-";

/// Folder in the state folder that holds deleted notes until they are restored
/// or removed by the user. Nothing in it expires.
pub const RECENTLY_DELETED_FOLDER: &str = "recently-deleted";
/// Folder in the state folder for anything a crash left unfinished.
pub const RECOVERED_FOLDER: &str = "recovered";

/// Recovery history: most versions kept per note (plan §3.5).
pub const HISTORY_MAX_VERSIONS: usize = 50;
/// Recovery history: versions older than this are removed (plan §3.5).
pub const HISTORY_MAX_AGE: Duration = Duration::from_secs(30 * 24 * 60 * 60);
/// Recovery history: autosave runs every second or so, so keep at most one
/// version per interval to make the history span more than a few minutes.
pub const HISTORY_MIN_INTERVAL: Duration = Duration::from_secs(2 * 60);

/// How often to retry a file replace that another program (antivirus, search
/// indexer) is briefly blocking, and how long to wait between tries.
pub const REPLACE_ATTEMPTS: u32 = 5;
pub const REPLACE_RETRY_DELAY: Duration = Duration::from_millis(40);

/// Longest note preview shown in a list row, in characters.
pub const PREVIEW_MAX_CHARS: usize = 140;
/// How many lines of a note the preview looks through before giving up.
pub const PREVIEW_MAX_LINES: usize = 40;

/// Where the app keeps its private per-library files, inside the library. A name
/// starting with a dot is never a note.
pub const APP_FOLDER: &str = ".commonplace";
/// The one file of looks in `APP_FOLDER`. The core stores it and never reads its meaning.
pub const LOOKS_FILE: &str = "looks.json";
/// Largest looks file the core will write, in bytes.
pub const MAX_LOOKS_BYTES: usize = 4 * 1024 * 1024;
/// Folder in `RECOVERED_FOLDER` for looks files this app did not write and has replaced.
pub const LOOKS_RECOVERED_FOLDER: &str = "looks";

/// The one file of book and sticky details in `APP_FOLDER`. Stored like the looks file.
pub const LIBRARY_FILE: &str = "library.json";
/// Folder in `RECOVERED_FOLDER` for library files this app did not write and has replaced.
pub const LIBRARY_RECOVERED_FOLDER: &str = "library";

/// The one file of pins in `APP_FOLDER`: note ids, one per line, in pin order. Core-owned.
pub const PINS_FILE: &str = "pins.txt";
/// Most pins the core keeps; more are ignored when reading and refused when pinning.
pub const MAX_PINS: usize = 500;
/// The pins file is never read past this many bytes; a larger file is damaged and means "nothing pinned".
/// Room for `MAX_PINS` ids of the longest accepted length (128 bytes) and their line ends.
pub const MAX_PINS_BYTES: usize = MAX_PINS * 130;
/// A note last changed this many days ago or fewer (and at least 2) is in "Previous 7 Days".
pub const RECENT_WEEK_DAYS: i64 = 7;
/// ... and up to this many in "Previous 30 Days"; older notes are grouped by month.
pub const RECENT_MONTH_DAYS: i64 = 30;

/// Largest attachment, in bytes.
pub const MAX_ATTACHMENT_BYTES: usize = 10 * 1024 * 1024;
/// File name stem for an attachment whose name has nothing usable in it.
pub const DEFAULT_ATTACHMENT_STEM: &str = "Attachment";
/// What can be kept as an attachment, lower case. Anything else, apps, scripts,
/// installers and folders included, is refused. `editor/src/config.mjs` lists the
/// same types for its file picker; a test keeps the two equal.
pub const ATTACHMENT_EXTENSIONS: &[&str] = &[
    "png", "jpg", "jpeg", "gif", "webp", "svg", "pdf", "txt", "md", "rtf", "doc", "docx", "odt",
    "pages", "xls", "xlsx", "ods", "numbers", "csv", "tsv", "json", "ppt", "pptx", "odp", "key",
    "mp3", "m4a", "wav", "aac", "flac", "ogg", "mp4", "mov", "webm", "m4v", "mkv", "zip", "tar",
    "gz", "tgz", "7z", "rar",
];
