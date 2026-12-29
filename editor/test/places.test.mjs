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
    open() { const draft = linkDraft(state); writing.hold("link", draft.from, draft.to, draft.from, draft); return draft; } };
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
test("a link made beside another leaves that one alone", () => {
  const old = "[a](https://example.com/x)", added = "[words](https://example.org/x)";
  for (const [doc, anchor, head, expected] of [
    [old + "words here", old.length, old.length + 5, old + added + " here"],
    [old + "words here", old.length + 5, old.length, old + added + " here"],
    ["words" + old, 0, 5, added + old],
  ]) {
    const { writing, open, text } = page(doc, anchor, head), draft = open();
    assert.equal(draft.existing, false);
    assert.equal(save(writing, draft), true);
    assert.equal(text(), expected);
  }
});
test("the second of two touching links is the one edited and removed", () => {
  const first = "[a](https://a.example)", doc = first + "[b](https://b.example)";
  const edited = page(doc, first.length + 2);
  assert.equal(save(edited.writing, edited.open(), "c"), true);
  assert.equal(edited.text(), first + "[c](https://example.org/x)");
  const removed = page(doc, first.length + 2), draft = removed.open();
  assert.equal(removed.writing.linkAction({ action: "remove", position: draft.from }), true);
  assert.equal(removed.text(), first + "b");
});
test("removing a link whose words changed says so", () => {
  const { writing, notices, update, open, text } = page("[tides](https://a.example)", 2), draft = open();
  update({ changes: { from: 3, insert: "y" } });
  const before = text();
  assert.equal(writing.linkAction({ action: "remove", position: draft.from }), false);
  assert.equal(text(), before);
  assert.equal(notices.length, 1);
});
test("files are neither kept for nor put into a note that changed, and it is said once", async () => {
  for (const during of ["read", "keep"]) {
    const { writing, notices, text } = page(short, 0), kept = [];
    const change = when => { if (when === during) writing.note = {}; };
    writing.app = { keep: async file => { kept.push(file.name); change("keep"); return "attachments/" + file.name; } };
    writing.insertAsset = () => assert.fail("inserted into the other note");
    const file = name => ({ name, size: 1, type: "text/plain", arrayBuffer: async () => { change("read"); return new ArrayBuffer(1); } });
    await writing.addFiles([file("a.txt"), file("b.txt")]);
    assert.equal(kept.length, during === "read" ? 0 : 1);
    assert.equal(notices.length, 1);
    assert.equal(text(), short);
  }
});

test("sides that move again mid-ease keep the place from before the first ease", context => {
  context.mock.timers.enable({ apis: ["setTimeout"] });
  const style = { setProperty() {}, removeProperty() {} }, classList = { add() {}, remove() {} };
  const page = { window: { scrollY: 40, innerWidth: 800 }, document: { documentElement: { style, classList }, querySelector: () => ({}) },
    getComputedStyle: () => ({}) };
  Object.assign(globalThis, page);
  context.after(() => { for (const name of Object.keys(page)) delete globalThis[name]; });
  const restored = [], places = ["first", "drifted"];
  const writing = Object.assign(Object.create(Writing.prototype), { view: { state: { doc: {} }, requestMeasure() {} },
    sided: true, cells: {}, follow() {}, anchor: () => places.shift(), restore: place => restored.push(place), publish() {} });
  writing.cover({ left: 200 });
  writing.cover({ left: 260 });
  context.mock.timers.runAll();
  assert.deepEqual(restored, ["first"]);
});
