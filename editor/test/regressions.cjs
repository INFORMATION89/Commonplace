// Exercise the built artifact through browser APIs, without editor internals.
const { chromium } = require("playwright");
const { readFileSync } = require("node:fs");
const assert = require("node:assert/strict");

(async () => {
  const browser = await chromium.launch({ executablePath: process.env.CHROMIUM || "/usr/bin/chromium" });
  try {
    const page = await browser.newPage({ offline: true, viewport: { width: 900, height: 610 } });
    page.setDefaultTimeout(5000);
    const errors = [];
    page.on("pageerror", error => errors.push(error.message));
    page.on("request", request => errors.push(request.url()));
    await page.setContent(readFileSync("dist/index.html", "utf8"));
    const content = page.locator(".cm-content");
    const press = key => page.keyboard.press(key);
    const settle = () => page.evaluate(() => new Promise(resolve =>
      requestAnimationFrame(() => requestAnimationFrame(() => resolve()))));
    async function source() {
      await page.click("#options");
      await page.click("#source");
      await settle();
    }
    async function paste(text) {
      await content.evaluate((node, value) => {
        const data = new DataTransfer();
        data.setData("text/plain", value);
        node.dispatchEvent(new ClipboardEvent("paste", { clipboardData: data, bubbles: true, cancelable: true }));
      }, text);
      await settle();
    }

    // The toolbar must stay mounted when Tab moves focus off the editor.
    await page.getByRole("textbox", {name:"Practice note"}).waitFor();
    // Even a local Markdown file must never reach CodeMirror's file importer.
    const dropped = await content.evaluate(node => {
      const dataTransfer = new DataTransfer();
      dataTransfer.items.add(new File(["sample"], "practice.md", {type:"text/markdown"}));
      let reachedEditor = false;
      const observe = () => { reachedEditor = true; };
      node.addEventListener("drop", observe, true);
      const event = new DragEvent("drop", {dataTransfer, bubbles:true, cancelable:true});
      node.dispatchEvent(event);
      node.removeEventListener("drop", observe, true);
      return {reachedEditor, canceled:event.defaultPrevented};
    });
    assert.deepEqual(dropped, {reachedEditor:false, canceled:true});
    await press("ControlOrMeta+Home");
    await press("Shift+ArrowRight");
    await page.waitForSelector("#tools:visible");
    assert.equal(await page.evaluate(() => getSelection().toString()), "A");
    await press("Tab");
    await settle();
    assert.ok(await page.getByRole("button", {name:"Bold"}).evaluate(node => node === document.activeElement));
    await press("Escape");
    await settle();
    assert.ok(await page.isHidden("#tools"));
    assert.ok(await content.evaluate(node => document.activeElement === node));
    await page.getByRole("button", {name:"Formatting",exact:true}).focus();
    await press("Enter");
    await settle();
    assert.ok(await page.getByRole("button", {name:"Bold"}).evaluate(node => node === document.activeElement));
    await press("Escape");
    await source();
    await press("ControlOrMeta+a");
    await paste("**left** and *right*");
    await press("Home");
    for (let i = 0; i < 4; i++) await press("ArrowRight");
    for (let i = 0; i < 12; i++) await press("Shift+ArrowRight");
    await source();
    await paste("文");
    await source();
    assert.equal(await content.innerText(), "le文ght");
    await press("ControlOrMeta+z");
    assert.equal(await content.innerText(), "**left** and *right*");
    await press(process.platform === "darwin" ? "Meta+Shift+z" : "Control+y");
    assert.equal(await content.innerText(), "le文ght");

    await press("ControlOrMeta+a");
    await paste("**left middle right**");
    await press("Home");
    for (let i = 0; i < 7; i++) await press("ArrowRight");
    for (let i = 0; i < 6; i++) await press("Shift+ArrowRight");
    await source();
    await press("ControlOrMeta+b");
    await source();
    assert.equal(await content.innerText(), "**left** middle **right**");
    await press("ControlOrMeta+a");
    await paste("**word**");
    await source();
    await press("ControlOrMeta+a");
    await press("ControlOrMeta+b");
    await source();
    assert.equal(await content.innerText(), "word");
    await press("ControlOrMeta+a");
    const paragraphs = Array.from({length: 90}, (_, i) =>
      "Paragraph " + i + " — **a sheltered bay** in the morning sunlight.");
    await paste(paragraphs.join("\n\n"));
    await source();
    const target = page.getByText("Paragraph 44 —", { exact: false }).last();
    await page.locator(".cm-scroller").evaluate(node => node.scrollTop = node.scrollHeight / 2 - 180);
    await settle();
    await target.waitFor();
    await target.evaluate(node => node.scrollIntoView({block:"center"}));
    await settle();
    const before = await target.boundingBox();
    await source();
    await source();
    const after = await target.boundingBox();
    assert.ok(after && Math.abs(before.y - after.y) < before.height, "logical scroll anchor changed");
    await target.dblclick({position:{x:24,y:12}});
    const selection = () => page.evaluate(() => getSelection().toString());
    const selected = await selection();
    assert.ok(selected.length);
    for (const width of [320, 1240]) {
      await page.setViewportSize({width, height:610});
      await settle();
      assert.equal(await selection(), selected);
      assert.ok(await page.evaluate(() => document.body.scrollWidth <= innerWidth));
    }
    await source();
    await press("ControlOrMeta+a");
    const copied = await content.evaluate(node => {
      const data = new DataTransfer();
      node.dispatchEvent(new ClipboardEvent("copy", {clipboardData:data, bubbles:true, cancelable:true}));
      return data.getData("text/plain");
    });
    assert.equal(copied, paragraphs.join("\n\n"));
    assert.deepEqual(errors, []);
    console.log("Clipboard, source history, scroll, resize and content checks passed");
  } finally {
    await browser.close();
  }
})().catch(error => { console.error(error); process.exitCode = 1; });
