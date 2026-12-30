import test from "node:test";
import assert from "node:assert/strict";
import { caretMotion, toolbarPlacement, slashMatches } from "../src/interaction.mjs";
import { commands, matchingCommands } from "../src/commands.mjs";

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
  // A long step on the same line still glides; a jump to another line does not.
  assert.ok(caretMotion({ ...range, left: range.left - 300 }, range, 24, {}), "sideways is near");
  assert.equal(caretMotion({ ...range, top: range.top - 40, bottom: range.bottom - 40 }, range, 24, {}), null, "lines away is far");
  for (const flag of ["reduced", "composing", "selecting", "viewportChanged"]) {
    assert.equal(caretMotion(before, range, 24, { [flag]: true }), null);
  }
  for (const previous of [null, range, screen]) assert.equal(caretMotion(previous, range, 24, {}), null);
});

test("slash filtering preserves paths, ordinary text and protected contexts", () => {
  const commands = [{ label: "Heading", aliases: [] }, { label: "Bold", aliases: [] }];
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

test("command ranking, aliases, spelling and stable ties", () => {
  for (const [input, id] of [
    ["heding", "heading1"], ["HEAD", "heading1"], ["heaDign", "heading1"], ["heading 3", "heading3"], ["h4", "heading4"],
    ["strong", "bold"], ["Emph", "italic"], ["mono", "code"], ["buld", "bold"], ["todo", "task"], ["word count", "info"],
    ["ordered", "number"], ["unordered", "bullet"], ["citation", "quote"], ["body", "paragraph"], ["distraction", "focus.chrome"],
  ]) assert.equal(matchingCommands(input)[0]?.id, id, input);
  assert.deepEqual(matchingCommands("zzzzz"), []);
  assert.equal(matchingCommands("").length, commands.length);
});
