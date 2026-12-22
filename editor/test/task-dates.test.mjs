import { test } from "node:test";
import assert from "node:assert/strict";
import { dateRange } from "../src/tasks.mjs";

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
