// The app's toolbar lies over the top of the page (EDITOR_HOST.md, `covered`):
// nothing the person is working on may end up under it.
const assert = require("node:assert/strict");
const { suite } = require("./harness.cjs");

const TOP = 52, ID = "11111111-1111-4111-8111-111111111111";
const lines = Array.from({ length: 200 }, (_, i) => i === 80 ? "## Far heading" : i === 120 ? "- [ ] A far task" : i === 150 ? "needle here" : "Line " + i);
const text = lines.join("\n");

async function start({ call, load, page, settle }) {
  await load(text);
  await call("covered", { top: TOP, left: 0, right: 0 });
  await page.focus(".cm-content");
  await settle();
}
const scrollY = page => page.evaluate(() => scrollY);
// The caret, and the box of the first line showing a string.
const caretBox = page => page.evaluate(() => {
  const node = getSelection().focusNode, range = new Range();
  range.setStart(node, getSelection().focusOffset);
  const at = range.getBoundingClientRect(), line = (node.nodeType === 3 ? node.parentElement : node).closest(".cm-line").getBoundingClientRect();
  return { top: at.height ? at.top : line.top, bottom: at.height ? at.bottom : line.bottom, height: innerHeight };
});
const lineBox = (page, needle) => page.evaluate(q => {
  const line = [...document.querySelectorAll(".cm-line")].find(node => node.textContent.includes(q));
  if (!line) return null;
  const box = line.getBoundingClientRect();
  return { top: box.top, bottom: box.bottom, height: innerHeight };
}, needle);
const inView = (box, what) => assert.ok(box && box.top >= TOP - 1 && box.bottom <= box.height, what + " " + JSON.stringify(box));

suite({
  async "nothing changes when the host never sends covered"({ load, page }) {
    await load(text);
    assert.equal(await page.evaluate(() => getComputedStyle(document.documentElement).getPropertyValue("--covered-top").trim()), "0px");
    assert.equal(await page.evaluate(() => getComputedStyle(document.querySelector("main")).marginLeft), "0px");
  },
  async "the title starts below the covered top, and a bad value counts as nothing"({ call, load, page }) {
    await load("One line");
    const before = await page.evaluate(() => document.querySelector("#heading input, #heading textarea, #heading").getBoundingClientRect().top + parseFloat(getComputedStyle(document.getElementById("heading")).paddingTop));
    assert.equal(await call("covered", { top: TOP }), true);
    const after = await page.evaluate(() => document.getElementById("heading").getBoundingClientRect().top + parseFloat(getComputedStyle(document.getElementById("heading")).paddingTop));
    assert.ok(Math.abs(after - before - TOP) < 1, before + " " + after);
    await call("covered", { top: -5, left: "wide" });
    assert.equal(await page.evaluate(() => getComputedStyle(document.documentElement).getPropertyValue("--covered-top").trim()), "0px");
  },
  async "a narrow Everyday title stays below the covered top"({ call, load, page }) {
    await load("One line");
    const padding = () => page.evaluate(() => {
      document.documentElement.setAttribute("data-everyday", "");
      document.querySelector("main").style.width = "400px";
      return parseFloat(getComputedStyle(document.getElementById("heading")).paddingTop);
    });
    const before = await padding();
    await call("covered", { top: TOP });
    assert.ok(Math.abs(await padding() - before - TOP) < 1);
  },
  async "the caret stays below the covered top while moving up and typing"(kit) {
    const { page, key, type } = kit;
    await start(kit);
    await key("ControlOrMeta+ArrowDown");
    for (let i = 0; i < 60; i++) await key("ArrowUp");
    inView(await caretBox(page), "arrowing up");
    // Scroll the caret under the toolbar, then type.
    const box = await caretBox(page);
    await page.evaluate(by => scrollBy(0, by), box.top - 10);
    await type("x");
    inView(await caretBox(page), "typing");
  },
  async "page keys move by what can be seen and keep the caret in view"(kit) {
    const { page, key } = kit;
    await start(kit);
    await key("ControlOrMeta+ArrowDown");
    const height = await page.evaluate(() => innerHeight);
    for (let i = 0; i < 4; i++) {
      const line = () => page.evaluate(() => { const node = getSelection().focusNode; return node.textContent; });
      const from = await scrollY(page), was = await line();
      await key("PageUp");
      inView(await caretBox(page), "PageUp " + i);
      const now = await line();
      assert.notEqual(now, was);
      assert.ok(from - await scrollY(page) <= height - TOP, "PageUp passed over covered lines");
    }
    for (let i = 0; i < 2; i++) { await key("PageDown"); inView(await caretBox(page), "PageDown " + i); }
    await key("Shift+PageUp");
    inView(await caretBox(page), "Shift+PageUp");
  },
  async "a heading jump and a find result land below the covered top"(kit) {
    const { call, page } = kit;
    await start(kit);
    await call("goTo", { index: 0 });
    inView(await lineBox(page, "Far heading"), "heading jump");
    await call("goTo", { position: text.indexOf("Line 30") });
    inView(await lineBox(page, "Line 30"), "jump upwards");
    await call("search", { text: "needle" });
    await call("hit", { index: 0 });
    const found = await lineBox(page, "needle here");
    inView(found, "find result");
    assert.ok(Math.abs((found.top + found.bottom) / 2 - (TOP + found.height) / 2) < 40, "centred in what can be seen " + JSON.stringify(found));
  },
  async "a popup over the selection is not placed under the toolbar"(kit) {
    const { page, settle, message, call } = kit;
    await start(kit);
    await call("goTo", { position: text.indexOf("Line 30") });
    // Put the selected line half under the toolbar.
    await page.keyboard.press("Shift+End");
    const box = await caretBox(page);
    await page.evaluate(by => scrollBy(0, by), box.top - TOP + 8);
    await settle();
    const tools = await message("tools");
    assert.ok(tools?.rect && tools.rect.top >= TOP, JSON.stringify(tools));
  },
}, { viewport: { width: 1100, height: 700 } });

// Notes that come from the app, as on the Mac.
suite({
  async "revealTask centres the task in what can be seen"({ call, page }) {
    const front = `---\ncommonplace: 1\nid: ${ID}\ncreated: 2026-07-17T12:00:00Z\n---\n\n`;
    await call("open", { session: "s1", id: ID, title: "Alpha", text: front + text, hash: "h1", looks: null, tasks: true });
    await call("covered", { top: TOP });
    const line = (front + text).split("\n").indexOf("- [ ] A far task");
    assert.equal(await call("revealTask", { session: "s1", line, text: "- [ ] A far task" }), "shown");
    const box = await lineBox(page, "A far task");
    inView(box, "revealTask");
    assert.ok(Math.abs((box.top + box.bottom) / 2 - (TOP + box.height) / 2) < 40, "centred in what can be seen " + JSON.stringify(box));
  },
  async "the reading place survives closing, opening and a change of covered height"({ call, page, settle }) {
    const front = `---\ncommonplace: 1\nid: ${ID}\ncreated: 2026-07-17T12:00:00Z\n---\n\n`;
    const note = { id: ID, title: "Alpha", text: front + text, hash: "h1", looks: null };
    await call("open", { session: "s1", ...note });
    await call("covered", { top: TOP });
    await page.evaluate(() => scrollTo(0, 1500));
    await settle();
    // The first line wholly below the toolbar, and where it is.
    const first = () => page.evaluate(top => {
      const line = [...document.querySelectorAll(".cm-line")].find(node => node.getBoundingClientRect().bottom > top);
      return { text: line.textContent, offset: line.getBoundingClientRect().top - top };
    }, TOP);
    const before = await first();
    const { place } = await call("take", { session: "s1" });
    assert.ok(Math.abs(place.top.offset) < 40, "offset is measured from the covered top " + JSON.stringify(place.top));
    await call("close", { session: "s1" });
    await call("open", { session: "s2", ...note, place });
    await settle();
    const after = await first();
    assert.equal(after.text, before.text);
    assert.ok(Math.abs(after.offset - before.offset) <= 2, before.offset + " " + after.offset);
    // Focus mode takes the cover away and gives it back.
    for (const top of [0, TOP]) {
      await call("covered", { top });
      const now = await page.evaluate(([cover, q]) => [...document.querySelectorAll(".cm-line")].find(n => n.textContent === q).getBoundingClientRect().top - cover, [top, before.text]);
      assert.ok(Math.abs(now - before.offset) <= 2, "covered " + top + ": " + before.offset + " " + now);
    }
  },
}, { library: true, viewport: { width: 1100, height: 700 } });
