import test from "node:test";
import assert from "node:assert/strict";
import { moveBlock, moveBlockTo, dropPoints } from "../src/blocks.mjs";
import { documentState } from "./support.mjs";

// Move Up / Down with the caret on the first occurrence of `word` (or a given range).
// Returns the new text and where the caret ended up, or null if nothing moved.
function key(text, word, up, to = null) {
  const from = text.indexOf(word), state = documentState(text, from, to === null ? from : from + to);
  const result = moveBlock(state, up);
  if (!result) return null;
  const set = state.changes(result.changes), next = state.update({ changes: set, selection: state.selection.map(set, up ? -1 : 1) }).state;
  return { text: next.doc.toString(), head: next.selection.main.head, from: next.selection.main.from, to: next.selection.main.to };
}
const text = (...args) => key(...args)?.text ?? null;

test("a heading moves with its whole section past a sibling section", () => {
  const doc = "# T\n\nintro\n\n## A\n\na\n\n### A1\n\na1\n\n## B\n\nb\n\n# U\n\nu";
  assert.equal(text(doc, "## A", false), "# T\n\nintro\n\n## B\n\nb\n\n## A\n\na\n\n### A1\n\na1\n\n# U\n\nu");
  assert.equal(text(doc, "## B", true), "# T\n\nintro\n\n## B\n\nb\n\n## A\n\na\n\n### A1\n\na1\n\n# U\n\nu");
  assert.equal(text(doc, "# T", false), "# U\n\nu\n\n# T\n\nintro\n\n## A\n\na\n\n### A1\n\na1\n\n## B\n\nb");
  assert.equal(text(doc, "### A1", true), null, "the only child has no sibling");
});
test("a section never leaves its parent or crosses a different level", () => {
  const doc = "# T\n\nintro\n\n## A\n\na\n\n## B\n\nb\n\n# U\n\nu";
  assert.equal(text(doc, "## B", false), null, "a higher heading follows");
  assert.equal(text(doc, "## A", true), null, "the parent heading is above");
  assert.equal(text("# T\n\n### deep\n\nd\n\n## B\n\nb", "## B", true), null, "a skipped level is not a sibling");
  assert.equal(text("# T\n\n### deep\n\nd\n\n## B\n\nb", "### deep", false), null);
  assert.equal(text("intro\n\n# A\n\na\n\n# B\n\nb", "# A", true), null, "intro text stays above the first section");
  assert.equal(text("# A\n\na\n\n# B\n\nb", "# B", false), null, "the last section has nowhere to go");
});
test("sections swap whatever the note ends with", () => {
  assert.equal(text("# A\na\n# B\nb", "# A", false), "# B\nb\n# A\na");
  assert.equal(text("# A\n\na\n\n# B\n\nb\n", "# A", false), "# B\n\nb\n\n# A\n\na\n");
  assert.equal(text("# A\n\na\n\n# B\n\nb", "# A", false), "# B\n\nb\n\n# A\n\na");
  assert.equal(text("A\n=\n\na\n\nB\n=\n\nb", "A\n=", false), "B\n=\n\nb\n\nA\n=\n\na");
  assert.equal(text("A\n=\n\na\n\nB\n=\n\nb", "B\n=", true), "B\n=\n\nb\n\nA\n=\n\na");
});
test("lists, tables, code and pictures travel inside a section unchanged", () => {
  const body = "1. 1\n1. 1\n1. 1\n\n| a | b |\n| - | - |\n| 1 | 2 |\n\n```\n# not a heading\n```\n\n![pic](a.png)";
  const doc = `# A\n\n${body}\n\n# B\n\nb`;
  assert.equal(text(doc, "# A", false), `# B\n\nb\n\n# A\n\n${body}`);
  assert.equal(text(`# B\n\nb\n\n# A\n\n${body}`, "# A", true), `# A\n\n${body}\n\n# B\n\nb`);
});
test("down then up restores the exact text, and the caret stays on its own text", () => {
  const doc = "# A\n\nalpha\n\n## A1\n\nsub\n\n# B\n\nbeta";
  for (const offset of [0, 1, 3]) {
    const state = documentState(doc, offset), set = state.changes(moveBlock(state, false).changes);
    const mid = state.update({ changes: set, selection: state.selection.map(set, 1) }).state, head = mid.selection.main.head;
    assert.equal(mid.sliceDoc(head - offset, head - offset + 3), "# A", "caret kept its place in the heading, offset " + offset);
    const up = moveBlock(mid, true), back = mid.update({ changes: up.changes }).state;
    assert.equal(back.doc.toString(), doc);
  }
});
test("a block's caret and both selection ends travel with it from any position", () => {
  const doc = "para\n\n1. a\n2. b";
  for (const [from, to] of [[0, 0], [4, 4], [0, 4], [4, 0], [2, 2]]) {
    const state = documentState(doc, from, to), result = moveBlock(state, false);
    const set = state.changes(result.changes), next = state.update({ changes: set, selection: state.selection.map(set, 1) }).state;
    assert.equal(next.doc.toString(), "1. a\n2. b\n\npara");
    const base = next.doc.toString().indexOf("para");
    assert.deepEqual([next.selection.main.anchor, next.selection.main.head], [base + from, base + to], `selection ${from}-${to}`);
  }
  for (const [from, to] of [[0, 0], [4, 4], [0, 4], [4, 0]]) {
    const start = "1. a\n2. b\n\npara", base = start.indexOf("para");
    const state = documentState(start, base + from, base + to), result = moveBlock(state, true);
    const set = state.changes(result.changes), next = state.update({ changes: set, selection: state.selection.map(set, -1) }).state;
    assert.equal(next.doc.toString(), "para\n\n1. a\n2. b");
    assert.deepEqual([next.selection.main.anchor, next.selection.main.head], [from, to], `up ${from}-${to}`);
  }
});
test("only a moved list item renumbers lists; a paragraph or section passing a list leaves it as written", () => {
  const doc = "para\n\n1. 1\n1. 1\n1. 1\n\n# H\n\nh";
  const state = documentState(doc, 0);
  assert.equal(moveBlock(state, false).items, false);
  assert.equal(moveBlockTo(state, 0, 2)?.items, false);
  assert.equal(moveBlock(documentState("1. a\n2. b", 0), false).items, true);
  assert.equal(moveBlockTo(documentState("1. a\n2. b\n3. c", 0), 0, 2).items, true);
});
test("a selection over several blocks keeps moving exactly those blocks", () => {
  const doc = "# A\n\none\n\ntwo\n\nthree\n\n# B";
  assert.equal(text(doc, "one", false, "one\n\ntwo".length), "# A\n\nthree\n\none\n\ntwo\n\n# B");
});
test("the keyboard and a drag give the same text for the same sibling swap", () => {
  const doc = "# A\n\nalpha\n\n## A1\n\nsub\n\n# B\n\nbeta\n\n# C\n\ngamma";
  const state = documentState(doc, 0), drag = moveBlockTo(state, 0, 6), keyed = text(doc, "# A", false);
  assert.equal(state.update({ changes: drag.changes }).state.doc.toString(), keyed);
  assert.ok(dropPoints(state, 0).points.length > 1, "a drag can still land further away");
});
test("a refused move returns nothing", () => {
  assert.equal(moveBlock(documentState("# A\n\na\n\n# B\n\nb", 0), true), null);
  assert.equal(moveBlock(documentState("- a\n\npara\n\n- b", 7), false), null, "would put two lists side by side");
});
test("a triple click (the selection ends at the next line's start) moves just that block", () => {
  const pick = (doc, word, up) => {
    const from = doc.indexOf(word), to = doc.indexOf("\n", from) + 1, state = documentState(doc, from, to), result = moveBlock(state, up);
    if (!result) return null;
    const set = state.changes(result.changes), next = state.update({ changes: set, selection: state.selection.map(set, up ? -1 : 1) }).state;
    return { text: next.doc.toString(), selected: next.sliceDoc(next.selection.main.from, next.selection.main.to) };
  };
  assert.deepEqual(pick("# A\n\nalpha\n\n# B\n\nbeta", "# A", false), { text: "# B\n\nbeta\n\n# A\n\nalpha", selected: "# A\n" });
  assert.equal(pick("# A\nalpha\nmore\n\nsecond\n\n# B\nbeta", "# A", false)?.text, "# B\nbeta\n\n# A\nalpha\nmore\n\nsecond");
  assert.equal(pick("one\n\ntwo\n\nthree", "two", false)?.text, "one\n\nthree\n\ntwo");
  assert.equal(pick("one\n\ntwo\n\nthree", "two", true)?.text, "two\n\none\n\nthree");
  assert.equal(pick("- a\n- b\n- c", "- a", false)?.text, "- b\n- a\n- c");
  assert.equal(pick("- a\n- b\n- c\n", "- c", true)?.text, "- a\n- c\n- b\n");
  assert.equal(pick("one\ntwo\nthree", "two", false), null, "one paragraph has nothing to pass");
});
