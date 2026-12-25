import test from "node:test";
import assert from "node:assert/strict";
import { EditorState } from "@codemirror/state";
import { Styles } from "../src/styles.mjs";

test("appearance snapshots and manual layout remain scoped through style changes", () => {
  const previous = globalThis.matchMedia;
  globalThis.matchMedia = () => ({ matches: false });
  try {
    const styles = new Styles({}), note = { id: "synthetic", title: "Synthetic" };
    styles.adopt(note);
    const state = EditorState.create({ doc: "Synthetic note" });
    const set = (scope, property, value) => styles.set(note, null, { scope, property, value });
    const look = scope => styles.describe(note, state, scope).settings;
    set("application", "bodySize", 100);
    set("application", "preset", "everyday");
    set("application", "lineSpacing", "regular");
    set("document", "preset", "journal");
    set("document", "column", "wide");
    set("document", "bodySize", 110);
    set("document", "palette", "wada-1");
    assert.deepEqual([look("application").preset.value, look("application").bodySize.value, look("application").column.value], ["everyday", 100, "regular"]);
    assert.deepEqual([look("document").preset.value, look("document").bodySize.value, look("document").column.value], ["journal", 110, "wide"]);
    set("document", "lineSpacing", "regular");
    set("document", "preset", "editorial");
    assert.equal(look("document").lineSpacing.value, "regular");
    assert.equal(look("document").lineSpacing.from, "document");
    set("document", "lineSpacing", null);
    assert.equal(look("document").lineSpacing.value, "loose");
    set("application", "preset", "editorial");
    assert.equal(look("application").lineSpacing.value, "regular");
    set("application", "lineSpacing", null);
    assert.equal(look("application").lineSpacing.value, "loose");
    assert.equal(look("document").bodySize.value, 110);
    assert.equal(styles.describe(note, state, "document").palette, "wada-1");
    assert.notEqual(styles.describe(note, state, "application").palette, "wada-1");
  } finally {
    globalThis.matchMedia = previous;
  }
});

test("a setting reports its style default, and an explicit equal choice is still kept", () => {
  const previous = globalThis.matchMedia;
  globalThis.matchMedia = () => ({ matches: false });
  try {
    const styles = new Styles({}), note = { id: "synthetic", title: "Synthetic" };
    styles.adopt(note);
    const state = EditorState.create({ doc: "Synthetic note" });
    const set = (scope, property, value) => styles.set(note, null, { scope, property, value });
    const look = scope => styles.describe(note, state, scope).settings;
    // Each style carries the family its name is drawn in.
    const stylesShown = styles.describe(note, state, "document").presets;
    assert.deepEqual(stylesShown.slice(0, 4).map(entry => entry.id), ["everyday", "editorial", "journal", "technical"]);
    assert.ok(stylesShown.every(entry => typeof entry.family === "string" && entry.family));
    set("document", "preset", "everyday");
    assert.equal(look("document").column.preset, "regular");
    assert.equal(look("document").column.from, null);
    // A choice that happens to equal the style default stays the scope's own.
    set("document", "column", "regular");
    assert.deepEqual([look("document").column.value, look("document").column.from, look("document").column.preset], ["regular", "document", "regular"]);
    // The style's default follows the style, not the stored choice.
    set("document", "preset", "journal");
    assert.equal(look("document").column.preset, "narrow");
    assert.equal(look("document").column.from, "document");
    set("document", "column", null);
    assert.equal(look("document").column.from, null);
    // A wider scope's explicit choice is what a narrower one without its own style inherits.
    set("document", "preset", null);
    set("application", "column", "wide");
    set("document", "column", "narrow");
    assert.equal(look("document").column.preset, "wide");
    assert.equal(look(null).column.preset, "wide");
    set("document", "column", null);
    assert.deepEqual([look("document").column.value, look("document").column.from], ["wide", "application"]);
  } finally {
    globalThis.matchMedia = previous;
  }
});

test("a saved style keeps the layout, and regenerating keeps a chosen palette", () => {
  const previous = globalThis.matchMedia;
  globalThis.matchMedia = () => ({ matches: false });
  try {
    const styles = new Styles({}), note = { id: "synthetic", title: "Synthetic" };
    styles.adopt(note);
    const state = EditorState.create({ doc: "Synthetic note" });
    const set = (scope, property, value) => styles.set(note, null, { scope, property, value });
    const look = scope => styles.describe(note, state, scope).settings;
    set("application", "preset", "everyday");
    set("document", "column", "wide");
    set("document", "lineSpacing", "loose");
    styles.savePreset(note, "Saved look");
    const saved = styles.presets.at(-1);
    assert.deepEqual(saved.layout, { column: "wide", lineSpacing: "loose", paragraphSpacing: "regular" });
    assert.equal(look("document").column.value, "wide", "saving does not change the note");
    // With the note's own choice gone, the saved style supplies the layout it was saved with.
    set("document", "column", null);
    set("document", "preset", saved.id);
    assert.equal(look("document").column.value, "wide");
    assert.equal(look("document").lineSpacing.value, "loose");
    // Another automatic palette leaves a palette chosen at the note alone.
    note.style.automatic = "first"; note.style.seed = 0;
    set("document", "palette", "wada-1");
    styles.regenerate(note);
    assert.equal(note.style.document.palette, "wada-1");
    assert.notEqual(note.style.automatic, "first");
  } finally {
    globalThis.matchMedia = previous;
  }
});
