// The checkbox messages of docs/specs/EDITOR_HOST.md, as pure work on the editor state. A line is named by its
// number (from 0, over the whole text) and its exact text; anything that does not match both is left alone.
import { covered } from "./covered.mjs";
import { tasks as config } from "./config.mjs";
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
  if (top < covered.top || top + block.height > innerHeight) scrollBy(0, top - (covered.top + innerHeight) / 2);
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
const weekdays = "Sunday|Monday|Tuesday|Wednesday|Thursday|Friday|Saturday";
const months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
// A repeat rule as the Mac follows it (`Repeat` in Tasks.swift): its frequency, named as the plain rule, and the day
// it ends. Null when the Mac cannot read it.
export function readRepeat(stored) {
  const found = /^(.+?)(?: until (\d{4}-\d{2}-\d{2}))?(?:, moved from (\d{4}-\d{2}-\d{2}))?$/.exec(stored);
  if (!found) return null;
  const [, rule, until, movedFrom] = found;
  const exists = day => {
    const [year, month, number] = day.split("-").map(Number), value = new Date(Date.UTC(year, month - 1, number));
    return value.getUTCMonth() === month - 1 && value.getUTCDate() === number;
  };
  if (rule.includes("moved from") || [until, movedFrom].some(day => day && !exists(day))) return null;
  const read = frequency => ({ frequency, until: until ?? null });
  if (/^every (day|week|month|year)$/.test(rule)) return read(rule);
  if (rule === "every month on the last") return read("every month");
  if (new RegExp(`^every week on (${weekdays})$`).test(rule)) return read("every week");
  const monthly = /^every month on the (\d{1,2})(st|nd|rd|th)$/.exec(rule);
  if (monthly) return monthly[1] >= 1 && monthly[1] <= 31 ? read("every month") : null;
  const annual = /^every ([A-Z][a-z]+) on the (\d{1,2})(st|nd|rd|th)$/.exec(rule);
  // 2028 is a leap year, so 29 February counts.
  const month = annual ? months.indexOf(annual[1]) : -1;
  return month >= 0 && annual[2] >= 1 && annual[2] <= new Date(Date.UTC(2028, month + 1, 0)).getUTCDate() ? read("every year") : null;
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

// The `#task` tag, by the same rule as TaskTag in the Mac's Tasks.swift (D-119): a whole tag, not inside code, a
// link or a comment.
const tag = "#task";
const hidden = [/<!--.*?-->|%%.*?%%/g, /!?\[\[[^\]]*\]\]/g, /!?\[(?:[^\[\]]|\[[^\[\]]*\])*\](?:\([^)]*\)|\[[^\]]*\])/g,
  /\[[^\[\]]*\]/g, /\$[^\s$](?:[^$]*[^\s$])?\$(?!\d)/g];
// Code spans as a run of backticks closed by the next run of the same length.
function blankCode(text) {
  const runs = [...text.matchAll(/`+/g)];
  let out = "", from = 0;
  for (let i = 0; i < runs.length; i++) {
    const close = runs.findIndex((run, j) => j > i && run[0].length === runs[i][0].length);
    if (close < 0) continue;
    const end = runs[close].index + runs[close][0].length;
    out += text.slice(from, runs[i].index) + "·".repeat(end - runs[i].index);
    from = end;
    i = close;
  }
  return out + text.slice(from);
}
// Where each tag that counts stands in a task's text (the line after its box, without its dates).
export function tagPositions(text) {
  if (!text.includes(tag)) return [];
  if (new TextEncoder().encode(text).length > config.longLine) {
    const found = text.startsWith(tag + " ") || text === tag ? [0] : [];
    if (text.endsWith(" " + tag)) found.push(text.length - tag.length);
    return found;
  }
  // Each blanked span keeps its length, so a position found here is a position in the text.
  let plain = blankCode(text);
  for (const pattern of hidden) plain = plain.replace(pattern, span => "·".repeat(span.length));
  plain = plain.replace(/<[^>\s][^>]*>/g, span => " ".repeat(span.length));
  return [...plain.matchAll(/(^|\s)#task(?=$|\s|[.,;:!?)}"”…*~=]|['’](?![\p{L}\p{N}]))/gu)].map(found => found.index + found[1].length);
}
// A checkbox line's parts with the text its tag may stand in, or null when the line is left alone.
function tagged(text) {
  const box = checkbox.exec(text + " "), found = box && parts(text);
  if (!found) return null;
  const start = Math.min(box[0].length, found.body.length);
  return { ...found, start, at: tagPositions(found.body.slice(start)).map(at => start + at) };
}
// Where the tags of a line with no date stand, for showing the Tasks symbol there. A dated line shows its date.
export function undatedTags(text) {
  const found = tagged(text);
  return found && !found.markers ? found.at.map(from => ({ from, to: from + tag.length })) : [];
}
const blockId = /\s+\^[\w-]+\s*$/;
// The change that puts a line into Tasks or takes its tag off: `{ remove, changes }` with positions in the line,
// or null. `caret`, when an empty box was tagged, is where its title is typed. A date never goes, and a line in Tasks by its date alone has nothing to add or take off.
export function tagChange(text) {
  // A tag may come off in front of a block id, which stays last as written. Nothing is added to such a line.
  const id = blockId.exec(text);
  if (id) {
    const inner = tagChange(text.slice(0, id.index));
    return inner?.remove ? inner : null;
  }
  const found = tagged(text);
  if (!found) return null;
  const { body, start, at, markers } = found, remove = at.length > 0;
  if (!remove && markers) return null;
  let changes, caret;
  if (remove) {
    changes = at.map(from => {
      const to = from + tag.length;
      // With the space before it; a tag that opens the text takes the space after it instead. What stands before is
      // taken only when it is a space: it can also be the end of an HTML tag.
      // A tag alone after an empty box takes the space that was kept for the title.
      const alone = /\]\s\s+$/.test(text.slice(0, from)) && /^\s*$/.test(text.slice(to));
      if (alone || (from > start && /\s/.test(text[from - 1]))) return { from: from - 1, to };
      return { from, to: to + (from === start && /\s/.test(text[to] ?? "") ? 1 : 0) };
    });
  } else {
    // At the end of the text, before a completion date. A box with nothing after it may already have its space.
    const from = body.length > start ? body.length : text.length;
    let insert = (/\s/.test(text[from - 1] ?? "") ? "" : " ") + tag;
    if (/\[[ xX]\]\s*$/.test(text)) {
      // Two spaces after an empty box: the title is typed between them.
      caret = /\s$/.test(text) ? from : from + 1;
      insert = (/\s$/.test(text) ? " " : "  ") + tag;
    }
    changes = [{ from, to: from, insert }];
  }
  let next = text;
  for (const change of [...changes].reverse()) next = next.slice(0, change.from) + (change.insert ?? "") + next.slice(change.to);
  // Never a change that would not do what it says (an unfinished construct can swallow the new tag).
  return (tagged(next)?.at.length > 0) === !remove ? { remove, changes, caret } : null;
}
// The tag change for the checkbox line at a position, with positions in the document, or null.
export function tagAt(state, pos) {
  const line = state.doc.lineAt(pos);
  if (!isTask(state, line)) return null;
  const found = tagChange(line.text);
  return found && { remove: found.remove, caret: found.caret === undefined ? undefined : line.from + found.caret, changes: found.changes.map(({ from, to, insert }) => ({ from: line.from + from, to: line.from + to, insert })) };
}
// Where the tag and dates that close a task line start (with their space), or null: none, or they cannot be told apart.
export function tailStart(text) {
  const found = parts(text);
  if (!found) return null;
  const tagged = /\s+#task$/.exec(found.body);
  return tagged ? tagged.index : found.markers || found.done ? found.body.length : null;
}
// A Task line with no date whose tag closes its text: where the tag starts (with its space) and the title before it.
export function taskLineEnd(text) {
  const box = checkbox.exec(text + " "), found = /(^|\s+)#task\s*$/.exec(text);
  if (!box || !found || !undatedTags(text).some(({ from }) => from === found.index + found[1].length)) return null;
  return { from: found.index, title: text.slice(Math.min(box[0].length, found.index), found.index).trim() };
}
