import test from "node:test";
import assert from "node:assert/strict";
import { history, undo } from "@codemirror/commands";
import { taskAt, findTask, doneChange, markerChange } from "../src/tasks.mjs";
import { documentState, change } from "./support.mjs";
import { Library } from "../src/library.mjs";

const note = "---\n- [ ] not a task\n---\n# T\n\n- [ ] Send details (due 17:00) ⏰ 2026-12-24 09:00 📅 2026-12-25 🔁 every week\n- [ ] Call\n\n```\n- [ ] Code\n```\n- [ ] Twice\n- [ ] Twice\n- [x] Old 📅 2026-01-01 ✅ 2026-01-02  ";
const lines = note.split("\n");
const at = part => lines.findIndex(line => line.includes(part));
const named = (part, more) => ({ line: at(part), text: lines[at(part)], ...more });
const after = (request, make = markerChange) => { const state = documentState(note); const spec = make(state, request); return spec && change(state, spec).split("\n")[request.line]; };

test("only a real checkbox line that reads exactly as named, and only once, is found", () => {
  const state = documentState(note);
  assert.ok(findTask(state, at("Call"), "- [ ] Call"));
  assert.equal(findTask(state, at("Call"), "- [ ] Call "), null);
  assert.equal(findTask(state, at("Call") + 1, "- [ ] Call"), null);
  for (const part of ["not a task", "Code", "Twice"]) assert.equal(findTask(state, at(part), lines[at(part)]), null, part);
  assert.deepEqual(taskAt(state, note.indexOf("Call")), { line: at("Call"), text: "- [ ] Call" });
  assert.equal(taskAt(state, note.indexOf("# T")), null);
});
test("checking changes one character, and a repeating task is refused", () => {
  assert.equal(after(named("Call", { done: true }), doneChange), "- [x] Call");
  assert.equal(after(named("Call", { done: false }), doneChange), null);
  assert.equal(after(named("Send", { done: true }), doneChange), null);
});
test("markers are replaced and everything else kept", () => {
  assert.equal(after(named("Send", { markers: "📅 2027-01-01" })), "- [ ] Send details 📅 2027-01-01");
  assert.equal(after(named("Send", { markers: "" })), "- [ ] Send details");
  assert.equal(after(named("Call", { markers: "(due 08:00) 📅 2027-01-01" })), "- [ ] Call (due 08:00) 📅 2027-01-01");
  assert.equal(after(named("Old", { markers: "📅 2027-01-01" })), "- [x] Old 📅 2027-01-01 ✅ 2026-01-02  ");
});
test("anything that is not the written spelling, or cannot be told apart, is refused", () => {
  for (const markers of ["hello", "📅 2027-01-01\n- [ ] x", "(due 08:00)", "🔁 every day 📅 2027-01-01"]) assert.equal(after(named("Call", { markers })), null, markers);
  const odd = "- [ ] a 📅 soon\n- [ ] b ^id";
  for (const [line, text] of odd.split("\n").entries()) assert.equal(markerChange(documentState(odd), { line, text, markers: "📅 2027-01-01" }), null, text);
});
test("a change is one Undo step and leaves the caret where it was", () => {
  const text = "- [ ] Call\nafter";
  let state = documentState(text, text.length);
  state = state.update({ changes: markerChange(state, { line: 0, text: "- [ ] Call", markers: "📅 2027-01-01" }) }).state;
  assert.equal(state.selection.main.head, state.doc.length);
  undo({ state, dispatch: tr => { state = tr.state; } });
  assert.equal(state.doc.toString(), text);
});

test("the page answers each message, edits nothing on a mismatch, and reports the caret's line once", () => {
  let state = documentState("- [ ] Call\nafter"), shown = null, edits = 0;
  const sent = [], view = { get state() { return state; }, dispatch: spec => { edits++; state = state.update(spec).state; } };
  const page = Object.assign(Object.create(Library.prototype), { session: "s", writing: { view, revealLine: from => { shown = from; } }, post: message => sent.push(message) });
  const named = { session: "s", line: 0, text: "- [ ] Call" };
  page.reportTask();
  page.reportTask();
  assert.deepEqual(sent, [{ type: "task", session: "s", line: 0, text: "- [ ] Call" }]);
  assert.equal(page.revealTask(named), "shown");
  assert.equal(shown, 0);
  assert.equal(page.setTaskDone({ ...named, session: "old", done: true }), null);
  assert.equal(page.setTaskDone({ ...named, done: true }), "done");
  assert.equal(page.setTaskMarkers({ ...named, markers: "📅 2027-01-01" }), "changed");
  assert.equal(page.revealTask(named), "ambiguous");
  assert.equal(edits, 1);
});
