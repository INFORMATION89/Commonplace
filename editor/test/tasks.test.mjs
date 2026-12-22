import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { markdownText } from "../src/markdown.mjs";
import { history, undo } from "@codemirror/commands";
import { taskAt, findTask, lineChange } from "../src/tasks.mjs";
import { documentState, change } from "./support.mjs";
import { Library } from "../src/library.mjs";

const note = "---\n- [ ] not a task\n---\n# T\n\n- [ ] Send details (due 17:00) ⏰ 2026-12-24 09:00 📅 2026-12-25 🔁 every week\n- [ ] Call\n\n```\n- [ ] Code\n```\n- [ ] Twice\n- [ ] Twice\n- [x] Old 📅 2026-01-01 ✅ 2026-01-02  ";
const lines = note.split("\n");
const at = part => lines.findIndex(line => line.includes(part));
const named = (part, more) => ({ line: at(part), text: lines[at(part)], ...more });
const after = (part, edit) => {
  const state = documentState(note), text = lines[at(part)], spec = lineChange(state, { line: at(part), text, replacement: edit(text) });
  return spec && change(state, spec).split("\n")[at(part)];
};
const retail = markers => text => text.replace(/ (\(due|⏰|📅).*$/, "") + (markers ? " " + markers : "");

test("only a real checkbox line that reads exactly as named, and only once, is found", () => {
  const state = documentState(note);
  assert.ok(findTask(state, at("Call"), "- [ ] Call"));
  assert.equal(findTask(state, at("Call"), "- [ ] Call "), null);
  assert.equal(findTask(state, at("Call") + 1, "- [ ] Call"), null);
  for (const part of ["not a task", "Code", "Twice"]) assert.equal(findTask(state, at(part), lines[at(part)]), null, part);
  assert.deepEqual(taskAt(state, note.indexOf("Call")), { line: at("Call"), text: "- [ ] Call" });
  assert.equal(taskAt(state, note.indexOf("# T")), null);
});
test("a quoted or indented box is a task like any other", () => {
  const state = documentState("> - [ ] quoted\n- a\n    - [ ] child");
  assert.ok(findTask(state, 0, "> - [ ] quoted"));
  assert.ok(findTask(state, 2, "    - [ ] child"));
});
test("checking changes one character, and a repeating line only goes between open and x", () => {
  assert.equal(after("Call", text => text.replace("[ ]", "[x]")), "- [x] Call");
  assert.equal(after("Call", text => text), null);
  assert.equal(after("Send", text => text.replace("[ ]", "[x]")), lines[at("Send")].replace("[ ]", "[x]"));
  assert.equal(after("Send", text => text.replace("[ ]", "[X]")), null);
  for (const [text, next] of [["- [x] a 🔁 every day", "- [ ] a 🔁 every day"], ["- [X] a 🔁 every day", "- [ ] a 🔁 every day"]])
    assert.equal(!!lineChange(documentState(text), { line: 0, text, replacement: next }), text.includes("[x]"), text);
});
test("markers are replaced and everything else kept", () => {
  assert.equal(after("Send", retail("📅 2027-01-01")), "- [ ] Send details 📅 2027-01-01");
  assert.equal(after("Send", retail("")), "- [ ] Send details");
  assert.equal(after("Call", retail("(due 08:00) 📅 2027-01-01")), "- [ ] Call (due 08:00) 📅 2027-01-01");
  assert.equal(after("Old", text => text.replace("2026-01-01", "2027-01-01")), "- [x] Old 📅 2027-01-01 ✅ 2026-01-02  ");
});
test("any other difference, or a line that cannot be told apart, is refused", () => {
  for (const next of ["- [ ] Ring", "- [ ] Call hello", "- [ ] Call 📅 2027-01-01\n- [ ] x", "- [ ] Call (due 08:00)", "- [ ] Call 🔁 every day 📅 2027-01-01", "- [x] Call 📅 2027-01-01", "- [ ] Call "])
    assert.equal(after("Call", () => next), null, next);
  assert.equal(after("Old", text => text.replace(" ✅ 2026-01-02", "")), null);
  for (const text of ["- [ ] a 📅 soon", "- [ ] b ^id"])
    assert.equal(lineChange(documentState(text), { line: 0, text, replacement: text + " 📅 2027-01-01" }), null, text);
});
test("two of any one marker, or a completed line, are left alone", () => {
  for (const marker of ["📅 2027-01-01", "⏰ 2027-01-01 09:00", "🔁 every week"]) {
    const text = `- [ ] a ${marker} ${marker}`;
    assert.equal(lineChange(documentState(text), { line: 0, text, replacement: "- [ ] a" }), null, marker);
  }
  const done = "- [x] a ✅ 2026-01-02";
  assert.equal(lineChange(documentState(done), { line: 0, text: done, replacement: done.replace("[x]", "[ ]") }), null);
});
test("a change is one Undo step and leaves the caret where it was", () => {
  const text = "- [ ] Call\nafter";
  let state = documentState(text, text.length);
  state = state.update({ changes: lineChange(state, { line: 0, text: "- [ ] Call", replacement: "- [ ] Call 📅 2027-01-01" }) }).state;
  assert.equal(state.selection.main.head, state.doc.length);
  undo({ state, dispatch: tr => { state = tr.state; } });
  assert.equal(state.doc.toString(), text);
});
test("undo puts a line back exactly, even one the app would not write, and only as that reverse", () => {
  const before = "- [ ] a  🔁 every week 📅 2026-12-25", after = "- [ ] a 📅 2027-01-01 🔁 every week";
  const request = { line: 0, text: after, replacement: before };
  assert.equal(lineChange(documentState(after), request), null);
  assert.equal(change(documentState(after), lineChange(documentState(after), { ...request, undo: true })), before);
  for (const other of ["- [ ] b 📅 2026-12-25 🔁 every week", "- [x] a 📅 2027-01-01 🔁 every week ✅ 2027-01-01"])
    assert.equal(lineChange(documentState(after), { ...request, replacement: other, undo: true }), null, other);
});
const ask = (text, replacement, undo) => {
  const state = documentState(text), spec = lineChange(state, { line: 0, text, replacement, undo });
  return spec && change(state, spec);
};
test("removing the last date may add #task, and Undo takes it off again", () => {
  for (const [before, after] of [
    ["- [ ] a 📅 2026-12-25", "- [ ] a #task"],
    ["- [ ] a ⏰ 2026-12-24 09:00", "- [ ] a #task"],
    ["- [ ] a (due 17:00) 📅 2026-12-25 🔁 every week", "- [ ] a #task"],
    ["- [ ] a 📅 2026-12-25  ", "- [ ] a #task  "],
    ["> - [ ] a 📅 2026-12-25", "> - [ ] a #task"],
    ["1. [ ] a 📅 2026-12-25", "1. [ ] a #task"],
    ["- [ ] 🎉 📅 2026-12-25", "- [ ] 🎉 #task"],
    ["- [ ] a  📅2026-12-25", "- [ ] a #task"],
  ]) {
    assert.equal(ask(before, after), after, before);
    assert.equal(ask(after, before, true), before, before);
  }
});
test("adding or removing #task any other way is refused", () => {
  const dated = "- [ ] a 📅 2026-12-25";
  for (const [text, next] of [
    ["- [ ] a ⏰ 2026-12-24 09:00 📅 2026-12-25", "- [ ] a #task 📅 2026-12-25"],
    ["- [ ] a", "- [ ] a #task"],
    [dated, "- [ ] b #task"],
    [dated, "- [ ] a #tasks"],
    [dated, "- [ ] a #Task"],
    [dated, "- [ ] a  #task"],
    ["- [ ] a #task 📅 2026-12-25", "- [ ] a #task #task"],
    ["- [ ] a #task", "- [ ] a"],
    [dated, "- [x] a #task"],
    ["- [ ] a 📅 2026-12-25 ^id", "- [ ] a #task ^id"],
  ]) assert.equal(ask(text, next), null, next);
});
test("completing a repeat is asked of the app once, and released by its answer", () => {
  const line = "- [ ] a 📅 2026-12-25 🔁 every day";
  let state = documentState(line);
  const sent = [], view = { get state() { return state; }, dispatch: spec => { state = state.update(spec).state; } };
  const page = Object.assign(Object.create(Library.prototype), { session: "s", revision: 0, writing: { view, host: {} }, post: message => sent.push(message) });
  page.completeTask(state.doc.line(1));
  page.completeTask(state.doc.line(1));
  assert.deepEqual(sent, [{ type: "complete", session: "s", revision: 0, line: 0, text: line, request: sent[0].request }]);
  assert.equal(state.doc.toString(), line);
  assert.equal(page.setTaskLine({ session: "s", revision: 0, line: 0, text: line, replacement: line, request: sent[0].request }), "changed");
  assert.equal(page.asking, null);
  assert.equal(state.doc.toString(), line);
});
test("the page answers each message, edits nothing on a mismatch, and reports the caret's line once", () => {
  let state = documentState("- [ ] Call\nafter"), shown = null, edits = 0;
  const sent = [], view = { get state() { return state; }, dispatch: spec => { edits++; state = state.update(spec).state; } };
  const page = Object.assign(Object.create(Library.prototype), { session: "s", writing: { view, revealLine: from => { shown = from; } }, post: message => sent.push(message), revision: 0 });
  const named = { session: "s", line: 0, text: "- [ ] Call" };
  page.reportTask();
  page.reportTask();
  assert.deepEqual(sent, [{ type: "task", session: "s", revision: 0, line: 0, text: "- [ ] Call" }]);
  assert.equal(page.revealTask(named), "shown");
  assert.equal(shown, 0);
  const check = { ...named, revision: 0, replacement: "- [x] Call" };
  assert.equal(page.setTaskLine({ ...check, session: "old" }), null);
  assert.equal(page.setTaskLine({ ...check, revision: 1 }), "changed");
  assert.deepEqual(page.setTaskLine(check), { revision: 0 });
  assert.equal(page.setTaskLine(check), "changed");
  assert.equal(page.revealTask(named), "ambiguous");
  assert.equal(edits, 1);
});
test("a repeat marker with a variation selector is a repeat to the editor too", () => {
  const line = "- [ ] a 📅 2026-12-25 🔁\ufe0f every day";
  const state = documentState(line);
  // Its box may only be ticked or cleared by the app's completion, never rewritten as an ordinary task.
  assert.equal(lineChange(state, { line: 0, text: line, replacement: line.replace("[ ]", "[X]") }), null);
  assert.equal(lineChange(state, { line: 0, text: line, replacement: line.replace("12-25", "12-26") }), null);
});
test("every line the app writes is accepted, and only that line changes, whatever the line endings", () => {
  const { cases } = JSON.parse(readFileSync(new URL("../../fixtures/tasks/lines.json", import.meta.url), "utf8"));
  let checked = 0;
  for (const { name, line, writes, completes } of cases) {
    for (const replacement of [...writes, ...completes].map(entry => entry.result).filter(Boolean)) {
      for (const [before, after] of [["- parent\n", "\nlast"], ["- parent\r\n", "\r\nlast\r\n"], ["- parent\r\n\n", ""]]) {
        let state = documentState(before + line + after);
        const at = before.split("\n").length - 1;
        const spec = lineChange(state, { line: at, text: line, replacement });
        assert.ok(spec, `${name}: ${replacement}`);
        state = state.update({ changes: spec }).state;
        assert.equal(markdownText(state), before + replacement + after, name);
        checked++;
      }
    }
  }
  assert.ok(checked > 60);
});
