import { syntaxTree, ensureSyntaxTree } from "@codemirror/language";
import { prefix } from "./structure.mjs";

const whole = (doc, from, to) => ({ from: doc.lineAt(from).from, to: doc.lineAt(to).to });

// The list item, or else the top-level block, around a position.
function unitAt(state, pos) {
  const line = state.doc.lineAt(pos);
  const at = line.from + /^[ \t]*/.exec(line.text)[0].length;
  let node = syntaxTree(state).resolveInner(Math.min(at, line.to), 1), top = null;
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

// Move the neighbour past the block instead of moving the block itself. The
// caret, folds and section styling attached to the block then stay with it.
export function moveBlock(state, up) {
  const { doc } = state, range = state.selection.main;
  const first = unitAt(state, range.from), last = range.empty ? first : unitAt(state, range.to);
  if (!first || !last) return null;
  let neighbour = up ? first.prevSibling : last.nextSibling;
  while (neighbour && neighbour.name !== "ListItem" && first.name === "ListItem") neighbour = up ? neighbour.prevSibling : neighbour.nextSibling;
  if (!neighbour) return null;
  const own = whole(doc, first.from, last.to), other = whole(doc, neighbour.from, neighbour.to);
  if (other.from < own.to && own.from < other.to) return null;
  const text = doc.sliceString(other.from, other.to), between = up ? doc.sliceString(other.to, own.from) : doc.sliceString(own.to, other.from);
  // The three seams of the new order: outside above, in the middle, outside below.
  const before = (up ? neighbour : first).prevSibling, after = (up ? last : neighbour).nextSibling;
  const gapOf = (a, b) => a && b ? doc.sliceString(a.to, b.from) : "";
  const seams = up ? [[before, first, gapOf(before, neighbour)], [last, neighbour, between], [neighbour, after, gapOf(last, after)]]
    : [[before, neighbour, gapOf(before, first)], [neighbour, first, between], [last, after, gapOf(neighbour, after)]];
  if (seams.some(([a, b]) => a && b && joins(a.name, b.name))) return null;
  const [fixTop, fixMiddle, fixBottom] = seams.map(([a, b, gap]) => !!a && !!b && needsBlank(a.name, b.name, gap));
  const gap = fixMiddle ? "\n\n" : between;
  const changes = up
    ? [{ from: other.from, to: own.from, insert: fixTop ? "\n" : "" }, { from: own.to, insert: gap + text + (fixBottom ? "\n" : "") }]
    : [{ from: own.from, insert: (fixTop ? "\n" : "") + text + gap }, { from: own.to, to: other.to, insert: fixBottom ? "\n" : "" }];
  // Where the neighbour starts afterwards, for anything anchored inside it.
  const start = up ? other.from + (own.to - own.from) + (own.from - other.to) : own.from;
  return { changes, jump: { ...other, start } };
}

function itemAt(state, pos) {
  let node = syntaxTree(state).resolveInner(pos, 1);
  while (node && node.name !== "ListItem") node = node.parent;
  return node;
}
const columnOf = (doc, pos) => pos - doc.lineAt(pos).from;

// Nest under the previous item, or move out beside the parent. The item's
// own lines and children keep their relative indentation.
export function indentItems(state, deeper) {
  const { doc } = state, range = state.selection.main, changes = [], done = new Set();
  for (let n = doc.lineAt(range.from).number; n <= doc.lineAt(range.to).number; n++) {
    const line = doc.line(n), block = prefix(line.text);
    if (block?.kind !== "list") continue;
    const item = itemAt(state, line.from + block.indent.length);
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
  (ensureSyntaxTree(state, Math.min(state.doc.length, to + 1)) ?? syntaxTree(state)).iterate({ from, to, enter(node) {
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

const heading = node => /^(ATX|Setext)Heading(\d)$/.exec(node.name)?.[2] ?? null;

// The movable blocks around a position, each as whole lines with its node
// name, plus the unit that holds the position. Null where nothing can move,
// such as a table cell.
export function blockUnits(state, pos) {
  const { doc } = state;
  const tree = ensureSyntaxTree(state, Math.min(doc.length, pos + 1), 50) ?? syntaxTree(state);
  const line = doc.lineAt(pos), at = line.from + /^[ \t]*/.exec(line.text)[0].length;
  let node = tree.resolveInner(Math.min(at, line.to), 1), item = null, top = null;
  for (; node.parent; node = node.parent) {
    if (node.name === "ListItem" && !item) item = node;
    top = node;
  }
  const unit = item ?? top;
  if (!unit) return null;
  const parent = item ? item.parent : tree.topNode, nodes = [];
  for (let child = parent.firstChild; child; child = child.nextSibling) if (item ? child.name === "ListItem" : true) nodes.push(child);
  const index = nodes.findIndex(node => node.from === unit.from && node.to === unit.to);
  if (index < 0) return null;
  const level = heading(unit);
  let last = index;
  if (!item && level) while (nodes[last + 1] && !(heading(nodes[last + 1]) && heading(nodes[last + 1]) <= level)) last++;
  const names = nodes.map(node => node.name);
  const lines = nodes.map(node => whole(doc, node.from, node.to));
  return { nodes: lines, names, index, last, own: { from: lines[index].from, to: lines[last].to } };
}

// The neighbour pairs a move creates: the block with what is now above it and
// below it, and the two blocks it leaves behind, now side by side.
function seams(names, index, last, slot) {
  const pairs = [[names[slot - 1], names[index]], [names[last], names[slot]]], closed = [names[index - 1], names[last + 1]];
  return slot < index ? [pairs[0], pairs[1], closed] : [closed, pairs[0], pairs[1]];
}
const allowed = (names, index, last, slot) => !seams(names, index, last, slot).some(([a, b]) => a && b && joins(a, b));

// Where a dragged block can land: the start of each sibling outside it, and
// the end of the last one. Landing places that would join two lists are left out.
export function dropPoints(state, pos) {
  const found = blockUnits(state, pos);
  if (!found) return null;
  const { nodes, names, index, last } = found, points = [];
  for (let slot = 0; slot <= nodes.length; slot++) {
    if (slot >= index && slot <= last + 1) continue;
    if (allowed(names, index, last, slot)) points.push({ pos: slot < nodes.length ? nodes[slot].from : nodes.at(-1).to, slot });
  }
  return { ...found, points };
}

// Move the block holding pos in front of sibling number slot (the sibling
// count means the end). Nothing outside the block, its neighbours and the
// separators between them is rewritten.
export function moveBlockTo(state, pos, slot) {
  const found = blockUnits(state, pos);
  if (!found) return null;
  const { doc } = state, { nodes, names, index, last, own } = found;
  if (slot < 0 || slot > nodes.length || (slot >= index && slot <= last + 1) || !allowed(names, index, last, slot)) return null;
  const text = doc.sliceString(own.from, own.to);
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
  const head = state.selection.main.head;
  const selection = head >= own.from && head <= own.to ? { anchor: start + head - own.from } : undefined;
  return { changes, jump: { ...own, start }, selection };
}
