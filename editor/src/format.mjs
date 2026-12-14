import { prefix } from "./structure.mjs";

// One command collection for toolbar, keyboard bindings and slash search.
export const commands = [
  { label: "Bold", short: "B", marker: "**", key: "Mod-b", node: "StrongEmphasis" },
  { label: "Italic", short: "I", marker: "*", key: "Mod-i", node: "Emphasis" },
  { label: "Inline code", short: "<>", marker: "`", key: "Mod-`", node: "InlineCode" },
  { label: "Heading", short: "H", block: "## ", key: "Mod-Alt-2" },
  { label: "Bullet list", short: "•", block: "- ", key: "Mod-Shift-8" },
  { label: "Numbered list", short: "1.", block: "1. ", key: "Mod-Shift-7" },
  { label: "Quote", short: "❝", block: "> ", key: "Mod-Shift-." },
  { label: "Paragraph", short: "¶", block: "" },
];

export function blockChange(line, command, slash) {
  const before = prefix(line.text)?.raw ?? "";
  const insert = command.block === before ? "" : command.block;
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
