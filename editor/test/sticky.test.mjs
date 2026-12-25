import test from "node:test";
import assert from "node:assert/strict";
import { catalog, colorRoles, stickyRoles, readable, symbolInk } from "../src/palettes.mjs";
import { contrast, toOklch } from "../src/color.mjs";

// The six papers the app offers (Stickies.swift).
const papers = ["#ffefae", "#f9c1ce", "#b4cdc2", "#a7d4e4", "#b5b1d8", "#f68c50"];
const hueGap = (a, b) => Math.abs(Math.atan2(Math.sin(a - b), Math.cos(a - b)));

test("every paper stays readable and tinted, light and dark, under every palette and treatment", () => {
  for (const palette of catalog) for (const treatment of ["accent", "tinted", "expressive"]) for (const scheme of ["light", "dark"]) {
    const plain = colorRoles(palette, treatment, scheme).paper;
    for (const paper of papers) for (const strong of [false, true]) {
      const roles = stickyRoles(palette, treatment, scheme, {}, { paper, strong });
      const about = [palette.id, treatment, scheme, paper, strong].join(" ");
      assert.ok(readable(roles, scheme), about);
      assert.ok(contrast(symbolInk[scheme], roles.paper) >= 7, about);
      assert.ok(contrast(roles["sticky-mark"], roles.paper) >= 3, about);
      assert.notEqual(roles.paper, plain, about);
      assert.ok(hueGap(toOklch(roles.paper).h, toOklch(paper).h) < 0.2, about);
    }
  }
});
test("Quick Sticky is a little stronger, and Increase Contrast drops the tint but keeps the mark", () => {
  for (const scheme of ["light", "dark"]) for (const paper of papers) {
    const open = stickyRoles(catalog[0], "accent", scheme, {}, { paper }), quick = stickyRoles(catalog[0], "accent", scheme, {}, { paper, strong: true });
    assert.ok(toOklch(quick.paper).c > toOklch(open.paper).c, scheme + paper);
    const contrasted = stickyRoles(catalog[0], "accent", scheme, {}, { paper }, true);
    assert.equal(contrasted.paper, colorRoles(catalog[0], "accent", scheme).paper);
    assert.ok(contrasted["sticky-mark"]);
  }
});
