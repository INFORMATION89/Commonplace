// The checkbox messages of docs/specs/EDITOR_HOST.md, as pure work on the editor state. A line is named by its
// number (from 0, over the whole text) and its exact text; anything that does not match both is left alone.
import { ensureSyntaxTree } from "@codemirror/language";

const checkbox = /^\s*(?:[-*+]|\d+[.)])\s+\[([ xX])\]\s+/;
const parseMs = 500;

const frontMatterLines = doc => {
  if (!/^﻿?---$/.test(doc.line(1).text)) return 0;
  for (let n = 2; n <= doc.lines; n++) if (/^(---|\.\.\.)$/.test(doc.line(n).text)) return n;
  return 0;
};
function isTask(state, line) {
  const found = checkbox.exec(line.text);
  if (!found || line.number <= frontMatterLines(state.doc)) return false;
  const tree = ensureSyntaxTree(state, line.to, parseMs);
  if (!tree) return false;
  for (let node = tree.resolveInner(line.from + line.text.indexOf("["), 1); node; node = node.parent) if (/^(FencedCode|CodeBlock)$/.test(node.name)) return false;
  return true;
}
// The checkbox line at a position, or null.
export function taskAt(state, pos) {
  const line = state.doc.lineAt(pos);
  return isTask(state, line) ? { line: line.number - 1, text: line.text } : null;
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

// Checks or unchecks: only the character in the box changes. A repeating task is never completed here.
export function doneChange(state, { line: number, text, done }) {
  const line = findTask(state, number, text);
  if (!line || typeof done !== "boolean" || text.includes("🔁")) return null;
  const found = checkbox.exec(text), at = line.from + text.indexOf("[") + 1;
  if ((found[1] !== " ") === done) return null;
  return { from: at, to: at + 1, insert: done ? "x" : " " };
}

const date = String.raw`\d{4}-\d{2}-\d{2}`, time = String.raw`(?:[01]\d|2[0-3]):[0-5]\d`;
// The only spelling the app may write, in this order.
const written = new RegExp(`^(?=.)(?:\\(due ${time}\\)(?=.*📅))?(?: ?⏰ ${date} ${time})?(?: ?📅 ${date})?(?: ?🔁 [A-Za-z0-9 ,!]+)?$`, "u");
const fields = [new RegExp(`\\s*📅\\s*${date}$`, "u"), new RegExp(`\\s*⏰\\s*${date} ${time}$`, "u"), /\s*🔁\s*[A-Za-z0-9, !]+$/u];
const completed = new RegExp(`\\s*✅\\s*${date}$`, "u");

// Replaces the deadline, reminder and repeat text of one line. Everything before it, a completion date and trailing
// spaces stay as they are. Refused when the line holds anything that cannot be told apart from them.
export function markerChange(state, { line: number, text, markers }) {
  const line = findTask(state, number, text);
  if (!line || typeof markers !== "string" || (markers && !written.test(markers))) return null;
  let body = text.replace(/\s+$/u, ""), kept = "";
  const done = completed.exec(body);
  if (done) { kept = done[0]; body = body.slice(0, done.index); }
  let dated = false;
  for (let found = true; found;) {
    found = false;
    for (const [index, field] of fields.entries()) {
      const match = field.exec(body);
      if (match) { body = body.slice(0, match.index); dated ||= index === 0; found = true; }
    }
  }
  if (dated) body = body.replace(new RegExp(`\\s*\\(due ${time}\\)$`, "u"), "");
  // A marker left over, or a block id that must stay last.
  if (/[📅⏰🔁✅]/u.test(body) || /\s\^[\w-]+$/.test(body) || !checkbox.test(body + " ")) return null;
  const next = body + (markers ? " " + markers : "") + kept + text.slice(text.replace(/\s+$/u, "").length);
  let from = 0, end = 0;
  while (from < text.length && text[from] === next[from]) from++;
  while (end < text.length - from && end < next.length - from && text[text.length - 1 - end] === next[next.length - 1 - end]) end++;
  // Never between the two halves of an emoji.
  if (/[\udc00-\udfff]/.test(text[from] ?? next[from] ?? "")) from--;
  if (/[\udc00-\udfff]/.test(text[text.length - end] ?? "")) end--;
  return { from: line.from + from, to: line.from + text.length - end, insert: next.slice(from, next.length - end) };
}
