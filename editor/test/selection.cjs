// Pick points from actual glyphs, independently of CodeMirror's height map.
// Headless pointer input is simulated; mac/Checks.swift repeats the key drags
// in a foreground WebKit window.
const assert = require("node:assert/strict");
const { open } = require("./harness.cjs");
const example = [
  "# Writing sample", "A short line", "## Heading one", "- An item", "  1. A nested item that is numbered",
  "### Another heading", "> A quotation", "## Last heading", "- [ ] A task",
  "Start **bold letters** with *emphasis* and `code` and [a link](https://example.com) " + "wrapped words ".repeat(9),
  "Next paragraph", "Last paragraph",
].join("\n");

const positions = page => page.evaluate(() => {
  const rows = [];
  for (const [line, el] of [...document.querySelectorAll(".cm-line")].entries()) {
    const walker = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
    let offset = 0;
    for (let n; (n = walker.nextNode()); offset += n.length) {
      if (n.parentElement.closest(".marker")) continue;
      for (let i = 0; i < n.length; i++) {
        if (!n.data[i].trim()) continue;
        const r = new Range();
        r.setStart(n, i);
        r.setEnd(n, i + 1);
        const rect = r.getBoundingClientRect(), y = rect.top + rect.height / 2, last = rows.at(-1);
        if (!last || last.line !== line || Math.abs(last.y - y) > rect.height / 2) rows.push({ line, y, points: [] });
        rows.at(-1).points.push({ line, offset: offset + i, x: rect.left + rect.width / 4, y });
      }
    }
  }
  return rows;
});
const endpoint = (page, which = "focus") => page.evaluate(which => {
  const sel = window.getSelection(), node = sel[which + "Node"];
  const el = (node.nodeType === Node.TEXT_NODE ? node.parentElement : node).closest(".cm-line"), range = new Range();
  range.setStart(el, 0);
  range.setEnd(node, sel[which + "Offset"]);
  return { line: [...document.querySelectorAll(".cm-line")].indexOf(el), offset: range.toString().length };
}, which);
const where = ({ line, offset }) => ({ line, offset });

(async () => {
  for (const [width, colorScheme, reducedMotion] of [[1070, "light", "no-preference"], [460, "dark", "reduce"]]) {
    const { browser, page, errors, load, settle, message } = await open({ viewport: { width, height: 1200 }, colorScheme, reducedMotion });
    try {
      await load(example);
      await page.evaluate(() => scrollTo(0, 0));
      await settle();
      assert.equal(await page.evaluate(() => !!document.querySelector(".cm-cursorLayer")), reducedMotion !== "reduce");
      const rows = await positions(page);
      assert.ok(rows.length > example.split("\n").length);
      const point = row => row.points[Math.floor(row.points.length / 2)];
      for (const row of rows) for (const p of [row.points[0], point(row), row.points.at(-1)]) {
        await page.mouse.click(p.x, p.y);
        assert.deepEqual(await endpoint(page), where(p), "click at " + JSON.stringify(p));
      }
      const tools = async () => !!(await message("tools"))?.rect;
      const start = point(rows[3]), end = point(rows.at(-3));
      for (const [a, b] of [[start, end], [end, start]]) {
        await page.mouse.move(a.x, a.y);
        await page.mouse.down();
        await page.mouse.move(b.x, b.y, { steps: 15 });
        await settle();
        assert.equal(await tools(), false, "controls wait for the end of the drag");
        assert.deepEqual(await endpoint(page, "anchor"), where(a));
        assert.deepEqual(await endpoint(page), where(b));
        if (reducedMotion !== "reduce") {
          // Bands start at the text, never in the margin, and no band is drawn past the last row.
          const bands = await page.evaluate(() => [...document.querySelectorAll(".cm-selectionBackground")].map(node => node.getBoundingClientRect()).map(({ left, right, bottom }) => ({ left, right, bottom })));
          const column = await page.evaluate(() => { const line = document.querySelectorAll(".cm-line")[1], style = getComputedStyle(line), box = line.getBoundingClientRect(); return [box.left + parseFloat(style.paddingLeft), box.right - parseFloat(style.paddingRight)]; });
          for (const band of bands) assert.ok(band.left >= column[0] - 1 && band.right <= column[1] + 1, JSON.stringify([band, column]));
        }
        await page.mouse.up();
        await settle();
        assert.equal(await tools(), true);
      }
      await page.mouse.click(start.x, start.y);
      await page.keyboard.down("Shift");
      for (let i = 0; i < 3; i++) {
        await page.keyboard.press("ArrowRight");
        await settle();
        assert.equal(await tools(), false);
      }
      await page.keyboard.up("Shift");
      await settle();
      assert.equal(await tools(), true);
      assert.deepEqual(await endpoint(page, "anchor"), where(start));
      for (const down of [true, false]) {
        const path = down ? rows : [...rows].reverse(), first = path[0].points[1];
        await page.mouse.click(first.x, first.y);
        for (const row of path.slice(1)) {
          await page.keyboard.press(down ? "ArrowDown" : "ArrowUp");
          const pos = await endpoint(page);
          assert.equal(pos.line, row.line);
          assert.ok(pos.offset >= row.points[0].offset - 1 && pos.offset <= row.points.at(-1).offset + 1, "vertical step missed wrapped row " + JSON.stringify([pos, row.line]));
        }
      }
      assert.deepEqual(errors, []);
      console.log("✓ selection", width, colorScheme, rows.length, "visual rows");
    } finally { await browser.close(); }
  }
})().catch(error => { console.error(error); process.exitCode = 1; });
