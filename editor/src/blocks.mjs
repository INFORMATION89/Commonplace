import { ensureSyntaxTree } from "@codemirror/language";
import { prefix } from "./structure.mjs";
import { lineEndings, metadataEnd } from "./markdown.mjs";
import { reading } from "./config.mjs";

// The tree, only once it reaches the end of the note: a block's end read from
// an unfinished tree would cut the block in two. Null means not yet; the next
// call carries on from where this one stopped.
export const wholeTree = (state, ms = reading.wholeParseMs) => ensureSyntaxTree(state, state.doc.length, ms);

const whole = (doc, from, to) => ({ from: doc.lineAt(from).from, to: doc.lineAt(to).to });

// The list item, or else the top-level block, around a position.
function unitAt(state, pos, ms) {
  const { doc } = state, tree = wholeTree(state, ms);
  if (!tree) return null;
  const line = doc.lineAt(pos), at = line.from + /^[ \t]*/.exec(line.text)[0].length;
  let node = tree.resolveInner(Math.min(at, line.to), 1), top = null;
  for (; node.parent; node = node.parent) {
    if (node.name === "ListItem") return node;
    top = node;
  }
  return top;
}

// --- Where two blocks meet ---
//
// A move creates new neighbour pairs. Markdown joins neighbours that have no
// blank line between them (a paragraph runs on, a quote takes the next line,
// a list takes the next item), so a pair without one gets a blank line, unless
// a heading is on either side or both are items of one list. Nothing else
// is changed.
const blank = gap => /\n[ \t]*\n/.test(gap);
// A heading ends the block before it, except an HTML block, which only a blank line ends.
const exempt = (a, b) => /^ATXHeading/.test(a) || (/^ATXHeading/.test(b) && a !== "HTMLBlock") || (a === "ListItem" && b === "ListItem");
const needsBlank = (a, b, gap) => !exempt(a, b) && !blank(gap);
// Markdown joins these even with a blank line between: two lists, two indented
// code blocks, and a list followed by indented code. Moves that would create such a pair are refused.
const joins = (a, b) => (a === b && /List$|^CodeBlock$/.test(a)) || (/List$/.test(a) && b === "CodeBlock");

function itemAt(tree, pos) {
  let node = tree.resolveInner(pos, 1);
  while (node && node.name !== "ListItem") node = node.parent;
  return node;
}
const columnOf = (doc, pos) => pos - doc.lineAt(pos).from;
// One line moved by delta columns: added to its text, or taken from its lead.
const shifted = (text, delta) => delta > 0 ? (text.trim() ? " ".repeat(delta) + text : text)
  : text.slice(Math.min(/^[ \t]*/.exec(text)[0].length, -delta));

// Nest under the previous item, or move out beside the parent. The item's
// own lines and children keep their relative indentation.
export function indentItems(state, deeper) {
  const { doc } = state, range = state.selection.main, changes = [], done = new Set(), tree = wholeTree(state);
  if (!tree) return null;
  for (let n = doc.lineAt(range.from).number; n <= doc.lineAt(range.to).number; n++) {
    const line = doc.line(n), block = prefix(line.text);
    if (block?.kind !== "list") continue;
    const item = itemAt(tree, line.from + block.indent.length);
    if (!item || done.has(item.from)) continue;
    let ancestor = item.parent?.parent, covered = false;
    for (let up = ancestor; up; up = up.parent) covered ||= done.has(up.from) && up.name === "ListItem";
    done.add(item.from);
    if (covered) continue;
    const own = columnOf(doc, item.from);
    let target;
    if (deeper) {
      const sibling = item.prevSibling;
      if (!sibling) continue;
      const mark = sibling.firstChild;
      target = columnOf(doc, sibling.from) + (mark.to - mark.from) + 1;
    } else {
      if (ancestor?.name !== "ListItem") continue;
      target = columnOf(doc, ancestor.from);
    }
    const delta = target - own;
    for (let at = doc.lineAt(item.from); at.from <= item.to; at = doc.line(at.number + 1)) {
      const next = shifted(at.text, delta);
      if (next !== at.text) changes.push(delta > 0 ? { from: at.from, insert: next.slice(0, delta) } : { from: at.from, to: at.from + at.text.length - next.length });
      if (at.number === doc.lines) break;
    }
  }
  return changes.length ? changes : null;
}

// Number the ordered lists touching a range in sequence. Used only after a
// command that changed the order or nesting of their items.
export function renumber(state, from, to) {
  const changes = [];
  // A list read only in part would be numbered in part: better left as it is.
  wholeTree(state)?.iterate({ from, to, enter(node) {
    if (node.name !== "OrderedList") return;
    const items = node.node.getChildren("ListItem");
    const numbers = items.map(item => state.sliceDoc(item.firstChild.from, item.firstChild.to - 1));
    let next = Math.min(...numbers.map(Number));
    if (node.node.parent?.name === "ListItem" && node.from >= from) next = 1;
    items.forEach((item, i) => {
      if (Number(numbers[i]) !== next) changes.push({ from: item.firstChild.from, to: item.firstChild.to - 1, insert: String(next) });
      next++;
    });
  } });
  return changes;
}

// --- Moving a block anywhere among its siblings ---
//
// A block moves among the blocks beside it: top-level blocks, or the items of
// one list. A heading carries its section, up to the next heading of the same
// or a higher level. Everything is a plain text move inside the one
// Markdown document, so undo, search, Source and the note itself stay in step.

const level = name => Number(/^(ATX|Setext)Heading(\d)$/.exec(name)?.[2]) || null;
// The last sibling of the section that starts at sibling i: up to the next heading of the same or a higher level.
function sectionEnd(names, i) {
  let last = i;
  while (names[last + 1] && !(level(names[last + 1]) && level(names[last + 1]) <= level(names[i]))) last++;
  return last;
}

// The movable blocks around a position, each as whole lines with its node
// name, plus the run that holds the position: one block, or a heading with its
// section. Null where nothing can move, such as a table cell.
function blockUnits(state, pos, ms) {
  const { doc } = state, body = metadataEnd(doc), unit = unitAt(state, pos, ms);
  if (!unit || unit.from < body) return null;
  const item = unit.name === "ListItem", raw = [];
  for (let child = unit.parent.firstChild; child; child = child.nextSibling) {
    if (item ? child.name === "ListItem" : child.from >= body) raw.push(child);
  }
  const index = raw.findIndex(node => node.from === unit.from && node.to === unit.to);
  if (index < 0) return null;
  const names = raw.map(node => node.name), nodes = raw.map(node => whole(doc, node.from, node.to));
  const last = !item && level(names[index]) ? sectionEnd(names, index) : index;
  return { raw, nodes, names, item, index, last, own: { from: nodes[index].from, to: nodes[last].to } };
}

// The neighbour pairs a move creates: the block with what is now above it and
// below it, and the two blocks it leaves behind, now side by side.
function seams(names, index, last, slot) {
  const pairs = [[names[slot - 1], names[index]], [names[last], names[slot]]], closed = [names[index - 1], names[last + 1]];
  return slot < index ? [pairs[0], pairs[1], closed] : [closed, pairs[0], pairs[1]];
}
// A heading with its section may land only where it cannot change what
// belongs to what: before a heading of the same or a higher level, or at the end.
const keepsSections = (names, index, slot) => !level(names[index]) || slot === names.length || (!!level(names[slot]) && level(names[slot]) <= level(names[index]));
const allowed = (names, index, last, slot) => keepsSections(names, index, slot) && !seams(names, index, last, slot).some(([a, b]) => a && b && joins(a, b));

// What the handle carries: one block or list item with its children, or a
// heading with its whole section, as whole lines. Null where nothing can move.
export function carried(state, pos, ms) { return blockUnits(state, pos, ms)?.own ?? null; }

// How deeply an item is nested: one per ListItem around and including it.
function itemDepth(node) {
  let depth = 0;
  for (let at = node; at; at = at.parent) if (at.name === "ListItem") depth++;
  return depth;
}
const leading = text => /^[ \t]*/.exec(text)[0].length;
const lineIndent = (doc, pos) => leading(doc.lineAt(pos).text);
const markerWidth = node => node.firstChild ? node.firstChild.to - node.firstChild.from : 2;
function firstChildItem(node) {
  for (const list of node.getChildren("List")) { const child = list.getChild("ListItem"); if (child) return child; }
  return null;
}
// The places a list item may nest into: the end of each sibling's children,
// and beside each item above it (out one level).
function nestedPoints(state, found) {
  const { doc } = state, { raw, nodes, index } = found, points = [];
  raw.forEach((node, j) => {
    if (j === index || node.name !== "ListItem") return;
    const child = firstChildItem(node);
    const indent = child ? lineIndent(doc, child.from) : lineIndent(doc, node.from) + markerWidth(node) + 1;
    points.push({ pos: node.to, slot: j + 1, child: j, indent, depth: itemDepth(node) + 1, after: true });
  });
  for (let parent = raw[index].parent?.parent; parent?.name === "ListItem"; parent = parent.parent?.parent) {
    const indent = lineIndent(doc, parent.from), depth = itemDepth(parent), at = parent.parent.getChildren("ListItem").indexOf(parent);
    points.push({ pos: parent.from, slot: at, out: parent.from, indent, depth, after: false });
    points.push({ pos: parent.to, slot: at + 1, out: parent.to, indent, depth, after: true });
  }
  return points;
}

// Where a dragged block can land: its own place (dropping there changes
// nothing), the start of each sibling outside it, and the end of the last one.
// Places that would join two lists or move a heading into another section are left out.
export function dropPoints(state, pos, ms) {
  const found = blockUnits(state, pos, ms);
  if (!found) return null;
  const { raw, nodes, names, index, last, item } = found, depth = item ? itemDepth(raw[index]) : 0;
  const points = [{ pos: nodes[index].from, slot: index, own: true, depth }];
  for (let slot = 0; slot <= nodes.length; slot++) {
    if (slot >= index && slot <= last + 1) continue;
    if (allowed(names, index, last, slot)) points.push({ pos: slot < nodes.length ? nodes[slot].from : nodes.at(-1).to, slot, depth });
  }
  if (item) points.push(...nestedPoints(state, found));
  return { ...found, depth, points };
}

// --- Line endings carried by a move ---
//
// CodeMirror's document stores line breaks as plain \n; the note's own endings
// live beside it (`lineEndings`), one per line break. A move keeps every break's
// ending with the text it belongs to: breaks in unchanged text, or in a block
// or gap copied to a new place, travel with that text, and a separator added at
// a seam takes an ending already used there.
function breaksBetween(state, from, to) {
  const all = lineEndings(state);
  if (!all) return [];
  const { doc } = state;
  return all.slice(doc.lineAt(from).number - 1, doc.lineAt(to).number - 1);
}
// The ending of the break before the line holding pos, or after it.
function endingBefore(state, pos) {
  const all = lineEndings(state);
  if (!all?.length) return "\n";
  const { doc } = state;
  return all[doc.lineAt(pos).number - 2] ?? all[0];
}
function endingAfter(state, pos) {
  const all = lineEndings(state);
  if (!all?.length) return "\n";
  const { doc } = state;
  return all[doc.lineAt(pos).number - 1] ?? all.at(-1);
}
const copied = (from, to) => ({ copy: [from, to] });
const breaksOf = list => ({ breaks: list });

// Each edit replaces old text [from, to) with `insert`. Its pieces list that
// inserted text in order: old text copied from [from, to) keeps the endings of
// its own breaks, and a new break takes the ending named for its seam.
function movedEndings(state, edits) {
  const all = lineEndings(state);
  if (!all) return null;
  const out = [], push = (from, to) => out.push(...breaksBetween(state, from, to));
  let cursor = 0;
  for (const edit of edits.toSorted((a, b) => a.from - b.from)) {
    push(cursor, edit.from);
    for (const piece of edit.pieces) {
      if (piece.copy) push(...piece.copy);
      else out.push(...piece.breaks);
    }
    cursor = edit.to ?? edit.from;
  }
  push(cursor, state.doc.length);
  return out;
}
function moved(state, edits) {
  return { changes: edits.map(({ from, to = from, insert }) => ({ from, to, insert })), endings: movedEndings(state, edits) };
}

// Move a run of siblings in front of sibling number slot (the sibling count
// means the end). Nothing outside the run, its neighbours and the separators
// between them is rewritten. Null where the move would join two lists or code blocks.
function relocate(state, { nodes, names, index, last, own }, slot) {
  if (slot < 0 || slot > nodes.length || (slot >= index && slot <= last + 1) || !allowed(names, index, last, slot)) return null;
  const { doc } = state, text = doc.sliceString(own.from, own.to);
  const gap = (a, b) => doc.sliceString(nodes[a].to, nodes[b].from);
  // A blank line is added where the new neighbours lack one they need.
  const fix = (a, b, between) => !!names[a] && !!names[b] && needsBlank(names[a], names[b], between);
  let start, edits;
  if (slot < index) {
    const target = nodes[slot], after = gap(slot, slot + 1);
    const above = slot > 0 && fix(slot - 1, index, gap(slot - 1, slot));
    const closed = last + 1 < nodes.length && fix(index - 1, last + 1, gap(last, last + 1));
    const newMiddle = fix(last, slot, after), middle = newMiddle ? "\n\n" : after;
    const seamBefore = endingBefore(state, target.from), seamAfter = endingAfter(state, nodes[slot].to);
    edits = [
      { from: target.from, insert: (above ? "\n" : "") + text + middle, pieces: [
        ...(above ? [breaksOf([seamBefore])] : []),
        copied(own.from, own.to),
        newMiddle ? breaksOf([seamAfter, seamAfter]) : copied(nodes[slot].to, nodes[slot + 1].from),
      ] },
      { from: nodes[index - 1].to, to: own.to, insert: closed ? "\n" : "",
        pieces: closed ? [breaksOf([endingAfter(state, own.to)])] : [] },
    ];
    start = target.from + (above ? 1 : 0);
  } else {
    const next = nodes[last + 1], removed = next.from - own.from;
    const closed = index > 0 && fix(index - 1, last + 1, gap(index - 1, index)), kept = removed - (closed ? 1 : 0);
    const remove = { from: own.from, to: next.from, insert: closed ? "\n" : "",
      pieces: closed ? [breaksOf([endingBefore(state, own.from)])] : [] };
    if (slot === nodes.length) {
      const between = gap(nodes.length - 2, nodes.length - 1), at = nodes.at(-1).to;
      const jointFix = fix(nodes.length - 1, index, between), joint = jointFix ? "\n\n" : between;
      const seam = endingBefore(state, nodes.at(-1).from);
      edits = [remove, { from: at, insert: joint + text, pieces: [
        jointFix ? breaksOf([seam, seam]) : copied(nodes[nodes.length - 2].to, nodes[nodes.length - 1].from),
        copied(own.from, own.to),
      ] }];
      start = at - kept + joint.length;
    } else {
      const between = gap(slot - 1, slot), above = fix(slot - 1, index, between), newMiddle = fix(last, slot, between);
      const middle = newMiddle ? "\n\n" : between, seam = endingBefore(state, nodes[slot].from);
      edits = [remove, { from: nodes[slot].from, insert: (above ? "\n" : "") + text + middle, pieces: [
        ...(above ? [breaksOf([seam])] : []),
        copied(own.from, own.to),
        newMiddle ? breaksOf([seam, seam]) : copied(nodes[slot - 1].to, nodes[slot].from),
      ] }];
      start = nodes[slot].from - kept + (above ? 1 : 0);
    }
  }
  return { ...moved(state, edits), jump: { ...own, start }, start, own, items: names[index] === "ListItem" };
}

// --- Moving an item to another level ---
//
// The run is lifted (with one separator) and put down at a line boundary of
// its new level, every line shifted by the level's indent change. Children
// keep their own extra indent because every line moves by the same amount.
function shiftLines(doc, from, to, delta) {
  if (!delta) return doc.sliceString(from, to);
  const lines = [];
  for (let line = doc.lineAt(from); line.from <= to; line = doc.line(line.number + 1)) {
    lines.push(shifted(line.text, delta));
    if (line.number === doc.lines) break;
  }
  return lines.join("\n");
}
// A plain line that a list item would run into without a blank line.
function runsOn(text) {
  if (!text.trim()) return false;
  const block = prefix(text);
  return !block || (block.kind !== "list" && block.kind !== "heading");
}
function indentMove(state, found, point) {
  const { doc } = state, { nodes, index, last, own } = found;
  const prev = nodes[index - 1], next = nodes[last + 1], pos = point.pos;
  const text = shiftLines(doc, own.from, own.to, point.indent - lineIndent(doc, own.from));
  // Take the run out with the separator that would otherwise double.
  const [from, to] = next ? [own.from, next.from] : prev ? [prev.to, own.to] : [Math.max(0, own.from - 1), own.to];
  // A new seam break takes the ending already used at that seam.
  const seam = point.after ? endingAfter(state, pos) : endingBefore(state, pos);
  const run = breaksBetween(state, own.from, own.to);
  let insert, pieces, lead;
  if (point.after) {
    const blank = pos < doc.length && runsOn(doc.lineAt(pos + 1).text);
    insert = "\n" + text + (blank ? "\n" : "");
    pieces = [breaksOf([seam]), breaksOf(run), ...(blank ? [breaksOf([seam])] : [])];
    lead = 1;
  } else {
    const blank = pos > 0 && runsOn(doc.line(doc.lineAt(pos).number - 1).text);
    insert = (blank ? "\n" : "") + text + "\n";
    pieces = [...(blank ? [breaksOf([seam])] : []), breaksOf(run), breaksOf([seam])];
    lead = blank ? 1 : 0;
  }
  const kept = to - from, shift = to <= pos ? -kept : 0, start = pos + shift + lead;
  const edits = [{ from, to, insert: "", pieces: [] }, { from: pos, insert, pieces }].sort((a, b) => a.from - b.from);
  return { ...moved(state, edits), jump: { from: own.from, to: own.to, start }, start, own, items: true };
}

// Drag: move the run holding pos (a block, or a heading with its section) to any landing place.
export function moveBlockTo(state, pos, place) {
  const found = blockUnits(state, pos), point = typeof place === "number" ? { slot: place } : place;
  const result = found && (point.indent === undefined ? relocate(state, found, point.slot) : indentMove(state, found, point));
  if (!result) return null;
  const { start, own } = result, head = state.selection.main.head;
  return { ...result, selection: head >= own.from && head <= own.to ? { anchor: start + head - own.from } : undefined };
}

// Keyboard: Move Up / Down. The neighbour moves past the selected blocks, so the
// caret, folds and styling of the user's own blocks stay put. A heading moves
// with its section, but only past a sibling section: the same level under the
// same parent. Everything else moves past the one block beside it.
export function moveBlock(state, up) {
  const range = state.selection.main, found = blockUnits(state, range.from);
  if (!found) return null;
  // A triple click selects up to the start of the next line: that selection ends on the line before.
  const stop = range.to > range.from && range.to === state.doc.lineAt(range.to).from ? range.to - 1 : range.to;
  const { names, index } = found, end = range.empty ? null : unitAt(state, stop);
  if (!range.empty && !end) return null;
  const at = end ? found.raw.findIndex(node => node.from === end.from && node.to === end.to) : index;
  if (at < index) return null;
  const section = !found.item && !!level(names[index]) && at === index, last = section ? found.last : at;
  let first = up ? index - 1 : last + 1, through = first;
  if (first < 0 || first >= names.length) return null;
  if (section) {
    const mine = level(names[index]);
    if (up) {
      while (first >= 0 && !(level(names[first]) && level(names[first]) <= mine)) first--;
      if (first < 0 || level(names[first]) !== mine) return null;
      through = index - 1;
    } else {
      if (level(names[first]) !== mine) return null;
      through = sectionEnd(names, first);
    }
  }
  // Swap the two runs, leaving the separators where they are. The three seams
  // of the new order get a blank line only where one is needed.
  const { doc } = state, { nodes } = found, own = { from: nodes[index].from, to: nodes[last].to }, other = { from: nodes[first].from, to: nodes[through].to };
  const text = doc.sliceString(other.from, other.to), between = up ? doc.sliceString(other.to, own.from) : doc.sliceString(own.to, other.from);
  const gapOf = (a, b) => nodes[a] && nodes[b] ? doc.sliceString(nodes[a].to, nodes[b].from) : "";
  const seams = up ? [[first - 1, index, gapOf(first - 1, first)], [last, first, between], [through, last + 1, gapOf(last, last + 1)]]
    : [[index - 1, first, gapOf(index - 1, index)], [through, index, between], [last, through + 1, gapOf(through, through + 1)]];
  if (seams.some(([a, b]) => names[a] && names[b] && joins(names[a], names[b]))) return null;
  const [fixTop, fixMiddle, fixBottom] = seams.map(([a, b, gap]) => !!names[a] && !!names[b] && needsBlank(names[a], names[b], gap));
  const gap = fixMiddle ? "\n\n" : between;
  const betweenBreaks = breaksBetween(state, ...(up ? [other.to, own.from] : [own.to, other.from]));
  const middleSeam = betweenBreaks.at(-1) ?? endingBefore(state, up ? own.from : other.from);
  const topPiece = fixTop ? [breaksOf([endingBefore(state, up ? other.from : own.from)])] : [];
  const middlePiece = fixMiddle ? breaksOf([middleSeam, middleSeam]) : up ? copied(other.to, own.from) : copied(own.to, other.from);
  const textPiece = copied(other.from, other.to);
  const bottomPiece = fixBottom ? [breaksOf([up ? endingAfter(state, own.to) : endingAfter(state, other.to)])] : [];
  const edits = up
    ? [{ from: other.from, to: own.from, insert: fixTop ? "\n" : "", pieces: topPiece },
      { from: own.to, insert: gap + text + (fixBottom ? "\n" : ""), pieces: [middlePiece, textPiece, ...bottomPiece] }]
    : [{ from: own.from, insert: (fixTop ? "\n" : "") + text + gap, pieces: [...topPiece, textPiece, middlePiece] },
      { from: own.to, to: other.to, insert: fixBottom ? "\n" : "", pieces: bottomPiece }];
  // Where the moved run starts afterwards, for anything anchored inside it.
  const start = up ? other.from + (own.to - own.from) + (own.from - other.to) : own.from;
  return { ...moved(state, edits), jump: { ...other, start }, items: found.item };
}
