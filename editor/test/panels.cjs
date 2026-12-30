// What the native panels ask of the editor, through the same protocol.
const assert = require("node:assert/strict");
const { suite } = require("./harness.cjs");
const top = page => page.evaluate(() => document.querySelector(".cm-line").getBoundingClientRect().top);
const variable = (page, name) => page.evaluate(n => getComputedStyle(document.documentElement).getPropertyValue(n).trim(), name);

suite({
  async "search shows results without moving the caret, then selects one"({ load, call, state, page, run, key, source }) {
    await load("# Tides\n\nThe **harbor** is calm.\n\n# Boats\n\nA harbour and a harbor.\n\n| place |\n| --- |\n| harbor |");
    await key("ControlOrMeta+Home");
    await call("search", { text: "harbor" });
    const { search } = await state();
    assert.equal(search.hits.length, 4);
    assert.deepEqual(search.groups.map(group => group.heading), ["Tides", "Boats"]);
    assert.equal(search.groups[1].hits.at(-1).exact, false);
    assert.equal(await page.locator(".hit").count(), 3);
    assert.equal(await page.evaluate(() => CSS.highlights.get("hit").size), 1);
    assert.equal(await page.evaluate(() => getSelection().toString()), "");
    await run("findNext"); await run("findNext");
    assert.equal((await state()).search.hit, 2);
    await call("hit", { index: 0 });
    assert.equal(await page.evaluate(() => getSelection().toString()), "harbor");
    assert.equal(await call("replace", { text: "port" }), 3);
    assert.equal((await state()).search.hits.length, 1);
    await call("replace", { text: "port", index: 0 });
    assert.equal(await source(), "# Tides\n\nThe **port** is calm.\n\n# Boats\n\nA port and a port.\n\n| place |\n| --- |\n| port |");
    await call("endSearch");
    assert.equal(await page.locator(".hit").count(), 0);
    await run("undo");
    assert.ok((await source()).includes("harbour"));
  },
  async "outline, folding and following a result into a folded section"({ load, call, state, page, run }) {
    await load("# One\n\nalpha\n\n## Two\n\nbeta\n\n# Three\n\ngamma");
    const { outline } = await state();
    assert.deepEqual(outline.map(({ text, level }) => text + level), ["One1", "Two2", "Three1"]);
    await call("foldAt", { index: 0 });
    assert.equal((await state()).outline[0].folded, true);
    assert.equal(await page.getByText("beta").count(), 0);
    await call("search", { text: "beta" });
    assert.equal(await page.locator(".hit").count(), 1);
    await run("foldAll"); await call("goTo", { index: 2 });
    assert.equal((await state()).section, 2);
    await run("unfoldAll");
    assert.ok((await state()).outline.every(heading => !heading.folded));
  },
  async "folding a section longer than the view folds all of it"({ load, run, page }) {
    await load(`# A\n\n${`${"words ".repeat(300)}\n\n`.repeat(1500)}end of A\n\n# B\n\nb`);
    assert.equal(await run("foldAll"), true);
    assert.equal(await page.getByText("end of A").count(), 0);
    assert.equal(await page.locator(".cm-line", { hasText: "words words" }).count(), 0);
    assert.equal(await page.getByText("B", { exact: true }).count(), 1);
  },
  async "statistics count visible words after a pause"({ load, page, state }) {
    await load("**one** two [three](https://example.com)");
    await page.waitForTimeout(400);
    const { statistics } = await state();
    assert.equal(statistics.words, 3);
  },
  async "notes keep their own text, caret and history"({ load, call, type, key, source, state }) {
    await load("mine"); await key("End"); await type("!");
    await call("note", { id: "shore" });
    assert.equal((await state()).note.id, "shore");
    assert.equal((await state()).commands.undo.enabled, false);
    await call("note", { id: "blank" });
    await type("?");
    assert.equal(await source(), "mine!?");
    await key("ControlOrMeta+z"); await key("ControlOrMeta+z");
    assert.ok(!(await source()).includes("?"));
  },
  async "typography cascades from app to paragraph and resets"({ load, call, state, page, caret }) {
    await load("# One\n\nalpha\n\n# Two\n\nbeta");
    const set = (scope, role, property, value) => call("style", { scope, role, property, value });
    const weight = text => page.evaluate(t => getComputedStyle([...document.querySelectorAll(".cm-line")].find(line => line.textContent === t)).fontWeight, text);
    await set("application", "body", "weight", "semibold");
    assert.deepEqual([await weight("alpha"), await weight("beta")], ["600", "600"]);
    await caret("alpha");
    await set("section", "body", "weight", "bold");
    assert.deepEqual([await weight("alpha"), await weight("beta")], ["700", "600"]);
    assert.equal((await state()).appearance.roles.body.weight.from, "section");
    await set("paragraph", "body", "weight", "regular");
    assert.equal(await weight("alpha"), "400");
    await call("styleReset", { scope: "paragraph" });
    assert.equal(await weight("alpha"), "700");
    await call("styleReset", { scope: "section" });
    assert.equal(await weight("alpha"), "600");
    assert.equal(await call("style", { scope: "document", role: "constructor", property: "x", value: 1 }), null);
  },
  async "appearance changes hold the reading position and never touch the note"({ call, run, key, message, page, settle }) {
    await call("note", { id: "everything" });
    const source = async () => { await page.focus(".cm-content"); await key("ControlOrMeta+a"); await run("copyMarkdown"); return (await message("copy")).text; };
    const before = await source();
    assert.ok(before.length > 900);
    await page.evaluate(() => scrollTo(0, 900));
    await settle();
    const visible = () => page.evaluate(() => [...document.querySelectorAll(".cm-line")].find(line => line.getBoundingClientRect().bottom > 4 && line.textContent.trim())?.textContent);
    const text = await visible();
    for (const [property, value] of [["preset", "editorial"], ["column", "narrow"], ["lineSpacing", "loose"], ["bodySize", 120], ["treatment", "expressive"], ["palette", "wada-1"]]) {
      await call("style", { scope: "document", property, value });
      await page.waitForTimeout(60);
      assert.equal(await visible(), text, property);
    }
    assert.equal(await variable(page, "--body-size"), "20.4px");
    assert.equal(await source(), before);
  },
  async "palettes: stable identity, regenerate, custom, favorite"({ call, state, load }) {
    await load("x");
    const first = (await state()).appearance.palette;
    await call("title", { text: "Renamed" });
    assert.equal((await state()).appearance.palette, first);
    await call("regenerate");
    const second = (await state()).appearance.palette;
    assert.notEqual(second, first);
    await call("savePalette", { name: "Mine", colors: ["#aa3355", "#224466"], dark: "#ff88aa" });
    const { palette, palettes } = (await state()).appearance;
    assert.equal(palette, palettes[0].id);
    await call("favorite", { id: second });
    assert.deepEqual((await state()).appearance.favorites, [second]);
    await call("savePreset", { label: "House style" });
    assert.equal((await state()).appearance.presets.at(-1).label, "House style");
  },
  async "shortcuts can be replaced, cleared and reset"({ load, call, key, message, source }) {
    await load("word"); await key("ControlOrMeta+a");
    assert.equal((await call("checkKey", { id: "bold", key: "Mod-i" })).problem, "conflict");
    await call("assignKey", { id: "bold", key: "Mod-i", replace: true });
    await key("ControlOrMeta+i");
    assert.equal(await source(), "**word**");
    assert.equal((await message("bindings")).keys.italic.key, null);
    await call("clearKey", { id: "bold" }); await key("ControlOrMeta+i");
    assert.equal(await source(), "**word**");
    await call("resetKeys"); await key("ControlOrMeta+b");
    assert.equal(await source(), "word");
  },
  async "focus options are independent and have a way out"({ load, page, run, state, key }) {
    await load("First one. Second one.\n\nOther");
    await key("ControlOrMeta+Home");
    await run("focus.sentence"); await run("focus.typewriter"); await run("focus.chrome");
    assert.ok(await page.locator(".dim").count() >= 2);
    await key("Escape");
    const { flags } = await state();
    assert.deepEqual([flags.chrome, flags.emphasis, flags.typewriter], [false, "sentence", true]);
    await run("focus.off");
    assert.equal(await page.locator(".dim").count(), 0);
  },
  async "focus mode holds the text width while the page widens, and lets go afterwards"({ load, call, page, run }) {
    await load("A paragraph long enough to fill the whole column of the note, twice over if it has to, so its width is the column's.\n\n| a | b |\n| - | - |\n| 1 | 2 |");
    const sizes = () => page.evaluate(() => {
      const line = document.querySelector(".cm-content > .cm-line"), style = getComputedStyle(line);
      return [line.clientWidth - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight), document.querySelector(".tablewrap table").getBoundingClientRect().width].map(Math.round);
    });
    const resize = async width => {
      await page.setViewportSize({ width, height: 800 });
      await page.waitForFunction(() => !document.documentElement.classList.contains("column-moving"));
    };
    const held = () => page.evaluate(() => document.documentElement.style.getPropertyValue("--held-room"));
    const column = async value => { await call("style", { scope: "document", property: "column", value }); await resize(page.viewportSize().width); };
    await resize(700);
    const before = await sizes();
    await run("focus.chrome"); await resize(1400);
    assert.deepEqual(await sizes(), before, "nothing re-wraps as the page widens");
    await column("narrow");
    const narrow = await sizes();
    assert.ok(narrow[0] < before[0], "a narrower column applies while held: " + narrow);
    await column("wide");
    const wide = await sizes();
    assert.ok(wide[0] > narrow[0] && wide[0] <= 700, "a wider one stays inside the held room: " + wide);
    await resize(400);
    assert.ok((await sizes())[0] < wide[0], "a narrower window still narrows the text");
    await resize(1400); await column(null);
    await run("focus.chrome");
    assert.deepEqual(await sizes(), before, "leaving does not jump wide");
    assert.ok(await held());
    await resize(700);
    // Sooner than the settling time: the narrow page itself lets go.
    await page.waitForFunction(() => !document.documentElement.style.getPropertyValue("--held-room"), null, { timeout: 200 });
    assert.deepEqual(await sizes(), before);
    // A window enlarged during focus mode never gets that narrow again.
    await run("focus.chrome"); await resize(1400); await run("focus.chrome"); await resize(1100);
    await page.waitForFunction(() => !document.documentElement.style.getPropertyValue("--held-room"));
    assert.ok((await sizes())[0] > before[0]);
    // Where the width never changes (Android), leaving lets go at once.
    await run("focus.chrome"); await run("focus.chrome");
    assert.equal(await held(), "");
  },
  async "source switch and resizing hold the place and selection"({ load, page, run, settle }) {
    await load(Array.from({ length: 90 }, (_, i) => "Paragraph " + i + " — **a sheltered bay** in the morning sunlight.").join("\n\n"));
    const target = page.getByText("Paragraph 44 —", { exact: false }).last();
    await page.evaluate(() => scrollTo(0, document.body.scrollHeight / 2 - 300));
    await settle(); await target.waitFor();
    await target.evaluate(node => node.scrollIntoView({ block: "center" })); await settle();
    const before = await target.boundingBox();
    await run("source"); await run("source"); await page.waitForTimeout(60);
    const after = await target.boundingBox();
    assert.ok(after && Math.abs(before.y - after.y) < before.height, "logical scroll anchor changed");
    await target.dblclick({ position: { x: 240, y: 12 } });
    const selection = () => page.evaluate(() => getSelection().toString()), selected = await selection();
    assert.ok(selected.length);
    for (const width of [320, 1240]) {
      await page.setViewportSize({ width, height: 610 }); await settle();
      assert.equal(await selection(), selected);
      assert.ok(await page.evaluate(() => document.body.scrollWidth <= innerWidth));
    }
  },
  async "document text never becomes markup"({ load, page, source }) {
    const text = '<img src="https://example.invalid/no" onerror="alert(1)">\n\n![x](https://example.invalid/y.png)\n\n[f](assets/none.pdf)';
    await load(text);
    assert.equal(await page.locator(".cm-content img[src]").count(), 0);
    assert.equal(await page.locator(".missing, .filecard").count(), 2);
    assert.equal(await source(), text);
  },
  async "Escape is consumed whenever the page acts on it, and the app is told when nothing is left"({ load, page, sent }) {
    // One capture listener records whether each Escape was consumed, after it ran.
    await page.evaluate(() => {
      window.escapes = [];
      window.addEventListener("keydown", event => {
        if (event.key === "Escape") setTimeout(() => window.escapes.push(event.defaultPrevented), 0);
      }, { capture: true });
    });
    const escapes = async () => { await page.waitForTimeout(60); return page.evaluate(() => window.escapes); };
    const slash = () => page.waitForFunction(() => window.native.slash?.items?.length > 0, null, { timeout: 4000 })
      .catch(async error => { console.log("slash state:", await page.evaluate(() => JSON.stringify(window.native.slash))); throw error; });
    await load(""); await page.waitForTimeout(100); await page.keyboard.type("/");
    await slash();
    await page.keyboard.press("Escape");
    assert.deepEqual(await escapes(), [true], "an open slash menu consumes Escape");
    assert.equal(await page.evaluate(() => window.native.slash.items.length), 0, "and the menu closed");
    assert.equal((await sent("leave")).length, 0, "closing the menu does not leave the note");
    await load("one two");
    await page.locator(".cm-line").first().click();
    await page.keyboard.press("Escape");
    assert.deepEqual(await escapes(), [true, false], "with an empty caret the page does not consume Escape");
    assert.deepEqual(await sent("leave"), [{ type: "leave" }], "and the app is told to leave the note");
    await page.keyboard.press("ControlOrMeta+a"); await page.keyboard.press("Escape");
    assert.deepEqual(await escapes(), [true, false, true], "a selection is collapsed by the page first");
    assert.equal((await sent("leave")).length, 1, "collapsing a selection does not leave again");
  },
  async "the page reports its paper colour to the host"({ load, page, state }) {
    await load("one");
    const paper = (await state()).colors?.paper;
    assert.match(paper, /^#[0-9a-f]{6}$/i, "the host gets the page's paper colour: " + paper);
    const drawn = await page.evaluate(() => getComputedStyle(document.documentElement).backgroundColor);
    const rgb = [1, 3, 5].map(at => parseInt(paper.slice(at, at + 2), 16)).join(", ");
    assert.equal(drawn, `rgb(${rgb})`, "and it is the colour the page is painted with");
  },
  async "typewriter keeps the line still while typing on it and glides only when the line changes"({ load, page, run, key, type, settle }) {
    await load(Array.from({ length: 40 }, (_, i) => `Paragraph ${i} with some words in it.`).join("\n\n"));
    await run("focus.typewriter");
    await page.focus(".cm-content"); await key("ControlOrMeta+Home");
    for (let i = 0; i < 10; i++) await page.keyboard.press("ArrowDown");
    await page.waitForTimeout(300);
    const before = await page.evaluate(() => scrollY);
    await type("abcdef"); await settle();
    assert.equal(await page.evaluate(() => scrollY), before, "typing on the same line does not scroll");
    await key("Enter"); await page.waitForTimeout(300);
    const after = await page.evaluate(() => scrollY);
    assert.ok(Math.abs(after - before) > 1, `a new line glides to the centre: ${before} -> ${after}`);
  },
  async "focus mode follows the pointer over a paragraph without moving the selection"({ load, page, run, settle }) {
    await load("one\n\ntwo\n\nthree");
    await run("focus.paragraph");
    const line = text => page.locator(".cm-line", { hasText: text }).first();
    await line("one").click(); await settle();
    const dim = async text => line(text).evaluate(node => node.classList.contains("dim"));
    assert.equal(await dim("one"), false, "the caret's paragraph is bright");
    assert.equal(await dim("three"), true, "others are dimmed");
    const box = await line("three").boundingBox();
    await page.mouse.move(box.x + 5, box.y + box.height / 2); await settle();
    assert.equal(await dim("three"), false, "the pointer's paragraph is bright");
    assert.equal(await dim("one"), true, "the caret's paragraph dims again");
    assert.equal(await page.evaluate(() => getSelection().toString()), "", "the selection did not move");
    await page.mouse.move(box.x + 5, 0); await settle();
    assert.equal(await dim("one"), false, "leaving the text goes back to the caret");
  },
  async "the slash menu steps aside while scrolling and comes back when it stops"({ load, page }) {
    await load(Array.from({ length: 40 }, (_, i) => `Paragraph ${i}.`).join("\n\n"));
    await page.focus(".cm-content");
    await page.keyboard.press("ControlOrMeta+End");
    await page.keyboard.press("Enter");
    await page.keyboard.type("/");
    await page.waitForFunction(() => window.native.slash?.items?.length > 0);
    const items = await page.evaluate(() => window.native.slash.items.length);
    const seen = await page.evaluate(() => window.sent.length);
    await page.evaluate(() => scrollBy(0, -300));
    await page.waitForFunction(start => window.sent.slice(start).some(message => message.type === "slash" && !message.items.length), seen);
    await page.evaluate(() => dispatchEvent(new Event("scrollend")));
    await page.waitForFunction(() => window.native.slash?.items?.length > 0);
    assert.equal(await page.evaluate(() => window.native.slash.items.length), items, "the same list comes back");
  },
  async "H3: the dimming fades with the configured time, and typewriter scrolling glides instead of jumping"({ load, page, run, key, type, settle }) {
    await load(Array.from({ length: 40 }, (_, i) => `Paragraph ${i} with some words in it.`).join("\n\n"));
    await run("focus.paragraph"); await run("focus.typewriter");
    const fade = await page.evaluate(() => [getComputedStyle(document.querySelector(".cm-line")).transitionDuration, getComputedStyle(document.documentElement).getPropertyValue("--focus-fade").trim()]);
    assert.equal(fade[0], parseFloat(fade[1]) / 1000 + "s", "lines fade over the configured time: " + fade);
    await page.focus(".cm-content"); await key("ControlOrMeta+Home");
    await page.evaluate(() => { window.ys = []; const tick = () => { window.ys.push(scrollY); if (window.ys.length < 120) requestAnimationFrame(tick); }; tick(); });
    for (let i = 0; i < 12; i++) await page.keyboard.press("ArrowDown");
    await page.waitForFunction(() => window.ys.length >= 120, null, { timeout: 8000 });
    const steps = await page.evaluate(() => new Set(window.ys.map(y => Math.round(y))).size);
    assert.ok(steps > 3, "the page glided through several positions, not one jump: " + steps);
  },
});
