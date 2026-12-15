import test from "node:test";
import assert from "node:assert/strict";
import { caretMotion, toolbarPlacement, slashMatches } from "../src/interaction.mjs";

const screen = { left: 12, top: 40, right: 332, bottom: 360 };
const range = { left: 300, top: 160, right: 320, bottom: 190 };
const bar = { width: 360, height: 48 };

test("docking respects the keyboard and floating controls clear handles", () => {
  const dock = toolbarPlacement(screen, range, bar, { touch: true, docked: true });
  assert.ok(dock.docked && dock.top + bar.height <= screen.bottom);
  for (const touch of [true, false]) {
    const floating = toolbarPlacement(screen, range, bar, { touch });
    assert.ok(floating.left >= screen.left && floating.left + floating.maxWidth <= screen.right);
    assert.ok(floating.top + bar.height < range.top);
  }
});

test("rotation and reduced height never force controls over a selection", () => {
  for (const bottom of [90, 200, 320, 680]) {
    for (let top = screen.top; top < bottom; top += 10) {
      const selected = { ...range, top, bottom: top + 30 };
      const placed = toolbarPlacement({ ...screen, bottom }, selected, bar, { touch: true, docked: true });
      if (!placed) continue;
      const end = placed.top + bar.height;
      assert.ok(placed.top >= screen.top && end <= bottom);
      assert.ok(end < top || placed.top > selected.bottom);
    }
  }
  assert.equal(toolbarPlacement(screen, screen, bar, { touch: true }), null);
});

test("nearby cursor movement uses a paint offset only", () => {
  const before = { ...range, left: range.left - 9 };
  assert.equal(caretMotion(before, range, 24, {})[0][0].transform, "translate(-9px, 0px)");
  for (const flag of ["reduced", "composing", "selecting", "viewportChanged"]) {
    assert.equal(caretMotion(before, range, 24, { [flag]: true }), null);
  }
  for (const previous of [null, range, screen]) assert.equal(caretMotion(previous, range, 24, {}), null);
});

test("slash filtering preserves paths, ordinary text and protected contexts", () => {
  const commands = [{ label: "Heading" }, { label: "Bold" }];
  const context = { emptyParagraph: true };
  assert.deepEqual(slashMatches("/", commands, context), commands);
  assert.deepEqual(slashMatches("/hea", commands, context), [commands[0]]);
  for (const line of ["/usr/bin", "https://", "a/b", "//", "/heading.md", "/tmp"]) {
    assert.deepEqual(slashMatches(line, commands, context), []);
  }
  for (const skip of [{ emptyParagraph: false }, { code: true }, { composing: true }, { source: true }]) {
    assert.deepEqual(slashMatches("/", commands, { ...context, ...skip }), []);
  }
});

test("both provisional palettes meet normal text contrast on both surfaces", async () => {
  const { readFile } = await import("node:fs/promises");
  const css = await readFile(new URL("../src/writing.css", import.meta.url), "utf8");
  function luminance(hex) {
    const channels = hex.match(/../g).map(pair => parseInt(pair, 16) / 255);
    const [r, g, b] = channels.map(c => c <= .04045 ? c / 12.92 : ((c + .055) / 1.055) ** 2.4);
    return .2126 * r + .7152 * g + .0722 * b;
  }
  const palettes = [...css.matchAll(/\.writing\s*\{([^}]+)\}/g)].filter(([, rules]) => rules.includes("--paper:"));
  assert.equal(palettes.length, 2);
  for (const [, rules] of palettes) {
    const colors = Object.fromEntries([...rules.matchAll(/--(\w+): #([\da-f]{6});/g)]
      .map(([, role, value]) => [role, luminance(value)]));
    for (const background of ["paper", "panel"]) {
      for (const foreground of ["ink", "quiet", "accent"]) {
        const a = colors[foreground], b = colors[background];
        assert.ok((Math.max(a, b) + .05) / (Math.min(a, b) + .05) >= 4.5);
      }
    }
  }
});

import { matchingCommands } from "../src/interaction.mjs";
import { commands } from "../src/format.mjs";
test("command ranking, aliases, spelling and stable ties", () => {
  for (const [input,label] of [
    ["heding","Heading"],["HEAD","Heading"],["heaDign","Heading"],["hedding","Heading"],
    ["strong","Bold"],["Emph","Italic"],["mono","Inline code"],["buld","Bold"],
    ["ordered","Numbered list"],["unordered","Bullet list"],["citation","Quote"],["body","Paragraph"],
  ]) {
    assert.equal(matchingCommands(input,commands)[0]?.label,label,input);
    assert.equal(slashMatches("/"+input,commands,{emptyParagraph:true})[0]?.label,label,input);
  }
  assert.deepEqual(matchingCommands("list",commands).map(c=>c.label),["Bullet list","Numbered list"]);
  assert.deepEqual(matchingCommands("zzzzz",commands),[]);
});
