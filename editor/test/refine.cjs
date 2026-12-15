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
});
