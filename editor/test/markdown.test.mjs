import test from "node:test";
import assert from "node:assert/strict";
import { Compartment } from "@codemirror/state";
import { undo, redo } from "@codemirror/commands";
import { visual, boundaryDelete, markdownText, protectedAt } from "../src/markdown.mjs";
import { ensureSyntaxTree } from "@codemirror/language";
import { documentState } from "./support.mjs";

test("BOM, unknown metadata, mixed endings, selection and undo across source", () => {
  const doc = "\uFEFF---\r\ncustom: **unchanged**\r\n---\n\n**café**\r文\r\n";
  const mode = new Compartment();
  let state = documentState(doc, 4, 2, mode);
  const dispatch = tr => {state = tr.state;};
  // The parser stops at a time limit on a busy machine: let it finish before looking at what it found.
  ensureSyntaxTree(state, state.doc.length, 5000);
  state = state.update({}).state;
  assert.equal(markdownText(state),doc);
  assert.equal(state.field(visual).spans.length,1);
  const selection = state.selection;
  dispatch(state.update({effects:mode.reconfigure([])}));
  assert.deepEqual(state.selection,selection);
  const pos = state.doc.toString().indexOf("café");
  dispatch(state.update({changes:{from:pos,to:pos+4,insert:"茶"}}));
  dispatch(state.update({effects:mode.reconfigure(visual)}));
  const edited = doc.replace("café","茶");
  assert.equal(markdownText(state),edited);
  assert.ok(undo({state,dispatch}));
  assert.equal(markdownText(state),doc);
  assert.ok(redo({state,dispatch}));
  assert.equal(markdownText(state),edited);
});
test("syntax protection and stable decoration through caret navigation", () => {
  const doc = "\\*literal\\*\n\n```\n# hi\n**abc**\n```\n\n*word*";
  let state = documentState(doc);
  ensureSyntaxTree(state, state.doc.length, 5000); state = state.update({}).state;
  const rendered = state.field(visual);
  assert.equal(rendered.spans.length,1);
  assert.equal(rendered.blocks.size,0);
  assert.ok(protectedAt(state,doc.indexOf("abc")));
  for(let i=0;i<=doc.length;i++) {
    state=state.update({selection:{anchor:i}}).state;
    assert.equal(state.field(visual),rendered);
    assert.equal(markdownText(state),doc);
  }
});
test("single grapheme removes paired markers and no neighbors", () => {
  for(const word of ["🌿","e\u0301","👨‍👧","文"]) {
    const doc = "a **"+word+"** b";
    const state = documentState(doc,doc.length-2);
    assert.equal(state.update({changes:boundaryDelete(state,true)}).state.doc.toString(),"a  b");
  }
});
test("partial selection across one edge leaves no orphan marker", () => {
  const state = documentState("x **word** y",0,6);
  assert.equal(state.update({changes:boundaryDelete(state,true)}).state.doc.toString(),"rd y");
});

test("a selection bridging two styles clears both unmatched delimiters", () => {
  const state = documentState("**left** and *right*", 4, 16);
  const changes = boundaryDelete(state, true);
  assert.equal(state.update({changes}).state.doc.toString(), "leght");
  for (const userEvent of ["input.paste", "input.type", "delete.cut"]) {
    const insert = userEvent === "delete.cut" ? "" : "文";
    const tr = state.update(state.replaceSelection(insert), {userEvent});
    assert.equal(tr.state.doc.toString(), "le" + insert + "ght");
    assert.equal(tr.state.selection.main.head, 2 + insert.length);
  }
});
test("replacing only styled content preserves its style", () => {
  const state = documentState("**word**", 2, 6);
  const tr = state.update(state.replaceSelection("文"), {userEvent:"input.type"});
  assert.equal(tr.state.doc.toString(),"**文**");
});

test("shared vault fixtures survive source switches, edit, undo and redo byte for byte", async () => {
  const { readFile, readdir } = await import("node:fs/promises");
  const folder = new URL("../../fixtures/vaults/edge-cases/", import.meta.url);
  const files = (await readdir(folder)).filter(name => name.endsWith(".md"));
  assert.ok(files.includes("bom-crlf.md") && files.includes("mixed-endings.md"));
  for (const file of files) {
    const bytes = await readFile(new URL(file, folder));
    const mode = new Compartment();
    let state = documentState(bytes.toString("utf8"), 0, 0, mode);
    const dispatch = tr => { state = tr.state; };
    const check = expected => assert.ok(Buffer.from(markdownText(state)).equals(expected), file);
    dispatch(state.update({ effects: mode.reconfigure([]) }));
    check(bytes);
    const insert = "文 📝 e\u0301  ";
    dispatch(state.update({ changes: { from: state.doc.length, insert } }));
    dispatch(state.update({ effects: mode.reconfigure(visual) }));
    const edited = Buffer.concat([bytes, Buffer.from(insert)]);
    check(edited);
    assert.ok(undo({ state, dispatch }));
    check(bytes);
    assert.ok(redo({ state, dispatch }));
    check(edited);
  }
});

test("word deletion moves stranded whitespace outside emphasis without losing it", () => {
  for (const [from, to, expected] of [[2,5," **words**"],[6,11,"**two** "]]) {
    const state = documentState("**two words**", to);
    const tr = state.update({changes:{from,to}, userEvent:"delete.backward"});
    assert.equal(tr.state.doc.toString(), expected);
    assert.equal(tr.state.field(visual).spans.length, 1);
  }
});

test("only supported syntax is interpreted", () => {
  const read = text => { const state = documentState(text); ensureSyntaxTree(state, state.doc.length, 5000); return state.update({}).state.field(visual); };
  for (const literal of ["H~2~O", "x^2^", ":smile:", "==mark==", "[^1]: note", "$x$"]) assert.equal(read(literal).spans.length, 0, literal);
  const all = read("# a\n\n~~b~~ [c](https://d.e)\n\n| x |\n| - |\n\n---\n\n```js\n1\n```\n\n![p](assets/p.png)\n\n- [x] t\n");
  assert.deepEqual([all.headings.length, all.spans.length, all.links.length, all.tables.length, all.codes[0].language, all.images.length], [1, 2, 1, 1, "js", 1]);
  assert.equal([...all.blocks.values()].at(-1).task, true);
  // Reference links and HTML stay visible as written.
  assert.equal(read("[a][b]\n\n[b]: https://example.com").links.filter(link => !link.auto).length, 0);
  assert.equal(read("<b>x</b>").spans.length, 0);
});
test("unfinished or nested blocks keep their source", () => {
  for (const text of ["```js\nabc", "- a\n\n  ```\n  b\n  ```", "> | a |\n> | - |"]) {
    const value = documentState(text).field(visual);
    assert.equal(value.codes.length + value.tables.length, 0, text);
  }
});
