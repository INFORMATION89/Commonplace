import test from "node:test";
import assert from "node:assert/strict";
import { moveBlockTo, dropPoints } from "../src/blocks.mjs";
import { documentState } from "./support.mjs";

// Move the block holding the first occurrence of `word` in front of sibling `slot`.
function move(text, word, slot) {
  const state = documentState(text), pos = text.indexOf(word);
  const result = moveBlockTo(state, pos, slot);
  return result && state.update({ changes: result.changes, selection: result.selection }).state.doc.toString();
}
const slots = (text, word) => dropPoints(documentState(text), text.indexOf(word)).points.map(point => point.slot);

test("a paragraph moves up and down past others, keeping the blank lines", () => {
  const text = "One\n\nTwo\n\nThree\n\nFour";
  assert.equal(move(text, "Three", 0), "Three\n\nOne\n\nTwo\n\nFour");
  assert.equal(move(text, "Three", 1), "One\n\nThree\n\nTwo\n\nFour");
  assert.equal(move(text, "One", 3), "Two\n\nThree\n\nOne\n\nFour");
  assert.equal(move(text, "One", 4), "Two\n\nThree\n\nFour\n\nOne");
  assert.equal(move(text, "Four", 0), "Four\n\nOne\n\nTwo\n\nThree");
});
test("dropping where the block already is does nothing", () => {
  const text = "One\n\nTwo\n\nThree";
  assert.equal(move(text, "Two", 1), null);
  assert.equal(move(text, "Two", 2), null);
  assert.deepEqual(slots(text, "Two"), [0, 3]);
});
test("a heading carries its section; lower headings stay inside it", () => {
  const text = "# A\n\nalpha\n\n## A1\n\nsub\n\n# B\n\nbeta";
  assert.equal(move(text, "# A", 6), "# B\n\nbeta\n\n# A\n\nalpha\n\n## A1\n\nsub");
  assert.equal(move(text, "# B", 0), "# B\n\nbeta\n\n# A\n\nalpha\n\n## A1\n\nsub");
  assert.ok(!slots(text, "# A").includes(2), "cannot drop inside its own section");
});
test("list items move among their own list with their children", () => {
  const text = "- a\n  - a1\n- b\n- c";
  assert.equal(move(text, "- a\n", 2), "- b\n- a\n  - a1\n- c");
  assert.equal(move(text, "- c", 0), "- c\n- a\n  - a1\n- b");
  assert.equal(move(text, "- a1", 0), null, "a lone nested item has nowhere to go");
});
test("moves only touch the blocks involved and keep code fences whole", () => {
  const text = "Intro\n\n```js\nlet a = 1;\n\nlet b = 2;\n```\n\n> quoted\n> more\n\nEnd";
  assert.equal(move(text, "```js", 3), "Intro\n\n> quoted\n> more\n\n```js\nlet a = 1;\n\nlet b = 2;\n```\n\nEnd");
  assert.equal(move(text, "> quoted", 0), "> quoted\n> more\n\nIntro\n\n```js\nlet a = 1;\n\nlet b = 2;\n```\n\nEnd");
});
test("the caret travels with a moved block", () => {
  const text = "One\n\nTwo\n\nThree", state = documentState(text, 10);
  const result = moveBlockTo(state, 10, 0);
  assert.equal(state.update({ changes: result.changes, selection: result.selection }).state.selection.main.head, 0);
});
