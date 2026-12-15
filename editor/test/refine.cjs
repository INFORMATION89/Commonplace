// Reading position and caret motion during ordinary use.
const assert = require("node:assert/strict");
const { suite } = require("./harness.cjs");
const note = Array.from({ length: 80 }, (_, i) => `Paragraph ${i} ` + "lorem ipsum dolor sit amet ".repeat(12)).join("\n\n");
// Text of the line that crosses the top edge of the window, and where it starts.
const firstLine = page => page.evaluate(() => {
  const line = [...document.querySelectorAll(".cm-line")].find(l => l.textContent && l.getBoundingClientRect().bottom > 0);
  return { text: line.textContent.slice(0, 14), top: line.getBoundingClientRect().top };
});

suite({
  async "changing the font keeps the line at the top edge exactly where it was"({ load, call, page, settle }) {
    await load(note);
    await page.evaluate(() => scrollTo(0, 1237)); await settle();
    const before = await firstLine(page);
    assert.ok(before.top < -5 && before.top > -40, "starts partly above the window");
    await call("style", { scope: "document", role: "body", property: "family", value: "serif" });
    const after = await firstLine(page);
    assert.equal(after.text, before.text);
    assert.ok(Math.abs(after.top - before.top) < 1, `moved ${after.top - before.top}px`);
  },
  async "returning focus to the page after a style change does not scroll it"({ load, call, page, settle }) {
    await load(note);
    await page.evaluate(() => scrollTo(0, 1500)); await settle();
    const before = await page.evaluate(() => scrollY);
    await call("style", { scope: "document", property: "density", value: "compact" });
    await call("focus");
    const after = await firstLine(page);
    assert.ok(after.top > -200);
    assert.ok(Math.abs((await page.evaluate(() => scrollY)) - before) < 400, "no jump to the caret");
  },
  async "the caret glides while typing, deleting and moving, never while scrolling"({ load, page, key, settle }) {
    await load("Hello world, this is a line\n\nAnother paragraph");
    await page.click(".cm-content");
    await key("ControlOrMeta+End");
    await page.evaluate(() => {
      window.glides = [];
      const animate = Element.prototype.animate;
      Element.prototype.animate = function (...args) { if (this.classList.contains("cm-cursor")) window.glides.push(args[0][0].transform); return animate.apply(this, args); };
    });
    for (const letter of "abc") { await page.keyboard.type(letter); await settle(); }
    assert.equal(await page.evaluate(() => glides.length), 3, "one glide per typed letter");
    await key("Backspace");
    assert.equal(await page.evaluate(() => glides.length), 4, "and for deleting");
    await key("ArrowLeft");
    assert.equal(await page.evaluate(() => glides.length), 5, "and for arrow keys");
    assert.equal(await page.locator(".cm-cursor").count(), 1);
    await key("ControlOrMeta+Home");
    assert.equal(await page.evaluate(() => glides.length), 5, "a distant jump is immediate");
    await page.evaluate(() => scrollBy(0, 1)); await settle();
    assert.equal(await page.evaluate(() => glides.length), 5, "scrolling alone is not caret motion");
  },
  async "reduced motion never glides"({ load, page, key, settle }) {
    await page.emulateMedia({ reducedMotion: "reduce" });
    await load("Hello world");
    await page.click(".cm-content"); await key("ControlOrMeta+End");
    await page.evaluate(() => { window.glides = 0; const a = Element.prototype.animate; Element.prototype.animate = function (...x) { if (this.classList.contains("cm-cursor")) glides++; return a.apply(this, x); }; });
    await page.keyboard.type("abc"); await settle();
    assert.equal(await page.evaluate(() => glides), 0);
  },
  async "search closes with its button, Escape, Back and its own shortcut, and keeps focus"({ page, key, settle }) {
    // The browser and Android page, not the native Mac one.
    const web = await require("./harness.cjs").open({ native: false });
    const { page: p, key: k, settle: s } = web;
    await p.click(".cm-content"); await k("End");
    for (const [name, close] of [
      ["button", () => p.click("#findclose")],
      ["Escape", () => k("Escape")],
      ["Back", () => p.evaluate(() => window.commonplace.back())],
      ["shortcut", () => k("ControlOrMeta+f")],
    ]) {
      await k("ControlOrMeta+f");
      assert.equal(await p.locator("#find").isVisible(), true, name);
      assert.equal(await p.evaluate(() => document.activeElement.id), "query");
      await close(); await s();
      assert.equal(await p.locator("#find").isVisible(), false, name);
      assert.equal(await p.evaluate(() => !!document.activeElement.closest(".cm-content")), true, name + " returns to the text");
    }
    assert.equal(await p.evaluate(() => window.commonplace.back()), false, "nothing open: Back leaves");
    assert.deepEqual(web.errors, []);
    await web.browser.close();
  },
  async "a block is dragged by its handle into a new place as one undo step"({ load, page, settle, source, run }) {
    const original = "# Plan\n\nFirst idea.\n\nSecond idea.\n\n- a\n- b\n- c\n\nLast words.";
    await load(original);
    const line = text => page.locator(".cm-line", { hasText: text }).first();
    const box = await line("Second idea").boundingBox();
    await page.mouse.move(box.x + 40, box.y + box.height / 2);
    await settle();
    const handle = page.locator(".blockhandle");
    assert.equal(await handle.isVisible(), true);
    const before = await line("Second idea").boundingBox();
    const grip = await handle.boundingBox();
    const textLeft = await page.evaluate(() => { const l = document.querySelector(".cm-line"); return l.getBoundingClientRect().left + parseFloat(getComputedStyle(l).paddingLeft); });
    assert.ok(grip.x + grip.width <= textLeft, "handle sits in the margin, left of the text");
    const target = await line("Last words").boundingBox();
    await page.mouse.move(grip.x + 4, grip.y + 4);
    await page.mouse.down();
    await page.mouse.move(grip.x + 30, grip.y + 30, { steps: 4 });
    assert.equal(await page.locator(".dropline").isVisible(), true);
    await page.mouse.move(box.x + 60, target.y + target.height + 2, { steps: 6 });
    assert.equal(await line("Second idea").boundingBox().then(b => b.y), before.y, "text does not move while dragging");
    await page.mouse.up(); await settle();
    assert.equal(await source(), "# Plan\n\nFirst idea.\n\n- a\n- b\n- c\n\nLast words.\n\nSecond idea.");
    await run("undo");
    assert.equal(await source(), original, "one undo puts it back");
    await run("redo");
    assert.ok((await source()).endsWith("Second idea."));
  },
  async "Escape cancels a drag and nothing changes"({ load, page, settle, source, key }) {
    const original = "One.\n\nTwo.\n\nThree.";
    await load(original);
    const box = await page.locator(".cm-line", { hasText: "One." }).first().boundingBox();
    await page.mouse.move(box.x + 20, box.y + 8); await settle();
    const grip = await page.locator(".blockhandle").boundingBox();
    await page.mouse.move(grip.x + 4, grip.y + 4); await page.mouse.down();
    await page.mouse.move(box.x + 30, box.y + 120, { steps: 5 });
    assert.equal(await page.locator(".dropline").isVisible(), true);
    await key("Escape");
    assert.equal(await page.locator(".dropline").isVisible(), false);
    await page.mouse.up(); await settle();
    assert.equal(await source(), original);
  },
});
