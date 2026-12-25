import test from "node:test";
import assert from "node:assert/strict";
import { covered, setCovered } from "../src/covered.mjs";

test("covered sizes are kept, and anything that is not a positive number counts as nothing", () => {
  const set = new Map(), root = { style: { setProperty: (name, value) => set.set(name, value) } };
  assert.equal(setCovered(undefined, root), false);
  assert.equal(setCovered({ top: 52, left: 240 }, root), true);
  assert.deepEqual(covered, { top: 52, left: 240, right: 0 });
  assert.equal(set.get("--covered-top"), "52px");
  assert.equal(setCovered({ top: 52, left: 240, right: 0 }, root), false);
  assert.equal(setCovered({ top: -1, left: NaN, right: "300" }, root), true);
  assert.deepEqual(covered, { top: 0, left: 0, right: 0 });
});
