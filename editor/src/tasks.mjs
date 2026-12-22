// The checkbox messages of docs/specs/EDITOR_HOST.md, as pure work on the editor state. A line is named by its
// number (from 0, over the whole text) and its exact text; anything that does not match both is left alone.
import { ensureSyntaxTree, syntaxTree, syntaxTreeAvailable } from "@codemirror/language";
import { StateField } from "@codemirror/state";
import { EditorView } from "@codemirror/view";

const checkbox = /^(?:\s*>)*\s*(?:[-*+]|\d+[.)])\s+\[([ xX])\]\s+/;
const parseMs = 500;

const frontMatterLines = doc => {
  if (!/^﻿?---$/.test(doc.line(1).text)) return 0;
  for (let n = 2; n <= doc.lines; n++) if (/^(---|\.\.\.)$/.test(doc.line(n).text)) return n;
  return 0;
};
// `parsed` gives the syntax tree up to the line's end, or null when it cannot.
function isTask(state, line, parsed = () => ensureSyntaxTree(state, line.to, parseMs)) {
  const found = checkbox.exec(line.text);
  if (!found || line.number <= frontMatterLines(state.doc)) return false;
  const tree = parsed();
  if (!tree) return false;
  for (let node = tree.resolveInner(line.from + line.text.indexOf("["), 1); node; node = node.parent) if (/^(FencedCode|CodeBlock)$/.test(node.name)) return false;
  return true;
}
// The checkbox line at a position, or null. Asked while typing, so it never parses: not yet parsed is no task.
export function taskAt(state, pos) {
  const line = state.doc.lineAt(pos);
  return isTask(state, line, () => syntaxTreeAvailable(state, line.to) ? syntaxTree(state) : null) ? { line: line.number - 1, text: line.text } : null;
}
// That very checkbox line, or null if it changed or another line reads the same.
export function findTask(state, number, text) {
  const { doc } = state;
  if (!Number.isInteger(number) || typeof text !== "string" || number < 0 || number >= doc.lines) return null;
  const line = doc.line(number + 1);
  if (line.text !== text || !isTask(state, line)) return null;
  for (let n = 1; n <= doc.lines; n++) if (n !== line.number && doc.line(n).text === text) return null;
  return line;
}

// Where an Undo or Redo changes checkbox lines away from the caret (a box that was clicked, a date the app moved),
// or null. Its own scroll would go to the caret, which the change never touched.
const away = StateField.define({
  create: () => null,
  update(value, tr) {
    if (!tr.docChanged && !tr.selection && !tr.effects.length) return value;
    if (!tr.isUserEvent("undo") && !tr.isUserEvent("redo")) return null;
    const caret = tr.state.doc.lineAt(tr.state.selection.main.head).number;
    let at = null, only = true;
    tr.changes.iterChanges((fromA, toA, from, to) => {
      const line = tr.state.doc.lineAt(from);
      if (to > line.to || tr.startState.doc.lineAt(fromA).to < toA || line.number === caret || !checkbox.test(line.text)) only = false;
      at ??= from;
    });
    return only ? at : null;
  },
});
// The page holds still when that change is in view, and otherwise shows the change, never the caret.
export const holdPlace = [away, EditorView.scrollHandler.of((view, range) => {
  const at = view.state.field(away);
  if (at === null || range.head !== view.state.selection.main.head) return false;
  const block = view.lineBlockAt(at), top = view.documentTop + block.top;
  if (top < 0 || top + block.height > innerHeight) scrollBy(0, top - innerHeight / 2);
  return true;
})];

const date = String.raw`\d{4}-\d{2}-\d{2}`, time = String.raw`(?:[01]\d|2[0-3]):[0-5]\d`;
// The only spelling the app may write, in this order.
const written = new RegExp(`^(?:\\(due ${time}\\)(?=.*📅))?(?: ?⏰ ${date} ${time})?(?: ?📅 ${date})?(?: ?🔁 [A-Za-z0-9 ,!-]+)?$`, "u");
const fields = [new RegExp(`\\s*📅\\s*${date}$`, "u"), new RegExp(`\\s*⏰\\s*${date} ${time}$`, "u"), /\s*🔁\s*[A-Za-z0-9, !-]+$/u];
const completed = new RegExp(`\\s*✅\\s*${date}$`, "u");

// A line as its task, its marker text, its completion date and its trailing spaces. Null when they cannot be told apart.
function parts(text) {
  const trail = text.slice(text.replace(/\s+$/u, "").length);
  let body = text.slice(0, text.length - trail.length), done = "";
  const found = completed.exec(body);
  if (found) { done = found[0]; body = body.slice(0, found.index); }
  const whole = body;
  const seen = new Set();
  for (let again = true; again;) {
    again = false;
    for (const [index, field] of fields.entries()) {
      const match = field.exec(body);
      if (!match) continue;
      // Two of one kind: which one is meant cannot be told, and neither may be dropped.
      if (seen.has(index)) return null;
      seen.add(index);
      body = body.slice(0, match.index);
      again = true;
    }
  }
  if (seen.has(0)) body = body.replace(new RegExp(`\\s*\\(due ${time}\\)$`, "u"), "");
  // A marker left over, or a block id that must stay last.
  if (/[📅⏰🔁✅]/u.test(body) || /\s\^[\w-]+$/.test(body)) return null;
  return { body, markers: whole.slice(body.length).replace(/^\s+/u, ""), done, trail };
}
// What a task line's date text says, for showing it in words, and where it stands with its completion date. Null when
// there is none, when the markers cannot be told apart, or when a date does not exist: the text then stays as written.
export function dateFields(text) {
  const found = parts(text);
  if (!found || !(found.markers || found.done)) return null;
  const from = text.indexOf(found.markers || found.done.trim(), found.body.length);
  const source = found.markers + found.done;
  const at = (day, clock) => {
    if (!day) return null;
    const [year, month, number] = day.split("-").map(Number), [hours, minutes] = (clock ?? "00:00").split(":").map(Number);
    // A date without a time is read at noon, which no clock change skips.
    const value = new Date(year, month - 1, number, clock ? hours : 12, minutes);
    // What does not read back as written (a year before 100, a time the clocks skip) is left as Markdown.
    const same = value.getFullYear() === year && value.getMonth() === month - 1 && value.getDate() === number
      && (!clock || value.getHours() === hours && value.getMinutes() === minutes);
    return same ? { date: value, timed: !!clock } : undefined;
  };
  const due = /📅\s*(\d{4}-\d{2}-\d{2})/u.exec(source), reminder = /⏰\s*(\d{4}-\d{2}-\d{2}) (\d{2}:\d{2})/u.exec(source);
  const read = { due: at(due?.[1], new RegExp(`\\(due (${time})\\)`, "u").exec(source)?.[1]), reminder: at(reminder?.[1], reminder?.[2]),
    completed: at(/✅\s*(\d{4}-\d{2}-\d{2})/u.exec(source)?.[1]) };
  if (Object.values(read).includes(undefined)) return null;
  return { from, to: text.length - found.trail.length, ...read, repeats: /🔁\s*([A-Za-z0-9, !-]+?)\s*(?=📅|⏰|✅|$)/u.exec(source)?.[1] ?? null };
}
// Where a task line's deadline, reminder and repeat text stands, or null when it has none that can be told apart.
export function dateRange(text) {
  const found = parts(text);
  if (!found?.markers) return null;
  const from = text.indexOf(found.markers, found.body.length);
  return { from, to: from + found.markers.length };
}
// The two edits the app may ask for: the character in the box, or the deadline, reminder and repeat text. Removing
// the last of that text may also add " #task" (the app decides when), so the line stays a task. On a repeating line
// the box only goes between open and "x": the last occurrence being completed, and that undone.
function allowed(text, next) {
  const box = text.indexOf("[") + 1;
  if (next.length === text.length && next.slice(0, box) === text.slice(0, box) && next.slice(box + 1) === text.slice(box + 1))
    return next !== text && !text.includes("✅")
      && (text.includes("🔁") ? [text[box], next[box]].sort().join("") === " x" : /^[ xX]$/.test(next[box]));
  const old = parts(text), now = parts(next);
  if (!old || !now) return false;
  const tagged = old.markers !== "" && now.markers === "" && now.body === old.body + " #task" && !/(^|\s)#task$/.test(old.body);
  return (old.body === now.body || tagged) && old.done === now.done && old.trail === now.trail
    && checkbox.test(now.body + " ") && (now.markers === "" || written.test(now.markers));
}

// The smallest change that turns the named line into `replacement`, or null when nothing may be edited. With
// `undo`, the change asked for is the reverse of one the app may make, so the line goes back exactly as it was.
export function lineChange(state, { line: number, text, replacement, undo = false }) {
  const line = findTask(state, number, text);
  if (!line || typeof replacement !== "string" || replacement === text || /[\r\n]/.test(replacement) || !(undo ? allowed(replacement, text) : allowed(text, replacement))) return null;
  let from = 0, end = 0;
  while (from < text.length && text[from] === replacement[from]) from++;
  while (end < text.length - from && end < replacement.length - from && text[text.length - 1 - end] === replacement[replacement.length - 1 - end]) end++;
  // Never between the two halves of an emoji.
  if (/[\udc00-\udfff]/.test(text[from] ?? replacement[from] ?? "")) from--;
  if (/[\udc00-\udfff]/.test(text[text.length - end] ?? "")) end--;
  return { from: line.from + from, to: line.from + text.length - end, insert: replacement.slice(from, replacement.length - end) };
}
