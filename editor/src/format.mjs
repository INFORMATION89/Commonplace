import { ChangeSet } from "@codemirror/state";
import { visual } from "./markdown.mjs";
import { prefix } from "./structure.mjs";

// One command collection for toolbar, keyboard bindings and slash search.
export const commands = [
  { label: "Bold", aliases: ["strong"], short: "B", marker: "**", key: "Mod-b", node: "StrongEmphasis" },
  { label: "Italic", aliases: ["emphasis", "italics"], short: "I", marker: "*", key: "Mod-i", node: "Emphasis" },
  { label: "Inline code", aliases: ["monospace", "snippet"], short: "<>", marker: "`", key: "Mod-`", node: "InlineCode" },
  { label: "Heading", aliases: ["title", "header"], short: "H", block: "## ", key: "Mod-Alt-2" },
  { label: "Bullet list", aliases: ["unordered", "bullets"], short: "•", block: "- ", key: "Mod-Shift-8" },
  { label: "Numbered list", aliases: ["ordered", "numbers"], short: "1.", block: "1. ", key: "Mod-Shift-7" },
  { label: "Quote", aliases: ["blockquote", "citation"], short: "❝", block: "> ", key: "Mod-Shift-." },
  { label: "Paragraph", aliases: ["body", "plain", "normal"], short: "¶", block: "" },
];

export function blockChange(line, command, slash, block = prefix(line.text), remove = command.block === block?.raw) {
  const before = block?.raw ?? "";
  const insert = (block?.indent ?? "") + (remove ? "" : command.block);
  return { from: line.from, to: slash?.to ?? line.from + before.length, insert };
}

// Parse boundaries come from the Markdown tree. Avoid treating literal
// delimiters on either side of a selection as a matching pair.
export function inlineChange(command, selection, text, span, doc) {
  const { from, to, anchor, head } = selection;
  if (span) {
    const { open, close } = span;
    if (from === to) return { selection: { anchor: close.to } };
    // Close and reopen the original style around only the selected words.
    // Whitespace belongs outside the new delimiters in CommonMark.
    const left = doc.sliceString(open.to, Math.max(open.to, from)).trimEnd();
    const right = doc.sliceString(Math.min(close.from, to), close.from).trimStart();
    const endLeft = open.to + left.length;
    const startRight = close.from - right.length;
    return { changes: [
      left ? { from: endLeft, insert: doc.sliceString(close.from, close.to) } : open,
      right ? { from: startRight, insert: doc.sliceString(open.from, open.to) } : close,
    ] };
  }
  if (from === to || /[\r\n]/.test(text)) return null;
  const start = text.length - text.trimStart().length;
  const end = text.trimEnd().length;
  if (start >= end) return null;
  let marker = command.marker;
  if (command.node === "InlineCode") {
    const ticks = text.match(/`+/g) ?? [];
    marker = "`".repeat(1 + Math.max(0, ...ticks.map(run => run.length)));
  }
  const pad = command.node === "InlineCode" && /^`|`$/.test(text.trim()) ? " " : "";
  const left = from + start, right = from + end;
  const offset = marker.length + pad.length;
  const a = left + offset, b = right + offset;
  return {
    changes: [{ from: left, insert: marker + pad }, { from: right, insert: pad + marker }],
    selection: anchor > head ? { anchor: b, head: a } : { anchor: a, head: b },
  };
}

function direction(range, from, to) {
  return range.anchor > range.head ? { anchor: to, head: from } : { anchor: from, head: to };
}

// A visual selection may include invisible delimiters on either side. Resolve
// the selected content once for the buttons, shortcuts and command menu.
export function formatting(state) {
  const range = state.selection.main;
  const { spans, protectedRanges, blocks } = state.field(visual);
  const first = state.doc.lineAt(range.from);
  const last = state.doc.lineAt(Math.max(range.from, range.to - 1));
  const lines = [];
  for (let n = first.number; n <= last.number; n++) {
    const line = state.doc.line(n);
    lines.push({ line, block: blocks.get(line.from) });
  }
  const blocked = protectedRanges.some(r => !r.inline && r.from <= last.to && r.to >= first.from);
  const protectedText = protectedRanges.some(r => !r.inline &&
    (range.empty ? r.from <= range.head && range.head < r.to : r.from < range.to && range.from < r.to));
  let { from, to } = range;
  if (!range.empty) {
    const prefix = blocks.get(first.from);
    if (prefix) from = Math.max(from, first.from + prefix.raw.length);
    for (const { open, close } of spans) {
      if (from >= open.from && from < open.to) from = open.to;
      if (to <= close.to && to > close.from) to = close.from;
    }
  }
  const inside = s => from >= s.open.to && to <= s.close.from;
  const touched = spans.filter(s => range.empty ? inside(s) : from < s.close.from && to > s.open.to);
  const code = touched.find(s => s.name === "InlineCode");
  const selection = { from, to, ...direction(range, from, to) };
  const singleLine = state.doc.lineAt(to).number === first.number;
  const hasText = from < to && singleLine && !!state.sliceDoc(from, to).trim();

  function status(command) {
    if (!command.marker) {
      const count = lines.filter(({block}) => {
        if (!block) return command.block === "";
        if (block.kind === "list") return command.block === (block.number ? "1. " : "- ");
        return command.block === (block.kind === "quote" ? "> " : "## ");
      }).length;
      return { enabled: !blocked && (!!command.block || lines.some(l => l.block)),
        active: count === lines.length || (count ? "mixed" : false) };
    }
    const same = touched.filter(s => s.name === command.node);
    const span = same.find(inside);
    const isCode = command.node === "InlineCode";
    const incompatible = code && (!isCode || !inside(code));
    const crossing = touched.some(s => {
      if (s.name === command.node) return false;
      const covers = from <= s.open.to && to >= s.close.from;
      return !covers && (isCode || !inside(s));
    });
    const enabled = !protectedText && !incompatible && !crossing && (range.empty || hasText);
    const active = !!span || (same.length ? "mixed" : false);
    return { enabled, active, span, same };
  }
  return { lines, selection, touched, status };
}

// For a partially styled selection, extend one pair across the union instead
// of wrapping existing markers. Code replaces complete emphasis pairs. Never
// reinterpret a partial crossing of different styles as literal punctuation.
export function toggleInline(state, command, context = formatting(state)) {
  const { selection, touched, status } = context;
  const { enabled, span, same } = status(command);
  if (!enabled) return null;
  const { from, to } = selection;
  const doc = state.doc;
  if (span) {
    if (from === to) return { selection: { anchor: span.close.to } };
    // A nested style with the same visible extent has its own hidden edges.
    // Unwrap the requested pair without cutting the inner delimiters apart.
    let left = from, right = to;
    for (const inner of [...touched].reverse()) {
      if (inner === span) break;
      if (left === inner.open.to && right === inner.close.from) {
        left = inner.open.from;
        right = inner.close.to;
      }
    }
    const spec = inlineChange(command, { from: left, to: right }, state.sliceDoc(left, right), span, doc);
    const changes = state.changes(spec.changes);
    return { changes, selection: direction(selection, changes.mapPos(from, 1), changes.mapPos(to, -1)) };
  }
  const strip = command.node === "InlineCode" ? touched : same;
  if (!strip.length) return inlineChange(command, selection, state.sliceDoc(from, to));
  const remove = state.changes(strip.flatMap(s => [s.open, s.close]));
  const bare = remove.apply(doc);
  const left = remove.mapPos(Math.min(from, ...strip.map(s => s.open.from)));
  const right = remove.mapPos(Math.max(to, ...strip.map(s => s.close.to)));
  const wrap = inlineChange(command, { from: left, to: right }, bare.sliceString(left, right));
  if (!wrap) return null;
  const changes = remove.compose(ChangeSet.of(wrap.changes, bare.length));
  const a = wrap.selection.anchor + remove.mapPos(from) - left;
  const b = wrap.selection.head - (right - remove.mapPos(to));
  return { changes, selection: direction(selection, a, b) };
}
