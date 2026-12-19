import { library } from "./config.mjs";

// The looks file: app-wide looks, custom palettes and styles, and per note its own looks, picture widths and
// section and paragraph looks. The core stores the text and never reads it; this is the only code that does.
// Keys this code does not know are kept as they were found.

const plain = value => value !== null && typeof value === "object" && !Array.isArray(value);
const fresh = () => ({ format: library.looksFormat, app: {}, notes: {} });

// status: "empty" (nothing there yet), "ok", "newer" (written by a later version: left untouched and never
// written), or "unreadable" (not a looks file: defaults are used, and the core keeps the old bytes when it is replaced).
export function readLooks(text) {
  if (!text || !text.trim()) return { status: "empty", file: fresh() };
  let data;
  try { data = JSON.parse(text); } catch { return { status: "unreadable", file: fresh() }; }
  if (!plain(data) || !Number.isInteger(data.format) || data.format < 1) return { status: "unreadable", file: fresh() };
  if (data.format > library.looksFormat) return { status: "newer", file: data };
  if (!plain(data.app)) data.app = {};
  if (!plain(data.notes)) data.notes = {};
  return { status: "ok", file: data };
}

export const writeLooks = file => JSON.stringify(file, null, 1) + "\n";

// A small, quick hash of text, to tell whether looks were placed on this very text. Not for security.
export function textHash(text) {
  let a = 0xdeadbeef, b = 0x41c6ce57;
  for (let i = 0; i < text.length; i++) {
    const code = text.charCodeAt(i);
    a = Math.imul(a ^ code, 2654435761);
    b = Math.imul(b ^ code, 1597334677);
  }
  a = Math.imul(a ^ (a >>> 16), 2246822507) ^ Math.imul(b ^ (b >>> 13), 3266489909);
  b = Math.imul(b ^ (b >>> 16), 2246822507) ^ Math.imul(a ^ (a >>> 13), 3266489909);
  return (4294967296 * (2097151 & b) + (a >>> 0)).toString(36);
}

// Section and paragraph looks as they are stored: where they are measured from the start of the text a person
// edits, so adding the id line to the file moves nothing; a section also names its heading.
export function storeLocals(locals, body, headings) {
  return locals.map(({ kind, from, scope }) => {
    const heading = kind === "section" ? headings.find(entry => entry.from === from) : null;
    return { kind, at: from - body, scope, ...(heading ? { heading: { level: heading.level, text: heading.text } } : {}) };
  });
}

// Where stored looks go on text that may have changed. Placed on the very same text they return exactly. Otherwise
// a section look follows a heading with the same level and words if there is exactly one; anything else is dropped,
// so that the part it was on falls back to the note's look.
export function placeLocals(stored, body, sameText, headings, lineStart) {
  const placed = [];
  for (const entry of Array.isArray(stored) ? stored : []) {
    if (!plain(entry) || !plain(entry.scope) || (entry.kind !== "section" && entry.kind !== "paragraph")) continue;
    if (sameText && Number.isInteger(entry.at)) { placed.push({ kind: entry.kind, from: lineStart(body + entry.at), scope: entry.scope }); continue; }
    if (entry.kind !== "section" || !plain(entry.heading)) continue;
    const same = headings.filter(heading => heading.level === entry.heading.level && heading.text === entry.heading.text);
    if (same.length === 1) placed.push({ kind: "section", from: same[0].from, scope: entry.scope });
  }
  return placed;
}
