import test from "node:test";
import assert from "node:assert/strict";
import source from "../assets/palettes/wada.json" with { type: "json" };
import { automatic, assign, catalog, colorRoles, customPalette } from "../src/palettes.mjs";
import { contrast } from "../src/color.mjs";
import { Cascade, initial, presets, roles, typographyVariables } from "../src/appearance.mjs";

test("the catalogue is complete and unaltered", () => {
  assert.equal(catalog.length, 348);
  assert.deepEqual([2, 3, 4].map(size => catalog.filter(({ colors }) => colors.length === size).length), [120, 120, 108]);
  const known = new Set(source.colors.map(({ hex }) => hex));
  for (const { colors } of catalog) for (const { hex } of colors) assert.ok(known.has(hex));
});
test("every palette is readable in every treatment, light and dark", () => {
  const minimum = { ink: 7, quiet: 4.5, accent: 4.5, second: 4.5 };
  const extremes = ["#000000", "#ffffff", "#ffff00", "#0000ff"].map(hex => customPalette("x", "x", [hex], { dark: hex }));
  for (const palette of [...catalog, ...extremes]) for (const treatment of ["accent", "tinted", "expressive"]) for (const scheme of ["light", "dark"]) {
    const colors = colorRoles(palette, treatment, scheme, palette.manual);
    for (const [role, ratio] of Object.entries(minimum))
      assert.ok(contrast(colors[role], colors.paper) >= ratio, `${palette.id ?? palette.name} ${treatment} ${scheme} ${role}`);
  }
});
test("automatic identity is curated, stable and title-informed", () => {
  assert.ok(automatic.length >= 60 && automatic.length < catalog.length, String(automatic.length));
  assert.equal(assign("Tide notes", "a"), assign("  tide NOTES ", "b"));
  assert.notEqual(assign("", "a"), assign("", "b"));
  const used = new Set(Array.from({ length: 400 }, (_, i) => assign("Note " + i, "")));
  assert.ok(used.size > automatic.length / 2);
});
test("each property is inherited on its own", () => {
  const section = { roles: { h2: { size: 2 } } }, note = { roles: { body: { family: "plexSerif" } } }, app = initial();
  const cascade = new Cascade([section, note, app]);
  assert.equal(cascade.role("h2", "size").from, section);
  assert.equal(cascade.role("h2", "weight").from, app);
  assert.equal(cascade.role("list", "family").value, "plexSerif");
  const variables = typographyVariables(cascade, section);
  assert.deepEqual(Object.keys(variables).filter(name => !/^--h[2-6]/.test(name)), []);
  assert.equal(variables["--h2-scale"], "2");
  assert.equal(variables["--h3-scale"], undefined);
});
test("presets and font names are complete and cannot escape their variable", () => {
  for (const { id } of presets) for (const role of roles) for (const property of ["family", "size", "weight", "lineHeight", "letterSpacing", "spacing"])
    assert.notEqual(new Cascade([{ ...initial(), preset: id }]).role(role.id, property).value, undefined, id + role.id + property);
  const name = 'Evil"; } body { color: red';
  const css = typographyVariables(new Cascade([{ roles: { body: { family: name } } }, initial()]))["--body-family"];
  assert.equal(css, '"Evil  body  color: red", system-ui, sans-serif');
});

test("every named choice is in the table, three options with a regular one", async () => {
  const { choices, optionFor, choiceOf, initial, bodySize, typographyVariables, Cascade } = await import("../src/appearance.mjs");
  for (const [name, { options }] of Object.entries(choices)) {
    assert.equal(options.length, 3, name);
    assert.ok(options.some(entry => entry.id === "regular"), name);
    assert.equal(new Set(options.map(({ id }) => id)).size, 3, name);
  }
  assert.deepEqual(choices.column.options.map(entry => entry.value), [50, 70, 90]);
  assert.deepEqual(choices.lineSpacing.options.map(entry => entry.value), [90, 100, 115]);
  assert.deepEqual(choices.paragraphSpacing.options.map(entry => entry.value), [50, 100, 250]);
  assert.deepEqual(choices.weight.options.map(entry => entry.value), [400, 600, 700]);
  assert.equal(optionFor("column", "nonsense").id, "regular");
  assert.equal(choiceOf("weight", 600), "semibold");
  assert.equal(choiceOf("letterShift", undefined), "regular");
  // Text Size is a percentage of the default, in steps of five.
  assert.deepEqual([bodySize.min, bodySize.max, bodySize.step], [80, 160, 5]);
  assert.equal((160 - 80) % 5, 0);
  const variables = typographyVariables(new Cascade([{ ...initial(), bodySize: 120 }]));
  assert.equal(variables["--body-size"], "20.4px");
  // Relative choices change the style's own value, not replace it.
  const shifted = typographyVariables(new Cascade([{ ...initial(), roles: { h1: { letterShift: 0.03, spacingScale: 1.5 } } }]));
  assert.equal(shifted["--h1-letterSpacing"], "0.02em");
  assert.equal(shifted["--h1-spacing"], "1.5em"); // Everyday's h1 sits one of its own lines down (D-109 addendum).
});
