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
