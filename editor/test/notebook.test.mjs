import test from "node:test";
import assert from "node:assert/strict";
import { contrast, mix, toOklch } from "../src/color.mjs";
import { colorRoles, notebookRoles, quietPaper, readable } from "../src/palettes.mjs";

globalThis.matchMedia ??= () => ({ matches: false, addEventListener() {} });
const { Styles } = await import("../src/styles.mjs");

// The eight approved cover pairs (LIST_AND_CANVAS).
const pairs = [["#1c4286", "#ebd3a2"], ["#004f46", "#ebd3a2"], ["#7d133a", "#f9c1ce"], ["#793327", "#ffefae"],
  ["#a84222", "#f5ecc2"], ["#007190", "#ffefae"], ["#ffdd00", "#1c4286"], ["#f37420", "#12354e"]].map(([cover, band]) => ({ cover, band }));

function page({ scheme = "light", book = pairs[0], sticky = null, document = {}, contrasted = false, stored = "wada-1" } = {}) {
  const values = {}, attributes = new Set();
  const root = { dataset: {}, style: { setProperty: (name, value) => { values[name] = value; }, removeProperty: name => { delete values[name]; } },
    toggleAttribute: (name, on) => { on ? attributes.add(name) : attributes.delete(name); }, removeAttribute: name => attributes.delete(name) };
  const styles = new Styles(root);
  Object.assign(styles, { sticky, book, dark: { matches: scheme === "dark" }, contrasted: { matches: contrasted } });
  const note = { id: "a", title: "Kyoto", style: { document, automatic: stored, seed: 0 } };
  styles.apply(note);
  return { values, tinted: attributes.has("data-notebook"), styles, note };
}

test("every pair is readable and tinted, light and dark", () => {
  for (const scheme of ["light", "dark"]) for (const pair of pairs) {
    const own = quietPaper[scheme], roles = notebookRoles(own, scheme, pair), about = [scheme, pair.cover, pair.band].join(" ");
    assert.ok(readable(roles, scheme), about);
    for (const name of ["ink", "quiet", "accent", "second"]) assert.ok(contrast(roles[name], roles.paper) >= 4.5, about + name);
    assert.notEqual(roles.paper, own.paper, about);
  }
});

test("the lighter color tints light pages under the darker one, and dark pages the reverse", () => {
  const [blue] = pairs, light = notebookRoles(quietPaper.light, "light", blue), dark = notebookRoles(quietPaper.dark, "dark", blue);
  assert.equal(light.accent, blue.cover);
  assert.equal(dark.accent, blue.band);
  assert.equal(dark.paper, mix(blue.cover, "#171717", 0.13));
  // The band may be the darker color.
  assert.equal(notebookRoles(quietPaper.light, "light", pairs[6]).accent, pairs[6].band);
  // A vivid color tints no more than the soft ones.
  assert.ok(toOklch(notebookRoles(quietPaper.light, "light", pairs[6]).paper).c <= 0.02);
});

test("the notebook colors the page, under Everyday and the other styles, over automatic colors", () => {
  for (const document of [{}, { preset: "journal" }]) {
    const { values, tinted, styles } = page({ document });
    assert.ok(tinted);
    assert.equal(styles.colors.paper, values["--notebook-paper"]);
    assert.equal(styles.colors.accent, values["--notebook-accent"]);
  }
});

test("what the person chose, and a sticky, come before the notebook", () => {
  for (const choice of [{ sticky: { paper: "#f2c6c2" } }, { document: { palette: "wada-2" } }, { document: { treatment: "tinted" } },
    { document: { treatment: "expressive" } }]) {
    const own = page(choice), without = page({ ...choice, book: null });
    assert.equal(own.tinted, false, JSON.stringify(choice));
    assert.deepEqual(own.values, without.values);
  }
});

test("Increase Contrast drops the tint and keeps the notebook's ink", () => {
  for (const scheme of ["light", "dark"]) {
    const { values } = page({ scheme, contrasted: true });
    assert.equal(values["--notebook-paper"], values["--paper"]);
    assert.ok(contrast(values["--notebook-accent"], values["--paper"]) >= 4.5);
  }
});

test("without a notebook the page is the default, and leaving one leaves nothing behind", () => {
  const { values, tinted, styles, note } = page({ book: null });
  assert.equal(tinted, false);
  assert.equal(values["--paper"], quietPaper.light.paper);
  assert.ok(Object.keys(values).every(name => !name.startsWith("--notebook-")));
  const plain = { ...values };
  styles.book = pairs[0];
  styles.apply(note);
  styles.book = null;
  styles.apply(note);
  assert.deepEqual(values, plain);
  // The page's own roles are never overwritten: print shows them.
  assert.equal(page().values["--paper"], colorRoles({ colors: [{ hex: "#064f6e" }] }, "accent", "light", {}, quietPaper.light.paper).paper);
});
