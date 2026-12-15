import test from "node:test";
import assert from "node:assert/strict";
import { safeUrl, linkAt, linkChange, linkDraft, unlink } from "../src/links.mjs";
import { visual } from "../src/markdown.mjs";
import { documentState, change } from "./support.mjs";

test("only web and mail addresses open", () => {
  assert.equal(safeUrl("example.com/a"), "https://example.com/a");
  assert.equal(safeUrl("me@example.com"), "mailto:me@example.com");
  for (const bad of ["javascript:alert(1)", "file:///etc/passwd", "data:text/html,x", "JaVaScRiPt:x", "", "two words", "https://a\nb", "word"]) assert.equal(safeUrl(bad), null, bad);
});
test("editing keeps the title and label formatting", () => {
  const text = '[**a** b](https://x.example "Title")', state = documentState(text, 3);
  const draft = linkDraft(state);
  assert.equal(change(state, linkChange(state, draft, draft.text, "https://y.example/(1)").changes), '[**a** b](<https://y.example/(1)> "Title")');
});
test("a removed automatic link stays plain text", () => {
  for (const text of ["see https://example.com ok", "www.example.com", "me@example.com"]) {
    const state = documentState(text), link = linkAt(state, text.indexOf(".") - 1);
    assert.equal(documentState(change(state, unlink(state, link))).field(visual).links.length, 0, text);
  }
});
