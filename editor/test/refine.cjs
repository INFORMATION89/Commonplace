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
const firstText = (page, mark = null) => page.evaluate(mark => {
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
}, mark);
const words = (name, count) => Array.from({ length: count }, (_, i) => name + i).join(" ");
const marked = Array.from({ length: 80 }, (_, i) => words(`p${i}w`, 55)).join("\n\n");
const giant = Array.from({ length: 10 }, (_, i) => words(`p${i}w`, 600)).join("\n\n");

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
  async "a style change keeps the reading place, and focus does not scroll"({ load, call, page, settle }) {
    await load(marked);
    await page.evaluate(() => scrollTo(0, 1500)); await settle();
    const before = await firstText(page);
    await call("style", { scope: "document", property: "density", value: "compact" });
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
    for (const value of ["compact", "spacious", "compact", "comfortable"]) {
      await call("style", { scope: "document", property: "density", value });
      const now = await firstText(page, before);
      assert.equal(now.text, before.text, value);
      assert.ok(Math.abs(now.top - before.top) <= 2, value + ": " + (now.top - before.top));
    }
    await call("style", { scope: "application", property: "bodySize", value: 20 });
    await call("style", { scope: "application", property: "bodySize", value: 17 });
    assert.ok(Math.abs((await firstText(page, before)).top - before.top) <= 2);
    await page.evaluate(() => scrollTo(0, 0)); await settle();
    await call("style", { scope: "document", property: "density", value: "spacious" });
    assert.equal(await page.evaluate(() => scrollY), 0, "at the top it stays at the top");
  },
  async "the line being read holds in any typeface, in short and very long paragraphs"({ load, call, page, settle }) {
    // Installed fonts differ between systems, and so do the guessed heights.
    for (const text of [marked, giant]) for (const font of ["Verdana, 'DejaVu Sans'", "'Arial Narrow', 'Liberation Sans Narrow', serif"]) {
      const style = await page.addStyleTag({ content: `.cm-editor .cm-line { font-family: ${font} !important; }` });
      await call("style", { scope: "document", property: "density", value: "comfortable" });
      await load(text);
      for (const y of [700, 1500, 2036, 3000, 4032]) {
        await page.evaluate(to => scrollTo(0, to), y); await settle();
        const before = await firstText(page);
        for (const value of ["compact", "spacious", "comfortable"]) {
          await call("style", { scope: "document", property: "density", value });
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
    const three = await page.locator(".cm-line", { hasText: "three" }).first().boundingBox();
    await page.mouse.move(three.x + 40, three.y + 8); await settle();
    const grip = await page.locator(".blockhandle").boundingBox();
    const one = await page.locator(".cm-line", { hasText: "one" }).first().boundingBox();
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
      await call("style", { scope: "section", role: "body", property: "weight", value: 700 });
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
    await call("imageWidth", { position, width: 60 }); await settle();
    assert.equal(await page.locator(".sizebadge").textContent(), "60%");
    await page.locator(".grip").focus();
    await page.keyboard.press("Shift+ArrowRight"); await settle();
    assert.equal(await page.locator(".sizebadge").textContent(), "61%");
    // The handle keeps the keyboard, so steps can follow each other.
    await page.keyboard.press("ArrowRight"); await settle();
    assert.equal(await page.locator(".sizebadge").textContent(), "66%");
    await page.locator(".picture").hover();
    await page.locator(".sizebadge").click(); await settle();
    const asked = await page.evaluate(() => window.native.sizes);
    assert.deepEqual([asked.position, asked.width, asked.choices], [position, 66, [100, 90, 80, 70, 60, 50]]);
    await call("imageWidth", { position, width: 100 }); await settle();
    assert.equal(await page.locator(".picture").evaluate(node => node.style.width), "");
    await run("undo"); await settle();
    assert.equal(await page.locator(".sizebadge").textContent(), "66%");
    assert.equal(await source(), text, "size is not written into the note");
  },
  async "spacing numbers, densities and redundant choices at every scope"({ load, call, state, page }) {
    await load("# Head\n\nOne paragraph that is here.");
    const style = (scope, property, value, role) => call("style", { scope, property, value, role });
    const look = async () => (await state()).appearance.settings;
    const line = () => page.evaluate(() => document.documentElement.style.getPropertyValue("--body-lineHeight"));
    await style("document", "density", "compact");
    assert.equal((await look()).lineSpacing.value, 92);
    await style("document", "lineSpacing", 120.4);
    assert.deepEqual(await look().then(s => [s.lineSpacing.value, s.lineSpacing.from]), [120, "document"], "a number beats its scope's density, on its step");
    await style("application", "lineSpacing", 140);
    assert.equal((await look()).lineSpacing.value, 120, "nearer wins");
    await style("document", "density", "spacious");
    assert.deepEqual(await look().then(s => [s.lineSpacing.value, s.paragraphSpacing.value]), [112, 267], "choosing a preset clears the numbers");
    await style("document", "density", null);
    assert.deepEqual(await look().then(s => [s.lineSpacing.value, s.paragraphSpacing.value]), [140, 100], "a nearer scope's nothing follows the farther number");
    await style("document", "lineSpacing", 140);
    assert.equal((await look()).lineSpacing.from, "application", "the same as inherited is not stored");
    await style("application", "lineSpacing", 150);
    assert.equal((await look()).lineSpacing.value, 150, "so it follows a later change");
    await style("application", "lineSpacing", null);
    await style("document", "lineSpacing", 80);
    assert.equal(await line(), "1.28");
    await style("document", "bodySize", 17);
    assert.equal((await look()).bodySize.from, "application", "a redundant size is not stored");
    for (const scope of ["notebook", "document", "section", "paragraph"]) {
      await page.locator(".cm-line", { hasText: "One paragraph" }).click();
      await style(scope, "weight", 400, "body");
      assert.notEqual((await state()).appearance.roles.body.weight.from, scope, scope + " stored a redundant value");
      await style(scope, "weight", 600, "body");
      assert.equal((await state()).appearance.roles.body.weight.from, scope);
      await style(scope, "weight", null, "body");
    }
    await style("document", "measure", 70);
    assert.equal((await look()).column.value, 70);
    const share = () => page.evaluate(() => { const l = document.querySelector(".cm-line:last-child"), s = getComputedStyle(l); return l.clientWidth - parseFloat(s.paddingLeft) - parseFloat(s.paddingRight); });
    const seventy = await share();
    await style("document", "measure", 100);
    assert.ok(await share() > seventy * 1.3, "the column follows its percentage");
    await style("document", "measure", "regular");
    assert.ok((await look()).column.value > 40);
  },
  async "a table is as wide as the text at every column width"({ load, call, page }) {
    const text = "A paragraph long enough to fill the whole column of the note, twice over if it has to, so its width is the column's.\n\n| a | b |\n| - | - |\n| 1 | 2 |";
    for (const width of [1100, 360]) {
      await page.setViewportSize({ width, height: 800 });
      await load(text);
      for (const value of [40, 70, 100, "regular"]) {
        await call("style", { scope: "document", property: "measure", value });
        const [column, table] = await page.evaluate(() => {
          const line = document.querySelector(".cm-content > .cm-line"), style = getComputedStyle(line);
          return [line.clientWidth - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight), document.querySelector(".tablewrap table").getBoundingClientRect().width];
        });
        assert.ok(Math.abs(column - table) <= 2, width + "px at " + value + ": text " + column + ", table " + table);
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
  async "spacing numbers that match no name are called custom, and a name can be chosen again"({ load, call, state }) {
    await load("Words.");
    const look = async () => (await state()).appearance.settings;
    await call("style", { scope: "document", property: "lineSpacing", value: 130 });
    assert.equal((await look()).density.value, "custom");
    await call("style", { scope: "document", property: "density", value: "comfortable" });
    assert.deepEqual(await look().then(s => [s.density.value, s.lineSpacing.value]), ["comfortable", 100]);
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
    const grip = async word => { const box = await page.locator(".cm-line", { hasText: word }).first().boundingBox(); await page.mouse.move(box.x + 40, box.y + 8); await settle(); return page.locator(".blockhandle").boundingBox(); };
    const handle = await grip("para"), top = await page.locator(".cm-line", { hasText: "1. 1" }).first().boundingBox().catch(() => null) ?? await page.locator(".cm-line").first().boundingBox();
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
      const grip = await page.locator(".blockhandle").boundingBox().catch(() => null);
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
