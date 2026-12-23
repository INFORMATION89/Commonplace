import { ensureSyntaxTree } from "@codemirror/language";
import { prefix } from "./structure.mjs";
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
      const spaces = /^[ \t]*/.exec(at.text)[0].length;
      if (delta > 0 && at.text.trim()) changes.push({ from: at.from, insert: " ".repeat(delta) });
      else if (delta < 0) changes.push({ from: at.from, to: at.from + Math.min(spaces, -delta) });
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
  const { doc } = state, unit = unitAt(state, pos, ms);
  if (!unit) return null;
  const item = unit.name === "ListItem", raw = [];
  for (let child = unit.parent.firstChild; child; child = child.nextSibling) if (!item || child.name === "ListItem") raw.push(child);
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

// Where a dragged block can land: its own place (dropping there changes
// nothing), the start of each sibling outside it, and the end of the last one.
// Places that would join two lists or move a heading into another section are left out.
export function dropPoints(state, pos, ms) {
  const found = blockUnits(state, pos, ms);
  if (!found) return null;
  const { nodes, names, index, last } = found, points = [{ pos: nodes[index].from, slot: index, own: true }];
  for (let slot = 0; slot <= nodes.length; slot++) {
    if (slot >= index && slot <= last + 1) continue;
    if (allowed(names, index, last, slot)) points.push({ pos: slot < nodes.length ? nodes[slot].from : nodes.at(-1).to, slot });
  }
  return { ...found, points };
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
  let changes, start;
  if (slot < index) {
    const target = nodes[slot], after = gap(slot, slot + 1);
    const above = slot > 0 && fix(slot - 1, index, gap(slot - 1, slot)), closed = last + 1 < nodes.length && fix(index - 1, last + 1, gap(last, last + 1));
    const middle = fix(last, slot, after) ? "\n\n" : after;
    changes = [{ from: target.from, insert: (above ? "\n" : "") + text + middle }, { from: nodes[index - 1].to, to: own.to, insert: closed ? "\n" : "" }];
    start = target.from + (above ? 1 : 0);
  } else {
    const next = nodes[last + 1], removed = next.from - own.from;
    const closed = index > 0 && fix(index - 1, last + 1, gap(index - 1, index)), kept = removed - (closed ? 1 : 0);
    const remove = { from: own.from, to: next.from, insert: closed ? "\n" : "" };
    if (slot === nodes.length) {
      const between = gap(nodes.length - 2, nodes.length - 1), joint = fix(nodes.length - 1, index, between) ? "\n\n" : between;
      changes = [remove, { from: nodes.at(-1).to, insert: joint + text }];
      start = nodes.at(-1).to - kept + joint.length;
    } else {
      const between = gap(slot - 1, slot), above = fix(slot - 1, index, between), middle = fix(last, slot, between) ? "\n\n" : between;
      changes = [remove, { from: nodes[slot].from, insert: (above ? "\n" : "") + text + middle }];
      start = nodes[slot].from - kept + (above ? 1 : 0);
    }
  }
  return { changes, jump: { ...own, start }, start, own, items: names[index] === "ListItem" };
}

// Drag: move the run holding pos (a block, or a heading with its section) to any landing place.
export function moveBlockTo(state, pos, slot) {
  const found = blockUnits(state, pos), result = found && relocate(state, found, slot);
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
  const changes = up
    ? [{ from: other.from, to: own.from, insert: fixTop ? "\n" : "" }, { from: own.to, insert: gap + text + (fixBottom ? "\n" : "") }]
    : [{ from: own.from, insert: (fixTop ? "\n" : "") + text + gap }, { from: own.to, to: other.to, insert: fixBottom ? "\n" : "" }];
  // Where the moved run starts afterwards, for anything anchored inside it.
  const start = up ? other.from + (own.to - own.from) + (own.from - other.to) : own.from;
  return { changes, jump: { ...other, start }, items: found.item };
}
