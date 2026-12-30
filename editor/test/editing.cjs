// Everyday writing through real keys, mouse and the command protocol.
const assert = require("node:assert/strict");
const { suite } = require("./harness.cjs");

const cases = {
  async "site icons are decorative and link edges remain editable"({ load, page, source, key, type, run, message, settle }) {
    const markdown = "A [word](https://github.com/path) [other](https://elsewhere.invalid/) Z";
    await load(markdown);
    await page.waitForFunction(() => document.querySelector('.link-icon-start[style]'));
    assert.equal(await page.locator('.link-icon-start').count(), 2);
    assert.equal(await page.locator('.link-icon-start[style]').count(), 1);
    assert.equal(await page.locator('.link-icon-start').first().getAttribute('data-url'), 'https://github.com/path');
    assert.equal(await page.locator('.link-icon-start').first().textContent(), 'word');
    assert.equal(await page.locator('.link-icon-start [tabindex], .link-icon-start [role]').count(), 0);
    await key('Home'); await key('ArrowRight'); await key('ArrowRight');
    for (let i = 0; i < 4; i++) await key('Shift+ArrowRight');
    await run('copyMarkdown');
    assert.equal((await message('copy')).text, 'word');
    await key('Backspace');
    assert.equal(await source(), 'A  [other](https://elsewhere.invalid/) Z');
    await run('undo');
    assert.equal(await source(), markdown);
    await key('Home'); await key('ArrowRight'); await key('ArrowRight'); await key('Backspace');
    assert.equal(await source(), 'A[word](https://github.com/path) [other](https://elsewhere.invalid/) Z');
    await run('undo');
    await key('Home'); await key('Shift+End'); await run('copyMarkdown');
    assert.equal((await message('copy')).text, markdown);
    await key('Home');
    for (let i = 0; i < 6; i++) await key('ArrowRight');
    for (let i = 0; i < 4; i++) await key('Shift+ArrowLeft');
    await run('copyMarkdown');
    assert.equal((await message('copy')).text, 'word');
    // Arrowing up to a link and typing writes before it, not into its label.
    await key('Home'); await key('ArrowRight'); await key('ArrowRight'); await type('X');
    assert.equal(await source(), 'A X[word](https://github.com/path) [other](https://elsewhere.invalid/) Z');
    await load('[a **bold** label](https://github.com/path)');
    assert.equal(await page.locator('.link-icon-start').count(), 1);
    assert.equal(await page.locator('.link-icon-start .strong').textContent(), 'bold');
    await load('a https://github.com z');
    await key('Home'); await key('ArrowRight'); await key('ArrowRight');
    await page.waitForTimeout(130);
    const cursor = () => page.locator('.cm-cursor').evaluate(element => element.getBoundingClientRect().left);
    const before = await cursor();
    await key('ArrowRight'); await key('ArrowLeft'); await page.waitForTimeout(130);
    assert.ok(Math.abs(await cursor() - before) < 2, 'automatic link boundary has one visible caret position');
    await settle();
  },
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
    // A long sideways move now glides too: wait for it before reading where the caret is.
    await page.waitForTimeout(130);
    const x = () => page.evaluate(() => { const box = document.querySelector(".cm-cursor").getBoundingClientRect(); return [Math.round(box.left * 10), Math.round(box.top)]; });
    const walk = async (name, steps) => { const seen = [String(await x())]; for (let i = 0; i < steps; i++) { await key(name); await page.waitForTimeout(130); const now = String(await x()); if (seen.at(-1) !== now) seen.push(now); } return seen; };
    const right = await walk("ArrowRight", 11);
    assert.equal(right.length, 12);
    const left = await walk("ArrowLeft", 11);
    assert.equal(left.length, 12);
    // Both directions stop at the same places, but for the link's start: going right stops before its icon (outside the
    // link), going left stops after it (inside the label).
    const apart = right.toReversed().map((spot, i) => left[i].split(",")[0] - spot.split(",")[0]).filter(gap => Math.abs(gap) > 5);
    const icon = await page.locator(".link-icon-start").evaluate(link => parseFloat(getComputedStyle(link).paddingLeft) * 10);
    assert.equal(apart.length, 1, apart.join(" "));
    assert.ok(Math.abs(apart[0] - icon) <= 10, apart[0] + " / " + icon);
  },
  async "[] then a space makes a checklist in text and stays as typed in code"({ load, page, source, run, settle }) {
    for (const text of ["```\nalpha\n\n```\nend", "    alpha\n    \n\nend"]) {
      await load(text);
      await page.locator(".cm-line", { hasText: "alpha" }).click();
      await page.keyboard.press("ArrowDown");
      await page.keyboard.press("End");
      await page.keyboard.type("[] x"); await settle();
      assert.ok((await source()).includes("[] x") && !(await source()).includes("- [ ]"), "code is left alone: " + JSON.stringify(await source()));
    }
    await load("");
    await page.locator(".cm-line").first().click();
    await page.keyboard.type("[] "); await settle();
    assert.equal(await source(), "- [ ] ");
    await run("undo"); await settle();
    assert.equal(await source(), "[]", "Undo gives back the typed text");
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
  async "the right-click menu's Edit and Remove act on the link under the pointer"({ load, page, call, message, source }) {
    await load("go [there](https://example.com/x) ok");
    await page.locator(".link").click({ button: "right" });
    const { link } = await message("context");
    assert.ok(link !== null);
    await call("linkAction", { action: "edit", position: link });
    const { draft } = await message("link");
    assert.deepEqual([draft.existing, draft.text, draft.url], [true, "there", "https://example.com/x"]);
    await call("linkAction", { action: "remove", position: link });
    assert.equal(await source(), "go there ok");
  },
  async "an open link form and menu follow their words through later changes"({ load, page, call, message, caret, run, source }) {
    await load("see the tables, [there](https://example.com/x)");
    await caret("see", 4);
    for (let i = 0; i < 10; i++) await page.keyboard.press("Shift+ArrowRight");
    await run("link");
    const { draft } = await message("link");
    await page.locator(".link").click({ button: "right" });
    const { link } = await message("context");
    await caret("see", 0);
    await page.keyboard.type("Now ");
    assert.equal(await call("link", { ...draft, url: "https://example.com/t" }), true);
    assert.equal(await call("linkAction", { action: "remove", position: link }), true);
    assert.equal(await source(), "Now see [the tables](https://example.com/t), there");
  },
  async "a click and a command-click both open a link"({ load, page, message, settle }) {
    await load("go [there](https://example.com/x) ok");
    await page.locator(".link").click();
    await settle();
    assert.equal((await message("open"))?.url, "https://example.com/x");
    await page.evaluate(() => { delete window.native.open; });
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
  async "C11-C14: a picture keeps its place and size while typing, moves by dragging, shows no caret and no bars"({ load, run, source, page, key, type, settle, caret }) {
    await load("before\n\ntext below");
    await caret("before", 6);
    await run("attachment", { source: "assets/tide-chart.svg", alt: "Waves" });
    await page.waitForSelector(".picture img");
    await settle();
    await page.evaluate(() => { const f = document.querySelector(".picture"); f.dataset.mark = "same"; });
    const shape = () => page.evaluate(() => { const f = document.querySelector(".picture"), r = f.getBoundingClientRect();
      return { mark: f.dataset.mark, width: Math.round(r.width), height: Math.round(r.height), x: Math.round(r.left) }; });
    const first = await shape();
    // C11: typing above and below, and making a list item above, redraws nothing about the picture.
    await caret("before", 6); await type(" and more words");
    let now = await shape();
    assert.deepEqual([now.mark, now.width, now.height, now.x], [first.mark, first.width, first.height, first.x], "typing above changed the picture");
    await key("Home"); await key("Enter"); await key("ArrowUp"); await type("- item");
    now = await shape();
    assert.deepEqual([now.mark, now.width, now.height, now.x], [first.mark, first.width, first.height, first.x], "a list item above changed the picture");
    await caret("text below", 10); await type(" more");
    now = await shape();
    assert.deepEqual([now.mark, now.width, now.height], [first.mark, first.width, first.height], "typing below changed the picture");
    // C14: no bars, and the width is shown only while it is changed.
    assert.equal(await page.evaluate(() => getComputedStyle(document.querySelector(".grip:not(.left)"), "::after").content), "none");
    await page.locator(".picture").hover();
    await settle();
    assert.equal(await page.evaluate(() => getComputedStyle(document.querySelector(".sizebadge")).opacity), "0", "the width shows when only pointed at");
    // C13: no caret beside a picture, wherever the arrow keys put it; a press on the picture selects it as a block.
    const box = await page.locator(".picture img").boundingBox();
    await caret("before", 3); await key("ArrowDown"); await key("ArrowDown");
    const state = () => page.evaluate(() => ({ on: document.querySelector(".cm-editor").classList.contains("on-picture"),
      shown: [...document.querySelectorAll(".cm-cursor")].some(c => getComputedStyle(c).display !== "none" && getComputedStyle(c.parentNode).display !== "none") }));
    for (let i = 0; i < 3; i++) {
      const at = await state();
      if (at.on) { assert.equal(at.shown, false, "a caret is drawn beside the picture"); break; }
      await key("ArrowDown");
      if (i === 2) assert.fail("the caret never reached the picture's line");
    }
    await page.mouse.click(box.x + box.width / 2, box.y + box.height / 2);
    await settle();
    assert.equal((await state()).shown, false, "a caret is drawn after a press on the picture " + JSON.stringify(await page.evaluate(() => ({ cursors: [...document.querySelectorAll(".cm-cursor")].map(c => c.className), bg: document.querySelectorAll(".cm-selectionBackground").length, sel: String(getSelection()), target: document.elementFromPoint(innerWidth / 2, 300)?.className, on: document.querySelector(".cm-editor").className }))));
    // C12: dragging the picture moves it below the last paragraph.
    const before = await source();
    const end = await page.locator(".cm-line", { hasText: "text below" }).boundingBox();
    await page.mouse.move(box.x + box.width / 2, box.y + box.height / 2);
    await page.mouse.down();
    await page.mouse.move(box.x + box.width / 2, box.y + box.height / 2 + 20, { steps: 4 });
    await page.mouse.move(box.x + box.width / 2, end.y + end.height + 30, { steps: 12 });
    await page.mouse.up();
    await settle(); await page.waitForTimeout(600);
    assert.equal(await page.evaluate(() => [document.documentElement.classList.contains("dragging"), !!document.querySelector(".dropslot"), !!document.querySelector(".dragcard")].join()), "false,false,false", "the drag did not finish");
    const after = await source();
    assert.notEqual(after, before, "the picture did not move");
    assert.ok(after.trimEnd().endsWith("![Waves](assets/tide-chart.svg)"), "the picture is not the last block: " + JSON.stringify([before, after]));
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
  async "lists copied without Markdown (bullet glyphs, rich text) paste as lists"({ load, page, source, settle }) {
    const paste = formats => page.evaluate(value => { const data = new DataTransfer(); for (const [type, text] of Object.entries(value)) data.setData(type, text);
      document.querySelector(".cm-content").dispatchEvent(new ClipboardEvent("paste", { clipboardData: data, bubbles: true, cancelable: true })); }, formats);
    await load("");
    await paste({ "text/plain": "•\tfirst\n•\tsecond\n\t◦\tinner" }); await settle();
    assert.equal((await source()).trim(), "- first\n- second\n  - inner");
    await load("");
    await paste({ "text/plain": "one two", "text/html": "<ul><li>one<ul><li>deep</li></ul></li><li>two</li></ul>" }); await settle();
    assert.equal((await source()).trim(), "- one\n  - deep\n- two");
    await load("");
    await paste({ "text/plain": "a\nb", "text/html": "<ol><li>a</li><li>b</li></ol>" }); await settle();
    assert.equal((await source()).trim(), "1. a\n2. b");
    await load("");
    await paste({ "text/plain": "A sentence with a • bullet in it." }); await settle();
    assert.ok(!(await source()).includes("- "), "a bullet inside a sentence is left alone");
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
  async "a list marker typed on its own never jumps sideways when its space and text follow"({ load, type, page, settle }) {
    await load("");
    await page.focus(".cm-content");
    const left = () => page.evaluate(() => {
      const line = document.querySelector(".cm-line"), mark = line.querySelector(".marker");
      if (mark) return Math.round(mark.getBoundingClientRect().left);
      const walker = document.createTreeWalker(line, NodeFilter.SHOW_TEXT), range = document.createRange(), node = walker.nextNode();
      range.setStart(node, 0); range.setEnd(node, 1);
      return Math.round(range.getBoundingClientRect().left);
    });
    await type("-"); await settle();
    const bare = await left();
    await type(" "); await settle();
    assert.equal(await left(), bare, "the dash is already where the bullet will be");
    const caret = await page.evaluate(() => [Math.round(document.querySelector(".cm-cursor").getBoundingClientRect().left), Math.round(document.querySelector(".marker").getBoundingClientRect().right)]);
    assert.ok(caret[0] >= caret[1] - 3, "the caret waits where the text will start, not inside the bullet: " + caret);
    await type("a"); await settle();
    assert.equal(await left(), bare);
    await load("");
    await page.focus(".cm-content");
    await type("1."); await settle();
    const number = await left();
    await type(" "); await settle();
    assert.equal(await left(), number, "and so is a number");
  },
  async "checking a task box plays a short animation, and none with Reduce Motion"({ load, page }) {
    const playing = () => page.evaluate(() => document.getAnimations().filter(a => a.effect?.target?.classList?.contains("checkbox")).length);
    await load("- [ ] a task");
    await page.locator(".checkbox").first().click();
    assert.equal(await page.locator('.checkbox[aria-checked="true"]').count(), 1, "the box toggled");
    assert.ok(await playing() > 0, "the checked box animates");
    await page.emulateMedia({ reducedMotion: "reduce" });
    await load("- [ ] b task");
    await page.locator(".checkbox").first().click();
    assert.equal(await page.locator('.checkbox[aria-checked="true"]').count(), 1, "the box toggled");
    assert.equal(await playing(), 0, "no animation with Reduce Motion");
  },
  async "Tab in a plain paragraph indents and Shift-Tab takes it back; Escape then Tab leaves"({ load, type, key, page, source }) {
    await load("");
    await type("plain words");
    const focused = () => page.evaluate(() => document.activeElement?.classList.contains("cm-content"));
    await key("Tab");
    assert.equal(await source(), "  plain words", "Tab indents the line");
    assert.equal(await focused(), true, "and focus stays in the note");
    await key("Shift+Tab");
    assert.equal(await source(), "plain words", "Shift-Tab takes the indent back");
    assert.equal(await focused(), true);
    await key("Escape"); await key("Tab");
    assert.equal(await focused(), false, "Escape then Tab is the way out");
    await page.focus(".cm-content");
    await key("Escape"); await type("x"); await key("Tab");
    assert.equal(await focused(), true, "anything between the two cancels the way out");
    // An old Escape does not stay armed: a click in the note is between the two as well.
    await key("Escape");
    await page.click(".cm-content");
    await key("Tab");
    assert.equal(await focused(), true, "a click between Escape and Tab cancels the way out");
    // Lists and code keep their own Tab.
    await load("- a\n- b");
    await key("ControlOrMeta+End"); await key("Tab");
    assert.equal(await source(), "- a\n  - b");
  },
  async "the floating bar ignores a little scrolling and steps aside for a real scroll"({ load, page, settle, message }) {
    await load(Array.from({ length: 80 }, (_, i) => "line number " + i).join("\n\n"));
    await page.evaluate(() => scrollTo(0, 0));
    await page.locator(".cm-line").first().dblclick();
    await settle();
    const shown = async () => !!(await message("tools"))?.rect;
    assert.equal(await shown(), true, "the bar appears beside the selected word");
    await page.evaluate(() => scrollBy(0, 8));
    await settle();
    assert.equal(await shown(), true, "a few points of scrolling keep it");
    await page.evaluate(() => scrollBy(0, 400));
    await settle();
    assert.equal(await shown(), false, "a real scroll sends it away");
  },
  async "spacing and the column glide, keeping the reading place; a new change takes over; none with Reduce Motion"({ load, page, settle }) {
    await load(Array.from({ length: 120 }, (_, i) => "paragraph number " + i + " with a few words in it").join("\n\n"));
    await page.evaluate(() => scrollTo(0, 900));
    await settle();
    const change = (property, value) => page.evaluate(async ([property, value]) => {
      const line = [...document.querySelectorAll(".cm-line")].find(node => node.getBoundingClientRect().top > 150), before = line.getBoundingClientRect().top;
      const started = performance.now();
      await window.commonplace.call("style", { scope: "document", property, value });
      const cost = performance.now() - started;
      // Only animations the page itself started: the caret's blink is a CSS animation of its own.
      const moving = document.getAnimations().filter(a => a.constructor === Animation);
      window.__running = moving;
      return { moving: moving.length, drift: Math.abs(line.getBoundingClientRect().top - before), cost };
    }, [property, value]);
    const spacing = await change("lineSpacing", "loose");
    assert.ok(spacing.moving > 0, "rows glide to their new places");
    assert.ok(spacing.drift < 2, "the line being read stays where it was: " + spacing.drift);
    const first = await page.evaluate(() => window.__running.length);
    const again = await change("paragraphSpacing", "large");
    assert.ok(again.drift < 2);
    assert.equal(await page.evaluate(() => window.__running.length && true), true);
    // The column is a CSS transition: read the text's width frame by frame until it ends.
    const glide = (value, next) => page.evaluate(async ([value, next]) => {
      // Rows still gliding from a spacing change would be measured mid-way.
      await Promise.allSettled(document.getAnimations().filter(a => a.constructor === Animation).map(a => a.finished));
      // The reading place is the first line on screen.
      const line = [...document.querySelectorAll(".cm-line")].find(node => node.getBoundingClientRect().bottom > 0), before = line.getBoundingClientRect().top;
      const width = () => { const s = getComputedStyle(line); return line.clientWidth - parseFloat(s.paddingLeft) - parseFloat(s.paddingRight); };
      const style = value => window.commonplace.call("style", { scope: "document", property: "column", value });
      const widths = [width()], started = performance.now();
      await style(value);
      const cost = performance.now() - started;
      while (document.documentElement.classList.contains("column-moving")) {
        await new Promise(requestAnimationFrame);
        widths.push(width());
        // A second choice part of the way through.
        if (next && widths.at(-1) !== widths[0]) { await style(next); next = null; widths.push(width()); }
      }
      widths.push(width());
      return { widths, cost, drift: Math.abs(line.getBoundingClientRect().top - before) };
    }, [value, next]);
    const between = ({ widths }) => widths.filter(w => w > Math.min(widths[0], widths.at(-1)) + 1 && w < Math.max(widths[0], widths.at(-1)) - 1);
    const column = await glide("narrow");
    assert.ok(column.widths.at(-1) < column.widths[0] && between(column).length, "the column glides: " + column.widths);
    assert.ok(column.drift < 2, "the reading place is kept: " + column.drift);
    const wide = await glide("wide");
    const taken = await glide("narrow");
    const over = await glide("wide", "regular");
    assert.ok(over.widths.at(-1) > taken.widths.at(-1) && over.widths.at(-1) < wide.widths.at(-1), "the new choice takes over: " + over.widths);
    assert.ok(first > 0);
    console.log("  layout cost ms (line, paragraph, column):", [spacing.cost, again.cost, column.cost].map(Math.round).join(", "));
    assert.ok(spacing.cost < 120 && again.cost < 120 && column.cost < 120, "layout stays cheap: " + [spacing.cost, again.cost, column.cost].map(Math.round));
    // A change in the middle of another ends it: nothing from the first is still running.
    const old = await page.evaluate(async () => {
      await window.commonplace.call("style", { scope: "document", property: "lineSpacing", value: "tight" });
      const earlier = document.getAnimations().filter(a => a.constructor === Animation);
      if (!earlier.length) throw new Error("no glide to interrupt");
      await window.commonplace.call("style", { scope: "document", property: "lineSpacing", value: "regular" });
      return earlier.filter(a => a.playState === "running").length;
    });
    assert.equal(old, 0, "the new change interrupts the old one");
    await page.emulateMedia({ reducedMotion: "reduce" });
    assert.equal((await change("lineSpacing", "loose")).moving, 0, "spacing does not animate with Reduce Motion");
    const still = await glide("wide");
    assert.ok(still.widths.at(-1) > still.widths[0] && !between(still).length, "the column does not glide with Reduce Motion: " + still.widths);
  },
  async "the slash list's current row follows the pointer"({ load, type, message, call }) {
    await load("");
    await type("/h");
    const first = await message("slash");
    assert.ok(first.items.length > 2 && first.index === 0);
    await call("slashHover", { index: 2 });
    assert.equal((await message("slash")).index, 2);
    await call("slashHover", { index: 2 });
    await type("e");
    assert.equal((await message("slash")).index, 0, "a new search starts again at the top");
  },
  async "a pasted domain becomes an https link, and file names and prose do not"({ load, page, source, settle }) {
    const paste = async text => {
      await load("");
      await page.evaluate(value => { const data = new DataTransfer(); data.setData("text/plain", value);
        document.querySelector(".cm-content").dispatchEvent(new ClipboardEvent("paste", { clipboardData: data, bubbles: true, cancelable: true })); }, text);
      await settle();
      return (await source()).trim();
    };
    assert.equal(await paste("google.com"), "[google.com](https://google.com)");
    assert.match(await paste("news.bbc.co.uk/a?b=1&c=2#d"), /\]\(https:\/\/news\.bbc\.co\.uk\/a\?b=1&c=2#d\)$/);
    assert.match(await paste("www.example.museum"), /\]\(https:\/\/www\.example\.museum\)$/);
    for (const text of ["readme.md", "main.rs", "Notes.app", "index.html", "e.g. this.com and that", "1.5", "src/app.io.js"])
      assert.equal(await paste(text), text, text);
  },
  async "a link's address shows under it on hover or keyboard arrival, and goes away"({ load, page, key, caret }) {
    await load("go [there](https://www.example.com/a/b?c=1) ok\n\nmore");
    const pill = page.locator(".linkhover");
    await page.locator(".link").hover();
    await pill.waitFor({ state: "visible" });
    assert.equal(await pill.textContent(), "example.com/a/b?c=1");
    const [link, box] = [await page.locator(".link").boundingBox(), await pill.boundingBox()];
    assert.ok(box.y >= link.y + link.height, "below the link, not over it");
    await key("Escape");
    assert.equal(await pill.isVisible(), false);
    await page.mouse.move(0, 0);
    await caret("go", 2);
    for (let i = 0; i < 3; i++) await key("ArrowRight");
    await pill.waitFor({ state: "visible" });
    await key("ArrowDown");
    assert.equal(await pill.isVisible(), false);
  },
  async "composed Japanese and Chinese after a slash close the list once committed"({ page, load, type, key, source, message, settle }) {
    const cdp = await page.context().newCDPSession(page);
    for (const [typed, committed] of [["にほ", "日本"], ["zhong", "中"]]) {
      await load("");
      await type("/");
      await cdp.send("Input.imeSetComposition", { text: typed, selectionStart: typed.length, selectionEnd: typed.length });
      await cdp.send("Input.insertText", { text: committed });
      await settle();
      assert.equal((await message("slash")).items.length, 0);
      await key("Enter");
      assert.equal(await source(), "/" + committed + "\n", "Enter writes a line and chooses nothing");
    }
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
  async "C6: a list marker is no taller than its line, so selecting an item stays on its own row"({ load, caret, key, page }) {
    await load("Intro\n\n- one\n- two\n- three");
    await caret("two"); await key("Home"); await key("Shift+End");
    const fit = await page.evaluate(() => {
      const line = [...document.querySelectorAll(".cm-line")].find(l => l.textContent.includes("two")).getBoundingClientRect();
      const marker = document.querySelector(".cm-line .marker").getBoundingClientRect();
      return { marker: marker.height <= line.height, selection: [...document.querySelectorAll(".cm-selectionBackground")].every(b => { const r = b.getBoundingClientRect(); return r.top >= line.top - 1 && r.bottom <= line.bottom + 1; }) };
    });
    assert.deepEqual(fit, { marker: true, selection: true });
  },
  async "G3 and G4: a selected picture shows a thin ring and no grey box; an empty line is as tall as a line with text beside every kind of block"({ load, run, page, key, type, settle, caret }) {
    await load("before\n\ntext below");
    await caret("before", 6);
    await run("attachment", { source: "assets/tide-chart.svg", alt: "Waves" });
    await page.waitForSelector(".picture img"); await settle();
    await page.locator(".picture img").click(); await settle();
    const ring = await page.evaluate(() => { const f = document.querySelector(".picture"), css = getComputedStyle(f.querySelector("img")), main = document.querySelector(".cm-editor");
      return { selected: f.hasAttribute("data-selected"), ring: parseFloat(css.outlineWidth) > 0 && css.outlineStyle === "solid", gapped: parseFloat(css.outlineOffset) > 0, grey: getComputedStyle(main.querySelector(".cm-selectionLayer")).visibility };
    });
    assert.deepEqual(ring, { selected: true, ring: true, gapped: true, grey: "hidden" });
    // G4: the same line, empty and with a letter, next to a picture, a table, a heading and a code block, has one height.
    const heights = [];
    for (const block of ["![A](assets/tide-chart.svg)", "| a |\n| --- |\n| 1 |", "# Head", "```\ncode\n```"]) {
      for (const above of [true, false]) {
        const pair = [];
        for (const typed of ["", "x"]) {
          await load(above ? "top\n\n" + block : block + "\n");
          await page.focus(".cm-content");
          if (above) { await key("ControlOrMeta+Home"); await key("ArrowDown"); } else await key("ControlOrMeta+End");
          if (typed) await type(typed);
          pair.push(await page.evaluate(text => { const own = [...document.querySelectorAll(".cm-editor > .cm-scroller .cm-line")].find(l => !l.closest(".tablewrap") && l.textContent === text); return own ? Math.round(own.getBoundingClientRect().height) : -1; }, typed));
        }
        heights.push(pair[0] > 0 && pair[0] === pair[1]);
      }
    }
    assert.deepEqual(heights, Array(8).fill(true), "an empty line changes height when it gets text");
  },
  async "C10: scrolling past several pictures never moves the view the other way"({ load, page, settle }) {
    const words = Array.from({ length: 8 }, (_, i) => "Paragraph " + i + " " + "lorem ipsum dolor ".repeat(10)).join("\n\n");
    await load(Array.from({ length: 8 }, (_, i) => words + "\n\n![Waves " + i + "](assets/tide-chart.svg)").join("\n\n") + "\n\n" + words);
    await page.evaluate(() => scrollTo(0, 0)); await settle();
    const wrong = await page.evaluate(async () => {
      const found = [];
      for (const step of [400, -400]) for (let i = 0; i < 80; i++) {
        const before = scrollY;
        if (step < 0 ? before <= 0 : before + innerHeight >= document.documentElement.scrollHeight - 1) break;
        scrollBy(0, step);
        await new Promise(done => requestAnimationFrame(() => requestAnimationFrame(() => setTimeout(done, 20))));
        if (Math.sign(scrollY - before) === -Math.sign(step) || Math.abs(scrollY - before) > Math.abs(step) + 1) found.push([step, before, scrollY]);
      }
      return found;
    });
    assert.deepEqual(wrong, [], "the page jumped while scrolling: " + JSON.stringify(wrong.slice(0, 3)));
  },
  async "typewriter scrolling stays put when a box elsewhere is checked"({ page, load, run, settle }) {
    await load("- [ ] one\n\n" + Array.from({ length: 60 }, (_, i) => "line " + i).join("\n\n"));
    await run("focus.typewriter"); await settle(); await page.waitForTimeout(400);
    await page.evaluate(() => scrollTo(0, 0)); await settle();
    await page.locator(".checkbox").first().click(); await page.waitForTimeout(400);
    assert.equal(await page.evaluate(() => scrollY), 0);
    await run("focus.typewriter");
  },

  async "the line through selected words takes their colour"({ page, load, key, settle }) {
    // WebKit ignores ::selection for a parent's line, so the selected words draw their own, innermost.
    await load("# Head ~~struck~~ words\n\nbody ~~gone~~ words");
    await key("ControlOrMeta+a"); await settle();
    const drawn = () => page.evaluate(() => [...document.querySelectorAll(".struck-selected")].map(mark =>
      mark.textContent + " " + (mark.children.length === 0) + " " + (getComputedStyle(mark).color === getComputedStyle(document.querySelector(".cm-content")).getPropertyValue("color"))));
    assert.deepEqual(await drawn(), ["struck true true", "gone true true"]);
    await key("ArrowRight"); await settle();
    assert.deepEqual(await drawn(), []);
  },

  async "checking a box never moves the page"({ load, page, caret, settle, key, run, source }) {
    const filler = from => Array.from({ length: 60 }, (_, i) => "paragraph " + (from + i)).join("\n\n");
    const markdown = filler(0) + "\n\n- [ ] first task\n  - [ ] nested task ⏰ 2030-12-30 09:00\n    - [ ] deeper task\n\n" + filler(60) + "\n\nend";
    await load(markdown);
    await caret("end");
    const boxes = page.locator(".checkbox");
    // Where the page is, after putting the first box this far down the window.
    const place = async fraction => {
      await page.evaluate(() => scrollTo(0, 0));
      for (let i = 0; i < 40 && !await boxes.count(); i++) { await page.evaluate(() => scrollBy(0, 300)); await settle(); }
      await page.evaluate(f => scrollBy(0, document.querySelector(".checkbox").getBoundingClientRect().top - innerHeight * f), fraction);
      await settle();
      return page.evaluate(() => scrollY);
    };
    const held = async (at, action, message) => {
      await action();
      await settle();
      assert.ok(Math.abs(await page.evaluate(() => scrollY) - at) <= 1, message);
    };
    for (const fraction of [.15, .5, .85]) {
      const at = await place(fraction);
      for (let i = 0; i < 3; i++) await held(at, () => boxes.nth(i).click(), "check " + i + " at " + fraction);
      for (let i = 0; i < 6; i++) await held(at, () => boxes.nth(0).click(), "repeated check");
      for (let i = 0; i < 3; i++) await held(at, () => key("ControlOrMeta+z"), "undo");
      for (let i = 0; i < 3; i++) await held(at, () => run("redo"), "redo");
    }
    // Scrolled away, Undo shows the box it changes, not the caret at the end.
    await place(.5);
    await boxes.first().click();
    await page.evaluate(() => scrollTo(0, 0));
    await run("undo");
    await settle();
    const top = await boxes.first().evaluate(node => node.getBoundingClientRect().top);
    assert.ok(top > 0 && top < await page.evaluate(() => innerHeight), "undo shows the box");
    assert.match(await source(), /nested task ⏰ 2030-12-30 09:00/);
  },
};

suite(cases);
