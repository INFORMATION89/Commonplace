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
  const text = doc.sliceString(other.from, other.to);
  const changes = up
    ? [{ from: other.from, to: own.from }, { from: own.to, insert: doc.sliceString(other.to, own.from) + text }]
    : [{ from: own.from, insert: text + doc.sliceString(own.to, other.from) }, { from: own.to, to: other.to }];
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

// The movable blocks around a position, each as whole lines, plus the unit
// that holds the position. Null where nothing can move, such as a table cell.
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
  const lines = node => whole(doc, node.from, node.to);
  return { nodes: nodes.map(lines), index, last, own: { from: lines(nodes[index]).from, to: lines(nodes[last]).to }, list: !!item };
}

// Where a dragged block can land: the start of each sibling outside it, and
// the end of the last one.
export function dropPoints(state, pos) {
  const found = blockUnits(state, pos);
  if (!found) return null;
  const { nodes, index, last } = found;
  const points = [];
  nodes.forEach((node, i) => { if (i < index || i > last + 1) points.push({ pos: node.from, slot: i }); });
  if (last + 1 < nodes.length) points.push({ pos: nodes[last + 1].from, slot: last + 1, noop: true });
  points.push({ pos: nodes.at(-1).to, slot: nodes.length });
  return { ...found, points: points.filter(point => !point.noop && point.slot !== index) };
}

// Move the block holding pos in front of sibling number slot (the sibling
// count means the end). Nothing outside the block, its neighbours and the
// separators between them is rewritten.
export function moveBlockTo(state, pos, slot) {
  const found = blockUnits(state, pos);
  if (!found) return null;
  const { doc } = state, { nodes, index, last, own } = found;
  if (slot < 0 || slot > nodes.length || (slot >= index && slot <= last + 1)) return null;
  const text = doc.sliceString(own.from, own.to);
  const gap = (a, b) => doc.sliceString(nodes[a].to, nodes[b].from);
  let changes, start;
  if (slot < index) {
    const target = nodes[slot];
    changes = [{ from: target.from, insert: text + gap(slot, slot + 1) }, { from: nodes[index - 1].to, to: own.to }];
    start = target.from;
  } else {
    const next = nodes[last + 1], removed = next.from - own.from;
    if (slot === nodes.length) {
      const between = gap(nodes.length - 2, nodes.length - 1);
      changes = [{ from: own.from, to: next.from }, { from: nodes.at(-1).to, insert: between + text }];
      start = nodes.at(-1).to - removed + between.length;
    } else {
      changes = [{ from: own.from, to: next.from }, { from: nodes[slot].from, insert: text + gap(slot - 1, slot) }];
      start = nodes[slot].from - removed;
    }
  }
  const head = state.selection.main.head;
  const selection = head >= own.from && head <= own.to ? { anchor: start + head - own.from } : undefined;
  return { changes, jump: { ...own, start }, selection, list: found.list };
}
