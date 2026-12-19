import { StateEffect, StateField } from "@codemirror/state";
import { Decoration, EditorView } from "@codemirror/view";
import { editDistance } from "./commands.mjs";
import { visibleLines, sourceRange, literal } from "./text.mjs";
import { visual, markerRepairs, protectedAt } from "./markdown.mjs";
import { plainText } from "./inline.mjs";
import { search as limits } from "./config.mjs";

export const defaults = Object.freeze({ text: "", fuzzy: true, matchCase: false, matchAccents: false, wholeWord: false });

// Fold case and accents while remembering each character's original offset,
// so matches always select whole characters of the real text.
export function fold(text, { matchCase, matchAccents }) {
  if (/^[\x00-\x7f]*$/.test(text)) return { text: matchCase ? text : text.toLowerCase(), at: null };
  let out = "";
  const at = [];
  let offset = 0;
  for (const char of text) {
    // A combining mark belongs to the letter before it.
    let next = matchAccents ? char.normalize("NFC") : char.normalize("NFD").replace(/\p{M}/gu, "");
    if (!matchCase) next = next.toLowerCase();
    for (let i = 0; i < next.length; i++) at.push(offset);
    out += next;
    offset += char.length;
  }
  at.push(text.length);
  return { text: out, at };
}
const wordCharacter = /[\p{L}\p{N}\p{M}]/u;
const allowance = word => word.length >= limits.twoEditsFrom ? 2 : word.length >= limits.oneEditFrom ? 1 : 0;

// { ranges: [[from, to]], exact, cost } in visible offsets.
function matchLine(line, query, options) {
  const folded = fold(line.text, options);
  const original = (from, to) => {
    if (!folded.at) return [from, to];
    let end = folded.at[to];
    const start = folded.at[from];
    // Include marks that were folded away after the last letter.
    while (end < line.text.length && /\p{M}/u.test(line.text[end])) end++;
    return [start, Math.max(end, start + 1)];
  };
  const hits = [];
  for (let at = folded.text.indexOf(query.text); at >= 0; at = folded.text.indexOf(query.text, at + query.text.length)) {
    const end = at + query.text.length;
    const whole = !wordCharacter.test(folded.text[at - 1] ?? "") && !wordCharacter.test(folded.text[end] ?? "");
    if (!options.wholeWord || whole) hits.push({ ranges: [original(at, end)], exact: true, cost: whole ? 0 : 0.5 });
  }
  if (!options.fuzzy || !query.words.length) return hits;
  const tokens = [...folded.text.matchAll(/[\p{L}\p{N}]+(?:['’][\p{L}]+)*/gu)].map(m => ({ text: m[0], from: m.index, to: m.index + m[0].length }));
  const cost = (word, token) => {
    if (word === token) return 0;
    if (!options.wholeWord && word.length > 1 && token.startsWith(word)) return 0.5;
    const distance = editDistance(word, token, allowance(word), !options.wholeWord && word.length >= limits.twoEditsFrom);
    return distance === Infinity ? Infinity : distance + 1;
  };
  const exact = hits.map(hit => hit.ranges[0]);
  const overlaps = ([from, to]) => exact.some(([a, b]) => from < b && a < to);
  let adjacent = false;
  for (let i = 0; i + query.words.length <= tokens.length; i++) {
    const total = query.words.reduce((sum, word, j) => sum + cost(word, tokens[i + j].text), 0);
    if (total === Infinity) continue;
    adjacent = true;
    const range = original(tokens[i].from, tokens[i + query.words.length - 1].to);
    if (!overlaps(range)) hits.push({ ranges: [range], exact: false, cost: total + 1 });
  }
  // Every word appears in this paragraph, though not side by side.
  if (query.words.length > 1 && !adjacent && !exact.length) {
    const found = query.words.map(word => tokens.map(token => ({ token, cost: cost(word, token.text) })).reduce((a, b) => b.cost < a.cost ? b : a, { cost: Infinity }));
    const total = found.reduce((sum, hit) => sum + hit.cost, 0);
    if (total < Infinity) {
      const ranges = found.map(hit => original(hit.token.from, hit.token.to)).sort((a, b) => a[0] - b[0]);
      hits.push({ ranges: ranges.filter((range, i) => !i || range[0] !== ranges[i - 1][0]), exact: false, scattered: true, cost: total + 10 });
    }
  }
  return hits;
}

function excerpt(text, ranges) {
  const around = limits.contextChars;
  let from = Math.max(0, ranges[0][0] - around), to = Math.min(text.length, ranges.at(-1)[1] + around);
  if (from) from = text.indexOf(" ", from) + 1 || from;
  if (from > ranges[0][0]) from = ranges[0][0];
  if (to < text.length) to = Math.max(ranges.at(-1)[1], text.lastIndexOf(" ", to));
  const lead = from ? "…" : "";
  return { text: lead + text.slice(from, to) + (to < text.length ? "…" : ""), marks: ranges.map(([a, b]) => [a - from + lead.length, b - from + lead.length]) };
}

// The headings of the note, worked out once for each rendering of it.
const outlines = new WeakMap();
export function outline(state) {
  const rendered = state.field(visual, false);
  if (!rendered) return [];
  let list = outlines.get(rendered);
  if (!list) outlines.set(rendered, list = rendered.headings.map(({ from, level }) => {
    const text = state.doc.lineAt(from).text.replace(/^[ \t]*#{1,6}[ \t]+|[ \t]+#+[ \t]*$/g, "");
    return { from, level, text: plainText(text) || "Untitled section" };
  }));
  return list;
}

// Hits in document order, and groups by heading with exact matches first.
export function find(state, request) {
  const options = { ...defaults, ...request };
  const folded = fold(options.text.trim().replace(/\s+/g, " "), options).text;
  if (!folded) return { hits: [], groups: [], truncated: false };
  const query = { text: folded, words: folded.match(/[\p{L}\p{N}]+(?:['’][\p{L}]+)*/gu) ?? [] };
  const headings = outline(state);
  const hits = [];
  let truncated = false, section = -1;
  for (const line of visibleLines(state)) {
    const start = line.pieces[0].from;
    while (section + 1 < headings.length && headings[section + 1].from <= start) section++;
    for (const hit of matchLine(line, query, options).sort((a, b) => a.ranges[0][0] - b.ranges[0][0])) {
      if (hits.length === limits.maxHits) { truncated = true; break; }
      const ranges = hit.ranges.map(([from, to]) => sourceRange(line, from, to));
      hits.push({ index: hits.length, exact: hit.exact, cost: hit.cost, ranges, visible: hit.ranges, section, cell: line.cell,
        replaceable: !hit.scattered && (!line.cell || ranges[0].plain), excerpt: excerpt(line.text, hit.ranges) });
    }
    if (truncated) break;
  }
  const groups = [];
  for (const hit of hits) {
    let group = groups.find(entry => entry.section === hit.section);
    if (!group) groups.push(group = { section: hit.section, heading: headings[hit.section]?.text ?? "", hits: [] });
    group.hits.push(hit);
  }
  for (const group of groups) group.hits.sort((a, b) => a.cost - b.cost || a.index - b.index);
  // Sections that contain an exact match come before approximate ones.
  groups.sort((a, b) => b.hits[0].exact - a.hits[0].exact || a.section - b.section);
  return { hits, groups, truncated };
}

// A change set for replacing hits. Scattered matches are never replaced and
// approximate ones only when passed here individually.
export function replacement(state, hits, text) {
  const { spans = [] } = state.field(visual, false) ?? {};
  const raw = !state.field(visual, false);
  let last = -1;
  const changes = [];
  for (const hit of hits) {
    if (!hit.replaceable || hit.ranges[0].from < last) continue;
    const { from, to } = hit.ranges[0];
    const code = spans.some(s => s.name === "InlineCode" && from >= s.open.from && to <= s.close.to) || (!hit.cell && !raw && protectedAt(state, from));
    const insert = raw || code ? text : literal(text);
    // Repairs may touch markers beyond the match itself.
    const repairs = raw || hit.cell ? [] : markerRepairs(state, from, to, !insert);
    changes.push({ from, to, insert: hit.cell ? insert.replace(/\|/g, "\\|") : insert }, ...repairs);
    last = Math.max(to, ...repairs.map(change => change.to ?? change.from));
  }
  return changes;
}

export const setHits = StateEffect.define();
const all = Decoration.mark({ class: "hit" }), close = Decoration.mark({ class: "hit near" }), current = Decoration.mark({ class: "hit current" });
export const highlights = StateField.define({
  create: () => Decoration.none,
  update(value, tr) {
    for (const effect of tr.effects) if (effect.is(setHits)) {
      const { hits, selected } = effect.value;
      return Decoration.set(hits.filter(hit => !hit.cell).flatMap(hit => hit.ranges.map(({ from, to }) =>
        (hit.index === selected ? current : hit.exact ? all : close).range(from, to))), true);
    }
    return value.map(tr.changes);
  },
  provide: field => EditorView.decorations.from(field),
});

// Table cells are widgets, so their matches use the platform's own text
// highlighting instead of editor decorations.
export function highlightCells(view, hits, selected) {
  if (!globalThis.CSS?.highlights) return;
  const sets = { hit: new Highlight(), "hit-current": new Highlight() };
  for (const hit of hits) if (hit.cell) {
    const dom = [...view.contentDOM.querySelectorAll(".tablewrap")]
      .find(node => view.posAtDOM(node) === hit.cell.table);
    const cell = dom?.firstChild.rows[hit.cell.row]?.cells[hit.cell.column];
    if (!cell || cell.editor) continue;
    for (const [from, to] of hit.visible) {
      const range = document.createRange(), walker = document.createTreeWalker(cell, NodeFilter.SHOW_TEXT);
      let at = 0, open = false;
      for (let node; (node = walker.nextNode()); at += node.length) {
        if (!open && from < at + node.length) { range.setStart(node, from - at); open = true; }
        if (open && to <= at + node.length) { range.setEnd(node, to - at); break; }
      }
      if (open) sets[hit.index === selected ? "hit-current" : "hit"].add(range);
    }
  }
  for (const [name, set] of Object.entries(sets)) CSS.highlights.set(name, set);
}
