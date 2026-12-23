import test from "node:test";
import assert from "node:assert/strict";
import { tagAt, tagChange, tagPositions, taskLineEnd, undatedTags } from "../src/tasks.mjs";
import { documentState } from "./support.mjs";

const apply = (text, found) => found && [...found.changes].reverse()
  .reduce((next, { from, to, insert = "" }) => next.slice(0, from) + insert + next.slice(to), text);

test("adding and taking off #task changes nothing else on the line", () => {
  for (const [line, added] of [
    ["- [ ] buy milk", "- [ ] buy milk #task"],
    ["- [x] buy milk ✅ 2026-12-01", "- [x] buy milk #task ✅ 2026-12-01"],
    ["  > 1) [ ]  odd   spacing  ", "  > 1) [ ]  odd   spacing #task  "],
    ["\t- [ ] nested\t", "\t- [ ] nested #task\t"],
    ["- [ ] ", "- [ ]  #task"],
    ["- [ ] see `#task`", "- [ ] see `#task` #task"],
    ["- [ ] see [#task](a.md) <!-- #task -->", "- [ ] see [#task](a.md) <!-- #task --> #task"],
  ]) {
    const found = tagChange(line);
    assert.equal(found?.remove, false, line);
    assert.equal(apply(line, found), added, line);
    assert.equal(apply(added, tagChange(added)), line, added);
  }
});

test("taking the tag off keeps dates, and a tag anywhere in the text goes", () => {
  for (const [line, removed] of [
    ["- [ ] #task first", "- [ ] first"],
    ["- [ ] a #task, then b", "- [ ] a, then b"],
    ["- [ ] a #task 📅 2026-12-25", "- [ ] a 📅 2026-12-25"],
    ["- [ ] a #task 🔁 every day", "- [ ] a 🔁 every day"],
    ["- [x] a #task ✅ 2026-12-01", "- [x] a ✅ 2026-12-01"],
    ["- [ ] a #task b #task", "- [ ] a b"],
    ["- [ ] a<b>#task</b>", "- [ ] a<b></b>"],
  ]) assert.equal(apply(line, tagChange(line)), removed, line);
});

test("lines that are left alone", () => {
  for (const line of [
    "- [ ] dated 📅 2026-12-25", "- [ ] reminded ⏰ 2026-12-25 09:00", "- [ ] again 🔁 every day",
    "- [ ] id ^abc", "- [ ] two 📅 2026-12-25 📅 2026-12-26", "- [ ] middle 📅 2026-12-25 text", "- bullet", "plain", "[ ] not a list",
  ]) assert.equal(tagChange(line), null, line);
});

test("in front of a block id the tag comes off and the id stays as written; nothing is added there", () => {
  assert.equal(apply("- [ ] #task ^id", tagChange("- [ ] #task ^id")), "- [ ]  ^id");
  assert.equal(apply("- [ ] a #task  ^id ", tagChange("- [ ] a #task  ^id ")), "- [ ] a  ^id ");
  assert.equal(tagChange("- [ ] a ^id"), null);
});

test("only a whole tag counts, as in the Mac's Tasks.swift", () => {
  for (const text of ["#tasks", "#task/x", "a#task", "`#task`", "``a ` #task``", "[[#task]]", "[x #task](y)", "%% #task %%", "$#task$", "<a title=\" #task\">"])
    assert.deepEqual(tagPositions(text), [], text);
  for (const [text, at] of [["#task", [0]], ["a #task.", [2]], ["a #task's", []], ["a #task'.", [2]], ["` #task", [2]], ["<b>#task</b>", [3]], ["x<br> #task", [6]]])
    assert.deepEqual(tagPositions(text), at, text);
  const long = "é".repeat(600);
  assert.deepEqual(tagPositions(long + " #task"), [601]);
  assert.deepEqual(tagPositions("a #task " + long), []);
});

test("front matter and code are not tasks; twin lines are told apart by position", () => {
  const state = documentState("---\n- [ ] meta\n---\n\n```\n- [ ] code\n```\n\n- [ ] twin\n- [ ] twin");
  assert.equal(tagAt(state, state.doc.line(2).from), null);
  assert.equal(tagAt(state, state.doc.line(6).from), null);
  const last = state.doc.line(10), next = state.update({ changes: tagAt(state, last.from).changes }).state;
  assert.equal(next.doc.line(9).text, "- [ ] twin");
  assert.equal(next.doc.line(10).text, "- [ ] twin #task");
});

test("the symbol stands only on an undated line, and Return knows where the title ends", () => {
  assert.deepEqual(undatedTags("- [ ] a #task"), [{ from: 8, to: 13 }]);
  assert.deepEqual(undatedTags("- [ ] a #task 📅 2026-12-25"), []);
  assert.deepEqual(undatedTags("- #task"), []);
  assert.deepEqual(taskLineEnd("- [ ] a #task"), { from: 7, title: "a" });
  assert.equal(taskLineEnd("- [ ]  #task").title, "");
  assert.equal(taskLineEnd("- [ ] #task first"), null);
  assert.equal(taskLineEnd("- [ ] a `#task`"), null);
});
