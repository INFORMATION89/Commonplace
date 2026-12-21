import test from "node:test";
import assert from "node:assert/strict";
import { prefix, separators, blockChange, blockId, leaveBlock, removePrefix, checklistPrefix } from "../src/structure.mjs";
import { inlineChange } from "../src/format.mjs";
import { moveBlock, indentItems, renumber } from "../src/blocks.mjs";
import { visual, boundaryDelete } from "../src/markdown.mjs";
import { command, documentState, change } from "./support.mjs";

const lineOf = text => ({ text, from: 8, to: 8 + text.length });
const applied = (text, { from, to = from, insert = "" }) => text.slice(0, from - 8) + insert + text.slice(to - 8);
test("prefixes describe nested structure", () => {
  for (const [text, id, raw] of [["  - [x] a", "task", "  - [x] "], ["> > 2) b", "number", "> > 2) "], ["###### c", "heading6", "###### "], ["> d", "quote", "> "], ["* e\u0301", "bullet", "* "]]) {
    const block = prefix(text);
    assert.equal(blockId(block), id);
    assert.equal(block.raw, raw);
  }
  for (const text of ["#", "####### ", "-abc", "3.14", "a > ", "\\* "]) assert.equal(prefix(text), null, text);
});
test("removing a structural marker never touches neighbouring lines", () => {
  for (const marker of ["# ", "###### ", "> ", "- ", "1. ", "- [ ] "]) {
    const line = lineOf(marker + "日本🌿");
    assert.equal(applied(line.text, removePrefix(line, prefix(line.text))), "日本🌿");
  }
});
test("block commands replace each other and quotes wrap", () => {
  const run = (text, id, remove) => { const line = lineOf(text); return applied(text, blockChange(line, command(id), prefix(text), remove)); };
  assert.equal(run("## Café", "heading2", true), "Café");
  assert.equal(run("## Café", "task"), "- [ ] Café");
  assert.equal(run("> - a", "heading1"), "> # a");
  assert.equal(run("- a", "quote"), "> - a");
  assert.equal(run("> - a", "quote", true), "- a");
  assert.equal(run("    - a", "paragraph"), "a");
});
test("leaving a list adds the blank line Markdown needs", () => {
  const doc = documentState("- a\n- b").doc, line = doc.line(2), block = prefix(line.text);
  assert.deepEqual(leaveBlock(doc, line, block, { from: 4, to: 6, insert: "" }), { from: 4, to: 6, insert: "\n" });
  const heading = documentState("a\n# b").doc;
  assert.deepEqual(leaveBlock(heading, heading.line(2), prefix("# b"), { from: 2, to: 4, insert: "" }), { from: 2, to: 4, insert: "" });
});
test("mixed original separators are distinguishable", () => {
  assert.deepEqual(separators("---\r\nkey: café\r\n---\n文\r"), ["\r\n", "\r\n", "\n", "\r"]);
});
test("format selection preserves whitespace, direction and Unicode", () => {
  const text = " 🌿文 ";
  const edit = inlineChange(command("bold"), { from: 0, to: text.length, anchor: text.length, head: 0 }, text);
  assert.deepEqual(edit.selection, { anchor: 6, head: 3 });
  assert.deepEqual(edit.changes, [{ from: 1, insert: "**" }, { from: 4, insert: "**" }]);
});
test("inline code chooses a longer fence and keeps literal ticks", () => {
  const edit = inlineChange(command("code"), { from: 0, to: 3 }, "`a`");
  assert.deepEqual(edit.changes, [{ from: 0, insert: "`` " }, { from: 3, insert: " ``" }]);
});
test("moving blocks keeps every other line byte for byte", () => {
  const text = "# A\n\none\ntwo\n\n| a |\n| - |\n| b |\n\nlast";
  const at = text.indexOf("one");
  const down = moveBlock(documentState(text, at), false);
  assert.equal(change(documentState(text), down.changes), "# A\n\n| a |\n| - |\n| b |\n\none\ntwo\n\nlast");
  const state = documentState("- a\n  - b\n- c", 12);
  assert.equal(change(state, moveBlock(state, true).changes), "- c\n- a\n  - b");
  assert.equal(moveBlock(documentState("only"), true), null);
});
test("nesting respects marker width and renumbers", () => {
  const state = documentState("1. a\n2. b\n3. c", 6);
  const nested = change(state, indentItems(state, true));
  assert.match(nested, /^1\. a\n {3}\d\. b\n3\. c$/);
  const next = documentState(nested);
  assert.equal(change(next, renumber(next, 0, nested.length)), "1. a\n   1. b\n2. c");
  assert.equal(indentItems(documentState("- a"), true), null);
});
test("deleting beside a hidden block never exposes or breaks it", () => {
  const text = "a\n\n---\n\nb", state = documentState(text, 2);
  assert.ok(state.field(visual).barriers.length);
  assert.equal(boundaryDelete(documentState("| a |\n| - |\n\nb", 12), true), false);
  assert.equal(change(documentState(text), boundaryDelete(documentState(text, 7), true)), "a\n\n\nb");
});

test("typing a space after [] starts a checklist item", () => {
  assert.equal(checklistPrefix("[]"), "- [ ] ");
  assert.equal(checklistPrefix("  []"), "  - [ ] ");
  // Only the bare box at the start of the line: not a checked box, not mid-sentence.
  assert.equal(checklistPrefix("[x]"), null);
  assert.equal(checklistPrefix("word []"), null);
  assert.equal(checklistPrefix("[] more"), null);
});
