// Line structure. Callers confirm a prefix against the syntax tree, so
// literal "# " inside code or metadata never counts as a heading.
// An empty Task keeps a space before its `#task` or date, so the box leaves that one to the text: the title goes before it.
const pattern = /^([ \t]*)((?:>[ \t]?)*)([ \t]*)(?:(#{1,6})[ \t]+|([-+*])[ \t]+(?:\[([ xX])\](?:[ \t](?=[ \t]+(?:#task(?:[ \t]*$|[ \t]+(?:📅|⏰))|📅|⏰))|[ \t]+))?|(\d{1,9})([.)])[ \t]+(?:\[([ xX])\](?:[ \t](?=[ \t]+(?:#task(?:[ \t]*$|[ \t]+(?:📅|⏰))|📅|⏰))|[ \t]+))?)?/;

// raw: everything before the text. quote: the "> " part, outer: indentation
// and quote, marker: the innermost structural marker with its space.
export function prefix(text) {
  const match = pattern.exec(text);
  const [raw, lead, quote, indent, hashes, bullet, boxA, number, dot, boxB] = match;
  const box = boxA ?? boxB;
  const kind = hashes ? "heading" : bullet || number ? "list" : quote ? "quote" : null;
  if (!kind) return null;
  const outer = lead + quote + (kind === "quote" ? "" : indent);
  return { raw: kind === "quote" ? lead + quote : raw, lead, quote, indent: outer, marker: raw.slice(outer.length) || quote, kind,
    level: hashes?.length ?? 0, bullet, number, dot, task: box === undefined ? null : box !== " " };
}

// Where a list inside this prefix begins: after any quote, else the margin.
const outside = block => block.quote ? block.lead.length + block.quote.length : 0;

// Typing a space after "[]" at the start of a line makes a checklist item.
// Returns the marker that replaces it, or null when it is ordinary text.
export function checklistPrefix(lead) {
  return /^[ \t]*\[\]$/.test(lead) ? lead.replace(/\[\]$/, "- [ ] ") : null;
}

// The block command that describes a prefix.
export function blockId(block) {
  if (!block) return "paragraph";
  if (block.kind === "heading") return "heading" + block.level;
  if (block.kind === "quote") return "quote";
  return block.task !== null ? "task" : block.number ? "number" : "bullet";
}

// Change only the structural marker. A quote wraps whatever is inside it;
// other block styles replace each other and keep the surrounding quote.
export function blockChange(line, command, block, remove) {
  if (command.id === "quote") {
    if (remove) {
      const at = line.from + block.lead.length;
      return { from: at, to: at + /^>[ \t]?/.exec(block.quote)[0].length };
    }
    return { from: line.from, insert: "> " };
  }
  const own = block && block.kind !== "quote";
  const from = line.from + (block ? (own ? block.indent.length : block.raw.length) : /^[ \t]*/.exec(line.text)[0].length);
  // Leaving a list also leaves its nesting.
  const start = !command.block && own && block.kind === "list" ? line.from + outside(block) : from;
  return { from: start, to: own ? line.from + block.raw.length : from, insert: remove ? "" : command.block };
}

// Backspace directly after a structural marker removes that structure. A
// nested item first moves out one level (handled by the caller).
export function removePrefix(line, block) {
  if (block.kind === "quote") {
    const inner = line.from + block.raw.length, last = /(>[ \t]?)$/.exec(block.quote)[0];
    return { from: inner - last.length, to: inner };
  }
  return { from: line.from + outside(block), to: line.from + block.raw.length };
}

// Text directly below a list or quote still belongs to it in Markdown. When a
// line leaves one, a blank line makes that true in the file as well.
export function leaveBlock(doc, line, block, change) {
  if (!block || block.kind === "heading" || line.number === 1 || !doc.line(line.number - 1).text.trim()) return change;
  const rest = line.text.slice(0, change.from - line.from) + change.insert + line.text.slice(change.to - line.from);
  if (prefix(rest)) return change;
  return { from: line.from, to: change.to, insert: "\n" + rest.slice(0, rest.length - (line.to - change.to)) };
}

// Use the exact original separators even for mixed files. Changes are in
// pre-transaction UTF-16 coordinates, as returned by ChangeSet.iterChanges.
export function separators(text) {
  return text.match(/\r\n?|\n/g) ?? [];
}
export function mapSeparators(previous, transaction) {
  const updated = previous.slice();
  const changes = [];
  transaction.changes.iterChanges((from, to, _start, _end, inserted) => {
    const doc = transaction.startState.doc;
    const index = doc.lineAt(from).number - 1;
    const count = doc.lineAt(to).number - index - 1;
    const endings = Array.from({ length: inserted.lines - 1 },
      (_, i) => previous[index + Math.min(i, count - 1)] ?? previous[index] ?? previous[0] ?? "\n");
    changes.push({ index, count, endings });
  });
  for (const { index, count, endings } of changes.reverse()) updated.splice(index, count, ...endings);
  return updated;
}
