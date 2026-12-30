// Reading position and caret motion during ordinary use.
const assert = require("node:assert/strict");
const { suite } = require("./harness.cjs");
const note = Array.from({ length: 80 }, (_, i) => `Paragraph ${i} ` + "lorem ipsum dolor sit amet ".repeat(12)).join("\n\n");
// Text of the line that crosses the top edge of the window, and where it starts.
const firstLine = page => page.evaluate(() => {
  const line = [...document.querySelectorAll(".cm-line")].find(l => l.textContent && l.getBoundingClientRect().bottom > 0);
  return { text: line.textContent.slice(0, 14), top: line.getBoundingClientRect().top };
});

// The first row of letters on screen: what a reader is looking at. Give it back
// as `mark` to find the same letters later.
// A glide that is still running moves the rows; measure where they come to rest.
const rested = page => page.evaluate(() => Promise.all(document.getAnimations().filter(a => a.constructor === Animation).map(a => a.finished.catch(() => 0))));
const firstText = async (page, mark = null) => { await rested(page); return page.evaluate(mark => {
  const range = document.createRange();
  for (const line of document.querySelectorAll(".cm-line")) {
    if (line.getBoundingClientRect().bottom <= 0) continue;
    const walker = document.createTreeWalker(line, NodeFilter.SHOW_TEXT);
    for (let node; (node = walker.nextNode());) for (const word of node.data.matchAll(/\S+/g)) {
      range.setStart(node, word.index); range.setEnd(node, word.index + 1);
      const box = range.getBoundingClientRect(), text = line.textContent.slice(0, 14) + "|" + word[0];
      if (mark ? text === mark.text : box.width && box.bottom > 0) return { text, top: box.top };
    }
  }
  return { text: "not on screen", top: NaN };
}, mark); };
const words = (name, count) => Array.from({ length: count }, (_, i) => name + i).join(" ");
const marked = Array.from({ length: 80 }, (_, i) => words(`p${i}w`, 55)).join("\n\n");
const giant = Array.from({ length: 10 }, (_, i) => words(`p${i}w`, 600)).join("\n\n");

const hoverZone = 56; // dragging.hoverZone in config.mjs
// A line's box, moved so that x + 20 to x + 40 lands in the margin beside its text, where the block handle answers.
const beside = async (page, locator) => {
  const box = await locator.boundingBox();
  const margin = await page.evaluate(() => { const line = document.querySelector("#heading"); return parseFloat(getComputedStyle(line).paddingLeft); });
  return { ...box, x: box.x + margin - hoverZone };
};
suite({
  async "changing the font keeps the line at the top edge exactly where it was"({ load, call, page, settle }) {
    await load(note);
    // Between two faces of like proportions: across others the letters stay put and the line box moves a pixel.
    await call("style", { scope: "document", role: "body", property: "family", value: "system" });
    await page.evaluate(() => scrollTo(0, 1237)); await settle();
    const before = await firstLine(page);
    assert.ok(before.top < -5 && before.top > -40, "starts partly above the window");
    await call("style", { scope: "document", role: "body", property: "family", value: "serif" });
    const after = await firstLine(page);
    assert.equal(after.text, before.text);
    assert.ok(Math.abs(after.top - before.top) < 1, `moved ${after.top - before.top}px`);
  },
  async "a style change keeps the reading place, and focus does not scroll"({ load, call, page, settle }) {
    await load(marked);
    await page.evaluate(() => scrollTo(0, 1500)); await settle();
    const before = await firstText(page);
    await call("style", { scope: "document", property: "lineSpacing", value: "tight" });
    const styled = await firstText(page, before);
    assert.equal(styled.text, before.text, "the same paragraph is at the top");
    assert.ok(Math.abs(styled.top - before.top) <= 2, `the paragraph moved ${styled.top - before.top}px`);
    const scrolled = await page.evaluate(() => scrollY);
    await call("focus");
    assert.equal(await page.evaluate(() => scrollY), scrolled, "focus does not scroll");
  },
  async "several style changes deep in a long note do not drift"({ load, call, page, settle }) {
    await load(marked);
    await page.evaluate(() => scrollTo(0, 6000)); await settle();
    const before = await firstText(page);
    for (const value of ["tight", "loose", "tight", "regular"]) {
      await call("style", { scope: "document", property: "lineSpacing", value });
      const now = await firstText(page, before);
      assert.equal(now.text, before.text, value);
      assert.ok(Math.abs(now.top - before.top) <= 2, value + ": " + (now.top - before.top));
    }
    await call("style", { scope: "application", property: "bodySize", value: 115 });
    await call("style", { scope: "application", property: "bodySize", value: 100 });
    assert.ok(Math.abs((await firstText(page, before)).top - before.top) <= 2);
    await page.evaluate(() => scrollTo(0, 0)); await settle();
    await call("style", { scope: "document", property: "lineSpacing", value: "loose" });
    assert.equal(await page.evaluate(() => scrollY), 0, "at the top it stays at the top");
  },
  async "the line being read holds in any typeface, in short and very long paragraphs"({ load, call, page, settle }) {
    // Installed fonts differ between systems, and so do the guessed heights.
    for (const text of [marked, giant]) for (const font of ["Verdana, 'DejaVu Sans'", "'Arial Narrow', 'Liberation Sans Narrow', serif"]) {
      const style = await page.addStyleTag({ content: `.cm-editor .cm-line { font-family: ${font} !important; }` });
      await call("style", { scope: "document", property: "lineSpacing", value: "regular" });
      await load(text);
      for (const y of [700, 1500, 2036, 3000, 4032]) {
        await page.evaluate(to => scrollTo(0, to), y); await settle();
        const before = await firstText(page);
        for (const value of ["tight", "loose", "regular"]) {
          await call("style", { scope: "document", property: "lineSpacing", value });
          const moved = (await firstText(page, before)).top - before.top;
          assert.ok(Math.abs(moved) <= 2, `${font} ${y} ${value}, ${before.text}: ${moved}`);
        }
      }
      await style.evaluate(node => node.remove());
    }
  },
  async "resizing the window keeps the reading place"({ load, page, settle }) {
    await load(marked);
    await page.evaluate(() => scrollTo(0, 4000)); await settle();
    const before = await firstText(page);
    for (const width of [520, 1100]) { await page.setViewportSize({ width, height: 800 }); await settle(); await settle(); }
    const after = await firstText(page, before);
    assert.equal(after.text, before.text);
    assert.ok(Math.abs(after.top - before.top) <= 2, `moved ${after.top - before.top}px`);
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
  async "a glide interrupted by the next key starts from where the caret is on screen"({ load, page, key, settle }) {
    await load("Hello world, this is a line");
    await page.click(".cm-content");
    await key("ControlOrMeta+End");
    await page.evaluate(() => {
      window.glides = [];
      const animate = Element.prototype.animate;
      // Freeze each glide half way, so the next key arrives mid-flight.
      Element.prototype.animate = function (...args) {
        const glide = animate.apply(this, args);
        if (this.classList.contains("cm-cursor")) { window.glides.push(parseFloat(args[0][0].transform.slice(10))); glide.pause(); glide.currentTime = args[1].duration / 2; }
        return glide;
      };
    });
    await page.keyboard.type("a"); await settle();
    await page.keyboard.type("b"); await settle();
    const [first, second] = await page.evaluate(() => glides);
    assert.ok(first < 0 && second < 0, "both glides run: " + [first, second]);
    assert.ok(Math.abs(second) > 1.2 * Math.abs(first), `second glide starts from the caret's shown place (${second} vs ${first})`);
  },
  async "search results follow the text after a pause, and are brought up to date before any use"({ load, call, page, state, settle, key }) {
    await load("alpha beta alpha\n\nend");
    await call("search", { text: "alpha" });
    assert.equal((await state()).search.hits.length, 2);
    await page.locator(".cm-line", { hasText: "end" }).first().click();
    await key("End");
    await page.keyboard.type(" alpha"); await settle();
    assert.equal((await state()).search.hits.length, 2, "not searched again at every key");
    assert.equal(await call("replace", { text: "Z" }), 3, "but replacing first looks again");
    await page.waitForTimeout(450);
    assert.equal((await state()).search.hits.length, 0);
    await page.keyboard.type(" Z"); await settle();
    await call("search", { text: "Z" });
    await page.keyboard.type(" Z"); await settle();
    await page.waitForTimeout(450);
    assert.equal((await state()).search.hits.length, 5, "and by itself after a pause");
  },
  async "a click on a result after an edit never acts on a different match"({ load, call, page, state, settle, source, key }) {
    await load("alpha beta alpha");
    await call("search", { text: "alpha" });
    await page.locator(".cm-line", { hasText: "alpha" }).first().click();
    await key("ControlOrMeta+Home");
    await page.keyboard.type("alpha "); await settle();
    assert.equal(await call("replace", { text: "Z", index: 0 }), 0, "the old first match is now the second");
    assert.equal(await source(), "alpha alpha beta alpha", "nothing was replaced");
    assert.equal((await state()).search.hits.length, 3, "the new list is shown");
    assert.equal(await call("replace", { text: "Z", index: 1 }), 1);
    assert.equal(await source(), "alpha Z beta alpha");
  },
  async "typing in the text sends nothing about the outline or the results"({ load, call, page, settle, key }) {
    await load("# One\n\nalpha\n\n## Two\n\nbeta alpha");
    await call("search", { text: "alpha" });
    await page.locator(".cm-line", { hasText: "beta" }).first().click();
    await page.waitForTimeout(450);
    await page.evaluate(() => { window.parts = []; const post = window.webkit.messageHandlers.commonplace.postMessage; window.webkit.messageHandlers.commonplace.postMessage = m => { if (m.type === "state") parts.push(...Object.keys(m.state)); post(m); }; });
    await key("End");
    await page.keyboard.type("xx"); await settle();
    const parts = await page.evaluate(() => parts);
    assert.ok(!parts.includes("outline"), "outline not sent: " + parts);
    assert.ok(!parts.includes("search"), "results not sent: " + parts);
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
  async "a block is dragged by its handle into a new place as one undo step, with a slot and a card"({ load, page, settle, source, run }) {
    const original = "# Plan\n\nFirst idea.\n\nSecond idea.\n\n- a\n- b\n- c\n\nLast words.";
    await load(original);
    const line = text => page.locator(".cm-line", { hasText: text }).first();
    const box = await beside(page, line("Second idea"));
    // The first move can meet the load's own queued scroll event, which puts the handle away; the next one shows it.
    await page.mouse.move(box.x + 30, box.y + box.height / 2 + 5); await settle();
    await page.mouse.move(box.x + 20, box.y + box.height / 2); await settle();
    await page.waitForSelector(".blockhandle[data-shown]");
    const grip = await page.locator(".blockhandle").boundingBox();
    const textLeft = await page.evaluate(() => { const l = document.querySelector(".cm-line"); return l.getBoundingClientRect().left + parseFloat(getComputedStyle(l).paddingLeft); });
    assert.ok(grip.x + grip.width <= textLeft, "handle sits in the margin, left of the text");
    const target = await beside(page, line("Last words"));
    await page.mouse.move(grip.x + 4, grip.y + 4);
    await page.mouse.down();
    await page.mouse.move(grip.x + 30, grip.y + 30, { steps: 4 });
    assert.equal(await page.locator(".dragcard").count(), 1, "a card shows the block");
    assert.equal(await page.locator(".blockhandle[data-shown]").count(), 0, "the handle is hidden while the block is carried");
    assert.match(await page.locator(".dragcard").textContent(), /Second idea/, "the card is the real block");
    assert.equal(await page.locator(".dropslot").count(), 1, "one slot is open");
    await page.mouse.move(box.x + 60, target.y + target.height + 40, { steps: 8 });
    await page.mouse.up(); await settle();
    await page.waitForFunction(() => !document.querySelector(".dragcard"));
    assert.equal(await page.locator(".dragcard, .dropslot").count(), 0, "card and slot are gone");
    assert.equal(await source(), "# Plan\n\nFirst idea.\n\n- a\n- b\n- c\n\nLast words.\n\nSecond idea.");
    await run("undo");
    assert.equal(await source(), original, "one undo puts it back");
    await run("redo");
    assert.ok((await source()).endsWith("Second idea."));
  },
  async "the card starts exactly where the block is, and the slot opens at the landing place"({ load, page, settle }) {
    await load("One.\n\nTwo.\n\nThree.\n\nFour.");
    const rect = async text => beside(page, page.locator(".cm-line", { hasText: text }).first());
    const two = await rect("Two."), four = await rect("Four.");
    await page.mouse.move(two.x + 20, two.y + 8); await page.waitForSelector(".blockhandle[data-shown]");
    const grip = await page.locator(".blockhandle").boundingBox();
    await page.mouse.move(grip.x + 4, grip.y + 4); await page.mouse.down();
    await page.mouse.move(grip.x + 4, grip.y + 8);
    const card = await page.locator(".dragcard").boundingBox();
    assert.ok(Math.abs(card.y - (two.y + 4)) <= 6, "lifted from where it was: " + card.y + " vs " + two.y);
    // Carry it down past Three. The slot opens before Four, a slot's height.
    await page.mouse.move(grip.x + 4, four.y + 2, { steps: 10 });
    await page.waitForFunction(() => !document.getAnimations().some(a => a.effect?.target?.parentNode?.classList.contains("cm-content")));
    const slot = await page.locator(".dropslot").boundingBox();
    // The slot is where the block will land: just above the next line, or after the last.
    const below = await page.evaluate(y => [...document.querySelector(".cm-editor").querySelectorAll(".cm-line")].map(l => l.getBoundingClientRect().top).filter(t => t >= y - 1), slot.y + slot.height);
    assert.ok(below.length === 0 || below[0] - (slot.y + slot.height) <= 40, "the slot is where it lands: " + JSON.stringify([slot, below.slice(0, 2)]));
    await page.mouse.up(); await settle();
    await page.waitForFunction(() => !document.querySelector(".dragcard"));
    const order = await page.evaluate(() => [...document.querySelector(".cm-editor").querySelectorAll(".cm-line")].map(l => l.textContent).filter(Boolean));
    assert.deepEqual(order, ["One.", "Three.", "Four.", "Two."], "dropped at the end");
  },
  async "a tiny movement, or dropping on its own place, changes nothing and leaves no undo step"({ load, page, settle, source, run }) {
    const original = "One.\n\nTwo.\n\nThree.";
    await load(original);
    await page.locator(".cm-line", { hasText: "Three." }).first().click();
    await page.keyboard.press("End"); await page.keyboard.type("x"); await settle();
    // What one undo does with the typing, before any drag.
    await run("undo"); await settle();
    const undone = await source();
    await run("redo"); await settle();
    const line = text => page.locator(".cm-line", { hasText: text }).first();
    const two = await beside(page, line("Two."));
    await page.mouse.move(two.x + 20, two.y + 8); await page.waitForSelector(".blockhandle[data-shown]");
    const grip = await page.locator(".blockhandle").boundingBox();
    // A twitch past the threshold, back where it started.
    await page.mouse.move(grip.x + 4, grip.y + 4); await page.mouse.down();
    await page.mouse.move(grip.x + 14, grip.y + 14, { steps: 3 });
    await page.mouse.move(grip.x + 4, grip.y + 4, { steps: 3 });
    assert.equal(await page.locator(".dropslot").count(), 1);
    await page.mouse.up(); await settle();
    assert.equal(await source(), original + "x");
    // Far away and back again.
    await page.mouse.move(two.x + 20, two.y + 8); await page.waitForSelector(".blockhandle[data-shown]");
    await page.mouse.move(grip.x + 4, grip.y + 4); await page.mouse.down();
    await page.mouse.move(grip.x + 4, grip.y + 120, { steps: 6 });
    await page.mouse.move(grip.x + 4, grip.y + 4, { steps: 6 });
    await page.mouse.up(); await settle();
    assert.equal(await source(), original + "x");
    await run("undo"); await settle();
    assert.equal(await source(), undone, "one undo takes back the typing: the drags left no step of their own");
  },
  async "every way of cancelling leaves the note as it was"({ load, page, settle, source, key }) {
    const original = "# Head\n\nOne.\n\n# Next\n\nTwo.\n\nThree.";
    for (const cancel of ["escape", "blur", "outside", "pointercancel"]) {
      await load(original);
      const head = await beside(page, page.locator(".cm-line", { hasText: "Head" }).first());
      await page.mouse.move(head.x + 20, head.y + 8); await page.waitForSelector(".blockhandle[data-shown]");
      const grip = await page.locator(".blockhandle").boundingBox();
      await page.mouse.move(grip.x + 4, grip.y + 4); await page.mouse.down();
      await page.mouse.move(grip.x + 4, grip.y + 150, { steps: 8 });
      assert.equal(await page.locator(".dragcard").count(), 1, cancel);
      if (cancel === "escape") await key("Escape");
      else if (cancel === "blur") await page.evaluate(() => window.dispatchEvent(new Event("blur")));
      else if (cancel === "outside") await page.mouse.move(-5, grip.y + 150);
      else await page.evaluate(() => document.querySelector(".blockhandle").dispatchEvent(new PointerEvent("pointercancel", { pointerId: 1, bubbles: true })));
      await page.mouse.up(); await settle();
      assert.equal(await source(), original, cancel);
      assert.equal(await page.locator(".dropslot").count(), 0, cancel + ": the slot is gone");
      await page.waitForFunction(() => !document.querySelector(".dragcard"));
    }
  },
  async "cancelling while scrolled far away keeps the reading place"({ load, page, settle, run, message, key }) {
    const filler = Array.from({ length: 60 }, (_, i) => "Paragraph " + i + " " + "lorem ipsum dolor ".repeat(8)).join("\n\n");
    const original = "# Top\n\nStart.\n\n# Rest\n\n" + filler;
    await load(original);
    await page.evaluate(() => scrollTo(0, 0)); await settle();
    const head = await beside(page, page.locator(".cm-line", { hasText: "Top" }).first());
    await page.mouse.move(head.x + 20, head.y + 8); await page.waitForSelector(".blockhandle[data-shown]");
    const grip = await page.locator(".blockhandle").boundingBox();
    await page.mouse.move(grip.x + 4, grip.y + 4); await page.mouse.down();
    await page.mouse.move(grip.x + 4, grip.y + 100, { steps: 4 });
    await page.evaluate(() => scrollTo(0, 2800)); await page.waitForFunction(() => scrollY > 2000); await settle();
    const reading = () => page.evaluate(() => { const l = [...document.querySelector(".cm-editor").querySelectorAll(".cm-line")].find(x => x.getBoundingClientRect().bottom > 10 && x.textContent.trim()); return [l.textContent.slice(0, 14), l.getBoundingClientRect().top]; });
    await page.waitForFunction(() => [...document.querySelector(".cm-editor").querySelectorAll(".cm-line")].some(l => l.getBoundingClientRect().bottom > 10 && l.textContent.trim()));
    await page.waitForFunction(() => !document.getAnimations().some(x => x.effect?.target?.parentNode?.classList.contains("cm-content")));
    const before = await reading();
    await key("Escape"); await settle();
    const after = await reading();
    // Not rounded: the page settles 0.125px higher, not growing with repeated cancels, and on some
    // line positions that alone crosses a rounding step.
    assert.equal(after[0], before[0]);
    assert.ok(Math.abs(after[1] - before[1]) < 1, "the line being read has not moved: " + before[1] + " to " + after[1]);
    await page.mouse.up();
    // The whole note, however much of it is drawn.
    await page.focus(".cm-content"); await key("ControlOrMeta+a"); await run("copyMarkdown");
    assert.equal((await message("copy")).text, original);
  },
  async "a pointer drop does not move the page to the caret, wherever the caret is"({ load, page, settle, source, key, run }) {
    await page.setViewportSize({ width: 1000, height: 700 });
    const paragraphs = Array.from({ length: 50 }, (_, i) => "Paragraph " + i + " " + "lorem ipsum dolor ".repeat(6));
    const original = paragraphs.join("\n\n");
    for (const caret of ["end", "start"]) {
      await load(original);
      await page.focus(".cm-content");
      await key(caret === "end" ? "ControlOrMeta+ArrowDown" : "ControlOrMeta+ArrowUp");
      await page.evaluate(() => scrollTo(0, 1500)); await settle();
      const line = await page.evaluate(() => { const l = [...document.querySelector(".cm-editor").querySelectorAll(".cm-line")].find(x => x.textContent.startsWith("Paragraph") && x.getBoundingClientRect().top > 150); return l.textContent.slice(0, 12); });
      const box = await beside(page, page.locator(".cm-line", { hasText: line }).first());
      await page.mouse.move(box.x + 30, box.y + 5); await page.mouse.move(box.x + 40, box.y + 8);
      await page.waitForSelector(".blockhandle[data-shown]");
      const grip = await page.locator(".blockhandle").boundingBox(), scrolled = await page.evaluate(() => scrollY);
      await page.mouse.move(grip.x + 4, grip.y + 4); await page.mouse.down();
      await page.mouse.move(grip.x + 4, grip.y + 200, { steps: 8 });
      await page.mouse.up(); await settle();
      await page.waitForFunction(() => !document.querySelector(".dragcard"));
      assert.ok(Math.abs(await page.evaluate(() => scrollY) - scrolled) <= 1, caret + ": the page stayed where it was: " + scrolled + " -> " + await page.evaluate(() => scrollY));
      const moved = await page.evaluate(text => { const l = [...document.querySelector(".cm-editor").querySelectorAll(".cm-line")].find(x => x.textContent.startsWith(text)); return l.getBoundingClientRect().top; }, line);
      assert.ok(moved > 0 && moved < 700, caret + ": the dropped block is in view where the slot was: " + moved);
      await run("undo");
    }
  },
  async "the card glides straight down onto the text, and lands within a pixel of it"({ load, page, settle }) {
    await load("One.\n\nTwo.\n\nThree.\n\nFour.");
    const two = await beside(page, page.locator(".cm-line", { hasText: "Two." }).first());
    await page.mouse.move(two.x + 30, two.y + 5); await page.mouse.move(two.x + 40, two.y + 8);
    await page.waitForSelector(".blockhandle[data-shown]");
    const grip = await page.locator(".blockhandle").boundingBox(), four = await beside(page, page.locator(".cm-line", { hasText: "Four." }).first());
    await page.mouse.move(grip.x + 4, grip.y + 4); await page.mouse.down();
    await page.mouse.move(grip.x + 4, four.y + 40, { steps: 8 }); await settle();
    await page.evaluate(() => { window.lefts = []; const tick = () => { const l = document.querySelector(".dragcard .cm-line"); if (l) { const r = document.createRange(); r.selectNodeContents(l); window.lefts.push(r.getBoundingClientRect().left); requestAnimationFrame(tick); } }; tick(); });
    await page.mouse.up(); await settle();
    await page.waitForFunction(() => !document.querySelector(".dragcard"));
    const lefts = await page.evaluate(() => window.lefts);
    const real = await page.evaluate(() => { const l = [...document.querySelector(".cm-editor").querySelectorAll(".cm-line")].find(x => x.textContent === "Two."), r = document.createRange(); r.selectNodeContents(l); return r.getBoundingClientRect().left; });
    assert.ok(lefts.length > 2, "the card was drawn while it settled");
    assert.ok(lefts.every(x => Math.abs(x - real) <= 1), "no sideways travel: " + lefts.map(Math.round) + " vs " + real);
  },
  async "E1 and E2: letting go above the top drops the block first, a cancel flies back and stays visible, and the card is small, see-through and caret-free"({ load, page, settle, source }) {
    const original = "One.\n\nTwo.\n\nThree.\n\nFour.";
    const grab = async text => {
      const box = await beside(page, page.locator(".cm-line", { hasText: text }).first());
      await page.mouse.move(box.x + 30, box.y + 5); await page.mouse.move(box.x + 40, box.y + 8);
      await page.waitForSelector(".blockhandle[data-shown]");
      const grip = await page.locator(".blockhandle").boundingBox();
      await page.mouse.move(grip.x + 4, grip.y + 4); await page.mouse.down();
      await page.mouse.move(grip.x + 4, grip.y + 60, { steps: 4 });
      return grip;
    };
    await load(original);
    const grip = await grab("Three.");
    const look = await page.evaluate(() => {
      const card = document.querySelector(".dragcard"), main = document.querySelector(".cm-editor:not(.dragcard .cm-editor)");
      const layers = [...main.querySelectorAll(":scope > .cm-scroller > :is(.cm-cursorLayer, .cm-selectionLayer)")];
      return { scale: new DOMMatrix(getComputedStyle(card).transform).a, opacity: +getComputedStyle(card).opacity, layers: layers.some(l => getComputedStyle(l).visibility !== "hidden") };
    });
    assert.ok(look.scale < 1 && look.opacity < 1, "the card is smaller and see-through: " + JSON.stringify(look));
    assert.equal(look.layers, false, "no caret or selection is drawn while a block is carried");
    await page.mouse.move(grip.x + 4, 0, { steps: 6 });
    await page.mouse.up(); await settle();
    await page.waitForFunction(() => !document.querySelector(".dragcard"));
    assert.equal(await source(), "Three.\n\nOne.\n\nTwo.\n\nFour.", "dropped at the top edge: first in the note");
    // A cancelled drag ends with the card gliding to a place inside the window, never fading.
    await load(original);
    await grab("Two.");
    await page.keyboard.press("Escape");
    const end = await page.evaluate(() => { const card = document.querySelector(".dragcard"); if (!card) return null; const a = card.getAnimations()[0]; return { opacity: a?.effect.getKeyframes().map(k => +k.opacity), top: a?.effect.getKeyframes().at(-1).transform }; });
    assert.ok(end === null || end.opacity.at(-1) === 1, "the card does not fade out: " + JSON.stringify(end));
    await page.waitForFunction(() => !document.querySelector(".dragcard"));
    assert.equal(await source(), original, "a cancelled drag changes nothing");
  },
  async "a picture's caption follows the Captions style"({ load, call, page, settle }) {
    await load("Before.\n\n![A chart](assets/tide-chart.svg \"Tide heights\")\n\nAfter.");
    await page.waitForFunction(() => document.querySelector(".picture img")?.complete); await settle();
    const read = () => page.evaluate(() => { const c = getComputedStyle(document.querySelector(".caption")); return { size: c.fontSize, weight: c.fontWeight, family: c.fontFamily, line: c.lineHeight, pad: c.paddingTop, color: c.color, align: c.textAlign }; });
    const first = await read();
    assert.equal(first.align, "center");
    assert.ok(parseFloat(first.pad) > 0, "caption has space above: " + first.pad);
    assert.notEqual(first.color, await page.evaluate(() => getComputedStyle(document.querySelector(".cm-line")).color), "quiet colour");
    for (const [property, value] of [["size", 1.4], ["weight", "bold"], ["lineHeight", 2.2], ["spacing", 1.2]]) {
      await call("style", { scope: "application", role: "caption", property, value }); await settle();
      const next = await read(), key = { size: "size", weight: "weight", lineHeight: "line", spacing: "pad" }[property];
      assert.notEqual(next[key], first[key], `${property} changes the caption (${first[key]} to ${next[key]})`);
    }
  },
  async "the preview has the layout the move will have: the card lands on the final line and nothing shifts on release"({ load, page, settle, source }) {
    await page.setViewportSize({ width: 1100, height: 1250 });
    const doc = "# Intro\n\nAlpha para.\n\nBeta para.\n\nGamma para.\n\nDelta para.\n\n- i1\n- i2\n- i3\n\n## S1\n\ntext s1\n\n## S2\n\ntext s2";
    const lines = () => page.evaluate(() => Object.fromEntries([...document.querySelector(".cm-editor").querySelectorAll(".cm-line")].filter(l => l.textContent.trim()).map(l => [l.textContent.replace(/^•\s*/, ""), l.getBoundingClientRect().top])));
    const cases = [
      ["Alpha para.", "Gamma para.", "after", "down"], ["Delta para.", "Beta para.", "before", "up"], ["Alpha para.", "Beta para.", "after", "adjacent"],
      ["Gamma para.", "Intro", "before", "first"], ["Alpha para.", "text s2", "after", "last"], ["i1", "i2", "after", "list item"], ["S1", "text s2", "after", "section down"], ["S2", "S1", "before", "section up"],
    ];
    for (const [grab, target, where, name] of cases) {
      await load(doc);
      await page.evaluate(() => scrollTo(0, 0)); await settle();
      const box = await beside(page, page.locator(".cm-line", { hasText: new RegExp("^(•\\s*)?" + grab.replace(".", "\\.") + "$") }).first());
      await page.mouse.move(box.x + 30, box.y + 5); await page.mouse.move(box.x + 40, box.y + 8);
      await page.waitForSelector(".blockhandle[data-shown]");
      const g = await page.locator(".blockhandle").boundingBox();
      await page.mouse.move(g.x + 4, g.y + 4); await page.mouse.down(); await page.mouse.move(g.x + 4, g.y + 30, { steps: 3 });
      const t = await beside(page, page.locator(".cm-line", { hasText: new RegExp("^(•\\s*)?" + target.replace(".", "\\.") + "$") }).first());
      const lift = box.y - g.y;
      const y = (where === "after" ? t.y + t.height + 4 : t.y - 4) - lift + 4;
      await page.mouse.move(g.x + 4, y, { steps: 10 });
      await page.waitForFunction(() => !document.getAnimations().some(a => a.effect?.target?.parentNode?.classList.contains("cm-content")));
      const before = await lines();
      await page.evaluate(() => { window.cardTop = null; const tick = () => { const l = document.querySelector(".dragcard .cm-line"); if (l) { window.cardTop = l.getBoundingClientRect().top; requestAnimationFrame(tick); } }; tick(); });
      const scrollBefore = await page.evaluate(() => scrollY);
      await page.mouse.up(); await settle();
      await page.waitForFunction(() => !document.querySelector(".dragcard"));
      const cardTop = await page.evaluate(() => window.cardTop), after = await lines(), scrollAfter = await page.evaluate(() => scrollY);
      assert.notEqual(await source(), doc, name + ": it moved");
      assert.ok(Math.abs(scrollAfter - scrollBefore) <= 1, name + ": the page scrolled " + scrollBefore + " to " + scrollAfter);
      const key = grab;
      assert.ok(Math.abs(after[key] - cardTop) <= 1, `${name}: the card's last frame ${cardTop} against the real line ${after[key]}`);
      for (const text of Object.keys(before)) if (text !== key && text !== "Untitled") assert.ok(Math.abs(before[text] - after[text]) <= 1, `${name}: "${text}" shifted on release, ${before[text]} to ${after[text]}`);
    }
  },
  async "overshooting the window edge while pressed keeps dragging; only letting go outside cancels"({ load, page, settle, source }) {
    const original = "One.\n\nTwo.\n\nThree.\n\nFour.";
    await load(original);
    const two = await beside(page, page.locator(".cm-line", { hasText: "Two." }).first());
    await page.mouse.move(two.x + 30, two.y + 5); await page.mouse.move(two.x + 40, two.y + 8);
    await page.waitForSelector(".blockhandle[data-shown]");
    const grip = await page.locator(".blockhandle").boundingBox(), four = await beside(page, page.locator(".cm-line", { hasText: "Four." }).first());
    await page.mouse.move(grip.x + 4, grip.y + 4); await page.mouse.down();
    await page.mouse.move(grip.x + 4, four.y + 40, { steps: 6 });
    await page.mouse.move(-20, four.y + 40, { steps: 3 }); await settle();
    assert.equal(await page.locator(".dragcard").count(), 1, "still carrying while outside");
    await page.mouse.move(grip.x + 4, four.y + 40, { steps: 3 });
    await page.mouse.up(); await settle();
    await page.waitForFunction(() => !document.querySelector(".dragcard"));
    assert.equal(await source(), "One.\n\nThree.\n\nFour.\n\nTwo.", "released inside: it moved");
  },
  async "a capped card is a whole rounded sheet; only its words fade"({ load, page, settle }) {
    const body = Array.from({ length: 12 }, (_, i) => "Paragraph " + i + " " + "lorem ipsum dolor ".repeat(8)).join("\n\n");
    await load("# Tall\n\n" + body + "\n\n# Other\n\nend");
    await page.evaluate(() => scrollTo(0, 0)); await settle();
    const head = await beside(page, page.locator(".cm-line", { hasText: "Tall" }).first());
    await page.mouse.move(head.x + 30, head.y + 5); await page.mouse.move(head.x + 20, head.y + 8); await page.waitForSelector(".blockhandle[data-shown]");
    const grip = await page.locator(".blockhandle").boundingBox();
    await page.mouse.move(grip.x + 4, grip.y + 4); await page.mouse.down();
    await page.mouse.move(grip.x + 4, grip.y + 60, { steps: 4 });
    const styles = await page.evaluate(() => { const c = document.querySelector(".dragcard"), e = c.querySelector(".cm-editor"); return { card: getComputedStyle(c).maskImage, words: getComputedStyle(e).maskImage, capped: c.classList.contains("capped"), lines: c.querySelectorAll(".cm-gap, .dropslot, .dragvoid").length }; });
    assert.equal(styles.capped, true);
    assert.equal(styles.card, "none", "the sheet and its shadow are not masked");
    assert.notEqual(styles.words, "none", "the words fade");
    assert.equal(styles.lines, 0, "no gaps or slots in the card");
    await page.keyboard.press("Escape");
    await page.mouse.up();
  },
  async "every kind of block has a handle that selects it and drags it, widgets included"({ load, page, settle, run, message, source }) {
    await page.setViewportSize({ width: 1000, height: 1300 });
    const blocks = { table: "| a | b |\n|---|---|\n| 1 | 2 |", code: "```js\nlet x = 1;\n```", picture: "![Waves](assets/tide-chart.svg)", quote: "> quoted text", divider: "---",
      task: "- [ ] a task\n- [ ] b task", numbered: "1. first\n2. second", nested: "- outer\n  - nested\n- other" };
    // An item moves among its own list's items (taking its children), so those are swapped; the rest go to the end.
    const moved = { task: "- [ ] b task\n- [ ] a task", numbered: "1. second\n2. first", nested: "- other\n- outer\n  - nested" };
    const picked = { task: "- [ ] a task", numbered: "1. first", nested: "- outer\n  - nested" };
    for (const [name, text] of Object.entries(blocks)) {
      const original = ["Intro.", text, "Outro."].join("\n\n");
      await load(original);
      await page.waitForFunction(() => [...document.querySelectorAll(".picture img")].every(i => i.complete)); await settle();
      await page.evaluate(() => scrollTo(0, 0));
      // The block's own drawing: its first element after the intro.
      const target = async () => page.evaluate(() => { const kids = [...document.querySelector(".cm-content").children].filter(c => c.getBoundingClientRect().height > 0); const i = kids.findIndex(c => c.textContent.startsWith("Intro.")); const c = kids[i + 2]; const r = c.getBoundingClientRect(); const range = document.createRange(); range.selectNodeContents(c); const left = [...range.getClientRects()].reduce((m, q) => Math.min(m, q.left), Infinity); return { x: r.left + Math.min(r.width / 2, 60) + (c.classList.contains("tablewrap") ? 300 : 0), y: r.top + Math.min(r.height / 2, 12), left: isFinite(left) ? left : r.left }; });
      const at = await target();
      await page.mouse.move(at.left - 30, at.y); await page.mouse.move(at.left - 20, at.y);
      await page.waitForSelector(".blockhandle[data-shown]", { timeout: 3000 }).catch(() => assert.fail(name + ": no handle"));
      const grip = await page.locator(".blockhandle").boundingBox();
      assert.ok(grip.x + grip.width <= at.left + 1, name + ": the handle is in the margin");
      // Click selects the block.
      await page.mouse.click(grip.x + grip.width / 2, grip.y + grip.height / 2); await settle();
      await run("copyMarkdown");
      assert.equal((await message("copy")).text.replace(/\s+$/, ""), picked[name] ?? text, name + ": click selects exactly the block");
      // A drag to the end moves it, as one piece.
      await page.mouse.move(at.left - 30, at.y); await page.mouse.move(at.left - 20, at.y);
      await page.waitForSelector(".blockhandle[data-shown]");
      const g = await page.locator(".blockhandle").boundingBox(), outro = await beside(page, page.locator(".cm-line", { hasText: "Outro." }).first());
      await page.mouse.move(g.x + g.width / 2, g.y + 4); await page.mouse.down();
      await page.mouse.move(g.x + g.width / 2, g.y + 40, { steps: 3 });
      assert.equal(await page.locator(".dragcard").count(), 1, name + ": a card");
      const lastItem = await page.evaluate(() => { const l = [...document.querySelector(".cm-content").children].filter(c => c.classList.contains("list")); const r = l.at(-1)?.getBoundingClientRect(); return r && r.bottom; });
      await page.mouse.move(g.x + g.width / 2, moved[name] ? lastItem + 6 : outro.y + outro.height + 30, { steps: 10 });
      await page.mouse.up(); await settle();
      await page.waitForFunction(() => !document.querySelector(".dragcard"));
      assert.equal(await source(), moved[name] ? ["Intro.", moved[name], "Outro."].join("\n\n") : ["Intro.", "Outro.", text].join("\n\n"), name + ": moved whole");
      await run("undo"); await settle();
      assert.equal(await source(), original, name + ": one undo");
    }
  },
  async "a heading can be grabbed and put back, and only lands where it keeps what belongs to it"({ load, page, settle, source, key }) {
    const original = "# A\n\nalpha\n\n# B\n\nbeta\n\n## B1\n\nsub\n\n# C\n\ngamma";
    await load(original);
    const head = await beside(page, page.locator(".cm-line", { hasText: /^B$/ }).first());
    await page.mouse.move(head.x + 20, head.y + 8); await page.waitForSelector(".blockhandle[data-shown]");
    const grip = await page.locator(".blockhandle").boundingBox();
    // Hold it, move around, come back: nothing moves.
    await page.mouse.move(grip.x + 4, grip.y + 4); await page.mouse.down();
    await page.mouse.move(grip.x + 4, grip.y + 60, { steps: 4 });
    await page.mouse.move(grip.x + 4, grip.y + 4, { steps: 4 });
    await page.mouse.up(); await settle();
    assert.equal(await source(), original, "picked up and put back");
    // Drag its section between paragraphs of another: it is not allowed to land there.
    await page.mouse.move(head.x + 20, head.y + 8); await page.waitForSelector(".blockhandle[data-shown]");
    const grip2 = await page.locator(".blockhandle").boundingBox(), gamma = await beside(page, page.locator(".cm-line", { hasText: "gamma" }).first());
    await page.mouse.move(grip2.x + 4, grip2.y + 4); await page.mouse.down();
    await page.mouse.move(grip2.x + 4, gamma.y + gamma.height + 20, { steps: 10 });
    await page.mouse.up(); await settle();
    assert.equal(await source(), "# A\n\nalpha\n\n# C\n\ngamma\n\n# B\n\nbeta\n\n## B1\n\nsub", "it lands at the end, whole");
  },
  async "a section taller than the window moves with a capped card, edge scrolling and one undo step"({ load, page, settle, run, message, key }) {
    await page.setViewportSize({ width: 1000, height: 700 });
    const body = Array.from({ length: 24 }, (_, i) => "Paragraph " + i + " " + "lorem ipsum dolor ".repeat(10)).join("\n\n");
    const original = "# Tall\n\n" + body + "\n\n# Other\n\nend";
    await load(original);
    await page.evaluate(() => scrollTo(0, 0)); await settle();
    const all = async () => { await page.focus(".cm-content"); await key("ControlOrMeta+a"); await run("copyMarkdown"); return (await message("copy")).text; };
    const head = await beside(page, page.locator(".cm-line", { hasText: "Tall" }).first());
    await page.mouse.move(head.x + 20, head.y + 8); await page.waitForSelector(".blockhandle[data-shown]");
    const grip = await page.locator(".blockhandle").boundingBox();
    await page.mouse.move(grip.x + 4, grip.y + 4); await page.mouse.down();
    await page.mouse.move(grip.x + 4, grip.y + 60, { steps: 4 });
    const card = await page.locator(".dragcard").boundingBox();
    assert.ok(card.height <= 221 && card.height > 100, "a long section's card is capped: " + card.height);
    assert.equal(await page.locator(".dragcard").evaluate(node => node.classList.contains("capped")), true);
    // Held at the bottom edge, the page scrolls on its own.
    await page.mouse.move(grip.x + 4, 690, { steps: 6 });
    await page.waitForFunction(() => scrollY > 800);
    await page.waitForFunction(() => scrollY + innerHeight >= document.documentElement.scrollHeight - 2);
    await page.mouse.move(grip.x + 4, 692);
    await page.mouse.up(); await settle();
    await page.waitForFunction(() => !document.querySelector(".dragcard"));
    assert.equal(await all(), "# Other\n\nend\n\n# Tall\n\n" + body, "the whole section landed at the end");
    await run("undo"); await settle();
    assert.equal(await all(), original, "one undo");
  },
  async "the handle shows on hover, fades by opacity, and goes when the pointer leaves, on typing, scrolling and blur"({ load, page, settle }) {
    await load("One.\n\nTwo.\n\nThree.");
    const state = () => page.evaluate(() => { const h = document.querySelector(".blockhandle"), s = getComputedStyle(h); return { shown: h.hasAttribute("data-shown"), opacity: Number(s.opacity), visibility: s.visibility, events: s.pointerEvents, hiddenAttr: h.hidden }; });
    assert.equal((await state()).visibility, "hidden", "out of the accessibility tree before it is shown");
    const two = await beside(page, page.locator(".cm-line", { hasText: "Two." }).first());
    await page.mouse.move(two.x + 20, two.y + 8);
    await page.waitForFunction(() => getComputedStyle(document.querySelector(".blockhandle")).opacity > 0.5);
    let now = await state();
    assert.deepEqual([now.shown, now.visibility, now.hiddenAttr], [true, "visible", false]);
    assert.ok(await page.evaluate(() => getComputedStyle(document.querySelector(".blockhandle")).transitionProperty.includes("opacity")), "a transition on opacity");
    assert.equal(await page.evaluate(() => document.querySelector(".blockhandle").getAttribute("title")), "Click to select, drag to move");
    for (const [name, leave] of [["the pointer leaves the page", () => page.evaluate(() => document.documentElement.dispatchEvent(new PointerEvent("pointerleave"))) ],
      ["typing", async () => { await page.mouse.move(two.x + 20, two.y + 8); await page.waitForSelector(".blockhandle[data-shown]"); await page.keyboard.press("ArrowRight"); }],
      ["the window loses focus", async () => { await page.mouse.move(two.x + 20, two.y + 9); await page.waitForSelector(".blockhandle[data-shown]"); await page.evaluate(() => window.dispatchEvent(new Event("blur"))); }],
      ["scrolling", async () => { await page.mouse.move(two.x + 20, two.y + 8); await page.waitForSelector(".blockhandle[data-shown]"); await page.evaluate(() => window.dispatchEvent(new Event("scroll"))); }]]) {
      if (name !== "the pointer leaves the page") await page.mouse.move(two.x + 20, two.y + 8 + (name === "typing" ? 1 : 2));
      await page.waitForSelector(".blockhandle[data-shown]");
      await leave();
      await page.waitForFunction(() => !document.querySelector(".blockhandle").hasAttribute("data-shown"));
      await page.waitForFunction(() => getComputedStyle(document.querySelector(".blockhandle")).visibility === "hidden");
      now = await state();
      assert.deepEqual([now.opacity, now.visibility], [0, "hidden"], name);
    }
  },
  async "clicking the handle selects what a drag would carry; shift-click extends; focus stays in the note"({ load, page, settle, call, state }) {
    await load("# A\n\nalpha\n\n## A1\n\nsub\n\n# B\n\n- one\n  - child\n- two\n\nlast");
    const selected = () => page.evaluate(() => getSelection().toString().replace(/\n+/g, "|"));
    const click = async (word, options = {}) => {
      const box = await beside(page, page.locator(".cm-line", { hasText: word }).first());
      await page.mouse.move(box.x + 40, box.y + 6); await page.waitForSelector(".blockhandle[data-shown]");
      const grip = await page.locator(".blockhandle").boundingBox();
      if (options.shift) await page.keyboard.down("Shift");
      await page.mouse.click(grip.x + 4, grip.y + 4);
      if (options.shift) await page.keyboard.up("Shift");
      await settle();
    };
    const doc = async () => (await state()).selection;
    await click("alpha");
    assert.equal(await selected(), "alpha", "a paragraph");
    await click("A");
    assert.ok((await selected()).startsWith("A|alpha|A1|sub"), "a heading with its whole section: " + await selected());
    assert.ok(!(await selected()).includes("B"), "and not the next section");
    await click("one");
    assert.equal((await selected()).replace(/•/g, ""), "one|child", "an item with its children");
    assert.equal(await page.evaluate(() => document.activeElement.classList.contains("cm-content")), true, "focus stays in the note");
    // Shift-click grows the selection to include the next run.
    await click("two", { shift: true });
    assert.equal((await selected()).replace(/•/g, ""), "one|child|two");
    assert.equal(await page.evaluate(() => document.querySelector(".dragcard")), null, "a click is not a drag");
  },
  async "Select Block is a shared command that selects the same run from the caret"({ load, page, call, run, settle }) {
    await load("# A\n\nalpha\n\n# B\n\nbeta");
    await page.locator(".cm-line", { hasText: "alpha" }).first().click();
    assert.equal(await run("selectBlock"), true);
    assert.equal(await page.evaluate(() => getSelection().toString()), "alpha");
    await page.locator(".cm-line", { hasText: /^A$/ }).first().click();
    await run("selectBlock"); await settle();
    assert.equal(await page.evaluate(() => getSelection().toString().replace(/\n+/g, "|")), "A|alpha");
  },
  async "the handle is faded out for reduced motion without a transition"({ load, page }) {
    await page.emulateMedia({ reducedMotion: "reduce" });
    await load("One.");
    assert.equal(await page.evaluate(() => getComputedStyle(document.querySelector(".blockhandle")).transitionDuration), "0s");
    await page.emulateMedia({ reducedMotion: "no-preference" });
  },
  async "a section or paragraph with its own style still opens Source, and back"({ load, call, page, run, source, settle }) {
    const text = "# Plan\n\nFirst idea.\n\n## Detail\n\nSecond idea.";
    for (const scope of ["section", "paragraph"]) {
      await load(text);
      await page.locator(".cm-line", { hasText: "First idea." }).first().click();
      await call("style", { scope, role: "body", property: "weight", value: 700 });
      const errors = [];
      page.on("pageerror", error => errors.push(error.message));
      await run("source");
      assert.equal(await page.evaluate(() => document.querySelector(".cm-editor").parentNode.classList.contains("raw")), true, scope + ": Source opens");
      await page.keyboard.type("x"); await settle();
      await run("source");
      assert.equal(await page.evaluate(() => document.querySelector(".cm-editor").parentNode.classList.contains("raw")), false, scope + ": and closes");
      await run("undo"); await settle();
      assert.deepEqual(errors, [], scope);
      assert.equal(await source(), text, scope + ": undo restores");
      page.removeAllListeners("pageerror");
    }
  },
  async "numbered lists renumber after a drag with the caret elsewhere, in one undo step"({ load, page, settle, source, run }) {
    const original = "1. one\n2. two\n3. three\n\nTail.";
    await load(original);
    await page.locator(".cm-line", { hasText: "Tail." }).first().click();
    const three = await beside(page, page.locator(".cm-line", { hasText: "three" }).first());
    await page.mouse.move(three.x + 40, three.y + 8); await settle();
    const grip = await page.locator(".blockhandle").boundingBox();
    const one = await beside(page, page.locator(".cm-line", { hasText: "one" }).first());
    await page.mouse.move(grip.x + 4, grip.y + 4); await page.mouse.down();
    await page.mouse.move(grip.x + 20, grip.y - 20, { steps: 4 });
    await page.mouse.move(one.x + 40, one.y + 1, { steps: 6 });
    await page.mouse.up(); await settle();
    assert.equal(await source(), "1. three\n2. one\n3. two\n\nTail.");
    await run("undo");
    assert.equal(await source(), original, "a single undo restores the numbers too");
  },
  async "Move Up and Down carry a heading's section, its styling and the caret, in one undo step"({ load, call, page, run, source, settle, key }) {
    const original = "# A\n\nalpha\n\n# B\n\nbeta\n\n# C\n\ngamma", moved = "# B\n\nbeta\n\n# A\n\nalpha\n\n# C\n\ngamma";
    const weight = word => page.locator(".cm-line", { hasText: word }).first().evaluate(line => getComputedStyle(line).fontWeight);
    for (const [styled, other] of [["A", "alpha"], ["B", "beta"]]) {
      await load(original);
      await page.locator(".cm-line", { hasText: new RegExp("^" + styled + "$") }).first().click();
      await call("style", { scope: "section", role: "body", property: "weight", value: "bold" });
      const word = styled === "A" ? "alpha" : "beta", plain = styled === "A" ? "beta" : "alpha";
      assert.equal(await weight(word), "700"); assert.notEqual(await weight(plain), "700");
      await page.locator(".cm-line", { hasText: /^A$/ }).first().click();
      await key("Home"); await run("moveDown"); await settle();
      assert.equal(await source(), moved, styled + ": section moved");
      assert.equal(await weight(word), "700", styled + ": styling went with its section");
      assert.notEqual(await weight(plain), "700");
      await run("undo"); await settle();
      assert.equal(await source(), original, "one undo takes back the move");
      assert.equal(await weight(word), "700", "and the styling is back where it was");
      await run("redo"); await settle();
      assert.equal(await source(), moved, "one redo");
      assert.equal(await weight(word), "700");
      await page.keyboard.type("Z"); await settle();
      assert.match(await source(), /# ZA\n\nalpha/, "the caret stayed at the start of its own heading");
      await load(original);
      await page.locator(".cm-line", { hasText: /^B$/ }).first().click();
      await run("moveUp"); await run("moveDown"); await settle();
      assert.equal(await source(), original, "up then down restores the exact text");
    }
  },
  async "Command-Shift arrows move a block; Option-Shift arrows still extend the selection"({ load, page, source, settle }) {
    // These are Apple shortcuts, and CI runs on Linux: the page is told it is on a Mac.
    await page.addInitScript(() => Object.defineProperty(navigator, "platform", { get: () => "MacIntel" }));
    await page.reload(); await page.waitForSelector(".cm-content", { state: "attached" });
    const original = "One.\n\nTwo.\n\nThree.";
    await load(original);
    await page.locator(".cm-line", { hasText: "Two." }).first().click();
    await page.keyboard.press("Meta+Shift+ArrowUp"); await settle();
    assert.equal(await source(), "Two.\n\nOne.\n\nThree.", "Command-Shift-Up moves the block past its neighbour");
    await page.keyboard.press("Meta+Shift+ArrowDown"); await settle();
    assert.equal(await source(), original, "Command-Shift-Down moves it back");
    await page.keyboard.press("Alt+ArrowUp"); await settle();
    assert.equal(await source(), "Two.\n\nOne.\n\nThree.", "the earlier Option-Arrow shortcut still moves the block");
    await load(original);
    await page.locator(".cm-line", { hasText: "Two." }).first().click();
    await page.keyboard.press("Alt+Shift+ArrowUp"); await settle();
    assert.equal(await source(), original, "Option-Shift-Up does not move blocks");
    assert.notEqual(await page.evaluate(() => getSelection().toString()), "", "Option-Shift-Up extends the text selection");
  },
  async "contrast, forced colours and reduced motion (simulated by the browser) keep text readable and editing working"({ load, page, settle, source, key, type }) {
    await load("# Title\n\nBody text with **bold** and a [link](https://example.com/x).\n\n- one\n- two");
    const ratio = () => page.evaluate(() => {
      const parse = value => value.match(/[\d.]+/g).map(Number);
      const luminance = ([r, g, b]) => [r, g, b].map(v => (v /= 255) <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4).reduce((sum, v, i) => sum + v * [0.2126, 0.7152, 0.0722][i], 0);
      const line = [...document.querySelectorAll(".cm-line")].find(node => node.textContent.startsWith("Body"));
      let back = line;
      for (; back; back = back.parentElement) { const c = getComputedStyle(back).backgroundColor; if (parse(c).length < 4 || parse(c)[3] > 0.99) break; }
      const a = luminance(parse(getComputedStyle(line).color)), b = luminance(parse(getComputedStyle(back ?? document.documentElement).backgroundColor));
      return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
    });
    for (const [name, media] of [["more contrast", { contrast: "more" }], ["forced colours", { forcedColors: "active" }], ["reduced motion", { reducedMotion: "reduce" }], ["dark and more contrast", { colorScheme: "dark", contrast: "more" }]]) {
      await page.emulateMedia(media); await settle();
      assert.ok(await ratio() >= 4.5, name + ": text contrast " + await ratio());
      await page.locator(".cm-line", { hasText: "Body" }).first().click();
      await key("End"); await type("!");
      assert.match(await source(), /\[link\]\(https:\/\/example.com\/x\)\.!/, name + ": still editing");
      if (name === "reduced motion") { await key("ArrowUp"); assert.equal(await page.evaluate(() => document.getAnimations().length), 0, "no caret glide with reduced motion"); }
      await key("Backspace");
    }
  },
  async "a triple-clicked heading moves its section, and a triple-clicked paragraph moves alone"({ load, page, run, source, settle }) {
    await load("# A\nalpha\nmore\n\nsecond\n\n# B\nbeta");
    await page.locator(".cm-line").first().click({ clickCount: 3 });
    await run("moveDown"); await settle();
    assert.equal(await source(), "# B\nbeta\n\n# A\nalpha\nmore\n\nsecond");
    await load("one\n\ntwo\n\nthree");
    await page.locator(".cm-line", { hasText: "two" }).first().click({ clickCount: 3 });
    await run("moveDown"); await settle();
    assert.equal(await source(), "one\n\nthree\n\ntwo");
  },
  async "a triple-clicked heading keeps its caret on the heading, not on the line after it"({ load, page, settle, source }) {
    await load("# A\nalpha\n\n# B\nbeta");
    await page.locator(".cm-line").first().click({ clickCount: 3 });
    await page.keyboard.type("x"); await settle();
    assert.equal(await source(), "x\nalpha\n\n# B\nbeta", "typing replaced the heading itself, not its break");
    // A paragraph keeps the usual triple click: the whole line and its break.
    await load("one\n\ntwo");
    await page.locator(".cm-line", { hasText: "one" }).first().click({ clickCount: 3 });
    await page.keyboard.type("y"); await settle();
    assert.equal(await source(), "y\ntwo", "a paragraph still selects through its break");
  },
  async "attached files keep their names as labels, resolve, and survive Source, undo and redo"({ load, call, page, run, source, settle }) {
    const names = ["photo\\.pdf", "a [b] (c).pdf", "x &amp; y.pdf", "**bold** _u_ `c`.pdf", "my résumé 😀.pdf", "ملف.pdf", "報告.v2.final.pdf", "he said \"hi\".pdf", "#1 > 2.pdf"];
    for (const name of names) {
      await load("");
      await call("attach", { name, type: "application/pdf", data: "JVBERg==" }); await settle();
      const card = page.locator(".filecard");
      assert.equal(await card.count(), 1, name + " :: " + await source());
      assert.equal(await card.locator("strong").textContent(), name.replace(/\.pdf$/, ""), name + ": the label is the person's own name");
      assert.ok(!(await card.getAttribute("aria-label")).includes("missing"), name + ": resolves");
      const text = await source();
      assert.equal(await page.locator(".filecard").count(), 1, name + ": back from Source");
      await run("undo"); await settle();
      assert.equal(await page.locator(".filecard").count(), 0, name + ": undo");
      await run("redo"); await settle();
      assert.equal(await source(), text, name + ": redo");
    }
    await load("");
    await call("attach", { name: "tool.sh", type: "text/x-sh", data: "IyE=" }); await settle();
    assert.equal(await source(), "", "a script is refused");
    await call("attach", { name: "broken.png", type: "image/png", data: "bm90" }); await settle();
    assert.equal(await page.locator(".filecard").count(), 1, "a picture that cannot be drawn is a card");
  },
  async "a picture becomes a card and back, and takes a percentage size"({ load, call, page, run, source, settle }) {
    await load("");
    const png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==";
    await call("attach", { name: "photo\\.png", type: "image/png", data: png }); await settle();
    assert.equal(await page.locator(".picture img").count(), 1, await source());
    const text = await source(), position = text.indexOf("!");
    await run("pictureForm", { position }); await settle();
    assert.equal(await source(), text.replace("![", "["), "only the mark changes");
    assert.equal(await page.locator(".filecard").count(), 1);
    await run("pictureForm", { position }); await settle();
    assert.equal(await source(), text);
    assert.match(await page.locator(".grip:not(.left)").getAttribute("aria-valuetext"), /^Automatic, \d+%$/, "a new picture is Automatic, and says how wide it is");
    assert.ok(await page.locator(".grip:not(.left)").getAttribute("aria-valuenow") !== null, "the slider has a value in Automatic too");
    await call("imageWidth", { position, width: 62 }); await settle();
    assert.equal(await page.locator(".sizebadge").textContent(), "60%", "a width is kept on its step");
    await page.locator(".grip:not(.left)").focus();
    await page.keyboard.press("ArrowRight"); await settle();
    assert.equal(await page.locator(".sizebadge").textContent(), "65%");
    // The handle keeps the keyboard, so steps can follow each other.
    await page.keyboard.press("ArrowRight"); await settle();
    assert.equal(await page.locator(".sizebadge").textContent(), "70%");
    await page.locator(".picture").hover();
    await page.locator(".grip:not(.left)").dblclick(); await settle();
    const asked = await page.evaluate(() => window.native.sizes);
    assert.deepEqual([asked.position, asked.width, asked.choices], [position, 70, [{ label: "Automatic", width: null }, { label: "Small", width: 40 }, { label: "Medium", width: 70 }, { label: "Full", width: 100 }]]);
    await call("imageWidth", { position, width: 100 }); await settle();
    assert.equal(await page.locator(".picture").evaluate(node => node.style.width), "100%", "Full is a real width");
    await call("imageWidth", { position, width: null }); await settle();
    assert.match(await page.locator(".grip:not(.left)").getAttribute("aria-valuetext"), /^Automatic, /);
    await run("undo"); await settle();
    assert.equal(await page.locator(".sizebadge").textContent(), "100%", "undo returns to Full, not Automatic");
    await run("undo"); await settle();
    assert.equal(await page.locator(".sizebadge").textContent(), "70%");
    assert.equal(await source(), text, "size is not written into the note");
  },
  async "pictures are centred; Automatic is natural, never enlarged, never taller than the window share"({ load, call, page, settle, source }) {
    await page.setViewportSize({ width: 1000, height: 800 });
    await load("");
    const make = (w, h) => page.evaluate(([w, h]) => { const c = document.createElement("canvas"); c.width = w; c.height = h; c.getContext("2d").fillRect(0, 0, w, h); return c.toDataURL().split(",")[1]; }, [w, h]);
    for (const [name, w, h] of [["small.png", 200, 100], ["tall.png", 300, 1800], ["wide.png", 4000, 100]])
      await call("attach", { name, type: "image/png", data: await make(w, h) });
    await settle();
    await page.waitForFunction(() => [...document.querySelectorAll(".picture img")].every(i => i.complete && i.naturalWidth));
    await settle();
    const boxes = await page.evaluate(() => {
      const line = document.querySelector(".cm-content > .cm-line"), style = getComputedStyle(line);
      const column = [line.getBoundingClientRect().left + parseFloat(style.paddingLeft), line.clientWidth - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight)];
      return { column, pictures: [...document.querySelectorAll(".picture")].map(p => { const r = p.querySelector("img").getBoundingClientRect(); return [r.left, r.width, r.height]; }) };
    });
    const [left, width] = boxes.column, [small, tall, wide] = boxes.pictures;
    assert.deepEqual([small[1], small[2]], [200, 100], "natural size, not enlarged");
    assert.ok(Math.abs(small[0] + small[1] / 2 - (left + width / 2)) <= 1, "centred");
    assert.ok(tall[2] <= 0.6 * 800 + 1 && Math.abs(tall[1] / tall[2] - 300 / 1800) < 0.01, "a tall picture stops at the height share with its proportions: " + tall);
    assert.ok(Math.abs(wide[1] - width) <= 1, "a wide picture fills the column and no more: " + wide[1] + " of " + width);
    // A chosen width is kept even when it makes the picture taller than the window.
    const text = await source(), at = text.indexOf("tall.png");
    const position = text.lastIndexOf("![", at);
    await call("imageWidth", { position, width: 100 }); await settle();
    const full = await page.locator(".picture").nth(1).locator("img").boundingBox();
    assert.ok(full.height > 800, "an explicit width ignores the height limit: " + full.height);
  },
  async "the sample picture without a width of its own is visible; small, wide, tall and broken pictures are sized"({ load, call, page, settle, run }) {
    await page.setViewportSize({ width: 1000, height: 800 });
    await load("Before.\n\n![Waves](assets/tide-chart.svg \"Tide\")\n\nAfter.");
    await page.waitForFunction(() => [...document.querySelectorAll(".picture img")].every(i => i.complete)); await settle();
    const column = () => page.evaluate(() => { const l = document.querySelector(".cm-content > .cm-line"), s = getComputedStyle(l); return l.clientWidth - parseFloat(s.paddingLeft) - parseFloat(s.paddingRight); });
    const box = await page.locator(".picture img").first().boundingBox(), width = await column();
    assert.ok(box.width > 100 && box.height > 40, "the SVG sample is drawn: " + JSON.stringify(box));
    assert.ok(Math.abs(box.width - width) <= 1 && Math.abs(box.width / box.height - 960 / 420) < 0.03, "it fills the column at its proportions");
    const figure = await page.locator(".picture").first().boundingBox();
    // The row is a paragraph's rhythm, not a paragraph's rhythm plus a line above and below.
    const rows = await page.evaluate(() => { const l = document.querySelector(".picture").closest(".cm-line"), r = l.getBoundingClientRect(), f = document.querySelector(".picture").getBoundingClientRect(); return [f.top - r.top, r.bottom - f.bottom]; });
    assert.ok(rows[0] <= 4 && rows[1] <= 4, "no empty lines around the picture: " + rows);
    // One arrow from Automatic moves one step from what is drawn.
    await page.locator(".grip:not(.left)").first().focus();
    const before = Number(await page.locator(".grip:not(.left)").first().getAttribute("aria-valuenow"));
    await page.keyboard.press("ArrowLeft"); await settle();
    const after = await page.locator(".picture img").first().boundingBox();
    assert.ok(Math.abs(after.width / width * 100 - (Math.round(before / 5) * 5 - 5)) <= 1, "one step left from the drawn width: " + after.width / width * 100);
    // A broken picture does not break the row.
    await load("");
    await call("attach", { name: "broken.png", type: "image/png", data: "bm90" }); await settle();
    assert.ok((await page.locator(".cm-content").boundingBox()).height > 20);
  },
  async "a click on a picture's edge, or a cancelled pointer, keeps Automatic; only a real change is a size"({ load, call, page, settle, source }) {
    await page.setViewportSize({ width: 1000, height: 800 });
    await load("");
    const data = await page.evaluate(() => { const c = document.createElement("canvas"); c.width = 400; c.height = 200; return c.toDataURL().split(",")[1]; });
    await call("attach", { name: "p.png", type: "image/png", data }); await settle();
    await page.waitForFunction(() => document.querySelector(".picture img")?.naturalWidth);
    const kind = () => page.locator(".picture").evaluate(node => node.classList.contains("automatic"));
    await page.locator(".picture").hover();
    const grip = await page.locator(".grip:not(.left)").boundingBox();
    await page.mouse.click(grip.x + grip.width / 2, grip.y + grip.height / 2); await settle();
    assert.equal(await kind(), true, "a plain click leaves Automatic alone");
    await page.mouse.move(grip.x + 2, grip.y + grip.height / 2); await page.mouse.down();
    await page.mouse.move(grip.x - 80, grip.y + grip.height / 2, { steps: 4 });
    await page.locator(".grip:not(.left)").evaluate(node => node.dispatchEvent(new PointerEvent("pointercancel", { pointerId: 1, bubbles: true })));
    await page.mouse.up(); await settle();
    assert.equal(await kind(), true, "a cancelled pointer puts the picture back");
    const geometry = await page.evaluate(() => { const l = document.querySelector(".cm-content > .cm-line"), s = getComputedStyle(l); return { centre: l.getBoundingClientRect().left + parseFloat(s.paddingLeft) + (l.clientWidth - parseFloat(s.paddingLeft) - parseFloat(s.paddingRight)) / 2 }; });
    await page.mouse.move(grip.x + 2, grip.y + grip.height / 2); await page.mouse.down();
    await page.mouse.move(geometry.centre + 100, grip.y + grip.height / 2, { steps: 4 }); await page.mouse.up(); await settle();
    assert.equal(await kind(), false, "a real change is a size");
  },
  async "picture width moves in steps of five from either edge, starting from what is drawn"({ load, call, page, settle, source }) {
    await page.setViewportSize({ width: 1000, height: 800 });
    await load("");
    const data = await page.evaluate(() => { const c = document.createElement("canvas"); c.width = 400; c.height = 200; return c.toDataURL().split(",")[1]; });
    await call("attach", { name: "p.png", type: "image/png", data }); await settle();
    await page.waitForFunction(() => document.querySelector(".picture img")?.naturalWidth);
    const geometry = () => page.evaluate(() => { const line = document.querySelector(".cm-content > .cm-line"), s = getComputedStyle(line), r = line.getBoundingClientRect(); const w = line.clientWidth - parseFloat(s.paddingLeft) - parseFloat(s.paddingRight); return { centre: r.left + parseFloat(s.paddingLeft) + w / 2, column: w }; });
    const { centre, column } = await geometry();
    await page.locator(".picture").hover();
    const badge = () => page.locator(".sizebadge").textContent();
    for (const [side, factor, expected] of [["right", 0.3, "60%"], ["left", 0.2, "40%"], ["right", 0.2203, "45%"]]) {
      const grip = await page.locator(side === "right" ? ".grip:not(.left)" : ".grip.left").boundingBox();
      await page.mouse.move(grip.x + grip.width / 2, grip.y + grip.height / 2);
      await page.mouse.down();
      const x = centre + (side === "right" ? 1 : -1) * factor * column;
      await page.mouse.move(x, grip.y + 5, { steps: 6 });
      assert.equal(await badge(), expected, "while dragging the " + side + " edge");
      await page.mouse.up(); await settle();
      assert.equal(await badge(), expected);
    }
    // Arrows start from the width drawn, which for an untouched picture is its natural share (400 px of the column).
    await call("imageWidth", { position: (await source()).indexOf("!["), width: null }); await settle();
    await page.locator(".grip:not(.left)").focus();
    await page.keyboard.press("ArrowLeft"); await settle();
    assert.equal(await badge(), Math.round(400 / column * 100 / 5) * 5 - 5 + "%", "one step from the natural share, " + 400 / column * 100 + "%");
    for (let i = 0; i < 20; i++) await page.keyboard.press("ArrowLeft");
    await settle();
    assert.equal(await badge(), "20%", "never narrower than the least width");
    assert.equal(await page.locator(".grip.left").getAttribute("aria-hidden"), "true", "one slider for assistive technology");
    assert.equal(await page.locator('.picture [role="slider"]').count(), 1);
  },
  async "named choices at every scope, redundant ones are not stored"({ load, call, state, page }) {
    await load("# Head\n\nOne paragraph that is here.");
    const style = (scope, property, value, role) => call("style", { scope, property, value, role });
    const look = async () => (await state()).appearance.settings;
    const line = () => page.evaluate(() => document.documentElement.style.getPropertyValue("--body-lineHeight"));
    assert.deepEqual(await look().then(s => [s.column.value, s.lineSpacing.value, s.paragraphSpacing.value, s.bodySize.value]), ["regular", "regular", "regular", 100]);
    await style("document", "lineSpacing", "tight");
    assert.deepEqual(await look().then(s => [s.lineSpacing.value, s.lineSpacing.from]), ["tight", "document"]);
    assert.equal(await line(), "1.44", "90 percent of 1.6");
    await style("application", "lineSpacing", "loose");
    assert.equal((await look()).lineSpacing.value, "tight", "nearer wins");
    await style("document", "lineSpacing", "loose");
    assert.equal((await look()).lineSpacing.from, "document", "an explicit choice is retained even when inherited");
    await style("application", "lineSpacing", "regular");
    assert.equal((await look()).lineSpacing.value, "loose", "the explicit choice survives a parent change");
    await style("document", "lineSpacing", null);
    assert.equal((await look()).lineSpacing.value, "regular", "reset follows the current parent");
    assert.equal(await style("document", "lineSpacing", "nonsense"), null, "an unknown choice is refused");
    assert.equal(await style("document", "column", 70), null, "a number is not a choice");
    await style("document", "bodySize", 100);
    assert.equal((await look()).bodySize.from, "application", "a redundant size is not stored");
    for (const scope of ["notebook", "document", "section", "paragraph"]) {
      await page.locator(".cm-line", { hasText: "One paragraph" }).click();
      await style(scope, "weight", "regular", "body");
      assert.notEqual((await state()).appearance.roles.body.weight.from, scope, scope + " stored a redundant value");
      await style(scope, "weight", "semibold", "body");
      assert.equal((await state()).appearance.roles.body.weight.from, scope);
      assert.equal((await state()).appearance.roles.body.weight.value, "semibold");
      await style(scope, "weight", null, "body");
    }
    assert.equal(await style("document", "spacingScale", "large", "body"), null, "Space Above is for headings only");
    await style("document", "spacingScale", "large", "h1");
    assert.equal((await state()).appearance.roles.h2.spacingScale.value, "large", "the lower headings follow");
    const share = () => page.evaluate(() => { const l = document.querySelector(".cm-line:last-child"), s = getComputedStyle(l); return l.clientWidth - parseFloat(s.paddingLeft) - parseFloat(s.paddingRight); });
    await page.setViewportSize({ width: 1600, height: 800 });
    const widths = [];
    for (const value of ["narrow", "regular", "wide"]) {
      await style("document", "column", value);
      // The column glides: measure once it has arrived.
      await page.waitForFunction(() => !document.documentElement.classList.contains("column-moving"));
      widths.push(await share());
    }
    assert.ok(widths[0] < widths[1] && widths[1] < widths[2], "the column grows with its choice: " + widths);
    assert.ok(widths[1] <= 44 * 17 + 1, "Regular stops at its ceiling: " + widths[1]);
  },
  async "a layout choice equal to the style survives a style switch"({ load, call, state }) {
    await load("# Head\n\nOne paragraph that is here.");
    const style = (scope, property, value) => call("style", { scope, property, value });
    const look = async () => (await state()).appearance.settings;
    await style("document", "preset", "everyday");
    // Everyday is Regular. Choosing Regular is a deliberate choice, not a no-op.
    await style("document", "lineSpacing", "regular");
    assert.deepEqual(await look().then(s => [s.lineSpacing.value, s.lineSpacing.from]), ["regular", "document"]);
    await style("document", "preset", "editorial");
    assert.equal((await look()).lineSpacing.value, "regular", "the chosen Regular survives Editorial's Loose");
    await style("document", "lineSpacing", null);
    assert.equal((await look()).lineSpacing.value, "loose", "resetting takes Editorial's Loose");
    // The same for Width: a manual Wide survives Journal, and reset takes Narrow.
    await style("document", "column", "wide");
    await style("document", "preset", "journal");
    assert.equal((await look()).column.value, "wide", "the chosen Wide survives Journal");
    await style("document", "column", null);
    assert.equal((await look()).column.value, "narrow", "resetting takes Journal's Narrow");
  },
  async "a table is as wide as the text at every column width"({ load, call, page }) {
    const text = "A paragraph long enough to fill the whole column of the note, twice over if it has to, so its width is the column's.\n\n| a | b |\n| - | - |\n| 1 | 2 |";
    for (const width of [1100, 360]) {
      await page.setViewportSize({ width, height: 800 });
      await load(text);
      for (const value of ["narrow", "regular", "wide"]) {
        await call("style", { scope: "document", property: "column", value });
        // Checked part of the way through the glide, and again once it has arrived.
        for (const arrived of [false, true]) {
        if (arrived) await page.waitForFunction(() => !document.documentElement.classList.contains("column-moving"));
        const [column, table] = await page.evaluate(() => {
          const line = document.querySelector(".cm-content > .cm-line"), style = getComputedStyle(line);
          return [line.clientWidth - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight), document.querySelector(".tablewrap table").getBoundingClientRect().width];
        });
        assert.ok(Math.abs(column - table) <= 2, width + "px at " + value + ": text " + column + ", table " + table);
        }
      }
    }
  },
  async "files attached together keep their order, an unreadable one does not stop the rest"({ load, page, source, settle }) {
    await load("");
    await page.evaluate(() => {
      const real = File.prototype.arrayBuffer;
      File.prototype.arrayBuffer = function () { return this.name === "gone.pdf" ? Promise.reject(Error("gone")) : real.call(this); };
    });
    await page.evaluate(() => window.commonplace.call("attach", { name: "gone.pdf", type: "application/pdf", data: "JVBERg==" }));
    const png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==";
    for (const [i, name] of ["1.png", "2.pdf", "3.png", "4.pdf"].entries())
      await page.evaluate(([n, d]) => window.commonplace.call("attach", { name: n, type: n.endsWith("png") ? "image/png" : "application/pdf", data: d }), [name, png]);
    await settle();
    assert.deepEqual((await source()).match(/assets\/\d\.\w+/g), ["assets/1.png", "assets/2.pdf", "assets/3.png", "assets/4.pdf"]);
  },
  async "a picture inside a line offers no size or card"({ load, call, page }) {
    await load("Words ![dot](assets/tide-chart.svg) more words.");
    for (const id of ["imageSize", "pictureForm"]) assert.equal(await call("run", { id, args: { position: 8 } }), false, id);
  },
  async "folded sections stay folded when they move or when a section moves past them"({ load, call, page, run, state, settle }) {
    for (const folded of [0, 1]) {
      await load("# A\n\nalpha\n\n# B\n\nbeta\n\n# C\n\ngamma");
      await call("foldAt", { index: folded }); await settle();
      await page.locator(".cm-line").first().click({ position: { x: 5, y: 5 } });
      await run("moveDown"); await settle();
      assert.deepEqual((await state()).outline.map(heading => heading.text + (heading.folded ? "*" : "")), folded === 0 ? ["B", "A*", "C"] : ["B*", "A", "C"]);
    }
  },
  async "a move that is refused changes nothing, and a paragraph passing a numbered list leaves it as written"({ load, page, run, source, settle, key }) {
    await load("# A\n\na\n\n# B\n\nb");
    await page.locator(".cm-line", { hasText: /^B$/ }).first().click();
    await key("End");
    await page.keyboard.type("z"); await settle();
    await run("moveDown"); await run("undo"); await settle();
    assert.equal(await source(), "# A\n\na\n\n# B\n\nb", "a refused move adds nothing to the history: one undo takes back the typing");
    await run("redo"); await page.keyboard.type("y"); await settle();
    assert.match(await source(), /# Bzy\n\nb/, "selection untouched");
    await load("para\n\n1. 1\n1. 1\n1. 1");
    await page.locator(".cm-line", { hasText: "para" }).first().click();
    await key("Home");
    await run("moveDown"); await settle();
    assert.equal(await source(), "1. 1\n1. 1\n1. 1\n\npara");
    await page.keyboard.type("Q"); await settle();
    assert.equal(await source(), "1. 1\n1. 1\n1. 1\n\nQpara", "the caret travelled with the paragraph");
    await key("Backspace");
    await run("moveDown"); await settle();
    assert.equal(await source(), "1. 1\n1. 1\n1. 1\n\npara", "it is already last");
    await run("moveUp"); await settle();
    assert.equal(await source(), "para\n\n1. 1\n1. 1\n1. 1");
    await load("1. 1\n1. 1\n1. 1\n\npara");
    const grip = async word => { const box = await beside(page, page.locator(".cm-line", { hasText: word }).first()); await page.mouse.move(box.x + 40, box.y + 8); await settle(); return page.locator(".blockhandle").boundingBox(); };
    const handle = await grip("para"), top = await beside(page, page.locator(".cm-line", { hasText: "1. 1" }).first()).catch(() => null) ?? await beside(page, page.locator(".cm-line").first());
    await page.mouse.move(handle.x + 4, handle.y + 4); await page.mouse.down();
    await page.mouse.move(handle.x + 20, handle.y - 20, { steps: 4 });
    await page.mouse.move(top.x + 40, top.y + 1, { steps: 6 });
    await page.mouse.up(); await settle();
    assert.equal(await source(), "para\n\n1. 1\n1. 1\n1. 1", "a drag leaves the list numbers as written");
  },
  async "moving and indenting numbered items are each one undo step"({ load, page, settle, source, run, key }) {
    const original = "1. one\n2. two\n3. three";
    for (const [name, act, expected] of [["move down", () => run("moveDown"), "1. two\n2. one\n3. three"], ["move up", () => run("moveUp"), "1. one\n2. two\n3. three"], ["indent", () => key("Tab"), "1. one\n   1. two\n2. three"]]) {
      await load(name === "move up" ? "1. one\n2. two\n3. three" : original);
      await page.locator(".cm-line", { hasText: name === "move up" ? "two" : name === "indent" ? "two" : "one" }).first().click();
      await act(); await settle();
      const result = await source();
      if (name === "move up") assert.equal(result, "1. two\n2. one\n3. three"); else assert.equal(result, expected, name);
      await run("undo");
      assert.equal(await source(), name === "move up" ? "1. one\n2. two\n3. three" : original, name + ": one undo");
    }
  },
});

// A phone-width screen with touch: the handle may never reach into the text.
suite({
  async "on a narrow touch screen the drag handle stays left of the text"({ load, page, settle }) {
    await load("Plain words here.\n\n> A quoted line.\n\n- [ ] a task\n\n1. numbered");
    let checked = 0;
    for (const word of ["Plain words", "A quoted line", "a task", "numbered"]) {
      await page.locator(".cm-line", { hasText: word }).first().tap(); await settle();
      const grip = await page.locator(".blockhandle[data-shown]").boundingBox().catch(() => null);
      if (!grip) continue; // no room for one: nothing to cover the text
      const text = await page.evaluate(w => {
        const row = [...document.querySelectorAll(".cm-line")].find(line => line.textContent.includes(w)), range = document.createRange();
        range.selectNodeContents(row);
        return Math.min(...[...range.getClientRects()].map(rect => rect.left));
      }, word);
      checked++;
      assert.ok(grip.x + grip.width <= text + 0.5, `${word}: handle ends at ${grip.x + grip.width}, text begins at ${text}`);
    }
    assert.ok(checked >= 2, "handles were measured: " + checked);
  },
}, { viewport: { width: 390, height: 800 }, hasTouch: true, isMobile: true });

// J16 data safety and pointer cases added with the drag hardening batch.
suite({
  async "a drag cancelled by a hidden page leaves the note and undo history untouched"({ load, page, settle, source, run }) {
    const original = "One.\n\nTwo.\n\nThree.\n\nFour.";
    await load(original);
    await page.locator(".cm-line", { hasText: "Three." }).first().click();
    await page.keyboard.press("End"); await page.keyboard.type("x"); await settle();
    const typed = original.replace("Three.", "Three.x");
    assert.equal(await source(), typed);
    const two = await beside(page, page.locator(".cm-line", { hasText: "Two." }).first());
    await page.mouse.move(two.x + 20, two.y + 8); await page.mouse.move(two.x + 30, two.y + 8);
    await page.waitForSelector(".blockhandle[data-shown]");
    const grip = await page.locator(".blockhandle").boundingBox();
    await page.mouse.move(grip.x + 4, grip.y + 4); await page.mouse.down();
    await page.mouse.move(grip.x + 4, grip.y + 120, { steps: 6 });
    assert.equal(await page.locator(".dragcard").count(), 1);
    await page.evaluate(() => {
      Object.defineProperty(document, "hidden", { configurable: true, get: () => true });
      document.dispatchEvent(new Event("visibilitychange"));
    });
    await page.waitForFunction(() => !document.querySelector(".dragcard"));
    assert.equal(await page.locator(".dropslot").count(), 0, "the slot is gone");
    await page.mouse.up(); await settle();
    assert.equal(await source(), typed, "the cancelled drag changed nothing");
    await run("undo"); await settle();
    assert.equal(await source(), original, "one undo takes back the typing: the cancel added no step");
  },

  async "switching notes mid-drag cancels before the switch and never drops into the new note"({ load, page, settle, source, call }) {
    const original = "One.\n\nTwo.\n\nThree.";
    await load(original);
    const two = await beside(page, page.locator(".cm-line", { hasText: "Two." }).first());
    await page.mouse.move(two.x + 20, two.y + 8); await page.mouse.move(two.x + 30, two.y + 8);
    await page.waitForSelector(".blockhandle[data-shown]");
    const grip = await page.locator(".blockhandle").boundingBox();
    await page.mouse.move(grip.x + 4, grip.y + 4); await page.mouse.down();
    await page.mouse.move(grip.x + 4, grip.y + 120, { steps: 6 });
    assert.equal(await page.locator(".dragcard").count(), 1);
    await call("note", { id: "shore" });
    assert.equal(await page.locator(".dragcard, .dropslot").count(), 0, "nothing of the old drag shows on the new note");
    assert.equal(await page.evaluate(() => document.documentElement.classList.contains("dragging")), false);
    await page.mouse.up(); await settle();
    await call("note", { id: "blank" });
    assert.equal(await source(), original, "the first note is unchanged");
  },

  async "Escape during the landing leaves one change and one undo step"({ load, page, settle, source, run, key }) {
    const original = "One.\n\nTwo.\n\nThree.\n\nFour.";
    await load(original);
    const two = await beside(page, page.locator(".cm-line", { hasText: "Two." }).first());
    await page.mouse.move(two.x + 20, two.y + 8); await page.mouse.move(two.x + 30, two.y + 8);
    await page.waitForSelector(".blockhandle[data-shown]");
    const grip = await page.locator(".blockhandle").boundingBox(), four = await beside(page, page.locator(".cm-line", { hasText: "Four." }).first());
    await page.mouse.move(grip.x + 4, grip.y + 4); await page.mouse.down();
    await page.mouse.move(grip.x + 4, four.y + four.height + 30, { steps: 8 });
    await page.mouse.up();
    await page.keyboard.press("Escape");
    await page.waitForFunction(() => !document.querySelector(".dragcard"));
    await settle();
    const moved = "One.\n\nThree.\n\nFour.\n\nTwo.";
    assert.equal(await source(), moved, "the drop stands");
    await run("undo"); await settle();
    assert.equal(await source(), original, "one undo restores the note");
    await run("redo"); await settle();
    assert.equal(await source(), moved, "the drop was one undo step");
    await run("undo"); await settle();
    assert.equal(await source(), original, "and the Escape added no step of its own");
  },

  async "typing, then a drag, then undo twice takes back the drag first and then the typing"({ load, page, settle, source, run }) {
    const original = "One.\n\nTwo.\n\nThree.";
    await load(original);
    await page.waitForTimeout(600);
    await page.locator(".cm-line", { hasText: "Three." }).first().click();
    await page.keyboard.press("End"); await page.keyboard.type("x"); await settle();
    const typed = "One.\n\nTwo.\n\nThree.x";
    const two = await beside(page, page.locator(".cm-line", { hasText: "Two." }).first());
    await page.mouse.move(two.x + 20, two.y + 8); await page.mouse.move(two.x + 30, two.y + 8);
    await page.waitForSelector(".blockhandle[data-shown]");
    const grip = await page.locator(".blockhandle").boundingBox(), three = await beside(page, page.locator(".cm-line", { hasText: "Three." }).first());
    await page.mouse.move(grip.x + 4, grip.y + 4); await page.mouse.down();
    await page.mouse.move(grip.x + 4, three.y + three.height + 30, { steps: 8 });
    await page.mouse.up(); await settle();
    await page.waitForFunction(() => !document.querySelector(".dragcard"));
    assert.equal(await source(), "One.\n\nThree.x\n\nTwo.");
    await run("undo"); await settle();
    assert.equal(await source(), typed, "the drag is undone first");
    await run("undo"); await settle();
    assert.equal(await source(), original, "then the typing");
  },

  async "with Reduce Motion a drag still follows the pointer and lands instantly with no animation"({ load, page, settle, source }) {
    await page.emulateMedia({ reducedMotion: "reduce" });
    const original = "One.\n\nTwo.\n\nThree.\n\nFour.";
    await load(original);
    await page.evaluate(() => {
      window.moves = 0; const animate = Element.prototype.animate;
      Element.prototype.animate = function (...args) { window.moves++; return animate.apply(this, args); };
    });
    const two = await beside(page, page.locator(".cm-line", { hasText: "Two." }).first());
    await page.mouse.move(two.x + 20, two.y + 8); await page.mouse.move(two.x + 30, two.y + 8);
    await page.waitForSelector(".blockhandle[data-shown]");
    const grip = await page.locator(".blockhandle").boundingBox(), four = await beside(page, page.locator(".cm-line", { hasText: "Four." }).first());
    await page.mouse.move(grip.x + 4, grip.y + 4); await page.mouse.down();
    await page.mouse.move(grip.x + 4, grip.y + 80, { steps: 5 });
    const card = await page.locator(".dragcard").boundingBox();
    await page.mouse.move(grip.x + 4, grip.y + 140, { steps: 5 });
    const moved = await page.locator(".dragcard").boundingBox();
    assert.ok(Math.abs((moved.y - card.y)) > 1 || moved.y > card.y, "the card still follows the pointer");
    await page.mouse.move(grip.x + 4, four.y + four.height + 30, { steps: 8 });
    await page.mouse.up();
    assert.equal(await page.locator(".dragcard").count(), 0, "no glide out: the card is gone immediately");
    await settle();
    assert.equal(await page.evaluate(() => window.moves), 0, "no Web Animations were started");
    assert.equal(await page.evaluate(() => document.getAnimations().length), 0, "no CSS animations either");
    assert.equal(await source(), "One.\n\nThree.\n\nFour.\n\nTwo.", "the drop still works");
  },

  async "the handle is hidden in Source view and hides when Source opens"({ load, page, settle, run }) {
    await load("One.\n\nTwo.\n\nThree.");
    const two = await beside(page, page.locator(".cm-line", { hasText: "Two." }).first());
    await page.mouse.move(two.x + 20, two.y + 8); await page.mouse.move(two.x + 30, two.y + 8);
    await page.waitForSelector(".blockhandle[data-shown]");
    await run("source");
    assert.equal(await page.locator(".blockhandle[data-shown]").count(), 0, "Source opening puts the handle away");
    await page.mouse.move(two.x + 10, two.y + 4); await page.mouse.move(two.x + 30, two.y + 8); await settle();
    assert.equal(await page.locator(".blockhandle[data-shown]").count(), 0, "no handle shows in Source view");
    await run("source");
  },

  async "a solo picture is carried by its body with its caption and width, and a press selects its line"({ load, page, settle, source, run, message, call }) {
    const original = "Before.\n\n![A chart](assets/tide-chart.svg \"Tide heights\")\n\nAfter.";
    await load(original);
    await page.waitForFunction(() => document.querySelector(".picture img")?.complete); await settle();
    await call("imageWidth", { position: 10, width: 40 });
    const figure = page.locator(".picture.solo").first();
    const drawn = await figure.evaluate(node => ({ width: node.style.width, caption: node.querySelector(".caption")?.textContent }));
    assert.equal(drawn.caption, "Tide heights");
    const img = await figure.locator("img").boundingBox();
    await page.mouse.move(img.x + img.width / 2, img.y + Math.min(img.height / 2, 20));
    await page.mouse.down();
    await page.mouse.move(img.x + img.width / 2, img.y + Math.min(img.height / 2, 20) + 30, { steps: 5 });
    assert.equal(await page.locator(".dragcard").count(), 1, "the picture is carried by itself");
    const card = await page.evaluate(() => { const c = document.querySelector(".dragcard"); return { caption: c.querySelector(".caption")?.textContent, width: c.querySelector(".picture")?.style.width, img: !!c.querySelector(".picture img") }; });
    assert.equal(card.caption, "Tide heights", "the card shows the caption");
    assert.equal(card.width, drawn.width, "and the chosen width");
    assert.equal(card.img, true, "and the picture");
    const after = await beside(page, page.locator(".cm-line", { hasText: "After." }).first());
    await page.mouse.move(img.x + img.width / 2, after.y + after.height + 30, { steps: 8 });
    await page.mouse.up(); await settle();
    await page.waitForFunction(() => !document.querySelector(".dragcard"));
    assert.equal(await source(), "Before.\n\nAfter.\n\n![A chart](assets/tide-chart.svg \"Tide heights\")", "the picture line moved whole");
    await run("undo"); await settle();
    assert.equal(await source(), original);
    // A press that goes nowhere selects the picture's whole line.
    const again = await page.locator(".picture.solo img").boundingBox();
    await page.mouse.move(again.x + again.width / 2, again.y + Math.min(again.height / 2, 20));
    await page.mouse.down(); await page.mouse.up(); await settle();
    await run("copyMarkdown");
    assert.equal((await message("copy")).text, "![A chart](assets/tide-chart.svg \"Tide heights\")");
  },

  async "dragging a missing picture keeps its link and placeholder"({ load, page, settle, source }) {
    const original = "Before.\n\n![Missing photo](assets/not-there.png)\n\nAfter.";
    await load(original);
    const missing = page.locator(".missing").first();
    assert.equal(await missing.count(), 1, "the missing placeholder is shown");
    const box = await beside(page, page.locator(".cm-line", { hasText: "Missing photo" }).first());
    await page.mouse.move(box.x + 30, box.y + 5); await page.mouse.move(box.x + 20, box.y + 8);
    await page.waitForSelector(".blockhandle[data-shown]");
    const grip = await page.locator(".blockhandle").boundingBox(), after = await beside(page, page.locator(".cm-line", { hasText: "After." }).first());
    await page.mouse.move(grip.x + 4, grip.y + 4); await page.mouse.down();
    await page.mouse.move(grip.x + 4, grip.y + 50, { steps: 4 });
    assert.match(await page.locator(".dragcard").textContent(), /Missing photo/);
    await page.mouse.move(grip.x + 4, after.y + after.height + 30, { steps: 8 });
    await page.mouse.up(); await settle();
    await page.waitForFunction(() => !document.querySelector(".dragcard"));
    assert.equal(await source(), "Before.\n\nAfter.\n\n![Missing photo](assets/not-there.png)", "the link is unchanged");
  },

  async "the table is dragged whole to the top and the bottom and its cell editor closes first"({ load, page, settle, source, run }) {
    const original = "Before.\n\n| a | b |\n|---|---|\n| 1 | 2 |\n\nAfter.";
    const box = async () => page.evaluate(() => {
      const c = document.querySelector(".tablewrap"), r = c.getBoundingClientRect(), range = document.createRange();
      range.selectNodeContents(c);
      const left = [...range.getClientRects()].reduce((least, q) => Math.min(least, q.left), Infinity);
      return { left: isFinite(left) ? left : r.left, y: r.top + Math.min(r.height / 2, 14) };
    });
    await load(original);
    // Editing a cell closes as soon as the drag lifts.
    await page.locator(".tablewrap td").first().click(); await settle();
    assert.ok(await page.locator(".tablewrap .editing").count() > 0, "the cell editor is open");
    let at = await box();
    await page.mouse.move(at.left - 30, at.y); await page.mouse.move(at.left - 20, at.y);
    await page.waitForSelector(".blockhandle[data-shown]");
    let grip = await page.locator(".blockhandle").boundingBox();
    await page.mouse.move(grip.x + 4, grip.y + 4); await page.mouse.down();
    await page.mouse.move(grip.x + 4, grip.y + 60, { steps: 5 });
    assert.equal(await page.locator(".tablewrap .editing").count(), 0, "the cell editor closed when the drag started");
    assert.equal(await page.locator(".dragcard").count(), 1);
    await page.mouse.move(grip.x + 4, 0, { steps: 8 });
    await page.mouse.up(); await settle();
    await page.waitForFunction(() => !document.querySelector(".dragcard"));
    assert.equal(await source(), "| a | b |\n|---|---|\n| 1 | 2 |\n\nBefore.\n\nAfter.", "the whole table lands first");
    await run("undo"); await settle();
    assert.equal(await source(), original);
    // Drag to the bottom slot: never split.
    at = await box();
    await page.mouse.move(at.left - 30, at.y); await page.mouse.move(at.left - 20, at.y);
    await page.waitForSelector(".blockhandle[data-shown]");
    grip = await page.locator(".blockhandle").boundingBox();
    const after = await beside(page, page.locator(".cm-line", { hasText: "After." }).first());
    await page.mouse.move(grip.x + 4, grip.y + 4); await page.mouse.down();
    await page.mouse.move(grip.x + 4, after.y + after.height + 30, { steps: 10 });
    await page.mouse.up(); await settle();
    await page.waitForFunction(() => !document.querySelector(".dragcard"));
    assert.equal(await source(), "Before.\n\nAfter.\n\n| a | b |\n|---|---|\n| 1 | 2 |", "the whole table lands last");
  },
});

// J16b: nesting by drag, added with the level-aware block model.
suite({
  async "a list item nests by dragging right and comes back out by dragging left"({ load, page, settle, source, run }) {
    const line = text => page.locator(".cm-line", { hasText: text }).first();
    // Hover 40px left of the line's first drawn character, at any nesting.
    const marginOf = async locator => {
      const box = await locator.boundingBox();
      const left = await locator.evaluate(node => {
        const range = document.createRange(); range.selectNodeContents(node);
        return Math.min(...[...range.getClientRects()].map(rect => rect.left));
      });
      return { ...box, x: left - 40 };
    };
    const grip = async text => {
      const box = await marginOf(line(text));
      await page.mouse.move(box.x + 20, box.y + 8); await page.mouse.move(box.x + 24, box.y + 8);
      await page.waitForSelector(".blockhandle[data-shown]");
      const at = await page.locator(".blockhandle").boundingBox();
      await page.mouse.move(at.x + 4, at.y + 4); await page.mouse.down();
      await page.mouse.move(at.x + 4, at.y + 40, { steps: 4 });
      return { at, box };
    };
    await load("- alpha\n- beta\n- gamma");
    let { box } = await grip("beta");
    const alpha = await marginOf(line("alpha"));
    // Right of the margin widens the levels: below alpha's line, beta becomes its child.
    await page.mouse.move(alpha.x + 80, alpha.y + alpha.height + 2, { steps: 10 });
    await page.mouse.up(); await settle();
    await page.waitForFunction(() => !document.querySelector(".dragcard"));
    assert.equal(await source(), "- alpha\n  - beta\n- gamma", "nested under alpha");
    await run("undo"); await settle();
    assert.equal(await source(), "- alpha\n- beta\n- gamma", "one undo");
    // From the nested place, the margin narrows to the first level: it comes back out.
    await load("- alpha\n  - beta\n- gamma");
    ({ box } = await grip("beta"));
    await page.mouse.move(box.x + 20, box.y + box.height + 2, { steps: 10 });
    await page.mouse.up(); await settle();
    await page.waitForFunction(() => !document.querySelector(".dragcard"));
    assert.equal(await source(), "- alpha\n- beta\n- gamma", "out beside alpha");
  },
});
