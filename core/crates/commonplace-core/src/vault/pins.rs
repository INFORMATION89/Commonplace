//! Pinned notes and the list's date groups.
//!
//! Pins are one small text file of note ids, one per line, in pin order, kept in `APP_FOLDER` beside the looks. It is
//! written atomically. A missing, damaged or unreadable file means nothing is pinned and never stops a note from
//! opening; ids of notes that are gone are left out when it is read. Pins belong to the library and are never synced.

use std::collections::HashSet;
use std::fs;
use std::io::Read;

use super::{join, NoteHit, Vault};
use crate::config::*;
use crate::time::civil_from_days;
use crate::{fsio, Error, Result};

/// Which heading a group of notes sits under.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum GroupKind {
    Pinned,
    Today,
    Yesterday,
    Previous7Days,
    Previous30Days,
    /// One month; `year` and `month` say which.
    Month,
    /// The notes a search found, in one group.
    Results,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct NoteGroup {
    pub kind: GroupKind,
    /// For `Month` only: the note's year and month (1 to 12); zero otherwise.
    pub year: i32,
    pub month: u32,
    pub notes: Vec<NoteHit>,
}

impl Vault {
    fn pins_relative() -> String {
        join(APP_FOLDER, PINS_FILE)
    }

    /// The ids in the pins file as written: no checks against the notes. Anything unreadable is "nothing pinned".
    fn read_pin_ids(&self) -> Vec<String> {
        let Ok(path) = self.resolve(&Self::pins_relative()) else {
            return Vec::new();
        };
        let Ok(file) = fs::File::open(path) else {
            return Vec::new();
        };
        // One byte more than allowed tells a too-large file from one that just fits, without reading it all.
        let mut bytes = Vec::new();
        if file
            .take(MAX_PINS_BYTES as u64 + 1)
            .read_to_end(&mut bytes)
            .is_err()
            || bytes.len() > MAX_PINS_BYTES
        {
            return Vec::new();
        }
        let Ok(text) = String::from_utf8(bytes) else {
            return Vec::new();
        };
        let mut seen = HashSet::new();
        text.lines()
            .map(str::trim)
            .filter(|line| {
                !line.is_empty() && line.len() <= 128 && !line.contains(char::is_whitespace)
            })
            .filter(|line| seen.insert(*line))
            .take(MAX_PINS)
            .map(str::to_owned)
            .collect()
    }

    /// Pinned note ids in pin order. Ids of notes that no longer exist are left out. Reads only.
    pub fn list_pinned(&self) -> Result<Vec<String>> {
        let pins = self.read_pin_ids();
        if pins.is_empty() {
            return Ok(pins);
        }
        let mut ids = self.lock();
        // Only the pinned notes are read. One that is not where it was may have moved, so then, and only then,
        // the whole library is read once.
        let found = |ids: &_| -> Vec<bool> {
            pins.iter()
                .map(|pin| self.remembered(ids, pin).is_some())
                .collect()
        };
        let mut present = found(&ids);
        if present.contains(&false) {
            self.scan(&mut ids)?;
            present = found(&ids);
        }
        drop(ids);
        Ok(pins
            .into_iter()
            .zip(present)
            .filter_map(|(pin, present)| present.then_some(pin))
            .collect())
    }

    /// Pins a note, last in the order. Pinning what is already pinned changes nothing. A note that has never been
    /// edited has no id in its file and is refused: the note file is never rewritten for a pin.
    pub fn pin(&self, id: &str) -> Result<()> {
        let mut pinned = self.list_pinned()?;
        let notes = self.list_notes()?;
        let Some(note) = notes.iter().find(|meta| meta.id == id) else {
            return Err(Error::NotFound);
        };
        // A note whose file has no id yet has one only for this session; a pin on it would be lost. The core never
        // writes an id except at the first real edit (D-006), so such a note cannot be pinned until then.
        if !note.has_stable_id {
            return Err(Error::InvalidName {
                reason: "the note has no id of its own until it is first edited".to_owned(),
            });
        }
        if pinned.iter().any(|pinned| pinned == id) {
            return Ok(());
        }
        if pinned.len() >= MAX_PINS {
            return Err(Error::TooLarge {
                limit: MAX_PINS as u64,
            });
        }
        pinned.push(id.to_owned());
        self.write_pins(&pinned)
    }

    /// Takes a pin away. A note that is not pinned (or not there) is not an error.
    pub fn unpin(&self, id: &str) -> Result<()> {
        let pinned = self.list_pinned()?;
        if !pinned.iter().any(|pinned| pinned == id) {
            return Ok(());
        }
        let rest: Vec<String> = pinned.into_iter().filter(|pinned| pinned != id).collect();
        self.write_pins(&rest)
    }

    fn write_pins(&self, ids: &[String]) -> Result<()> {
        fs::create_dir_all(self.resolve(APP_FOLDER)?)?;
        let path = self.resolve(&Self::pins_relative())?;
        let mut text = ids.join("\n");
        if !text.is_empty() {
            text.push('\n');
        }
        // The pins file is the core's own and is not shared with other writers, so nothing is waiting to be proved.
        fsio::replace(&path, text.as_bytes(), || true)?;
        Ok(())
    }

    /// The list as it is shown: with an empty `query`, a Pinned group (in pin order) first, then the rest by when they
    /// were last changed (Today, Yesterday, Previous 7 Days, Previous 30 Days, then one group per month), newest first
    /// within each, a pinned note appearing only under Pinned. With a query, one group of results, newest first.
    /// `now_ms` and `utc_offset_seconds` (the person's time zone now) decide what "today" is.
    pub fn grouped_notes(
        &self,
        query: &str,
        now_ms: i64,
        utc_offset_seconds: i64,
    ) -> Result<Vec<NoteGroup>> {
        let hits = self.search_notes(query)?;
        if !query.trim().is_empty() {
            return Ok(if hits.is_empty() {
                Vec::new()
            } else {
                vec![NoteGroup {
                    kind: GroupKind::Results,
                    year: 0,
                    month: 0,
                    notes: hits,
                }]
            });
        }
        Ok(group_hits(
            hits,
            &self.list_pinned()?,
            now_ms,
            utc_offset_seconds,
        ))
    }
}

/// Groups a list of notes (newest first) the way the list shows them: a Pinned group in pin order, then Today,
/// Yesterday, Previous 7 Days, Previous 30 Days and one group per month, each keeping the order it was given in. A pinned
/// note appears only under Pinned; ids in `pinned` that are not among the notes are ignored. Pure: nothing is read.
pub fn group_hits(
    hits: Vec<NoteHit>,
    pinned: &[String],
    now_ms: i64,
    utc_offset_seconds: i64,
) -> Vec<NoteGroup> {
    let mut groups: Vec<NoteGroup> = Vec::new();
    let (mut pinned_hits, rest): (Vec<NoteHit>, Vec<NoteHit>) = hits
        .into_iter()
        .partition(|hit| pinned.contains(&hit.meta.id));
    pinned_hits.sort_by_key(|hit| pinned.iter().position(|id| *id == hit.meta.id));
    if !pinned_hits.is_empty() {
        groups.push(NoteGroup {
            kind: GroupKind::Pinned,
            year: 0,
            month: 0,
            notes: pinned_hits,
        });
    }
    let today = local_day(now_ms, utc_offset_seconds);
    for hit in rest {
        let day = local_day(hit.meta.modified_ms, utc_offset_seconds);
        let (kind, year, month) = heading(today - day, day);
        match groups
            .iter_mut()
            .find(|group| group.kind == kind && group.year == year && group.month == month)
        {
            // Not newest first (an outside change moved a date): the group stays together.
            Some(group) => group.notes.push(hit),
            None => groups.push(NoteGroup {
                kind,
                year,
                month,
                notes: vec![hit],
            }),
        }
    }
    groups
}

/// Whole days since 1970-01-01 in the person's own time zone.
fn local_day(ms: i64, utc_offset_seconds: i64) -> i64 {
    (ms.div_euclid(1000) + utc_offset_seconds).div_euclid(86_400)
}

/// The heading for a note changed `days` days before today (negative: in the future, which counts as today).
fn heading(days: i64, day: i64) -> (GroupKind, i32, u32) {
    match days {
        ..=0 => (GroupKind::Today, 0, 0),
        1 => (GroupKind::Yesterday, 0, 0),
        2..=RECENT_WEEK_DAYS => (GroupKind::Previous7Days, 0, 0),
        d if d <= RECENT_MONTH_DAYS => (GroupKind::Previous30Days, 0, 0),
        _ => {
            let (year, month, _) = civil_from_days(day);
            (GroupKind::Month, year as i32, month as u32)
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn headings_follow_the_days_between() {
        assert_eq!(heading(0, 0).0, GroupKind::Today);
        assert_eq!(heading(-3, 0).0, GroupKind::Today);
        assert_eq!(heading(1, 0).0, GroupKind::Yesterday);
        assert_eq!(heading(2, 0).0, GroupKind::Previous7Days);
        assert_eq!(heading(7, 0).0, GroupKind::Previous7Days);
        assert_eq!(heading(8, 0).0, GroupKind::Previous30Days);
        assert_eq!(heading(30, 0).0, GroupKind::Previous30Days);
        // 2026-10-02 is day 20_728 since 1970.
        assert_eq!(heading(31, 20_728), (GroupKind::Month, 2026, 10));
    }

    #[test]
    fn the_day_is_the_persons_own() {
        // 23:30 UTC on day 1 is already day 2 an hour and a half east, and still day 1 an hour west.
        let ms = (86_400 + 23 * 3600 + 1800) * 1000;
        assert_eq!(local_day(ms, 0), 1);
        assert_eq!(local_day(ms, 5400), 2);
        assert_eq!(local_day(ms, -3600), 1);
        assert_eq!(local_day(-1000, 0), -1);
    }
}
