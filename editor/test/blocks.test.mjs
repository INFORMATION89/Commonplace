import test from "node:test";
import assert from "node:assert/strict";
import { ensureSyntaxTree } from "@codemirror/language";
import { undo, redo } from "@codemirror/commands";
import { moveBlockTo, moveBlock, dropPoints, carried } from "../src/blocks.mjs";
import { endingsAt, markdownText } from "../src/markdown.mjs";
import { documentState } from "./support.mjs";

function applyMove(state, result) {
  return state.update({ changes: result.changes, selection: result.selection,
    effects: result.endings ? [endingsAt.of({ index: 0, list: result.endings })] : [] }).state;
}
// Move the block holding the first occurrence of `word` in front of sibling `slot`.
function move(text, word, slot) {
  const state = documentState(text), pos = state.doc.toString().indexOf(word);
  const result = moveBlockTo(state, pos, slot);
  return result && applyMove(state, result).doc.toString();
}
function moveMarkdown(text, word, slot) {
  const state = documentState(text), pos = state.doc.toString().indexOf(word);
  const result = moveBlockTo(state, pos, slot);
  return result && { state: applyMove(state, result), text: markdownText(applyMove(state, result)) };
}
function keyboardMarkdown(text, word, up) {
  const pos = documentState(text).doc.toString().indexOf(word) + 1;
  const state = documentState(text, pos), result = moveBlock(state, up);
  return result && { state: applyMove(state, result), text: markdownText(applyMove(state, result)) };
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
  assert.deepEqual(slots(text, "Two"), [1, 0, 3], "its own place first, then the others");
  assert.equal(dropPoints(documentState(text), text.indexOf("Two")).points[0].own, true);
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
        for (const { slot, own } of points) {
          if (own) { assert.equal(moveBlockTo(state, pos, slot), null, "its own place moves nothing"); continue; }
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
  assert.deepEqual(slots("- a\n\npara\n\n- b", "para"), [1], "only its own place");
  assert.equal(move(text, "para", 0), null);
});

test("the handle carries a block, an item with its children, or a heading with its whole section", () => {
  const state = text => documentState(text), at = (text, word) => carried(state(text), text.indexOf(word));
  const text = "# A\n\nalpha\n\n## A1\n\nsub\n\n# B\n\n- one\n  - child\n- two\n\nlast";
  assert.deepEqual(at(text, "alpha"), { from: 5, to: 10 });
  assert.equal(text.slice(at(text, "# A").from, at(text, "# A").to), "# A\n\nalpha\n\n## A1\n\nsub", "a heading with its section");
  assert.equal(text.slice(at(text, "## A1").from, at(text, "## A1").to), "## A1\n\nsub");
  assert.equal(text.slice(at(text, "- one").from, at(text, "- one").to), "- one\n  - child", "an item with its children");
  assert.equal(text.slice(at(text, "- two").from, at(text, "- two").to), "- two");
  const holder = "- one\n  ## Inside\n\n  more\n- two";
  assert.equal(holder.slice(at(holder, "## Inside").from, at(holder, "## Inside").to), "- one\n  ## Inside\n\n  more", "a heading inside an item carries the item, not a section");
});
test("a section lands only where it cannot capture or lose text", () => {
  const text = "# A\n\nalpha\n\n## A1\n\nsub\n\n# B\n\nbeta\n\n## B1\n\nsub2\n\n# C\n\ngamma";
  // Blocks: 0 # A, 1 alpha, 2 ## A1, 3 sub, 4 # B, 5 beta, 6 ## B1, 7 sub2, 8 # C, 9 gamma
  assert.deepEqual(slots(text, "# A"), [0, 8, 10], "own place, before the next section, and the end");
  assert.deepEqual(slots(text, "# B"), [4, 0, 10]);
  // A lower heading may go before a heading of its own level or a higher one, never between paragraphs.
  assert.deepEqual(slots(text, "## A1"), [2, 0, 6, 8, 10]);
  for (const word of ["# A", "# B", "## A1", "## B1", "# C"]) {
    const found = dropPoints(documentState(text), text.indexOf(word));
    for (const { slot, own } of found.points) {
      if (own) continue;
      const next = move(text, word, slot);
      const heads = doc => doc.split("\n").filter(line => /^#+ /.test(line)).length;
      assert.equal(heads(next), heads(text), word + " to " + slot);
      // Every paragraph still sits under the heading it sat under, or a heading that moved with it.
      const owner = doc => Object.fromEntries(doc.split("\n\n").reduce(([pairs, head], part) => /^#/.test(part) ? [pairs, part.split("\n")[0]] : [[...pairs, [part, head]], head], [[], null])[0]);
      if (!/^## /.test(word)) assert.deepEqual(owner(next), owner(text), word + " to " + slot + " changed what belongs to what");
    }
  }
});

test("a CRLF note keeps its endings through a move, undo and redo", () => {
  for (const [text, moved] of [
    ["One.\r\n\r\nTwo.\r\n\r\nThree.\r\n\r\nFour.\r\n", "Three.\r\n\r\nOne.\r\n\r\nTwo.\r\n\r\nFour.\r\n"],
    ["One.\r\n\r\nTwo.\r\n\r\nThree.", "Three.\r\n\r\nOne.\r\n\r\nTwo."],
  ]) {
    let state = documentState(text), dispatch = tr => { state = tr.state; };
    const result = moveBlockTo(state, state.doc.toString().indexOf("Three"), 0);
    assert.ok(result);
    state = applyMove(state, result);
    assert.equal(markdownText(state), moved);
    assert.ok(undo({ state, dispatch }), "one undo");
    assert.equal(markdownText(state), text, "undo restores every byte");
    assert.ok(redo({ state, dispatch }), "one redo");
    assert.equal(markdownText(state), moved, "redo restores the moved note's bytes");
  }
});
test("a mixed note keeps each surviving ending and a seam uses its own ending", () => {
  const mixed = "One\r\n\r\nTwo\n\nThree\r\n\r\nFour\n\nFive";
  const down = moveMarkdown(mixed, "One", 4);
  assert.equal(down.text, "Two\n\nThree\r\n\r\nFour\n\nOne\n\nFive");
  let state = documentState(mixed);
  state = applyMove(state, moveBlockTo(state, state.doc.toString().indexOf("One"), 4));
  assert.equal(markdownText(state), down.text);
  const dispatch = tr => { state = tr.state; };
  assert.ok(undo({ state, dispatch }));
  assert.equal(markdownText(state), mixed, "undo is byte-identical");
  const seam = "A\r\nB\r\n\r\nC\n\nD";
  assert.equal(moveMarkdown(seam, "C", 0).text, "C\r\n\r\nA\r\nB\n\nD");
});
test("keyboard moves keep CRLF and mixed endings", () => {
  const crlf = "# A\r\n\r\nalpha\r\n\r\n# B\r\n\r\nbeta";
  assert.equal(keyboardMarkdown(crlf, "# B", true).text, "# B\r\n\r\nbeta\r\n\r\n# A\r\n\r\nalpha");
  const mixed = "One\r\n\r\nTwo\n\nThree\r\n\r\nFour";
  assert.equal(keyboardMarkdown(mixed, "Two", false).text, "One\r\n\r\nThree\n\nTwo\r\n\r\nFour");
});
test("front matter stays untouched and cannot be dragged", () => {
  const text = "---\nid: abc\n---\n\nOne.\n\nTwo.";
  assert.equal(moveMarkdown(text, "One.", 2).text, "---\nid: abc\n---\n\nTwo.\n\nOne.");
  const state = documentState(text), inside = text.indexOf("id:");
  assert.equal(carried(state, inside), null);
  assert.equal(dropPoints(state, inside), null);
  assert.equal(moveBlockTo(state, inside, 0), null);
  assert.equal(moveBlock(documentState(text, inside + 1), true), null);
  const crlf = "---\r\nid: abc\r\n---\r\n\r\nOne.\r\n\r\nTwo.";
  assert.equal(moveMarkdown(crlf, "One.", 2).text, "---\r\nid: abc\r\n---\r\n\r\nTwo.\r\n\r\nOne.");
});

// --- Nesting by drag (J16b) ---
const pointFor = (text, word, test) => dropPoints(documentState(text), text.indexOf(word)).points.find(test);
test("an item nests into a sibling and comes back out, every line rebased", () => {
  const text = "- a\n  - a1\n  - a2\n- b\n- c";
  assert.equal(move(text, "- b", pointFor(text, "- b", point => point.child === 0)), "- a\n  - a1\n  - a2\n  - b\n- c", "b becomes a's last child");
  const nested = "- a\n  - a1\n  - a2\n- b";
  assert.equal(move(nested, "- a1", pointFor(nested, "- a1", point => point.out !== undefined && point.after)), "- a\n  - a2\n- a1\n- b", "a1 moves out to a's level");
  const before = "- x\n- a\n  - a1";
  assert.equal(move(before, "- a1", pointFor(before, "- a1", point => point.out !== undefined && !point.after)), "- x\n- a1\n- a", "and out above its parent");
});
test("a child keeps its own children and their relative indent", () => {
  const text = "- a\n  - a1\n    - deep\n  - a2\n- b";
  assert.equal(move(text, "- a1", pointFor(text, "- a1", point => point.out !== undefined && point.after)), "- a\n  - a2\n- a1\n  - deep\n- b");
});
test("a drop is never offered inside the carried item or its children", () => {
  const text = "- a\n  - a1\n  - a2\n- b";
  const own = carried(documentState(text), text.indexOf("- a"));
  for (const point of dropPoints(documentState(text), text.indexOf("- a")).points) {
    assert.ok(point.pos <= own.from || point.pos >= own.to, "point at " + point.pos + " outside " + JSON.stringify(own));
  }
});
test("task text, markers and line endings survive a nested move", () => {
  const tasks = "- [ ] a\n- [x] b";
  assert.equal(move(tasks, "- [x] b", pointFor(tasks, "- [x] b", point => point.child === 0)), "- [ ] a\n  - [x] b");
  const crlf = "- a\r\n- b\r\n- c";
  assert.equal(moveMarkdown(crlf, "- b", pointFor(crlf, "- b", point => point.child === 0)).text, "- a\r\n  - b\r\n- c");
  const numbered = "1. one\n2. two\n3. three";
  assert.equal(move(numbered, "3. three", pointFor(numbered, "3. three", point => point.child === 0)), "1. one\n   3. three\n2. two", "the marker is not rewritten by the move");
});
test("a child point is drawn one level deeper than its parent", () => {
  const text = "- a\n- b";
  assert.equal(pointFor(text, "- b", point => point.child === 0).depth, 2);
  assert.equal(pointFor(text, "- b", point => point.slot === 0).depth, 1);
});
