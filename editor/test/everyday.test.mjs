import test from "node:test";
import assert from "node:assert/strict";
import { contrast } from "../src/color.mjs";
import { Cascade, initial, presets, typographyVariables } from "../src/appearance.mjs";
import { quietPaper } from "../src/palettes.mjs";
import { specks } from "../src/grain.mjs";

globalThis.matchMedia ??= () => ({ matches: false, addEventListener() {} });
const { Styles } = await import("../src/styles.mjs");

function page({ document = {}, sticky = null, contrasted = false } = {}) {
  const values = {}, attributes = new Set();
  const root = { dataset: {}, style: { setProperty: (name, value) => { values[name] = value; }, removeProperty: name => { delete values[name]; } },
    toggleAttribute: (name, on) => { on ? attributes.add(name) : attributes.delete(name); }, removeAttribute: name => attributes.delete(name) };
  const styles = new Styles(root);
  styles.sticky = sticky;
  styles.contrasted = { matches: contrasted };
  const note = { id: "a", title: "Kyoto", style: { document, automatic: "wada-1", seed: 0 } };
  styles.apply(note);
  return { values, everyday: attributes.has("data-everyday"), note, styles };
}

test("Everyday sets the title, body and headings", () => {
  const look = typographyVariables(new Cascade([initial()]));
  for (const role of ["title", "body", "h1", "h2", "list", "quote"]) assert.match(look[`--${role}-family`], /^'Archivo', system-ui/);
  assert.match(look["--codeBlock-family"], /monospace/);
  assert.equal(look["--title-weight"], "800");
  assert.equal(look["--title-size"], "2em");
  assert.equal(look["--title-lineHeight"], "1.1");
  assert.equal(look["--body-size"], "17px");
  assert.equal(look["--body-weight"], "400");
  assert.equal(Math.round(17 * look["--body-lineHeight"]), 27);
  for (const [role, size] of [["h1", 24], ["h2", 20], ["h3", 18]]) {
    assert.equal(look[`--${role}-weight`], "700");
    assert.ok(Math.abs(Number(look[`--${role}-scale`]) * 17 - size) < 0.01, role);
  }
});

test("the other styles look as they did", () => {
  const look = id => ["title", "h1", "h2", "h3", "body"].map(role => ["size", "weight", "lineHeight", "spacing"]
    .map(property => new Cascade([{ preset: id }]).role(role, property).value).join(" "));
  const headings = ["1.7 600 1.3 1.1", "1.4 600 1.3 1", "1.2 600 1.3 0.9"];
  assert.deepEqual(look("editorial"), ["1.9 600 1.15 0", ...headings, "1 400 1.65 0"]);
  assert.deepEqual(look("journal"), ["1.9 400 1.15 0", "1.7 400 1.3 1.1", "1.4 400 1.3 1", "1.2 400 1.3 0.9", "1 400 1.7 0"]);
  assert.deepEqual(look("technical"), ["1.9 600 1.15 0", ...headings, "0.92 400 1.6 0"]);
  assert.deepEqual(presets.map(({ id }) => id), ["everyday", "editorial", "journal", "technical"]);
});

test("a person's own type and size win over Everyday", () => {
  const document = { bodySize: 120, roles: { title: { weight: 700 }, body: { family: "plexSerif" } } };
  const { values, note } = page({ document });
  assert.equal(values["--title-weight"], "700");
  assert.match(values["--body-family"], /IBM Plex Serif/);
  assert.equal(values["--body-size"], "20.4px");
  assert.deepEqual(note.style.document, document);
});

test("a sticky keeps its own page, with a Bold title", () => {
  const sticky = page({ sticky: { paper: "#f2c6c2" } });
  assert.deepEqual([sticky.values["--title-weight"], sticky.everyday], ["700", false]);
  assert.equal(page({ sticky: { paper: "#f2c6c2" }, document: { roles: { title: { weight: 800 } } } }).values["--title-weight"], "800");
});

test("Quiet paper is the Everyday page's alone", () => {
  for (const scheme of ["light", "dark"]) {
    const { paper, ink, quiet, accent } = quietPaper[scheme];
    for (const [color, ratio] of [[ink, 7], [quiet, 4.5], [accent, 4.5]]) assert.ok(contrast(color, paper) >= ratio, scheme + color);
  }
  const plain = page();
  assert.deepEqual([plain.values["--paper"], plain.values["--accent"], plain.everyday], ["#fbf8f1", "#064f6e", true]);
  // A chosen palette keeps its accent on the warm paper.
  const chosen = page({ document: { palette: "wada-2" } });
  assert.equal(chosen.values["--paper"], "#fbf8f1");
  assert.notEqual(chosen.values["--accent"], "#064f6e");
  for (const preset of ["editorial", "journal", "technical"]) {
    const other = page({ document: { preset } });
    assert.deepEqual([other.values["--paper"], other.everyday], ["#fcfcfa", false], preset);
  }
  const tinted = page({ document: { treatment: "tinted" } });
  assert.notEqual(tinted.values["--paper"], "#fbf8f1");
  assert.equal(page({ sticky: { paper: "#f2c6c2" } }).everyday, false);
});

test("the grain is one fixed tile of mostly faint specks", () => {
  const tile = specks();
  assert.equal(tile.length, 128 * 128);
  assert.deepEqual(tile, specks());
  const mean = tile.reduce((a, b) => a + b, 0) / tile.length;
  assert.ok(mean > 0.2 && mean < 0.3, String(mean));
  assert.ok(tile.every(value => value >= 0 && value < 1));
});
