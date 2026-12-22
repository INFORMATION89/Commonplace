import assert from "node:assert/strict";
import test from "node:test";
import { Places } from "../src/places.mjs";
import { linkDraft } from "../src/links.mjs";
import { trusted } from "../src/markdown.mjs";
import { documentState } from "./support.mjs";

// The editor looks at the window as it loads; nothing here draws.
Object.assign(globalThis, { matchMedia: () => ({ matches: false, addEventListener() {} }) });
const { Writing } = await import("../src/editor.mjs");

const header = "---\nid: 01a29fc9-deed-75d7-9915-3f1ca350be1e\n---\n";

// The editor's own link and file commands, on a state with no page around it.
function page(doc, anchor, head = anchor) {
  let state = documentState(doc, anchor, head);
  const notices = [], view = { get state() { return state; }, focus() {}, dispatch: spec => update(spec) };
  const writing = Object.assign(Object.create(Writing.prototype), { view, places: new Places(), note: {},
    host: { notice: text => notices.push(text) }, dispatch: (_, spec) => update(spec), publish() {} });
  function update(spec) {
    const tr = state.update(spec);
    state = tr.state;
    writing.places.changed(tr.changes);
  }
  return { writing, notices, update, text: () => state.doc.toString(),
    open() { const draft = linkDraft(state); writing.hold("link", draft.from, draft.to); return draft; } };
}
const save = (writing, draft, text = draft.text || "word") => writing.applyLink({ ...draft, text, url: "https://example.org/x" });
const firstSave = update => update({ changes: { from: 0, insert: header }, annotations: trusted.of(true) });
const short = "# Limewash\n\nThree thin coats, then sand gently.\n";

test("a link lands where its form was opened after the note's header is added", () => {
  const at = short.indexOf("sand gently"), link = "[sand gently](https://example.org/x)";
  for (const [anchor, head, expected] of [
    [at, at, short.replace("sand gently", "[word](https://example.org/x)sand gently")],
    [at, at + 11, short.replace("sand gently", link)],
  ]) {
    const { writing, update, open, text } = page(short, anchor, head), draft = open();
    firstSave(update);
    assert.equal(save(writing, draft), true);
    assert.equal(text(), header + expected);
  }
  const old = "see [tides](https://example.com/t) now", existing = page(old, 6), draft = existing.open();
  firstSave(existing.update);
  assert.equal(save(existing.writing, draft, "moon"), true);
  assert.equal(existing.text(), header + "see [moon](https://example.org/x) now");
});
test("typing before and after the place moves it with its words", () => {
  const at = short.indexOf("sand gently"), { writing, update, open, text } = page(short, at, at + 11), draft = open();
  update({ changes: { from: at, insert: "please " } });
  update({ changes: { from: at + 7 + 11, insert: " twice" } });
  assert.equal(save(writing, draft), true);
  assert.equal(text(), short.replace("sand gently", "please [sand gently](https://example.org/x) twice"));
});
test("nothing is written when the place is gone or its words changed", () => {
  const at = short.indexOf("sand gently");
  for (const [anchor, head, changes] of [
    [at, at + 11, { from: at, to: at + 11 }],
    [at, at + 11, { from: at + 4, insert: "y" }],
    [at + 3, at + 3, { from: at, to: at + 11 }],
  ]) {
    const { writing, notices, update, open, text } = page(short, anchor, head), draft = open();
    update({ changes });
    const before = text();
    assert.equal(save(writing, draft), false);
    assert.equal(text(), before);
    assert.equal(notices.length, 1);
  }
});
test("nothing is written into another note", () => {
  const { writing, open, text } = page(short, 14, 19), draft = open();
  writing.places.leave();
  assert.equal(save(writing, draft), false);
  assert.equal(text(), short);
});
test("a link removed from the form or a menu is the one that was meant", () => {
  const doc = "[a](https://a.example) [b](https://b.example)", { writing, update, text } = page(doc, 1);
  writing.hold("contextLink", 23, doc.length, 24);
  firstSave(update);
  assert.equal(writing.linkAction({ action: "remove", position: 24 }), true);
  assert.equal(text(), header + "[a](https://a.example) b");
  assert.equal(writing.linkAction({ action: "remove", position: 24 }), false);
});
test("a file read while another note is opened is not put into it", async () => {
  const { writing, text } = page(short, 0);
  writing.app = { keep: async () => { writing.note = {}; return "attachments/a.txt"; } };
  writing.insertAsset = () => assert.fail("inserted into the other note");
  await writing.addFiles([{ name: "a.txt", size: 1, type: "text/plain", arrayBuffer: async () => new ArrayBuffer(1) }]);
  assert.equal(text(), short);
});
