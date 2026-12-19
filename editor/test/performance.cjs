// A report, not a pass/fail gate: what typing, moving, scrolling and searching
// cost in a note of 20, 200 and 800 sections (about 5k, 51k and 208k characters).
// Script milliseconds per action and bytes sent to the window, in desktop Chrome.
// Run: node test/performance.cjs [20,200,800]
const { open } = require("./harness.cjs");
const section = i => [`## Section ${i}`, `Some **bold** and *italic* words with a [link](https://example.com/${i}) and \`code\` near the harbor, repeated so the line wraps once or twice in the column of text ${i}.`,
  `- item one ${i}\n- item **two**\n  - nested\n- [ ] task`, `> quote ${i}`, ...(i % 10 === 0 ? ["| a | b |\n| - | - |\n| 1 | 2 |", "```js\nconst a = 1;\nconst b = 2;\n```"] : [])];
const make = count => Array.from({ length: count }, (_, i) => section(i).join("\n\n")).join("\n\n");

(async () => {
  for (const count of (process.argv[2] || "20,200,800").split(",").map(Number)) {
    const kit = await open(), { page, settle } = kit, text = make(count);
    await kit.load(text);
    await page.waitForTimeout(1500);
    await page.evaluate(() => {
      window.bytes = 0;
      const handler = window.webkit.messageHandlers.commonplace, post = handler.postMessage;
      handler.postMessage = message => { bytes += JSON.stringify(message).length; post(message); };
    });
    const cdp = await page.context().newCDPSession(page);
    await cdp.send("Performance.enable");
    const metrics = async () => Object.fromEntries((await cdp.send("Performance.getMetrics")).metrics.map(({ name, value }) => [name, value]));
    const rows = [];
    const measure = async (name, times, action) => {
      await page.evaluate(() => { bytes = 0; });
      const before = await metrics();
      for (let i = 0; i < times; i++) await action(i);
      await settle();
      const after = await metrics(), sent = await page.evaluate(() => bytes);
      rows.push(`${name.padEnd(24)} ${(((after.ScriptDuration - before.ScriptDuration) * 1000) / times).toFixed(1).padStart(6)} ms ${(sent / times / 1000).toFixed(1).padStart(7)} KB`);
    };
    await kit.call("goTo", { position: 0 });
    await page.locator(".cm-line", { hasText: "Some" }).first().click();
    await settle();
    await measure("typing", 40, async () => { await page.keyboard.type("x"); await settle(); });
    await measure("arrow key", 40, async () => { await page.keyboard.press("ArrowLeft"); await settle(); });
    await measure("scroll step", 40, async () => { await page.mouse.wheel(0, 60); await settle(); });
    await kit.call("goTo", { position: 0 });
    await kit.call("search", { text: "harbor" });
    await page.locator(".cm-line", { hasText: "Some" }).first().click();
    await measure("typing, search open", 15, async () => { await page.keyboard.type("y"); await settle(); });
    console.log(`\n${count} sections, ${text.length} characters\n${rows.join("\n")}`);
    if (kit.errors.length) console.log(kit.errors.slice(0, 2));
    await kit.browser.close();
  }
})();
