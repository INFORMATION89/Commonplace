// What the native panels ask of the editor, through the same protocol.
const assert = require("node:assert/strict");
const { suite } = require("./harness.cjs");
const top = page => page.evaluate(() => document.querySelector(".cm-line").getBoundingClientRect().top);
const variable = (page, name) => page.evaluate(n => getComputedStyle(document.documentElement).getPropertyValue(n).trim(), name);

suite({
  async "search shows results without moving the caret, then selects one"({ load, call, state, page, run, key, source }) {
    await load("# Tides\n\nThe **harbor** is calm.\n\n# Boats\n\nA harbour and a harbor.\n\n| place |\n| --- |\n| harbor |");
    await key("ControlOrMeta+ArrowUp");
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
    await call("foldAt", { position: outline[0].from });
    assert.equal((await state()).outline[0].folded, true);
    assert.equal(await page.getByText("beta").count(), 0);
    await call("search", { text: "beta" });
    assert.equal(await page.locator(".hit").count(), 1);
    await run("foldAll"); await call("goTo", { position: outline[2].from });
    assert.equal((await state()).section, 2);
    await run("unfoldAll");
    assert.ok((await state()).outline.every(heading => !heading.folded));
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
    await call("appearanceShown", { shown: true });
    const set = (scope, role, property, value) => call("style", { scope, role, property, value });
    const weight = text => page.evaluate(t => getComputedStyle([...document.querySelectorAll(".cm-line")].find(line => line.textContent === t)).fontWeight, text);
    await set("application", "body", "weight", 500);
    assert.deepEqual([await weight("alpha"), await weight("beta")], ["500", "500"]);
    await caret("alpha");
    await set("section", "body", "weight", 600);
    assert.deepEqual([await weight("alpha"), await weight("beta")], ["600", "500"]);
    assert.equal((await state()).appearance.roles.body.weight.from, "section");
    await set("paragraph", "body", "weight", 700);
    assert.equal(await weight("alpha"), "700");
    await call("styleReset", { scope: "paragraph" });
    assert.equal(await weight("alpha"), "600");
    await call("styleReset", { scope: "section" });
    assert.equal(await weight("alpha"), "500");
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
    for (const [property, value] of [["preset", "editorial"], ["measure", "narrow"], ["density", "spacious"], ["bodySize", 22], ["treatment", "expressive"], ["palette", "wada-1"]]) {
      await call("style", { scope: "document", property, value });
      await page.waitForTimeout(60);
      assert.equal(await visible(), text, property);
    }
    assert.equal(await variable(page, "--body-size"), "22px");
    assert.equal(await source(), before);
  },
  async "palettes: stable identity, regenerate, custom, favorite"({ call, state, load }) {
    await load("x");
    await call("appearanceShown", { shown: true });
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
    await key("ControlOrMeta+ArrowUp");
    await run("focus.sentence"); await run("focus.typewriter"); await run("focus.chrome");
    assert.ok(await page.locator(".dim").count() >= 2);
    await key("Escape");
    const { flags } = await state();
    assert.deepEqual([flags.chrome, flags.emphasis, flags.typewriter], [false, "sentence", true]);
    await run("focus.off");
    assert.equal(await page.locator(".dim").count(), 0);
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
});
