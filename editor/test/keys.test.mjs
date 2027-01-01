import test from "node:test";
import assert from "node:assert/strict";
import { commands } from "../src/commands.mjs";
import { Bindings, canonical, display } from "../src/keys.mjs";

test("every default is unique and allowed on each platform", () => {
  for (const apple of [true, false]) {
    const bindings = new Bindings(apple);
    for (const { id } of commands) {
      const key = bindings.get(id);
      if (key) assert.deepEqual(bindings.check(id, key), { key, problem: null }, id + " " + key);
    }
  }
});
test("Move Up and Down default to Command-Shift arrows, leaving Option-Shift to extend the selection", () => {
  const bindings = new Bindings(true);
  assert.equal(bindings.get("moveUp"), "Mod-Shift-ArrowUp");
  assert.equal(bindings.get("moveDown"), "Mod-Shift-ArrowDown");
  assert.equal(bindings.label("moveUp"), "⇧⌘↑");
  assert.equal(bindings.label("moveDown"), "⇧⌘↓");
  assert.equal(bindings.owner("Alt-Shift-ArrowUp"), null);
  assert.equal(bindings.owner("Alt-Shift-ArrowDown"), null);
});
test("conflicts are reported before anything changes", () => {
  const bindings = new Bindings(true);
  assert.deepEqual(bindings.assign("bold", "Mod-i"), { key: "Mod-i", problem: "conflict", other: "italic" });
  assert.equal(bindings.custom.size, 0);
  assert.equal(bindings.assign("bold", "Mod-i", true).problem, null);
  assert.deepEqual([bindings.get("bold"), bindings.get("italic")], ["Mod-i", null]);
  assert.deepEqual(bindings.reset("italic"), { key: "Mod-i", problem: "conflict", other: "bold" });
  bindings.resetAll();
  assert.deepEqual([bindings.get("bold"), bindings.get("italic")], ["Mod-b", "Mod-i"]);
});
test("system, clipboard and typing keys stay available", () => {
  const mac = new Bindings(true), other = new Bindings(false);
  for (const key of ["Mod-c", "Mod-q", "Mod-Shift-4", "Mod-ArrowLeft", "Alt-ArrowRight"]) assert.equal(mac.check("bold", key).problem, "reserved", key);
  assert.equal(mac.check("bold", "Alt-e").problem, "typing");
  assert.equal(mac.check("bold", "Shift-a").problem, "plain");
  assert.equal(mac.check("bold", "F5").problem, null);
  assert.equal(other.check("bold", "Alt-F4").problem, "reserved");
});
test("labels follow each platform's order", () => {
  assert.equal(display(canonical("Shift-Alt-Mod-v", true), true), "⌥⇧⌘V");
  assert.equal(display(canonical("Ctrl-Cmd-ArrowUp", true), true), "⌃⌘↑");
  assert.equal(display(canonical("Ctrl-Shift-v", false), false), "Ctrl+Shift+V");
  assert.equal(canonical("Mod--", true), "Mod--");
});
