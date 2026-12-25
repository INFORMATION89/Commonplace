// Commands on a note longer than what has been parsed: all of a block, or nothing.
import test from "node:test";
import assert from "node:assert/strict";
import { moveBlock, moveBlockTo, dropPoints, carried, indentItems } from "../src/blocks.mjs";
import { documentState, change } from "./support.mjs";

const long = "line of words in the long section\n\n".repeat(16000);
const doc = `# Z\n\nz\n\n# A\n\n${long}end of A\n\n# B\n\nb`;
// The command may refuse while the parser catches up; asked again it finishes.
function whenParsed(run) {
  for (let tries = 0; tries < 100; tries++) { const result = run(); if (result) return result; }
  return null;
}
const moved = `# A\n\n${long}end of A\n\n# Z\n\nz\n\n# B\n\nb`;

test("a very long section moves whole or not at all", () => {
  const state = documentState(doc, doc.indexOf("# A"));
  const first = moveBlock(state, true);
  if (first) assert.equal(change(state, first.changes), moved);
  assert.equal(change(state, whenParsed(() => moveBlock(state, true)).changes), moved);
});
test("dragging a very long section carries all of it", () => {
  const at = doc.indexOf("# A"), state = documentState(doc, at), end = doc.indexOf("\n\n# B");
  const run = carried(state, at);
  if (run) assert.deepEqual(run, { from: at, to: end });
  assert.deepEqual(whenParsed(() => carried(state, at)), { from: at, to: end });
  assert.deepEqual(dropPoints(state, at).own, { from: at, to: end });
  assert.equal(change(state, moveBlockTo(state, at, 0).changes), moved);
});
test("indenting a very long list item takes all of it", () => {
  const item = `- a\n- b\n${"  more of b\n\n".repeat(40000)}  end`, state = documentState(item, item.indexOf("- b"));
  const specs = whenParsed(() => indentItems(state, true));
  assert.ok(change(state, specs).endsWith("\n    end"));
});
