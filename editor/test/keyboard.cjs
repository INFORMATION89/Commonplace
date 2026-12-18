// Platform keys, clipboard, composition and formatting history.
const assert = require("node:assert/strict");
const { suite } = require("./harness.cjs");
const mac = process.platform === "darwin";
const redo = mac ? "Meta+Shift+z" : "Control+y";
const selection = page => page.evaluate(() => getSelection().toString());
const text = page => page.evaluate(() => [...document.querySelectorAll(".cm-line")].map(line => line.textContent).join("\n"));

const cases = {
  async "copy, cut, paste and undo"({ load, page, key, clipboard, settle }) {
    await load("copy me");
    await key("ControlOrMeta+a");
    assert.equal(await clipboard("copy"), "copy me");
    assert.equal(await clipboard("cut"), "copy me");
    await settle();
    assert.equal((await text(page)).trim(), "");
    await key("ControlOrMeta+z");
    assert.equal(await text(page), "copy me");
    await key(redo);
    await clipboard("paste", "word");
    await settle();
    assert.equal((await text(page)).trim(), "word");
  },
  async "Escape closes what is open, then collapses a range selection to where it ends, and never moves the keyboard"({ load, page, key, settle }) {
    await load("alpha beta gamma");
    await key("Home");
    for (let i = 0; i < 5; i++) await page.keyboard.press("Shift+ArrowRight");
    assert.equal(await selection(page), "alpha");
    const caret = () => page.evaluate(() => { const s = getSelection(); return [s.isCollapsed, document.activeElement.classList.contains("cm-content")]; });
    // The selection tools (shown for a range) take the first Escape; at most one more collapses the range.
    for (let i = 0; i < 2 && !(await caret())[0]; i++) { await key("Escape"); await settle(); }
    assert.deepEqual(await caret(), [true, true], "the range collapsed and the keyboard stayed in the note");
    await page.keyboard.type("X"); await settle();
    assert.equal(await text(page), "alphaX beta gamma", "the caret is where the selection ended");
    await key("Escape"); await settle();
    assert.deepEqual(await caret(), [true, true], "Escape with nothing to close does nothing");
  },
  async "C5: typing what's and a space keeps the caret moving, also when the system swaps the apostrophe for a curly one"({ load, page, key, type, settle, source }) {
    await load("");
    await type("what's"); await key("Space"); await type("next");
    await settle();
    assert.equal(await source(), "what's next");
    // macOS replaces the straight apostrophe by its curly one as the space is typed. That is a replacement inside the text
    // just before the caret, as a native edit: the caret must stay after the text and the next letters must follow it.
    await load("");
    await type("what's");
    await page.evaluate(() => {
      const view = document.querySelector(".cm-content"), text = view.textContent, at = text.indexOf("'");
      const range = document.createRange(), node = [...view.querySelectorAll(".cm-line")][0].firstChild;
      const walker = document.createTreeWalker(view, NodeFilter.SHOW_TEXT); let found = null, offset = 0;
      for (let n = walker.nextNode(); n; n = walker.nextNode()) { if (offset + n.length > at) { found = n; break; } offset += n.length; }
      range.setStart(found, at - offset); range.setEnd(found, at - offset + 1);
      const selection = getSelection(); const saved = selection.getRangeAt(0).cloneRange();
      selection.removeAllRanges(); selection.addRange(range); document.execCommand("insertText", false, "\u2019");
      selection.removeAllRanges();
      const end = document.createRange(); end.selectNodeContents(view.querySelector(".cm-line")); end.collapse(false); selection.addRange(end);
    });
    await key("Space"); await type("next"); await settle();
    assert.equal(await text(page), "what\u2019s next", "the letters after the swap follow the caret");
  },
  async "C8: typing near the bottom of the window moves the view only when the caret would leave it"({ load, page, key, type, settle }) {
    await load(Array.from({ length: 60 }, (_, i) => `Line ${i} of a long note with some words in it.`).join("\n\n"));
    await key("ControlOrMeta+ArrowUp"); await settle();
    // Put the caret on a line whose bottom is a few pixels above the window's bottom edge, then type.
    await page.evaluate(() => scrollTo(0, 0));
    for (let i = 0; i < 22; i++) await key("ArrowDown");
    const edge = () => page.evaluate(() => { const r = getSelection().getRangeAt(0).getBoundingClientRect(); return [Math.round(scrollY), Math.round(innerHeight - r.bottom)]; });
    for (let i = 0; i < 30 && (await edge())[1] > 30; i++) await key("ArrowDown");
    const start = await edge();
    const seen = [];
    for (const letter of "abcdefghij") { await page.keyboard.type(letter); await settle(); seen.push((await edge())[0]); }
    assert.ok(start[1] > 0, "the caret starts inside the window " + start);
    assert.deepEqual([...new Set(seen)].length <= 2, true, "the view drifted while typing: " + seen);
  },
  async "replacing across two styles leaves no stray markers"({ load, page, key, source, clipboard, settle }) {
    await load("**left** and *right*");
    await key("Home");
    for (let i = 0; i < 2; i++) await page.keyboard.press("ArrowRight");
    for (let i = 0; i < 9; i++) await page.keyboard.press("Shift+ArrowRight");
    assert.equal(await selection(page), "ft and ri");
    await clipboard("paste", "文");
    await settle();
    assert.equal(await source(), "le文ght");
    await key("ControlOrMeta+z");
    assert.equal(await source(), "**left** and *right*");
    await key(redo);
    assert.equal(await source(), "le文ght");
  },
  async "formatting keeps its selection through undo and redo"({ load, page, key, source, state }) {
    await load("word");
    await key("ControlOrMeta+a"); await key("ControlOrMeta+i"); await key("ControlOrMeta+Shift+m");
    const { commands } = await state();
    assert.equal(commands.code.active, true);
    assert.equal(commands.italic.enabled, false);
    for (let i = 0; i < 4; i++) await key("ControlOrMeta+i");
    assert.equal(await selection(page), "word");
    assert.equal(await source(), "`word`");
    await key("ControlOrMeta+z"); assert.equal(await source(), "*word*");
    await key(redo); assert.equal(await source(), "`word`");
  },
  async "typing continues and ends a style"({ load, type, key, source }) {
    await load("");
    await key("ControlOrMeta+b"); await type("one two "); await key("ControlOrMeta+b"); await type("three");
    assert.equal(await source(), "**one two** three");
    await load("**text**"); await key("End"); await type("X"); await key("ArrowLeft"); await key("Backspace");
    assert.equal(await source(), "**texX**");
  },
  async "composed input in and beside formatting"({ load, page, source, settle, key }) {
    await load("a **b** c");
    const cdp = await page.context().newCDPSession(page);
    const compose = async (partial, final) => {
      await cdp.send("Input.imeSetComposition", { text: partial, selectionStart: partial.length, selectionEnd: partial.length });
      await settle();
      await cdp.send("Input.insertText", { text: final });
      await settle();
    };
    await key("End"); await compose("かな", "仮名");
    assert.equal(await source(), "a **b** c仮名");
    await key("Home"); await key("ArrowRight"); await key("ArrowRight"); await key("ArrowRight"); await compose("´", "é");
    assert.match(await source(), /^a \*\*b(é\*\*|\*\*é) c仮名$/);
    await load("- "); await key("End"); await compose("かな", "仮名");
    assert.equal(await source(), "- 仮名");
  },
  async "graphemes, accents and right-to-left text"({ load, page, key, source }) {
    await load("x 👨‍👧 é שלום");
    await key("ControlOrMeta+a"); await key("ControlOrMeta+b");
    assert.equal(await source(), "**x 👨‍👧 é שלום**");
    await load("a👨‍👧"); await key("End"); await key("Backspace");
    assert.equal(await source(), "a");
  },
  ...(mac && {
    async "Mac word, line and document keys"({ load, page, key, type, source }) {
      await load("keep\nalpha beta");
      await key("Meta+ArrowDown"); await key("Meta+ArrowLeft"); await key("Alt+Shift+ArrowRight");
      assert.equal(await selection(page), "alpha");
      await key("Meta+ArrowRight"); await key("Alt+Shift+ArrowLeft");
      assert.equal(await selection(page), "beta");
      await key("Meta+ArrowRight"); await key("Alt+Backspace");
      assert.equal(await text(page), "keep\nalpha ");
      await key("Meta+Backspace");
      assert.equal(await text(page), "keep\n");
      await key("Meta+ArrowUp"); await type("z");
      assert.equal(await source(), "zkeep\n");
      await key("Control+e"); await type("!"); await key("Control+a"); await type("?");
      assert.equal(await source(), "?zkeep!\n");
    },
    async "Command-Delete respects wrapped rows and undoes alone"({ load, page, key }) {
      const full = "keep\n" + "wrapped words ".repeat(21) + "end";
      await load(full);
      await key("Meta+ArrowDown"); await key("Meta+Shift+ArrowLeft");
      const tail = await selection(page);
      assert.ok(tail.endsWith("end") && tail.length < full.length - 5);
      await key("ArrowRight"); await key("Meta+Backspace");
      assert.equal(await text(page), full.slice(0, -tail.length));
      await key("Meta+z"); assert.equal(await text(page), full);
      await key(redo); assert.equal(await text(page), full.slice(0, -tail.length));
    },
    async "deleting a styled word keeps its neighbours styled"({ load, key, source }) {
      await load("a **two words**"); await key("End"); await key("Alt+Backspace");
      assert.equal(await source(), "a **two** ");
      await load("a **word**"); await key("End"); await key("ArrowLeft"); await key("Meta+Backspace");
      assert.equal(await source(), "d");
    },
    async "Option-Left leaves a list item in one press"({ load, key, type, source }) {
      await load("one\n- two"); await key("Meta+ArrowDown"); await key("Alt+ArrowLeft"); await key("Alt+ArrowLeft"); await type("!");
      assert.equal(await source(), "one!\n- two");
    },
  }),
};
suite(cases, { viewport: { width: 730, height: 680 } });
