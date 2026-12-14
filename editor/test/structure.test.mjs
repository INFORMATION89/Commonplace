import test from "node:test";
import assert from "node:assert/strict";
import { structureEdit, prefix, separators } from "../src/structure.mjs";

function edit(text, key = "Enter") {
  const line = { text, from: 8, to: 8 + text.length };
  return structureEdit(line, line.to, key);
}

test("continue nested, ordered and Unicode items at UTF-16 offsets", () => {
  assert.deepEqual(edit("  - 日本🌿"), { from: 16, insert: "\n  - " });
  assert.equal(edit("9) déjà").insert, "\n10) ");
  assert.equal(edit("* e\u0301").insert, "\n* ");
});
test("empty structure removal never includes the preceding newline", () => {
  for (const marker of ["# ", "###### ", "> ", "- ", "  + ", "1. "]) {
    assert.deepEqual(edit(marker, "Backspace"), { from: 8, to: 8 + marker.length, insert: "" });
  }
  assert.deepEqual(edit("- "), edit("- ", "Backspace"));
});
test("literal syntax and non-empty structures survive structural deletion", () => {
  for (const text of ["#", "####### ", "    - ", "\\* ", "-abc", "3.14", "a > "]) {
    assert.equal(prefix(text), null);
  }
  assert.equal(edit("- 🌿", "Backspace"), null);
  assert.equal(edit("> abc"), null);
});
test("mixed original separators are distinguishable", () => {
  assert.deepEqual(separators("---\r\nkey: café\r\n---\n文\r"), ["\r\n", "\r\n", "\n", "\r"]);
});
