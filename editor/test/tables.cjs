// Editing table cells in place. The note's Markdown stays the only copy.
const assert = require("node:assert/strict");
const { suite } = require("./harness.cjs");
const start = "before\n\n| a | b |\n| --- | --- |\n| 1 | 2 |\n\nafter";
const cell = (page, row, column) => page.locator(`.tablewrap tr:nth-child(${row + 1}) > :nth-child(${column + 1})`).first();

suite({
  async "click, type, Tab and leave"({ load, page, key, type, source }) {
    await load(start);
    await cell(page, 1, 1).click(); await key("End"); await type("**x**|y"); await key("Tab");
    await type("new"); await key("Shift+Tab"); await key("Escape");
    assert.equal(await source(), start.replace("| 1 | 2 |", "| 1 | 2**x**\\|y |\n| new |  |"));
  },
  async "arrows enter, cross and leave the table"({ load, page, caret, key, type, source }) {
    await load(start);
    await caret("before"); await key("ArrowDown"); await key("ArrowDown"); await type("A");
    await key("ArrowDown"); await type("B"); await key("ArrowDown"); await type("C");
    const text = await source();
    assert.ok(/A/.test(text.split("\n")[2]) && /B/.test(text.split("\n")[4]), text);
    assert.ok(text.includes("C"));
  },
  async "structure commands and one undo history"({ load, page, run, source, key, type, state }) {
    await load(start);
    await cell(page, 1, 0).click();
    assert.equal((await state()).table, true);
    await run("table.columnAfter"); await type("mid"); await run("table.rowAbove"); await run("table.alignRight");
    assert.equal(await source(), "before\n\n| a |  | b |\n| --- | --: | --- |\n|  |  |  |\n| 1 | mid | 2 |\n\nafter");
    for (let i = 0; i < 8 && await source() !== start; i++) await key("ControlOrMeta+z");
    assert.equal(await source(), start);
    await cell(page, 0, 0).click(); await run("table.delete");
    assert.equal(await source(), "before\n\n\nafter");
  },
  async "formatting and spreadsheet paste inside a cell"({ load, page, run, source, key, clipboard, settle }) {
    await load(start);
    await cell(page, 1, 0).click(); await key("ControlOrMeta+a"); await run("bold");
    await cell(page, 1, 1).click(); await clipboard("paste", "x\ty\nz\tw"); await settle(); await key("Escape");
    assert.equal(await source(), "before\n\n| a | b |  |\n| --- | --- | --- |\n| **1** | x | y |\n|  | z | w |\n\nafter");
  },
  async "deleting beside a table enters it instead of breaking it"({ load, page, caret, key, type, source }) {
    await load("before\n\n| a |\n| --- |\n| 1 |\nafter".replace("\nafter", "\n\nafter"));
    await caret("after"); await key("Backspace"); await type("9"); await key("Escape");
    assert.ok((await source()).includes("| 19 |"), await source());
    await load(start); await caret("before"); await key("End"); await key("Shift+ArrowDown"); await key("Backspace");
    assert.ok((await source()).includes("\n\n| a | b |\n| --- | --- |\n| 1 | 2 |\n\nafter"), await source());
    await load("| a |\n| --- |\n| 1 |\n"); await key("ControlOrMeta+End"); await type("text");
    assert.equal(await source(), "| a |\n| --- |\n| 1 |\n\ntext");
  },
  async "E3: a cell has a thin outline, the note shows no caret or bar outside it, and the + buttons and right-click commands work"({ load, page, source, state, settle, key, type }) {
    await load(start);
    await cell(page, 1, 0).click(); await settle();
    const seen = await page.evaluate(() => {
      const main = document.querySelector(".cm-editor"), shown = el => getComputedStyle(el).visibility !== "hidden";
      const own = [...main.querySelectorAll(":scope > .cm-scroller > :is(.cm-cursorLayer, .cm-selectionLayer)")];
      return { outside: own.some(shown), outline: getComputedStyle(document.querySelector(".tablewrap .editing")).outlineWidth };
    });
    assert.deepEqual(seen, { outside: false, outline: "1px" }, "nothing is drawn outside the cell, and the outline is thin");
    // The block handle stays available beside the table while a cell is being edited.
    const box = await page.locator(".tablewrap table").boundingBox();
    await page.mouse.move(box.x + 20, box.y + 10); await page.mouse.move(box.x + 24, box.y + 12);
    await page.waitForSelector(".blockhandle[data-shown]");
    // The + at the right edge adds a column and the one at the bottom adds a row; the new cell takes the typing.
    await page.locator(".tableadd.column").dispatchEvent("click"); await type("N");
    await page.locator(".tableadd.row").dispatchEvent("click"); await type("M");
    assert.equal(await source(), "before\n\n| a | b |  |\n| --- | --- | --- |\n| 1 | 2 | N |\n| M |  |  |\n\nafter");
    // Right-click makes the cell current, so the table commands are enabled for the menu and the command list.
    await key("Escape");
    await cell(page, 1, 1).click({ button: "right" }); await settle();
    assert.equal((await state()).commands["table.deleteRow"].enabled, true);
  },
});
