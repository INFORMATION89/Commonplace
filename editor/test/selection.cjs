// Pick points from actual glyphs, independently of CodeMirror's height map.
const { chromium } = require("playwright");
const { readFileSync } = require("node:fs");
const assert = require("node:assert/strict");
const html = readFileSync(process.env.W1_HTML || "dist/index.html", "utf8");
const example = [
  "# Writing sample", "A short line", "## Heading one", "- An item",
  "### Another heading", "> A quotation", "## Last heading",
  "Start **bold letters** with *emphasis* and `code` " + "wrapped words ".repeat(9),
  "Next paragraph", "Last paragraph",
].join("\n");
const settle = page => page.evaluate(() => new Promise(resolve =>
  requestAnimationFrame(() => requestAnimationFrame(() => resolve()))));
async function positions(page) {
  return page.evaluate(() => {
    const rows = [];
    for (const [line, el] of [...document.querySelectorAll(".cm-line")].entries()) {
      const walker = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
      let offset = 0;
      for (let n; (n = walker.nextNode()); offset += n.length) {
        if (n.parentElement.closest(".bullet")) continue;
        for (let i = 0; i < n.length; i++) {
          if (!n.data[i].trim()) continue;
          const r = new Range();
          r.setStart(n, i);
          r.setEnd(n, i + 1);
          const rect = r.getBoundingClientRect();
          const y = rect.top + rect.height / 2;
          const last = rows.at(-1);
          if (!last || last.line !== line || Math.abs(last.y - y) > rect.height / 2)
            rows.push({line, y, points:[]});
          rows.at(-1).points.push({line, offset:offset+i, x:rect.left+rect.width/4, y});
        }
      }
    }
    return rows;
  });
}
async function endpoint(page, which = "focus") {
  return page.evaluate(which => {
    const sel = window.getSelection(), node = sel[which+"Node"];
    const el = (node.nodeType === Node.TEXT_NODE ? node.parentElement : node).closest(".cm-line");
    const range = new Range();
    range.setStart(el, 0);
    range.setEnd(node, sel[which+"Offset"]);
    return {line:[...document.querySelectorAll(".cm-line")].indexOf(el), offset:range.toString().length};
  }, which);
}
const where = ({line,offset}) => ({line,offset});
(async () => {
  const browser = await chromium.launch({executablePath:process.env.CHROMIUM || "/usr/bin/chromium"});
  try {
    for (const [width, size, colorScheme, reducedMotion] of [
      [1070,16,"light","no-preference"], [460,19,"dark","reduce"],
    ]) {
      const page = await browser.newPage({offline:true,viewport:{width,height:1200},colorScheme,reducedMotion});
      const errors = [];
      page.on("pageerror", error => errors.push(error.message));
      page.setDefaultTimeout(3000);
      await page.setContent(html);
      await page.locator(".cm-content").waitFor();
      await page.evaluate(size => document.documentElement.style.fontSize = size + "px",size);
      await page.keyboard.press("ControlOrMeta+a");
      await page.keyboard.insertText(example);
      await page.evaluate(() => document.querySelector(".cm-scroller").scrollTop = 0);
      await settle(page);
      const appearance = await page.evaluate(() => ({
        paper: getComputedStyle(document.body).backgroundColor,
        drawn: !!document.querySelector(".cm-cursorLayer"),
      }));
      assert.equal(appearance.drawn, reducedMotion !== "reduce");
      assert.equal(appearance.paper, colorScheme === "dark" ? "rgb(32, 37, 36)" : "rgb(251, 250, 245)");
      const rows = await positions(page);
      assert.ok(rows.length > example.split("\n").length);
      const point = row => row.points[Math.floor(row.points.length/2)];
      for (const row of rows) {
        for (const p of [row.points[0],point(row),row.points.at(-1)]) {
          await page.mouse.click(p.x,p.y);
          assert.deepEqual(await endpoint(page),where(p), "click at "+JSON.stringify(p));
        }
      }
      const tools = page.locator("#tools");
      const start = point(rows[3]), end = point(rows.at(-3));
      for (const [a,b] of [[start,end],[end,start]]) {
        await page.mouse.move(a.x,a.y);
        await page.mouse.down();
        await page.mouse.move(b.x,b.y,{steps:15});
        await settle(page);
        assert.equal(await tools.isVisible(),false);
        assert.deepEqual(await endpoint(page,"anchor"),where(a));
        assert.deepEqual(await endpoint(page),where(b));
        await page.mouse.up();
        await tools.waitFor({state:"visible"});
        const box = await tools.boundingBox();
        assert.ok(box.y+box.height <= Math.min(a.y,b.y) || box.y >= Math.max(a.y,b.y));
      }
      await page.mouse.click(start.x,start.y);
      await page.keyboard.down("Shift");
      for (let i = 0; i < 3; i++) {
        await page.keyboard.press("ArrowRight");
        await settle(page);
        assert.equal(await tools.isVisible(),false);
      }
      await page.keyboard.up("Shift");
      await tools.waitFor({state:"visible"});
      assert.deepEqual(await endpoint(page,"anchor"),where(start));
      for (const down of [true,false]) {
        const path = down ? rows : [...rows].reverse();
        const first = path[0].points[1];
        await page.mouse.click(first.x,first.y);
        for (const row of path.slice(1)) {
          await page.keyboard.press(down ? "ArrowDown" : "ArrowUp");
          const pos = await endpoint(page);
          assert.equal(pos.line,row.line);
          assert.ok(pos.offset >= row.points[0].offset - 1 && pos.offset <= row.points.at(-1).offset + 1,
            "vertical step missed wrapped row " + JSON.stringify(pos));
        }
      }
      assert.deepEqual(errors,[]);
      console.log("Selection passed",width,rows.length,"visual rows");
      await page.close();
    }
  } finally { await browser.close(); }
})().catch(e=>{console.error(e);process.exitCode=1});
