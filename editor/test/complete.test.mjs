import test from "node:test";
import assert from "node:assert/strict";
import { Library } from "../src/library.mjs";
import { tasks } from "../src/config.mjs";
import { documentState } from "./support.mjs";

// A completion that answers too late must not apply, and must not pass for the answer to a later request.
test("a delayed answer to complete changes nothing, and a retry advances one occurrence only", t => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  const line = "- [ ] a 📅 2026-12-25 🔁 every day", next = line.replace("12-25", "12-26");
  let state = documentState(line);
  const sent = [], notices = [], view = { get state() { return state; }, dispatch: spec => { state = state.update(spec).state; } };
  const page = Object.assign(Object.create(Library.prototype), {
    session: "s", revision: 0, writing: { view, host: { notice: text => notices.push(text) } }, post: message => sent.push(message),
  });
  const answer = asked => ({ session: "s", revision: 0, line: 0, text: line, replacement: next, request: asked.request });

  page.completeTask(state.doc.line(1));
  t.mock.timers.tick(tasks.answerWait);
  assert.equal(notices.length, 1);
  assert.equal(page.setTaskLine(answer(sent[0])), "expired");
  assert.equal(state.doc.toString(), line);

  page.completeTask(state.doc.line(1));
  assert.notEqual(sent[1].request, sent[0].request);
  assert.equal(page.setTaskLine(answer(sent[0])), "expired");
  assert.ok(page.asking, "the later request still waits");
  // An answer that names no request is refused too while one waits on that line.
  assert.equal(page.setTaskLine({ ...answer(sent[1]), request: undefined }), "expired");
  assert.equal(state.doc.toString(), line);
  assert.deepEqual(page.setTaskLine(answer(sent[1])), { revision: 0 });
  assert.equal(state.doc.toString(), next);
  assert.equal(page.setTaskLine(answer(sent[1])), "expired");
});

test("an answer for a note that was left is expired, not unanswered", () => {
  const page = Object.assign(Object.create(Library.prototype), { session: "new", asking: null, writing: {} });
  assert.equal(page.setTaskLine({ session: "old", line: 0, text: "x", replacement: "y", request: "1" }), "expired");
});
