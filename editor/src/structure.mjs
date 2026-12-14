// Operate only on a line confirmed as editable Markdown by the syntax tree.
// Return CodeMirror change specs without normalizing the rest of the document.
export function prefix(text) {
  const match = /^( {0,3})(#{1,6}|>|[-+*]|(\d{1,9})[.)])([ \t]+)/.exec(text);
  if (!match) return null;
  const [raw, indent, marker, number, space] = match;
  const kind = marker.startsWith("#") ? "heading" : marker === ">" ? "quote" : "list";
  return { raw, indent, marker, number, space, kind };
}

export function structureEdit(line, head, key) {
  const block = prefix(line.text);
  if (!block || head < line.from + block.raw.length) return null;
  if (block.raw === line.text && (key === "Backspace" || block.kind === "list")) {
    return { from: line.from, to: line.to, insert: "" };
  }
  if (key !== "Enter" || block.kind !== "list") return null;
  const next = block.number ? String(Number(block.number) + 1) + block.marker.at(-1) : block.marker;
  return { from: head, insert: "\n" + block.indent + next + block.space };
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
