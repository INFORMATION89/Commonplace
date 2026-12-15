import test from "node:test";
import assert from "node:assert/strict";
import { formatting, toggleInline } from "../src/format.mjs";
import { command, documentState } from "./support.mjs";

const [bold, italic, code, strike] = ["bold", "italic", "code", "strikethrough"].map(command);
const selected = (doc, anchor = 0, head = doc.length) => documentState(doc, anchor, head);
function apply(state,command) {
  const spec = toggleInline(state,command);
  return spec ? state.update(spec).state : state;
}
test("inline code replaces emphasis and rejects further emphasis, including reverse selection", () => {
  let state = selected("word",4,0);
  for(const action of [italic,code,italic,italic,bold]) state = apply(state,action);
  assert.equal(state.doc.toString(),"`word`");
  assert.equal(formatting(state).status(italic).enabled,false);
  assert.ok(state.selection.main.anchor > state.selection.main.head);
  assert.equal(apply(state,code).doc.toString(),"word");
});
test("nested toggles remove only their own delimiters", () => {
  for(const [first,second] of [[bold,italic],[italic,bold]]) {
    let state = selected("hello");
    for(let i=0;i<8;i++) {
      state = apply(apply(state,first),second);
      assert.equal(state.doc.toString(),"***hello***");
      state = apply(state,first);
      assert.equal(state.doc.toString(),second.marker+"hello"+second.marker);
      state = apply(state,second);
      assert.equal(state.doc.toString(),"hello");
    }
  }
});
test("mixed and overlapping selections extend the existing style once", () => {
  for(const anchor of [0,4]) {
    const state = selected("**one** two",anchor);
    assert.equal(formatting(state).status(bold).active,"mixed");
    const next = apply(state,bold);
    assert.equal(next.doc.toString(),"**one two**");
    assert.equal(formatting(next).status(bold).active,true);
    assert.equal(next.selection.main.from,Math.max(2,anchor));
  }
});
test("literal backticks and protected Markdown survive toggles", () => {
  for(const value of ["a`b","abc`","`abc"]) {
    const state = apply(selected(value),code);
    assert.equal(apply(state,code).doc.toString(),value);
  }
  for (const text of ["a `b` c","```\nhello\n```"]) {
    const state = selected(text);
    assert.equal(apply(state,italic),state);
  }
});

test("partial crossings and code inside emphasis stay unchanged", () => {
  for (const [doc, start, end, command] of [
    ["a *bc* d", 0, 4, bold],
    ["*one two*", 1, 4, code],
    ["a `bc` d", 0, 6, italic],
    ["plain\nmore", 0, 6, bold],
  ]) {
    const state = selected(doc, start, end);
    assert.equal(formatting(state).status(command).enabled, false);
    assert.equal(apply(state, command), state);
  }
  const state = selected("plain [link](url)", 0, 5);
  assert.equal(apply(state, bold).doc.toString(), "**plain** [link](url)");
});

test("styles nest inside links, and code never swallows an address", () => {
  const state = selected("see [tides](https://example.com) now", 5, 10);
  assert.equal(apply(state, bold).doc.toString(), "see [**tides**](https://example.com) now");
  const wide = selected("see [tides](https://example.com) now");
  assert.equal(apply(wide, strike).doc.toString(), "~~see [tides](https://example.com) now~~");
  assert.equal(formatting(wide).status(code).enabled, false);
});
