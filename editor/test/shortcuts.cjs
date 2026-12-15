// Interact with the built document. Clipboard events carry private test data
// so these checks never read or replace the user's system clipboard.
const { chromium } = require("playwright");
const { readFileSync } = require("node:fs");
const assert = require("node:assert/strict");

(async () => {
  const browser = await chromium.launch({ executablePath: process.env.CHROMIUM || "/usr/bin/chromium" });
  try {
    const page = await browser.newPage({ offline: true, viewport: { width: 730, height: 680 } });
    page.setDefaultTimeout(3000);
    const errors = [];
    page.on("pageerror", error => errors.push(error.message));
    await page.setContent(readFileSync(process.env.W1_HTML || "dist/index.html", "utf8"));
    const content = page.locator(".cm-content");
    const press = key => page.keyboard.press(key);
    const selection = () => page.evaluate(() => getSelection().toString());
    const text = () => content.innerText();
    const mac = process.platform === "darwin";
    const redo = mac ? "Meta+Shift+z" : "Control+y";
    async function replace(value) {
      await press("ControlOrMeta+a");
      await page.keyboard.insertText(value);
    }
    async function checkSource(value) {
      for (const raw of [true, false]) {
        await page.click("#options");
        await page.click("#source");
        if (raw) assert.equal(await text(), value);
      }
    }
    async function clipboard(action, value) {
      return content.evaluate((el, {action, value}) => {
        const data = new DataTransfer();
        if (value) data.setData("text/plain", value);
        el.dispatchEvent(new ClipboardEvent(action, {clipboardData:data, bubbles:true, cancelable:true}));
        return data.getData("text/plain");
      }, {action, value});
    }
    await content.waitFor();
    if (mac) {
      await replace("keep\nalpha beta");
      await press("Meta+ArrowLeft");
      await press("Alt+Shift+ArrowRight");
      assert.equal(await selection(), "alpha");
      await press("Meta+ArrowRight");
      await press("Alt+Shift+ArrowLeft");
      assert.equal(await selection(), "beta");
      await press("Meta+ArrowRight");
      await press("Alt+Backspace");
      assert.equal(await text(), "keep\nalpha ");
      await press("Meta+Backspace");
      assert.equal(await page.locator(".cm-line").last().innerText().then(s => s.trim()), "");
      assert.equal(await page.locator(".cm-line").first().innerText(), "keep");
      await replace("keep\n" + "wrapped words ".repeat(11) + "end");
      await press("Meta+Shift+ArrowLeft");
      const tail = await selection(), full = await text();
      assert.ok(tail.endsWith("end") && tail.length < full.length - "keep\n".length);
      await press("ArrowRight");
      await press("Meta+Backspace");
      assert.equal(await text(), full.slice(0, -tail.length));
      await press("Meta+z");
      assert.equal(await text(), full);
      await press(redo);
      assert.equal(await text(), full.slice(0, -tail.length));
      await replace("a **two words**");
      await press("Alt+Backspace");
      await checkSource("a **two** ");
      await replace("a **word**");
      await press("ArrowLeft");
      await press("ArrowLeft");
      await press("Meta+Backspace");
      await checkSource("d");
    }
    await replace("copy me");
    await press("ControlOrMeta+a");
    assert.equal(await selection(), "copy me");
    assert.equal(await clipboard("copy"), "copy me");
    assert.equal(await clipboard("cut"), "copy me");
    assert.equal((await text()).trim(), "");
    await clipboard("paste", "word");
    await press("ControlOrMeta+a");
    await press("ControlOrMeta+i");
    const tool = name => page.locator("#tools").getByRole("button", { name, exact:true });
    await tool("Inline code").click();
    await tool("Inline code").waitFor();
    assert.equal(await tool("Inline code").getAttribute("aria-pressed"), "true");
    assert.ok(await tool("Italic").isDisabled());
    for (let i = 0; i < 6; i++) await press("ControlOrMeta+i");
    assert.equal(await selection(), "word");
    await checkSource("`word`");
    await press("ControlOrMeta+z");
    await checkSource("*word*");
    await press(redo);
    await checkSource("`word`");
    await press("ControlOrMeta+a");
    await press("Backspace");
    await page.keyboard.type("/heding");
    const first = page.locator("#results .current");
    assert.equal(await first.innerText(), "Heading");
    await press("Enter");
    await page.keyboard.type("Shore");
    await checkSource("## Shore");
    await press("ControlOrMeta+/");
    await page.fill("#filter", "list");
    await press("ArrowDown");
    assert.equal(await first.innerText(), "Numbered list");
    await press("ArrowUp");
    assert.equal(await first.innerText(), "Bullet list");
    await page.fill("#filter", "STRONG");
    assert.equal(await first.innerText(), "Bold");
    await press("Escape");
    assert.equal(await text(), "Shore");
    for (const [label, prefix] of [
      ["Heading", "## "], ["Quote", "> "], ["Bullet list", "- "], ["Numbered list", "1. "],
    ]) {
      await replace("first\nsecond");
      await press("ControlOrMeta+a");
      for (let i = 0; i < 4; i++) {
        await tool(label).click();
        const mark = i % 2 === 0 ? prefix : "";
        await checkSource(mark + "first\n" + mark + "second");
      }
    }
    await replace("## first\nsecond");
    await press("ControlOrMeta+a");
    await tool("Heading").waitFor();
    assert.equal(await tool("Heading").getAttribute("aria-pressed"), "mixed");
    await tool("Heading").click();
    await checkSource("## first\n## second");
    await tool("Paragraph").click();
    await checkSource("first\nsecond");
    assert.deepEqual(errors, []);
    console.log("Commands, clipboard, format history and " + (mac ? "Mac shortcuts" : "shared shortcuts") + " passed");
  } finally {
    await browser.close();
  }
})().catch(error => { console.error(error); process.exitCode = 1; });
