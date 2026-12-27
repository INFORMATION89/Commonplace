import test from "node:test";
import assert from "node:assert/strict";
import { undo } from "@codemirror/commands";
import { mention, mentionId, mentionWords, wikiLinks } from "../src/links.mjs";
import { Mentions } from "../src/mentions.mjs";
import { Places } from "../src/places.mjs";
import { boundaryDelete, rerender } from "../src/markdown.mjs";
import { dateFields } from "../src/tasks.mjs";
import { plainText } from "../src/inline.mjs";
import { environment } from "../src/widgets.mjs";
import { StateEffect, Transaction } from "@codemirror/state";
import { documentState } from "./support.mjs";

const id = "0192f8a0-1111-7222-8333-444455556666";

// The page's side of a mention, with the app as a list of the messages sent to it.
function page(doc = "") {
  const sent = [], places = new Places();
  const view = {
    state: documentState(doc, doc.length), focus() {}, contentDOM: {},
    dispatch(...specs) {
      const tr = specs[0] instanceof Transaction ? specs[0] : view.state.update(...specs);
      view.state = tr.state;
      if (tr.docChanged) places.changed(tr.changes);
      if (tr.docChanged || tr.selection) mentions.update({ state: tr.state, docChanged: tr.docChanged, changes: tr.changes, transactions: [tr] });
    },
  };
  const writing = {
    view, places, rect: () => null,
    app: { mentions: true, session: "s1", current(session) { return session === this.session; } },
    host: { mention: message => sent.push(message), mentionList() {} },
    hold(kind, from, to, at) { places.hold(kind, at, from, to, view.state.doc); },
  };
  const mentions = new Mentions(writing);
  const type = text => {
    for (const character of text) {
      const { from, to } = view.state.selection.main;
      view.dispatch({ changes: { from, to, insert: character }, selection: { anchor: from + character.length }, userEvent: "input.type" });
    }
  };
  const last = kind => sent.filter(message => message.type === kind).at(-1);
  const answer = (notes = [{ id, title: "Trip", where: "" }]) => mentions.found({ session: "s1", request: last("find").request, notes });
  const key = name => mentions.key({ key: name, preventDefault() {}, stopPropagation() {} });
  const added = (title = "Trip to Lisbon") => mentions.add({ session: "s1", request: last("mention").request, id, title });
  return { view, writing, mentions, sent, type, last, answer, key, added, text: () => view.state.doc.toString() };
}

test("titles with brackets, backslashes, line breaks, marks and emoji round-trip", () => {
  for (const title of ["a [b] c", "a ] b [", "back\\slash\\", "two\nlines", "📅 2026-01-01 🎉", "a `code` *b* _c_ <d> $e$ ~f~", "x](evil)"]) {
    const source = mention(title, id), words = source.slice(1, source.lastIndexOf("]("));
    assert.equal(mentionWords(words), title.replace("\n", " "), source);
    // One link whatever the title holds, deleted whole.
    const state = documentState(source, source.length)
      .update({ effects: StateEffect.appendConfig.of(environment.of({ mentions: () => true, mention: () => "now" })) }).state;
    const drawn = state.update({ effects: rerender.of(null) }).state;
    assert.deepEqual(boundaryDelete(drawn, true), { from: 0, to: source.length }, source);
  }
});

test("only a UUID is a note's id", () => {
  assert.equal(mentionId("commonplace:note/" + id.toUpperCase()), id);
  for (const url of ["commonplace:note/../secrets", "commonplace:note/" + id + "/x", "commonplace:note/", "https://commonplace:note/" + id]) {
    assert.equal(mentionId(url), null, url);
  }
});

test("@ at the start of a word searches; an email address or code does not", () => {
  for (const [before, typed, searches] of [["", "@tr", true], ["see ", "＠tr", true], ["(", "@tr", true], ["", "[[tr", true],
    ["me", "@example", false], ["a.", "@b", false], ["`x ", "@tr", false], ["", "![[tr", false]]) {
    const p = page(before === "`x " ? "`x `" : before);
    if (before === "`x ") p.view.dispatch({ selection: { anchor: 3 } });
    p.type(typed);
    assert.equal(p.last("find")?.query === "tr", searches, before + typed);
  }
});

test("Escape keeps what was typed and the search stays closed", () => {
  const p = page();
  p.type("@tr");
  p.answer();
  assert.equal(p.key("Escape"), true);
  const asked = p.sent.length;
  p.type("i");
  assert.equal(p.text(), "@tri");
  assert.equal(p.sent.length, asked);
});

test("nothing is inserted until the app has given the note its id, and one undo removes the mention", () => {
  const p = page("Go: ");
  p.type("@tr");
  p.answer();
  assert.equal(p.key("Enter"), true);
  assert.equal(p.text(), "Go: @tr");
  assert.equal(p.added(), true);
  assert.equal(p.text(), `Go: [Trip to Lisbon](commonplace:note/${id})`);
  undo(p.view);
  assert.equal(p.text(), "Go: @tr");
});

test("a changed or closed note takes no mention", () => {
  for (const change of [p => p.view.dispatch({ changes: { from: 1, insert: "x" } }), p => { p.writing.app.session = "s2"; }, p => p.mentions.opened()]) {
    const p = page();
    p.type("@tr");
    p.answer();
    p.key("Enter");
    change(p);
    const before = p.text();
    assert.equal(p.added(), false);
    assert.equal(p.text(), before);
  }
});

test("an app that does not say it knows mentions is asked nothing", () => {
  const p = page();
  p.writing.app.mentions = false;
  p.type("@tr [[x");
  assert.equal(p.sent.length, 0);
});

test("a mention in a task keeps its date", () => {
  const line = `- [ ] call ${mention("Plan 📅 2020-01-01", id)} 📅 2026-05-04`;
  assert.equal(dateFields(line).due.date.getFullYear(), 2026);
});

test("old [[Name]] links are found, embeds are not", () => {
  assert.deepEqual([...wikiLinks("[[A]] ![[B]] [[C#h|d]]")].map(found => found.name), ["A", "C"]);
});

test("a click or focus elsewhere closes the list, so its keys are free", () => {
  for (const target of [null, { id: "title" }, { id: "cell" }]) {
    const p = page();
    p.type("@Tr");
    p.answer();
    p.mentions.leave(p.view.contentDOM);
    assert.equal(p.mentions.open, true);
    p.mentions.leave(target);
    assert.equal(p.key("Enter"), false);
    assert.equal(p.text(), "@Tr");
    assert.equal(p.sent.some(message => message.type === "mention"), false);
  }
});

test("Choose Another Note… types into its own field, never the note", () => {
  const source = `see ${mention("Gone", id)}`, p = page(source), field = { target: {}, focus() {}, removed: false, remove() { this.removed = true; } };
  let typed;
  p.writing.host.mentionField = (rect, input) => { typed = input; return field; };
  assert.equal(p.mentions.swap(6), true);
  p.answer();
  p.mentions.leave(field.target);
  for (const name of ["Dead", "a", "Backspace", "Process"]) assert.equal(p.key(name), false);
  assert.equal(p.mentions.open, true);
  typed("é");
  assert.equal(p.last("find").query, "é");
  assert.equal(p.text(), source);
  p.mentions.leave(null);
  assert.equal(field.removed, true);
  assert.equal(p.mentions.open, false);
});
