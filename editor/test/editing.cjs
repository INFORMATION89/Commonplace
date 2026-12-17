// Everyday writing through real keys, mouse and the command protocol.
const assert = require("node:assert/strict");
const { suite } = require("./harness.cjs");

const cases = {
  async "typed Markdown becomes formatting and round-trips"({ load, type, key, source }) {
    await load("");
    await type("# Title");
    await key("Enter");
    await type("Some **bold** and *soft* and ~~old~~ and `code`.");
    await key("Enter"); await key("Enter");
    await type("- one"); await key("Enter"); await type("two"); await key("Enter"); await key("Enter");
    await type("end");
    assert.equal(await source(), "# Title\nSome **bold** and *soft* and ~~old~~ and `code`.\n\n- one\n- two\n\nend");
  },
  async "nesting, outdent and ordered numbering"({ load, type, key, source }) {
    await load("");
    await type("1. a"); await key("Enter"); await type("b"); await key("Tab"); await key("Enter"); await type("c"); await key("Shift+Tab");
    assert.equal(await source(), "1. a\n   1. b\n2. c");
    await key("Backspace"); await key("Home"); await key("Backspace");
    assert.equal(await source(), "1. a\n   1. b\n\n");
  },
  async "Enter keeps styles intact on both lines"({ load, type, key, source, caret }) {
    await load("- **bold word** and [a link](https://example.com)");
    await caret("word"); await key("Enter");
    assert.equal(await source(), "- **bold**\n- **word** and [a link](https://example.com)");
    await key("End"); await key("Enter"); await type("x");
    assert.equal(await source(), "- **bold**\n- **word** and [a link](https://example.com)\n- x");
    await load("**a**"); await caret("a"); await key("Enter");
    assert.equal(await source(), "\n**a**");
  },
  async "each arrow press moves one visible character"({ load, page, key }) {
    await load("a **b** [c](https://example.com)d\n- item");
    await key("ControlOrMeta+Home").catch(() => {});
    for (let i = 0; i < 12; i++) await page.keyboard.press("ArrowUp");
    await key("Home");
    const x = () => page.evaluate(() => { const box = document.querySelector(".cm-cursor").getBoundingClientRect(); return [Math.round(box.left * 10), Math.round(box.top)]; });
    const walk = async (name, steps) => { const seen = [String(await x())]; for (let i = 0; i < steps; i++) { await key(name); await page.waitForTimeout(130); const now = String(await x()); if (seen.at(-1) !== now) seen.push(now); } return seen; };
    const right = await walk("ArrowRight", 11);
    assert.equal(right.length, 12);
    const left = await walk("ArrowLeft", 11);
    assert.equal(left.length, 12);
    for (const [i, spot] of right.toReversed().entries()) assert.ok(Math.abs(spot.split(",")[0] - left[i].split(",")[0]) <= 5, spot + " / " + left[i]);
  },
  async "checklists toggle by pointer and command"({ load, page, source, run, caret }) {
    await load("- [ ] one\n- [x] two");
    await page.locator(".checkbox").first().click();
    assert.equal(await source(), "- [x] one\n- [x] two");
    await caret("two");
    await run("toggleTask");
    assert.equal(await source(), "- [x] one\n- [ ] two");
    await run("undo");
    assert.equal(await source(), "- [x] one\n- [x] two");
  },
  async "block styles replace each other and quotes wrap them"({ load, source, run, caret }) {
    await load("alpha");
    await caret("alpha", 2);
    for (const [id, expected] of [["heading3", "### alpha"], ["task", "- [ ] alpha"], ["number", "1. alpha"], ["quote", "> 1. alpha"],
      ["bullet", "> - alpha"], ["quote", "- alpha"], ["paragraph", "alpha"], ["heading6", "###### alpha"], ["heading6", "alpha"]]) {
      await run(id);
      assert.equal(await source(), expected, id);
    }
  },
  async "repeated toggles never accumulate markers"({ load, source, run, page }) {
    await load("word");
    await page.keyboard.press("ControlOrMeta+a");
    for (let i = 0; i < 6; i++) for (const id of ["italic", "code", "italic", "strikethrough", "bold"]) await run(id);
    for (const id of ["italic", "code", "strikethrough", "bold"]) if ((await page.evaluate(() => window.native.state.commands))[id].active) await run(id);
    assert.equal(await source(), "word");
  },
  async "links are created, edited, pasted over and removed"({ load, source, run, page, message, call, caret }) {
    await load("see the tables now");
    await caret("see", 4);
    for (let i = 0; i < 10; i++) await page.keyboard.press("Shift+ArrowRight");
    await run("link");
    const { draft } = await message("link");
    assert.equal(draft.text, "the tables");
    assert.ok(draft.rect.bottom > draft.rect.top);
    assert.equal(await call("link", { ...draft, url: "javascript:alert(1)" }), false);
    assert.equal(await call("link", { ...draft, url: "example.com/a_(b)" }), true);
    assert.equal(await source(), "see [the tables](<https://example.com/a_(b)>) now");
    await caret("the tables", 2);
    await run("link");
    const edit = (await message("link")).draft;
    assert.equal(edit.existing, true);
    await call("link", { ...edit, text: "tides", url: "https://example.com/t" });
    assert.equal(await source(), "see [tides](https://example.com/t) now");
    await caret("tides", 1);
    await call("linkAction", { action: "open" });
    assert.equal((await message("open")).url, "https://example.com/t");
    await call("linkAction", { action: "remove" });
    assert.equal(await source(), "see tides now");
  },
  async "command-click opens a link and a plain click does not"({ load, page, message, settle }) {
    await load("go [there](https://example.com/x) ok");
    await page.locator(".link").click();
    assert.equal(await message("open"), undefined);
    await page.locator(".link").click({ modifiers: ["ControlOrMeta"] });
    await settle();
    assert.equal((await message("open"))?.url, "https://example.com/x");
  },
  async "code blocks stay literal and close themselves"({ load, type, key, source, page }) {
    await load("");
    await type("```js"); await key("Enter"); await type("const a = `**x**`; // /heading");
    assert.equal(await page.locator(".tok-keyword").count(), 1);
    assert.equal(await page.locator(".codeblock .strong").count(), 0);
    await key("ArrowDown"); await type("after");
    assert.equal(await source(), "```js\nconst a = `**x**`; // /heading\n```\nafter");
    await key("ArrowUp"); await type("z");
    assert.ok((await source()).includes("/heading"), "fence intact");
    assert.ok((await source()).startsWith("```js\n"));
  },
  async "divider, images and files"({ load, run, source, page, caret }) {
    await load("top\n\nend");
    await caret("top", 3);
    await run("divider");
    assert.equal(await source(), "top\n\n---\n\nend");
    await page.waitForSelector(".divider");
    await run("attachment", { source: "assets/tide-chart.svg", alt: "Waves", caption: "One day" });
    await page.waitForSelector(".picture img");
    assert.ok(await page.evaluate(() => document.querySelector(".picture img").naturalWidth > 0));
    assert.ok((await source()).includes('![Waves](assets/tide-chart.svg "One day")'));
    await run("attachment", { source: "assets/tide-table.csv", alt: "Tide table" });
    await page.waitForSelector(".filecard");
    const before = await source();
    const box = await page.locator(".grip:not(.left)").boundingBox();
    await page.locator(".picture").hover();
    await page.mouse.move(box.x + 5, box.y + 20); await page.mouse.down(); await page.mouse.move(box.x - 200, box.y + 20, { steps: 5 }); await page.mouse.up();
    const width = await page.evaluate(() => document.querySelector(".picture").style.width);
    assert.match(width, /^\d+%$/);
    assert.equal(parseInt(width) % 5, 0, "a drag snaps to steps of five");
    assert.equal(await source(), before, "resizing never touches Markdown");
    await run("undo");
    assert.equal(await page.evaluate(() => document.querySelector(".picture").style.width), "");
  },
  async "moving blocks and changing case"({ load, run, source, caret, page }) {
    await load("one **two**\n\n- a\n- b\n  - c\n\nlast");
    await caret("one");
    await run("moveDown");
    assert.equal(await source(), "- a\n- b\n  - c\n\none **two**\n\nlast");
    await caret("b");
    await run("moveUp");
    assert.equal(await source(), "- b\n  - c\n- a\n\none **two**\n\nlast");
    await caret("one");
    await page.keyboard.press("Shift+End");
    await run("upperCase");
    assert.ok((await source()).includes("ONE **TWO**"));
    await run("capitalize");
    assert.ok((await source()).includes("One **Two**"));
  },
  async "clipboard keeps Markdown inside and plain text outside"({ load, page, source, key, settle }) {
    await page.context().grantPermissions(["clipboard-read", "clipboard-write"]).catch(() => {});
    await load("- **a** [b](https://example.com)");
    const copied = await page.evaluate(() => {
      const view = document.querySelector(".cm-content"), data = new DataTransfer();
      view.focus(); document.execCommand("selectAll");
      return new Promise(done => requestAnimationFrame(() => { view.dispatchEvent(new ClipboardEvent("copy", { clipboardData: data, bubbles: true, cancelable: true })); done([data.getData("text/plain"), data.getData("text/html")]); }));
    });
    assert.equal(copied[0], "a b");
    assert.ok(copied[1].includes("<strong>a</strong>"));
    const paste = text => page.evaluate(value => { const data = new DataTransfer(); data.setData("text/plain", value);
      document.activeElement.dispatchEvent(new ClipboardEvent("paste", { clipboardData: data, bubbles: true, cancelable: true })); }, text);
    await key("End"); await key("Enter"); await paste("a b"); await settle();
    assert.ok((await source()).endsWith("**a** [b](https://example.com)"), await source());
  },
  async "paste literally, as Markdown and as a table"({ load, run, source, page, settle }) {
    await load("");
    await run("pastePlain", { text: "*not* #1 [x]" });
    assert.equal(await source(), "\\*not\\* #1 \\[x\\]");
    assert.equal(await page.evaluate(() => document.querySelector(".cm-line").textContent), "*not* #1 [x]");
    await load("");
    await run("pasteMarkdown", { text: "*yes*" });
    assert.equal(await page.locator(".emphasis").count(), 1);
    await load("");
    await page.evaluate(() => { const data = new DataTransfer(); data.setData("text/plain", "a\tb|c\n1\t\"x\ny\"\n");
      document.querySelector(".cm-content").dispatchEvent(new ClipboardEvent("paste", { clipboardData: data, bubbles: true, cancelable: true })); });
    await settle();
    assert.equal((await source()).trim(), "| a | b\\|c |\n| --- | --- |\n| 1 | x y |");
  },
  async "slash search finds and inserts, and leaves ordinary slashes alone"({ load, type, key, source, message }) {
    await load("");
    await type("/chek");
    assert.deepEqual((await message("slash")).items, ["task"]);
    await key("Enter"); await type("milk");
    assert.equal(await source(), "- [ ] milk");
    await load(""); await type("/usr/bin");
    assert.equal((await message("slash")).items.length, 0);
    assert.equal(await source(), "/usr/bin");
    await load("a"); await key("End"); await type("/b");
    assert.equal(await source(), "a/b");
    await load(""); await type("/h"); await key("Escape"); await type("i");
    assert.equal(await source(), "/hi");
    await load(""); await type("/table"); await key("Enter"); await type("Name"); await key("Tab"); await type("Age");
    assert.ok((await source()).startsWith("| Name | Age |  |\n| --- | --- | --- |"), await source());
  },
  async "source and undo share one history"({ load, type, run, source, key }) {
    await load("");
    await type("first"); await run("source"); await key("End"); await type(" **x**"); await run("source");
    assert.equal(await source(), "first **x**");
    await run("undo"); await run("undo");
    assert.ok(!(await source()).includes("**"));
  },
};

suite(cases);
