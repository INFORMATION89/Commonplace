import test from "node:test";
import assert from "node:assert/strict";
import { find, replacement, outline } from "../src/search.mjs";
import { statistics, visibleLines, literal } from "../src/text.mjs";
import { visual } from "../src/markdown.mjs";
import { documentState, change } from "./support.mjs";

const look = (text, query, options) => find(documentState(text), { text: query, ...options });
const shown = result => result.hits.map(hit => (hit.exact ? "=" : "~") + hit.excerpt.marks.map(([a, b]) => hit.excerpt.text.slice(a, b)).join("+"));
test("exact before approximate, across formatting, without hidden syntax", () => {
  assert.deepEqual(shown(look("a **li**ght lihgt lights", "light")), ["=light", "~lihgt", "=light"]);
  for (const hidden of ["**", "https", "](", "#"]) assert.equal(look("# a **b** [x](https://example.com)", hidden).hits.length, 0, hidden);
  const { groups } = look("# One\n\nlihgt\n\n# Two\n\nlight", "light");
  assert.deepEqual(groups.map(group => group.heading), ["Two", "One"]);
});
test("case, accents and whole words", () => {
  assert.deepEqual(shown(look("Café CAFE cafeteria", "cafe", { fuzzy: false })), ["=Café", "=CAFE", "=cafe"]);
  assert.deepEqual(shown(look("Café cafe", "café", { fuzzy: false, matchAccents: false })), ["=Café", "=cafe"]);
  assert.equal(look("Café cafe", "Café", { fuzzy: false, matchAccents: true, matchCase: true }).hits.length, 1);
  assert.equal(look("cafe cafeteria", "cafe", { fuzzy: false, wholeWord: true }).hits.length, 1);
});
test("exact replacement keeps surrounding formatting and escapes new text", () => {
  const text = "a **red boat** and red `red` [red](https://red.example)";
  const state = documentState(text), { hits } = find(state, { text: "red", fuzzy: false });
  assert.equal(change(state, replacement(state, hits, "*blue*")), "a **\\*blue\\* boat** and \\*blue\\* `*blue*` [\\*blue\\*](https://red.example)");
  const crossing = documentState("one **two** three"), found = find(crossing, { text: "one two", fuzzy: false }).hits;
  assert.equal(documentState(change(crossing, replacement(crossing, found, "x"))).field(visual).spans.length, 0);
});
test("words found apart are never replaceable", () => {
  const { hits } = look("tide and then the harbor", "harbor tide");
  assert.equal(hits.length, 1);
  assert.equal(hits[0].replaceable, false);
});
test("cells are searched and replaced inside their column", () => {
  const state = documentState("| a | b |\n| - | - |\n| tide | x |"), { hits } = find(state, { text: "tide" });
  assert.deepEqual(hits[0].cell, { table: 0, row: 1, column: 0 });
  assert.equal(change(state, replacement(state, hits, "a|b")), "| a | b |\n| - | - |\n| a\\|b | x |");
});
test("outline and statistics describe visible text", () => {
  const state = documentState("# A *b* #\n\nOne two. It's 3\n\n- [ ] naïve\n\n```\ncode here\n```\n\nSub\n---\n");
  assert.deepEqual(outline(state).map(({ text, level }) => [text, level]), [["A b", 1], ["Sub", 2]]);
  assert.equal(statistics(visibleLines(state)).words, 10);
});
test("literal text stays literal", () => {
  for (const text of ["# a", "- b", "1. c", "*d*", "`e`", "[f](g)", "> h", "---", "a_b_", "| i |\n| - |", "~~j~~", "a | b\n:- | -:", "\\k", "<b>", "&amp;", "===", "    l"]) {
    const value = documentState(literal(text)).field(visual);
    assert.equal(value.spans.length + value.blocks.size + value.links.length + value.tables.length + value.headings.length + value.barriers.length, 0, text);
    assert.equal(visibleLines(documentState(literal(text))).map(line => line.text).join("\n").trim(), text.trim(), text);
  }
});
