import { visual } from "./markdown.mjs";
import { parseTable } from "./table.mjs";
import { inlinePieces } from "./inline.mjs";
import { reading } from "./config.mjs";

// The document as a reader sees it, one entry per visible line or table
// cell. Each piece maps back to the Markdown it came from:
// { text, pieces: [{ at, from, length }], cell }.
export function visibleLines(state) {
  const { doc } = state, lines = [];
  let line = { text: "", pieces: [] };
  const add = (from, text) => {
    if (!text) return;
    line.pieces.push({ at: line.text.length, from, length: text.length });
    line.text += text;
  };
  const flush = () => { if (line.text.trim()) lines.push(line); line = { text: "", pieces: [] }; };
  const run = (from, to) => {
    while (from < to) {
      const source = doc.lineAt(from), stop = Math.min(source.to, to);
      add(from, doc.sliceString(from, stop));
      if (stop === source.to) flush();
      from = stop + 1;
    }
  };
  const value = state.field(visual, false);
  let at = 0;
  if (value) {
    const tables = new Map(value.tables.map(table => [table.from, table]));
    for (const cursor = value.atomic.iter(); cursor.value; cursor.next()) {
      if (cursor.from < at) continue;
      run(at, cursor.from);
      at = cursor.to;
      const table = tables.get(cursor.from);
      if (!table) continue;
      flush();
      parseTable(doc.sliceString(table.from, table.to)).rows.forEach((row, r) => row.cells.forEach((cell, c) => {
        for (const piece of inlinePieces(cell.text)) add(table.from + cell.from + piece.from, piece.text);
        line.cell = { table: table.from, row: r, column: c };
        flush();
      }));
    }
  }
  run(at, doc.length);
  flush();
  return lines;
}

// Document positions for a range of visible text in one line.
export function sourceRange(line, from, to) {
  const position = (offset, end) => {
    const piece = line.pieces.find(p => end ? offset > p.at && offset <= p.at + p.length : offset >= p.at && offset < p.at + p.length);
    return piece.from + offset - piece.at;
  };
  const a = position(from, false), b = position(to, true);
  return { from: a, to: b, plain: b - a === to - from };
}

const words = new Intl.Segmenter(undefined, { granularity: "word" });
const letters = new Intl.Segmenter(undefined, { granularity: "grapheme" });
export function statistics(lines) {
  let count = 0, characters = 0;
  for (const { text } of lines) {
    for (const part of words.segment(text)) count += part.isWordLike ? 1 : 0;
    for (const _ of letters.segment(text)) characters++;
  }
  return { words: count, characters, minutes: count ? Math.max(1, Math.round(count / reading.wordsPerMinute)) : 0 };
}

// Keep pasted or replacement text literal: the reader should see exactly
// these characters, not formatting.
export function literal(text) {
  return text.replace(/[\\`*~[\]<]|&(?=#?\w+;)|(?<![\p{L}\p{N}])_|_(?![\p{L}\p{N}])/gu, "\\$&")
    .replace(/^([ \t]*)(#{1,6}(?=\s)|>|\||:?-+:?\s*\||[-+](?=\s)|=+\s*$|-+\s*$)/gm, "$1\\$2")
    .replace(/^([ \t]*\d{1,9})([.)])(?=\s)/gm, "$1\\$2");
}
