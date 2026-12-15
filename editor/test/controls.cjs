// Exercise DOM controls with a synthetic selection, independently of CodeMirror.
const { chromium } = require("playwright");
const { readFileSync } = require("node:fs");
const assert = require("node:assert/strict");
const { createHash } = require("node:crypto");
const read = name => readFileSync("src/" + name, "utf8");
(async () => {
  const browser = await chromium.launch({ executablePath: process.env.CHROMIUM || "/usr/bin/chromium" });
  try {
    for (const mobile of [false, true]) {
      const page = await browser.newPage({
        viewport: mobile ? { width: 375, height: 530 } : { width: 1200, height: 800 },
        hasTouch: mobile, reducedMotion: mobile ? "reduce" : "no-preference",
      });
      const js = read("interaction.mjs").replaceAll("export ", "") +
        read("controls.mjs").replace(/^import .*;/, "").replace("export ", "") + `
        const refresh = () => ui.position({
          selection: { top: 160, bottom: 186, left: 100, right: 140 },
          empty: true, active: () => false, enabled: () => true, focused: true,
        });
        const ui = controls({
          commands: [{label:"Bold",short:"B"},{label:"Italic",short:"I"}],
          refresh, run: (command, range) => window.result = [command.label, range],
          focus() {}, toggleSource() { window.raw = !window.raw; return window.raw; }
        });
        window.ui = ui;
      `;
      const hash = createHash("sha256").update(js).digest("base64");
      await page.setContent(read("index.html").replace("HASH", hash)
        .replace("/*CSS*/", () => read("writing.css")).replace("/*JS*/", () => js));
      page.setDefaultTimeout(2500);
      const click = id => mobile ? page.tap(id) : page.click(id);
      await click("#format");
      await click("#tools button:first-child");
      assert.deepEqual(await page.evaluate(() => window.result), ["Bold", null]);
      await click("#commands");
      await page.fill("#filter", "ita");
      await page.keyboard.press("Enter");
      assert.deepEqual(await page.evaluate(() => window.result), ["Italic", null]);
      await click("#options");
      await page.selectOption("#width", "50ch");
      await click("#source");
      assert.ok(await page.evaluate(() => window.raw));
      await click("#options");
      await click("#source");
      await page.evaluate(() => window.ui.slash("/", { emptyParagraph: true }, { from: 0, to: 1 }));
      await page.keyboard.press("Escape");
      assert.ok(await page.isHidden("#palette"));
      assert.deepEqual(await page.evaluate(() => window.result), ["Italic", null]);
      await page.close();
    }
  } finally { await browser.close(); }
})().catch(error => { console.error(error); process.exitCode = 1; });
