// The editor's behavioural limits and timings. Visual roles live in
// appearance.mjs and writing.css. No other file should introduce a number
// that a designer or a platform host might want to change.
export const motion = Object.freeze({
  nearbyLines: 1.5, // farther caret moves are immediate
  caretMs: 75,
  controlsMs: 120,
  handleMs: 140, // the block handle fading in and out
  spacingMs: 180, // line and paragraph spacing gliding to their new values
  columnFadeMs: 150, // the column's width: a short cross-fade, never an animated rewrap
  toolsHideScroll: 24, // pixels the page scrolls before the selection's floating bar steps aside
  easing: "cubic-bezier(.2,0,.2,1)",
});
export const dragging = Object.freeze({
  threshold: 4, // pixels before a press on the handle becomes a drag
  edge: 56, // pixels from the window edge where dragging scrolls the page
  scrollStep: 18, // largest scroll per frame, at the very edge
  reach: 80, // pixels left of the text where the handle still follows the pointer
  gap: 4, // between the handle and the text
  margin: 2, // between the handle and the window edge
  width: 24, // handle width before the page has measured it
  narrowest: 12, // narrower than this, there is no room and no handle
  cardMax: 220, // tallest the card and its slot grow; a longer section fades out
  cardFade: 56, // how much of a capped card's end fades away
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
});
export const placement = Object.freeze({ edge: 8, touchClearance: 32 });
export const search = Object.freeze({
  contextChars: 42, // either side of a match in an excerpt
  maxHits: 500,
  oneEditFrom: 4, // query word length that tolerates one typo
  twoEditsFrom: 8,
});
export const reading = Object.freeze({
  wordsPerMinute: 238,
  countAfterMs: 250,
  parseMs: 50, // longest wait to style text before it is shown
  restorePasses: 5, // most corrections when returning to a place in the text
});
// The note's name replaces the page's title in the window's breadcrumb, never both at once. The page's coordinates start at
// the toolbar's bottom edge, so the title is under the bar when its bottom edge is above 0. The name appears only once the
// title is `out` pixels fully under the bar, and goes as soon as the title's bottom edge is back below 0; the band between
// is where neither shows, which keeps a title resting there from flickering. A change is reported only once it has held
// for `settleMs`, so fast scrolling back and forth sends nothing.
export const titleEdge = Object.freeze({ out: 8, settleMs: 150 });
export const assets = Object.freeze({
  folder: "assets/",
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
export const table = Object.freeze({ columns: 3, rows: 2, maxPaste: 2000 });
export const links = Object.freeze({ schemes: ["https:", "http:", "mailto:"] });
// The editor's side of the notes contract (docs/specs/EDITOR_HOST.md).
export const library = Object.freeze({
  rememberedNotes: 8, // notes whose undo history and place are kept while others are open
  attachments: "attachments/", // where pictures and files live in the library
  looksFormat: 1, // the looks file; a newer one is left alone
  untitled: "Untitled", // a note without a name of its own
  scheme: "commonplace-attachment:", // where the app serves attachment pictures from; reads only that folder
});
