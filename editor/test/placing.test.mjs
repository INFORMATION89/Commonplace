// Where several lines pasted or dropped into a task go.
import test from "node:test";
import assert from "node:assert/strict";
import { EditorState } from "@codemirror/state";
import { history } from "@codemirror/commands";
import { ensureSyntaxTree } from "@codemirror/language";
import { markdown, markdownLanguage } from "@codemirror/lang-markdown";
import { dialect } from "../src/inline.mjs";
import { visual, preserveEndings } from "../src/markdown.mjs";
import { environment } from "../src/widgets.mjs";

const state = doc => EditorState.create({ doc, extensions: [
  markdown({ base: markdownLanguage, extensions: dialect }), history(), preserveEndings(doc), environment.of({ tasks: () => true }), visual,
] });
const paste = (doc, at, insert) => state(doc).update({ changes: { from: at, insert }, userEvent: "input.paste" }).state.doc.toString();
const task = "- [ ] abc def 📅 2027-01-05";

for (const [name, before, kid] of [
  ["in a quote", "> ", ">   - [ ] kid"],
  ["under a tab", "- a\n  ", "\t- [ ] kid"],
  ["under mixed spaces and tabs", "- a\n  ", "  \t- [ ] kid\n\t  - [ ] grandkid"],
]) test(`lines pasted into a task go after its subtasks ${name}`, () => {
  const doc = `${before}${task}\n${kid}`;
  assert.equal(paste(doc, doc.indexOf("def"), "Z\nY"), `${before}- [ ] abc Zdef 📅 2027-01-05\n${kid}\nY`);
});
test("in a long note, lines pasted at once still go after every subtask", () => {
  const kids = Array.from({ length: 40 }, (_, i) => `  - [ ] kid ${i}`).join("\n");
  const long = "line of words before the task\n\n".repeat(40000), doc = `${long}${task}\n${kids}\n\nafter`;
  // As after a jump: read as far as the view, part of the way down the subtasks.
  let shown = state(doc);
  ensureSyntaxTree(shown, doc.indexOf("kid 3"), 5000);
  shown = shown.update({}).state;
  const next = shown.update({ changes: { from: doc.indexOf("def"), insert: "Z\nY" }, userEvent: "input.paste" }).state;
  assert.equal(next.doc.toString(), `${long}- [ ] abc Zdef 📅 2027-01-05\n${kids}\nY\n\nafter`);
});
test("a task's own title dropped on its date words leaves the date whole", () => {
  const doc = "zz\n- [ ] abc def 📅 2027-01-05", from = 1, to = doc.indexOf(" def"), words = doc.indexOf("2027");
  const next = state(doc).update({ changes: [{ from, to }, { from: words, insert: doc.slice(from, to) }], userEvent: "move.drop" }).state;
  assert.equal(next.doc.toString(), "z def 📅 2027-01-05\nz\n- [ ] abc");
});
