// The editor's behavioural limits and timings. Visual roles live in
// appearance.mjs and writing.css. No other file should introduce a number
// that a designer or a platform host might want to change.
export const motion = Object.freeze({
  nearbyLines: 1.5, // farther caret moves are immediate
  caretMs: 75,
  controlsMs: 120,
  handleMs: 140, // the block handle fading in and out
  focusFadeMs: 220, // focus mode: the dimming moving to another paragraph, and emphasis turning on or off
  typewriterMs: 180, // typewriter scrolling gliding the caret's line to the middle; instant with Reduce Motion
  appearMs: 160, // controls that appear on hover (table + and grips) and the picture's selection ring fade in this long; none with Reduce Motion
  // A note or a style that changes fades its new look in: a note from nothing, like the app's own
  // arriving content; new fonts from most of the way, so text is never gone.
  arriveMs: 180, arriveEasing: "ease-in", fontFadeFrom: 0.35,
  spacingMs: 180, // line and paragraph spacing gliding to their new values
  columnMs: 150, // the writing column gliding between width stops
  // A sidebar, note list or inspector sliding on the Mac: the text moves with it. The same time as `Timing.columns` in
  // apps/macos/Sources/App/Tokens.swift. The curve is ease in and out, which is how AppKit's split view slides a column
  // (measured; it does not take `Motion.columnCurve` from that file).
  slideMs: 250, slideEasing: "cubic-bezier(.42,0,.58,1)",
  columnSettleMs: 400, // after focus mode: a resized page this still is done, so the held text width is let go
  easing: "cubic-bezier(.2,0,.2,1)",
  hoverMs: 250, // the pointer rests this long on a link before its address shows
  checkMs: 200, // a checkbox's mark popping in or drawing back; instant with Reduce Motion
  checkEasing: "cubic-bezier(.3,1.7,.5,1)", // checking overshoots a little and settles
});
export const dragging = Object.freeze({
  threshold: 4, // pixels before a press on the handle becomes a drag
  edge: 56, // pixels from the window edge where dragging scrolls the page
  scrollStep: 18, // largest scroll per frame, at the very edge
  hoverZone: 56, // the handle shows only while the pointer is within this many pixels left of the block's text
  gap: 4, // between the handle and the text
  margin: 2, // between the handle and the window edge
  width: 24, // handle width before the page has measured it
  narrowest: 12, // narrower than this, there is no room and no handle
  cardMax: 220, // tallest the card and its slot grow; a longer section fades out
  cardFade: 56, // how much of a capped card's end fades away
  cardScale: 0.92, // the carried card is a little smaller than the block (anchored at the text's left edge, so the words never travel sideways)
  cardOpacity: 0.86, // and slightly see-through, so the note shows beneath it
  slideMs: 160, // neighbours sliding aside
  dropMs: 180, // the card gliding into the slot or back
});
// Pictures of the bundled typefaces for the native font menu. The page draws
// them because only the page can read the embedded font files.
export const fontPreview = Object.freeze({
  width: 300, height: 52, scale: 2,
  nameSize: 18, nameWeight: 600, sampleSize: 13,
  nameHeight: 26, // the family name's own line, at the top of each picture
  sample: "Sphinx of black quartz, judge my vow.",
  // The name alone, at the size of a pop-up's value, for the closed Font row.
  rowSize: 13, rowHeight: 16, rowBaseline: 12.5,
  // "Aa" in each style's body font, for the style cards.
  presetWidth: 48, presetHeight: 28, presetSize: 20,
});
export const placement = Object.freeze({ edge: 8, touchClearance: 32 });
export const search = Object.freeze({
  contextChars: 42, // either side of a match in an excerpt
  maxHits: 500,
  oneEditFrom: 4, // query word length that tolerates one typo
  twoEditsFrom: 8,
});
export const reading = Object.freeze({
  keepMs: 150, // how long the page is at rest before its first row is noted, to be kept through a resize
  wordsPerMinute: 238,
  flashMs: 1600, countAfterMs: 250,
  parseMs: 50, // longest wait to style text before it is shown
  wholeParseMs: 500, // longest a command waits to read a long note to its end before doing nothing
  restorePasses: 5, // most corrections when returning to a place in the text
});
export const assets = Object.freeze({
  folder: "assets/",
  doublePressMs: 450, // two presses on a picture's edge this close open the list of sizes
  maxBytes: 10 * 1024 * 1024,
  imageTypes: ["image/png", "image/jpeg", "image/gif", "image/webp", "image/svg+xml"],
  // What can be added. Anything else, apps, scripts, installers and folders
  // included, is refused.
  extensions: ["png", "jpg", "jpeg", "gif", "webp", "svg", // shown as pictures
    "pdf", "txt", "md", "rtf", "doc", "docx", "odt", "pages", "xls", "xlsx", "ods", "numbers", "csv", "tsv", "json", "ppt", "pptx", "odp", "key",
    "mp3", "m4a", "wav", "aac", "flac", "ogg", "mp4", "mov", "webm", "m4v", "mkv", "zip", "tar", "gz", "tgz", "7z", "rar"],
  maxName: 120,
  // A picture's width is a percent of the writing column, in steps. Without a
  // chosen width it is Automatic: its natural size, never wider than the
  // column, never enlarged and never taller than maxHeight.
  minWidth: 20,
  widthStep: 5,
  maxHeight: 60, // percent of the window's height, Automatic only
  sizes: [{ label: "Small", width: 40 }, { label: "Medium", width: 70 }, { label: "Full", width: 100 }],
});
export const table = Object.freeze({ columns: 3, rows: 2, maxPaste: 2000, grip: 10, gripGap: 3, gripDrag: 4, menuGap: 4 });
// The thin ring that shows a picture is selected: its width and the gap between it and the picture, in pixels.
export const pictureRing = Object.freeze({ width: 1.5, gap: 3 });
// How long the page waits for the app to answer a request to complete a repeating task, in milliseconds.
// symbolLabel: what the Tasks symbol on a line says, aloud and on hover. symbolPath: its own glyph on a 16-unit
// square, a ticked line over a second line. longLine: the bytes past which only a tag at either end counts, as on the Mac.
export const tasks = Object.freeze({ answerWait: 10000, longLine: 1000, symbolBox: "0 0 16 16", symbolLabel: "Shows in Tasks",
  symbolPath: "M1.5 4l1.7 1.7L6 2.5M8.5 4.5h6M1.5 11l1.7 1.7L6 9.5M8.5 11.5h6" });
// A task's chips in a note, worded as in the Mac's Tasks list, with a glyph each on the symbol's square.
export const taskChips = Object.freeze({ today: "Today", tomorrow: "Tomorrow", yesterday: "Yesterday",
  due: "Due", reminds: "Reminds", at: "at", repeats: "Repeats", completed: "Completed", until: "until",
  repeatNames: Object.freeze({ "every day": "Daily", "every week": "Weekly", "every month": "Monthly", "every year": "Yearly" }),
  // The field of the app's choices that each chip opens.
  fields: Object.freeze({ due: "due", reminder: "reminder", repeats: "repeats" }),
  icons: Object.freeze({ due: "M2.5 3.5h11v10h-11zM2.5 6.5h11M5 2v3M11 2v3", reminder: "M4 11V7a4 4 0 0 1 8 0v4l1 1H3zM6.5 14h3",
    repeats: "M3 8V7a2 2 0 0 1 2-2h8M11 3l2 2-2 2M13 8v1a2 2 0 0 1-2 2H3M5 13l-2-2 2-2", completed: "M3 8.5l3.5 3.5L13 5" }) });
export const links = Object.freeze({
  schemes: ["https:", "http:", "mailto:"],
  // Endings that make a pasted word without "https://" or "www." an address. Deliberately short: many real
  // endings are also file names (readme.md, main.rs, run.sh, Notes.app), which stay ordinary text.
  pastedEndings: ["com", "org", "net", "edu", "gov", "io", "co", "dev", "ai", "info", "uk", "us", "ca", "au", "nz", "ie", "de", "fr", "es", "it", "nl", "se", "no", "dk", "fi", "ch", "at", "be", "pt", "br", "mx", "ar", "jp", "kr", "cn", "in"],
});
// The editor's side of the notes contract (docs/specs/EDITOR_HOST.md).
export const library = Object.freeze({
  rememberedNotes: 8, // notes whose undo history and place are kept while others are open
  attachments: "attachments/", // where pictures and files live in the library
  looksFormat: 1, // the looks file; a newer one is left alone
  untitled: "Untitled", // a note without a name of its own
  scheme: "commonplace-attachment:", // where the app serves attachment pictures from; reads only that folder
});
