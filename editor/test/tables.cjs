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
    await page.mouse.move(box.x - 20, box.y + 10); await page.mouse.move(box.x - 18, box.y + 12);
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
  async "G2: grips select a row or column, Delete removes it as one undo step, dragging moves it, and right-click on a grip tells the host"({ load, page, source, key, settle, message }) {
    const grid = "before\n\n| a | b | c |\n| --- | --- | --- |\n| 1 | 2 | 3 |\n| 4 | 5 | 6 |\n\nafter";
    await load(grid);
    await cell(page, 2, 1).hover(); await settle();
    const grip = kind => page.locator(".tablegrip." + kind);
    assert.ok((await grip("row").boundingBox()).x < (await page.locator(".tablewrap table").boundingBox()).x, "the row grip sits at the row's left");
    await grip("row").click(); await settle();
    assert.equal(await page.locator(".tablewrap .picked").count(), 3, "the whole row is highlighted");
    await key("Delete");
    assert.equal(await source(), grid.replace("| 4 | 5 | 6 |\n", "").replace("| 1 | 2 | 3 |\n\n", "| 1 | 2 | 3 |\n\n").replace("| 1 | 2 | 3 |\n\nafter", "| 1 | 2 | 3 |\n\nafter"));
    await key("ControlOrMeta+z");
    assert.equal(await source(), grid, "one undo brings the row back");
    // Dragging the first column's grip past the last column moves it there.
    await cell(page, 1, 0).hover(); await settle();
    const from = await grip("column").boundingBox(), last = await cell(page, 1, 2).boundingBox();
    await page.mouse.move(from.x + from.width / 2, from.y + from.height / 2); await page.mouse.down();
    await page.mouse.move(last.x + last.width - 4, from.y + 3, { steps: 6 }); await page.mouse.up(); await settle();
    assert.equal(await source(), grid.replace("| a | b | c |", "| b | c | a |").replace("| 1 | 2 | 3 |", "| 2 | 3 | 1 |").replace("| 4 | 5 | 6 |", "| 5 | 6 | 4 |"));
    await key("ControlOrMeta+z");
    // The host learns that the pointer is on a column grip.
    await cell(page, 1, 1).hover(); await settle();
    await grip("column").click({ button: "right" }); await settle();
    assert.equal((await message("context")).tableLine, "column");
  },
  async "the add row strip under a table is fully drawn, with its icon"({ load, page, settle }) {
    await load("Before.\n\n| a | b |\n|---|---|\n| 1 | 2 |\n\nAfter.");
    await page.locator(".tablewrap").hover(); await settle();
    const add = page.locator(".tableadd.row");
    assert.equal(await add.textContent(), "+");
    const hit = await page.evaluate(() => {
      const node = document.querySelector(".tableadd.row"), box = node.getBoundingClientRect();
      const at = document.elementFromPoint(box.left + box.width / 2, box.top + box.height / 2);
      return { reachable: at === node || node.contains(at), box: { top: box.top, bottom: box.bottom } };
    });
    assert.equal(hit.reachable, true, "the whole strip and its icon are visible: " + JSON.stringify(hit.box));
    const wrap = await page.locator(".tablewrap").boundingBox();
    assert.ok(hit.box.bottom <= wrap.y + wrap.height + 0.5, "it stays inside the table's box");
  },
});
