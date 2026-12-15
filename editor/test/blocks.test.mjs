import test from "node:test";
import assert from "node:assert/strict";
import { ensureSyntaxTree } from "@codemirror/language";
import { moveBlockTo, moveBlock, dropPoints } from "../src/blocks.mjs";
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

// Every block must still be its own block after any move, whether blocks are
// separated by a blank line or by a single newline.
const pool = { P: "para one", Q: "> quoted", L: "- a\n- b", N: "1. x\n2. y", H: "## Head", C: "```js\ncode\n```", T: "| a | b |\n| - | - |\n| 1 | 2 |",
  R: "***", X: "<div>\nhtml\n</div>", I: "![pic](assets/a.png)", P2: "para two\nsecond line", S: "Setext\n===", K: "    indented code" };
const keys = Object.keys(pool);
const blocks = state => {
  const out = [];
  for (let node = ensureSyntaxTree(state, state.doc.length, 5000).topNode.firstChild; node; node = node.nextSibling) out.push(node.name + ":" + state.sliceDoc(node.from, node.to).trim());
  return out.sort().join("|");
};
for (const [label, sep] of [["a blank line", "\n\n"], ["a single newline", "\n"]]) {
  test(`moving any block keeps every block whole when they are separated by ${label}`, () => {
    let moves = 0;
    for (const a of keys) for (const b of keys) for (const c of keys) {
      const parts = [a, b, c].map(key => pool[key]), text = parts.join(sep), state = documentState(text);
      const before = blocks(state);
      if (before.split("|").length !== 3) continue; // these already read as fewer blocks
      let at = 0;
      for (const part of parts) {
        const pos = at; at += part.length + sep.length;
        const found = dropPoints(state, pos), points = found?.names[found.index] === "ListItem" ? [] : found?.points ?? [];
        for (const { slot } of points) {
          const result = moveBlockTo(state, pos, slot);
          assert.ok(result, JSON.stringify(text) + " slot " + slot);
          const next = state.update({ changes: result.changes }).state;
          assert.equal(blocks(next), before, JSON.stringify(text) + " from " + pos + " to " + slot + " gave " + JSON.stringify(next.doc.toString()));
          moves++;
        }
        for (const up of [true, false]) {
          const result = found?.names[found.index] === "ListItem" ? null : moveBlock(documentState(text, pos + 1), up);
          if (!result) continue;
          const next = documentState(text, pos + 1).update({ changes: result.changes }).state;
          assert.equal(blocks(next), before, "keyboard " + (up ? "up " : "down ") + JSON.stringify(text) + " gave " + JSON.stringify(next.doc.toString()));
          moves++;
        }
      }
    }
    assert.ok(moves > 1000, "tested " + moves);
  });
}
test("moving across a single newline adds only the blank line it needs", () => {
  const text = "Alpha\n- one\n- two\nBeta\n\nGamma";
  // Alpha, a list (with Beta running on as part of its last item) and Gamma.
  assert.equal(move(text, "Gamma", 0), "Gamma\n\nAlpha\n- one\n- two\nBeta");
  assert.equal(move("# H\nbody\nmore\n\nP", "P", 0), "P\n# H\nbody\nmore");
});
test("two lists are never put side by side", () => {
  const text = "- a\n\npara\n\n- b";
  assert.deepEqual(slots("- a\n\npara\n\n- b", "para"), []);
  assert.equal(move(text, "para", 0), null);
});
