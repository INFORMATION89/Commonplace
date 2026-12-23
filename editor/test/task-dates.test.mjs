import { test } from "node:test";
import assert from "node:assert/strict";
import { dateFields, dateRange } from "../src/tasks.mjs";
import { taskDateDecorations } from "../src/markdown.mjs";
import { TaskDates } from "../src/widgets.mjs";
import { documentState } from "./support.mjs";

const dates = text => { const range = dateRange(text); return range && text.slice(range.from, range.to); };

test("a task's date text is found without its task, its completion date or its trailing spaces", () => {
  assert.equal(dates("- [ ] Call ⏰ 2027-01-01 09:00 📅 2027-01-02"), "⏰ 2027-01-01 09:00 📅 2027-01-02");
  assert.equal(dates("- [x] Call (due 10:00) 📅 2027-01-02 ✅ 2027-01-02  "), "(due 10:00) 📅 2027-01-02");
  assert.equal(dates("- [ ] 📅 2027-01-02"), "📅 2027-01-02");
  // Nothing to set apart: a plain checkbox, and a line whose markers cannot be told apart.
  assert.equal(dates("- [ ] Call"), null);
  assert.equal(dates("- [ ] 📅 2027-01-02 then call"), null);
  assert.equal(dates("- [ ] Call 📅 2027-01-02 📅 2027-01-03"), null);
});

test("the words put the deadline and the reminder apart, and a date that does not exist stays as written", () => {
  const line = "- [x] Call (due 10:00) ⏰ 2027-01-01 09:00 📅 2027-01-02 🔁 every week ✅ 2027-01-02  ";
  const fields = dateFields(line);
  assert.equal(line.slice(fields.from, fields.to), "(due 10:00) ⏰ 2027-01-01 09:00 📅 2027-01-02 🔁 every week ✅ 2027-01-02");
  assert.deepEqual([fields.due.date.getHours(), fields.reminder.date.getDate(), fields.repeats, fields.completed.date.getDate()], [10, 1, "every week", 2]);
  const words = new TaskDates(fields).text;
  assert.ok(words.startsWith("Due ") && words.indexOf("Reminder ") > 0 && words.includes("Repeats every week") && words.includes("Completed "));
  assert.equal(dateFields("- [ ] Call 📅 2027-02-30"), null);
  assert.equal(dateFields("- [ ] Call 📅 2027-01-02 then"), null);
  assert.equal(dateFields("- [ ] Call"), null);
});

const drawn = state => {
  const found = [];
  taskDateDecorations(state).between(0, state.doc.length, (from, to, value) => { found.push({ text: state.sliceDoc(from, to), words: value.spec.widget?.text ?? null }); });
  return found;
};

test("dates are words until the caret is in them, and the text never changes", () => {
  const doc = "- [ ] Call 📅 2027-01-02\nafter";
  const off = documentState(doc, doc.length), title = documentState(doc, 8), on = documentState(doc, doc.indexOf("2027"));
  assert.equal(drawn(off)[0].text, "📅 2027-01-02");
  assert.match(drawn(off)[0].words, /^Due /);
  assert.match(drawn(title)[0].words, /^Due /);
  assert.deepEqual(drawn(on), [{ text: "📅 2027-01-02", words: null }]);
  // A selection that reaches into the dates shows it as written, so what is copied is what is seen.
  assert.equal(drawn(documentState(doc, doc.length, 3))[0].words, null);
  assert.equal(off.doc.toString(), doc);
  assert.equal(on.doc.toString(), doc);
  // A caret sent past the title from elsewhere (End, Up, Down) stays at its end.
  const sent = off.update({ selection: { anchor: doc.indexOf("\n") } }).state;
  assert.equal(sent.selection.main.head, "- [ ] Call".length);
  assert.match(drawn(sent)[0].words, /^Due /);
});

test("a year or a time that would be worded as another stays as written", () => {
  const zone = process.env.TZ;
  process.env.TZ = "America/New_York";
  try {
    assert.equal(dateFields("- [ ] Call 📅 0026-01-02"), null);
    assert.equal(dateFields("- [ ] Call ⏰ 2027-03-14 02:30"), null);
    assert.equal(dateFields("- [ ] Call (due 02:30) 📅 2027-03-14"), null);
    assert.equal(dateFields("- [ ] Call ⏰ 2027-03-14 03:30").reminder.date.getHours(), 3);
    assert.equal(dateFields("- [ ] Call 📅 2027-03-14").due.date.getDate(), 14);
  } finally {
    if (zone === undefined) delete process.env.TZ; else process.env.TZ = zone;
  }
});

test("dropped text, a browser's own deletion, a swap and a line-end deletion keep clear of the words", () => {
  const doc = "- [ ] abc def #task 📅 2027-01-05", title = doc.indexOf(" #task"), date = doc.indexOf("📅");
  const after = (spec, caret = title) => documentState(doc, caret).update(spec).state.doc.toString();
  assert.equal(after({ changes: { from: doc.length, insert: "Z" }, userEvent: "input.drop" }), doc.replace(" #task", "Z #task"));
  assert.equal(after({ changes: { from: date, insert: "Z" }, userEvent: "input.drop" }), doc.replace(" #task", "Z #task"));
  assert.equal(after({ changes: { from: doc.length, insert: "x\ny" }, userEvent: "input.drop" }), doc + "\nx\ny");
  assert.equal(after({ changes: { from: date - 1, to: date }, userEvent: "input.type" }, date - 1), doc);
  assert.equal(after({ changes: { from: title - 1, to: title + 1, insert: " f" }, userEvent: "move.character" }), doc);
  const middle = doc.indexOf("def");
  const cut = documentState(doc, middle).update({ changes: { from: middle, to: doc.length }, userEvent: "delete.forward" }).state;
  assert.deepEqual([cut.doc.toString(), cut.selection.main.head], [doc.replace("def", ""), middle]);
});
