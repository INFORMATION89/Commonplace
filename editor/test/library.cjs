// The notes contract between the editor page and the app that owns the notes (docs/specs/EDITOR_HOST.md).
// The page is driven as the app would drive it: through window.commonplace.call, with a recorded stand-in for the window.
const assert = require("node:assert/strict");
const { suite } = require("./harness.cjs");

const front = id => `---\nid: ${id}\n---\n`;
const ID = "11111111-1111-4111-8111-111111111111", OTHER = "22222222-2222-4222-8222-222222222222";
const open = (call, extra = {}) => call("open", { session: "s1", id: ID, title: "Alpha", text: front(ID) + "Body text\n", hash: "h1", looks: null, ...extra });
const take = (call, session = "s1") => call("take", { session });
const typeAtEnd = async ({ page, settle }, text) => {
  await page.focus(".cm-content");
  await page.keyboard.press("ControlOrMeta+End");
  await page.keyboard.type(text);
  await settle();
};

// The steps the Task cases share.
function tasked({ call, run, page, settle, message }) {
  let session = 0;
  const text = async () => (await call("take", { session: "k" + session })).text.slice(front(ID).length);
  const start = async body => { session++; await open(call, { id: ID, text: front(ID) + body, hash: "k" + session, session: "k" + session, tasks: true }); await page.focus(".cm-content"); await page.keyboard.press("ControlOrMeta+End"); await settle(); };
  // One Undo gives back the exact text, and Redo the result.
  const step = async (action, after) => {
    const before = await text();
    await action();
    assert.equal(await text(), after);
    if (before === after) return;
    await run("undo"); assert.equal(await text(), before, "undo");
    await run("redo"); assert.equal(await text(), after, "redo");
  };
  const rightClick = async words => {
    await page.locator(".cm-line", { hasText: words }).first().click({ button: "right", position: { x: 40, y: 5 } });
    await settle();
    return message("context");
  };
  return { text, start, step, rightClick };
}

suite({
  async "another note and a preset fade and glide in, at once with Reduce Motion"({ call, page }) {
    const running = () => page.evaluate(() => document.getAnimations().filter(animation => animation.constructor.name === "Animation" && animation.playState === "running").length);
    const moving = () => page.evaluate(() => document.documentElement.classList.contains("column-moving"));
    const other = session => open(call, { id: OTHER, session, hash: session, text: front(OTHER) + "Other text\n" });
    await open(call);
    assert.equal(await running(), 0, "the first note opens without a fade");
    await other("s2");
    assert.ok(await running() > 0, "another note fades in");
    await open(call, { session: "s3" });
    assert.ok(await running() <= 3, "fades never stack");
    await call("style", { scope: "document", property: "preset", value: "editorial" });
    assert.ok(await moving(), "a preset glides the column");
    await call("styleReset", { scope: "document" });
    assert.ok(await moving(), "so does a reset");
    await page.emulateMedia({ reducedMotion: "reduce" });
    await page.waitForFunction(() => !document.getAnimations().some(animation => animation.constructor.name === "Animation") && !document.documentElement.classList.contains("column-moving"));
    await other("s4");
    await call("style", { scope: "document", property: "preset", value: "journal" });
    assert.equal(await running(), 0);
    assert.equal(await moving(), false);
    await page.emulateMedia({ reducedMotion: "no-preference" });
  },

  async "a window whose notes come from the app starts with none and cannot be typed in"({ message, page }) {
    const ready = await message("ready");
    assert.deepEqual(ready.notes, []);
    assert.equal(await page.evaluate(() => document.querySelector(".cm-content").contentEditable), "false");
    assert.ok(await page.evaluate(() => document.documentElement.classList.contains("empty")));
  },

  async "a notebook's colors tint the open note on screen only, and anything invalid counts as none"({ call, page, settle }) {
    const pair = { cover: "#1c4286", band: "#ebd3a2" };
    const look = () => page.evaluate(() => {
      const style = getComputedStyle(document.documentElement);
      return { paper: style.getPropertyValue("--paper").trim(), accent: style.getPropertyValue("--accent").trim(), background: style.backgroundColor,
        title: getComputedStyle(document.getElementById("title")).color, marked: document.documentElement.hasAttribute("data-notebook") };
    });
    await open(call);
    const plain = await look();
    await open(call, { session: "s2", notebook: pair });
    const tinted = await look();
    assert.ok(tinted.marked);
    assert.notEqual(tinted.background, plain.background);
    assert.equal(tinted.accent, "#1c4286");
    assert.equal(tinted.title, "rgb(28, 66, 134)");
    await page.emulateMedia({ media: "print" });
    assert.equal((await look()).paper, plain.paper);
    assert.equal((await look()).title, plain.title);
    await page.emulateMedia({ media: "screen" });
    assert.equal(await call("notebook", { session: "other", notebook: null }), null);
    assert.ok((await look()).marked);
    for (const notebook of [null, "#1c4286", { cover: "#1c4286" }, { cover: "blue", band: "#ebd3a2" }]) {
      assert.equal(await call("notebook", { session: "s2", notebook: pair }), true);
      assert.equal(await call("notebook", { session: "s2", notebook }), true);
      await settle();
      assert.deepEqual(await look(), plain, JSON.stringify(notebook));
    }
    assert.equal(await call("notebook", { session: "s2", notebook: pair }), true);
    const taken = await take(call, "s2");
    assert.equal(taken.text, front(ID) + "Body text\n");
    assert.equal(taken.revision, 0);
    assert.doesNotMatch(String(taken.looks), /#1c4286|#ebd3a2/);
  },

  async "opening a note replies with revision 0 and changes nothing: the first take is the exact text"({ call }) {
    const text = front(ID) + "One\r\nTwo\nThree\rFour\r\n";
    assert.deepEqual(await open(call, { text }), { session: "s1", revision: 0 });
    const taken = await take(call);
    assert.equal(taken.text, text);
    assert.equal(taken.revision, 0);
  },

  async "bytes come back exactly: every kind of line ending, emoji, combining marks, empty and very large"({ call }) {
    const cases = [
      front(ID) + "LF one\nLF two\n", front(ID) + "CRLF one\r\nCRLF two\r\n", front(ID) + "mixed\r\nlines\nand\rmore\r\n",
      front(ID) + "emoji 👩🏽‍💻 and é and ﬁ and ​ zero width\n", front(ID), "", "no front matter\n\n\n",
      front(ID) + ("A line of ordinary words.\r\n").repeat(40000),
    ];
    for (const text of cases) {
      await open(call, { text, hash: "h" + text.length });
      assert.equal((await take(call)).text, text);
    }
  },

  async "a change raises the revision by one and is announced without its text; a late or foreign session changes nothing"({ call, page, sent, settle }) {
    await open(call);
    await typeAtEnd({ page, settle }, "ab");
    const changes = await sent("changed");
    assert.deepEqual(changes.map(message => message.revision), [1, 2]);
    assert.ok(changes.every(message => message.session === "s1" && Object.keys(message).sort().join() === "revision,session,type"));
    assert.equal(await take(call, "other"), null);
    assert.equal(await call("saved", { session: "other", revision: 2, id: ID, hash: "x", text: "nothing" }), null);
    assert.equal(await call("adopt", { session: "other", id: OTHER, title: "Other", hash: "x" }), null);
    assert.equal(await call("close", { session: "other" }), null);
    const taken = await take(call);
    assert.equal(taken.revision, 2);
    assert.ok(taken.text.endsWith("Body text\nab"));
  },

  async "an old session cannot touch the note that replaced it"({ call, page, settle }) {
    await open(call, { session: "s1" });
    await open(call, { session: "s2", id: OTHER, title: "Beta", text: front(OTHER) + "Beta body\n", hash: "hb" });
    assert.equal(await take(call, "s1"), null);
    await typeAtEnd({ page, settle }, "!");
    assert.equal((await take(call, "s2")).text, front(OTHER) + "Beta body\n!");
    // A repeated or old `saved` for s1 is ignored.
    assert.equal(await call("saved", { session: "s1", revision: 1, id: ID, hash: "old", text: front(ID) + "evil" }), null);
    assert.equal((await take(call, "s2")).text, front(OTHER) + "Beta body\n!");
  },

  async "switching A, B, C, A keeps each note's text apart and undo never crosses notes"({ call, page, settle }) {
    const note = (id, name) => ({ session: "s" + name, id, title: name, text: front(id) + name + " body\n", hash: "h" + name });
    const ids = { A: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa", B: "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb", C: "cccccccc-cccc-4ccc-8ccc-cccccccccccc" };
    await call("open", note(ids.A, "A"));
    await typeAtEnd({ page, settle }, "1");
    await call("open", { ...note(ids.B, "B"), session: "sB" });
    await typeAtEnd({ page, settle }, "2");
    await call("open", { ...note(ids.C, "C"), session: "sC" });
    // C has nothing to undo, whatever was typed in the notes before it.
    await page.keyboard.press("ControlOrMeta+z");
    await settle();
    assert.equal((await take(call, "sC")).text, front(ids.C) + "C body\n");
    // Back to A, which was left with an unsaved change: the file is what counts, so it starts fresh from the file.
    await call("open", { ...note(ids.A, "A"), session: "sA2" });
    assert.equal((await take(call, "sA2")).text, front(ids.A) + "A body\n", "the text is the file's, and nothing of B or C");
    assert.equal((await take(call, "sB")), null);
  },

  async "a note left on the version it was saved as keeps its undo; a different version starts fresh"({ call, page, settle }) {
    const A = { id: ID, title: "A", text: front(ID) + "A body\n", hash: "h1" };
    await call("open", { session: "s1", ...A });
    await typeAtEnd({ page, settle }, "xyz");
    const taken = await take(call);
    await call("saved", { session: "s1", revision: taken.revision, id: ID, hash: "h2" });
    await call("open", { session: "s2", id: OTHER, title: "B", text: front(OTHER) + "B\n", hash: "hb" });
    // The same note on the version it was saved as: undo history is still there.
    await call("open", { session: "s3", ...A, hash: "h2", text: taken.text });
    await page.focus(".cm-content");
    await page.keyboard.press("ControlOrMeta+z");
    await settle();
    assert.notEqual((await take(call, "s3")).text, taken.text, "undo still works");
    // On a version it was not left on: fresh, so nothing to undo.
    await call("open", { session: "s4", id: OTHER, title: "B", text: front(OTHER) + "B\n", hash: "hb" });
    await call("open", { session: "s5", ...A, hash: "elsewhere", text: front(ID) + "changed outside\n" });
    await page.focus(".cm-content");
    await page.keyboard.press("ControlOrMeta+z");
    await settle();
    assert.equal((await take(call, "s5")).text, front(ID) + "changed outside\n");
  },

  async "only a bounded number of notes are remembered"({ call, page }) {
    for (let n = 0; n < 12; n++) {
      const id = `00000000-0000-4000-8000-${String(n).padStart(12, "0")}`;
      await call("open", { session: "s" + n, id, title: "N" + n, text: front(id) + "x\n", hash: "h" + n });
    }
    assert.ok(await page.evaluate(() => document.querySelector(".cm-content") !== null));
  },

  async "the front matter is hidden in the visual editor and shown in Source"({ call, run, page }) {
    await open(call);
    assert.equal(await page.evaluate(() => document.querySelector(".cm-content").textContent.includes("id:")), false);
    await run("source");
    assert.equal(await page.evaluate(() => document.querySelector(".cm-content").textContent.includes("id: " + "11111111")), true);
    await run("source");
    assert.equal(await page.evaluate(() => document.querySelector(".cm-content").textContent.includes("id:")), false);
  },

  async "the front matter survives Select All, deleting, pasting and block moves"({ call, page, settle, run, clipboard }) {
    const text = front(ID) + "First block\n\nSecond block\n\n- one\n- two\n";
    await open(call, { text });
    await page.focus(".cm-content");
    // Select All and delete.
    await page.keyboard.press("ControlOrMeta+a");
    await page.keyboard.press("Backspace");
    await settle();
    assert.equal((await take(call)).text, front(ID));
    // Select All and type over it.
    await page.keyboard.press("ControlOrMeta+a");
    await page.keyboard.type("new");
    await settle();
    assert.equal((await take(call)).text, front(ID) + "new");
    // Select All and paste over it.
    await page.keyboard.press("ControlOrMeta+a");
    await clipboard("paste", "pasted text");
    await settle();
    assert.ok((await take(call)).text.startsWith(front(ID)));
    assert.ok((await take(call)).text.includes("pasted text"));
    // Backspace and Delete at the very start of the text, and Home/Up arrows.
    await call("open", { session: "s2", id: ID, title: "Alpha", text, hash: "h2" });
    await page.keyboard.press("ControlOrMeta+Home");
    await page.keyboard.press("Backspace");
    await page.keyboard.press("ArrowUp");
    await page.keyboard.press("Backspace");
    await settle();
    assert.ok((await take(call, "s2")).text.startsWith(front(ID)));
    // Moving blocks up and down cannot carry or shift it.
    await call("open", { session: "s3", id: ID, title: "Alpha", text, hash: "h3" });
    await page.keyboard.press("ControlOrMeta+Home");
    for (const id of ["moveUp", "moveUp", "moveDown", "moveDown", "moveDown"]) await run(id);
    const moved = (await take(call, "s3")).text;
    assert.ok(moved.startsWith(front(ID)), moved);
    assert.equal(moved.split(front(ID)).length, 2);
  },

  async "in Source the front matter can be edited like any text"({ call, run, page, settle }) {
    await open(call);
    await run("source");
    await page.focus(".cm-content");
    await page.keyboard.press("ControlOrMeta+Home");
    await page.keyboard.type("# ");
    await settle();
    assert.ok((await take(call)).text.startsWith("# ---\n"));
  },

  async "the title is reported on Return and on leaving the field, never for each letter; empty stays Untitled"({ call, page, settle, sent }) {
    await open(call, { title: "Untitled", text: front(ID) });
    // A note named Untitled shows its name as a placeholder, not as text.
    assert.equal(await page.inputValue("#title"), "");
    await call("focusTitle");
    await page.keyboard.type("My plan");
    assert.equal((await sent("title")).length, 0);
    await page.keyboard.press("Enter");
    await settle();
    assert.deepEqual((await sent("title")).map(({ session, title }) => [session, title]), [["s1", "My plan"]]);
    // Leaving the field reports it too.
    await call("adopt", { session: "s1", id: ID, title: "My plan", hash: "h2" });
    await page.focus("#title");
    await page.keyboard.press("End");
    await page.keyboard.type(" B");
    await page.focus(".cm-content");
    await settle();
    assert.equal((await sent("title")).at(-1).title, "My plan B");
    // Clearing the title and leaving it puts the old one back and reports nothing.
    await call("adopt", { session: "s1", id: ID, title: "My plan B", hash: "h3" });
    const before = (await sent("title")).length;
    await page.focus("#title");
    await page.keyboard.press("ControlOrMeta+a");
    await page.keyboard.press("Backspace");
    await page.focus(".cm-content");
    await settle();
    assert.equal((await sent("title")).length, before);
    assert.equal(await page.inputValue("#title"), "My plan B");
  },

  async "a note with no title typed stays Untitled: nothing is reported"({ call, page, settle, sent }) {
    await open(call, { title: "Untitled", text: front(ID) });
    await call("focusTitle");
    await page.keyboard.press("Enter");
    await settle();
    assert.equal((await sent("title")).length, 0);
  },

  async "a question about a pasted link stays through a first save and lands on its words"({ call, page, settle }) {
    const before = "see the tables now\n";
    await call("open", { session: "s1", id: ID, title: "Plan", text: before, hash: "h1" });
    await page.focus(".cm-content");
    await page.keyboard.press("ControlOrMeta+Home");
    for (let i = 0; i < 4; i++) await page.keyboard.press("ArrowRight");
    for (let i = 0; i < 10; i++) await page.keyboard.press("Shift+ArrowRight");
    await page.evaluate(() => { const data = new DataTransfer(); data.setData("text/plain", "https://example.com/t");
      document.querySelector(".cm-content").dispatchEvent(new ClipboardEvent("paste", { clipboardData: data, bubbles: true, cancelable: true })); });
    const taken = await take(call);
    await call("saved", { session: "s1", revision: taken.revision, id: ID, hash: "h2", text: front(ID) + before });
    await settle();
    await page.keyboard.press("Enter");
    await settle();
    assert.equal((await take(call)).text, front(ID) + "see [the tables](https://example.com/t) now\n");
  },

  async "saving that adds the id line is applied around anything typed since, outside undo, without moving the caret"({ call, page, settle, sent }) {
    // A note without an id: the core adds the block on its first save.
    const before = "# Plan\n\nFirst line\n";
    await call("open", { session: "s1", id: ID, title: "Plan", text: before, hash: "h1" });
    await page.focus(".cm-content");
    await page.keyboard.press("ControlOrMeta+End");
    await page.keyboard.type("typed");
    await settle();
    const taken = await take(call);
    assert.equal(taken.text, before + "typed");
    // More typing while the save runs.
    await page.keyboard.type(" more");
    await settle();
    const changesBefore = (await sent("changed")).length;
    await call("saved", { session: "s1", revision: taken.revision, id: ID, hash: "h2", text: front(ID) + before + "typed" });
    await settle();
    assert.equal((await sent("changed")).length, changesBefore, "applying the saved text is not a change");
    const after = await take(call);
    assert.equal(after.text, front(ID) + before + "typed more");
    assert.equal(after.revision, 10, "only the ten typed letters counted; applying the saved text did not");
    // The caret is still at the end of the typed text; undo takes back the typing, not the id line.
    await page.keyboard.type("!");
    await page.keyboard.press("ControlOrMeta+z");
    await page.keyboard.press("ControlOrMeta+z");
    await page.keyboard.press("ControlOrMeta+z");
    await settle();
    assert.ok((await take(call)).text.startsWith(front(ID)), "undo cannot remove the id line");
  },

  async "the id line added to a CRLF note keeps CRLF"({ call, page, settle }) {
    const before = "Line one\r\nLine two\r\n";
    await call("open", { session: "s1", id: ID, title: "Crlf", text: before, hash: "h1" });
    await page.focus(".cm-content");
    await page.keyboard.press("ControlOrMeta+End");
    await page.keyboard.type("x");
    await settle();
    const taken = await take(call);
    await call("saved", { session: "s1", revision: taken.revision, id: ID, hash: "h2", text: `---\r\nid: ${ID}\r\n---\r\n` + before + "x" });
    assert.equal((await take(call)).text, `---\r\nid: ${ID}\r\n---\r\n` + before + "x");
  },

  async "first-save ID insertion followed by Undo and Redo preserves the exact mixed Markdown"({ call, page, run, key }) {
    const before = "Packing list\r\n\nLast line\r";
    const frontmatter = `---\r\nid: ${ID}\r\n---\r\n`;
    await open(call, { text: before });
    await page.focus(".cm-content");
    await key("ControlOrMeta+Home");
    await key("Shift+End");
    assert.equal(await run("bold"), true);
    const taken = await take(call);
    assert.equal(taken.text, "**Packing list**\r\n\nLast line\r");
    await call("saved", { session: "s1", revision: taken.revision, id: ID, hash: "with-id", text: frontmatter + taken.text });
    assert.equal(await run("undo"), true);
    assert.equal((await take(call)).text, frontmatter + before);
    assert.equal(await run("redo"), true);
    assert.equal((await take(call)).text, frontmatter + taken.text);
  },

  async "undo can reinsert a deleted mixed separator after the first save added front matter"({ call, page, run, key }) {
    const before = "One\r\nTwo\nThree\rFour";
    const frontmatter = `---\nid: ${ID}\n---\n`;
    await open(call, { text: before });
    await page.focus(".cm-content");
    await key("ControlOrMeta+Home");
    await key("ArrowDown");
    await key("ArrowDown");
    await key("End");
    await key("Delete");
    const taken = await take(call);
    assert.equal(taken.text, "One\r\nTwo\nThreeFour");
    await call("saved", { session: "s1", revision: taken.revision, id: ID, hash: "with-id", text: frontmatter + taken.text });
    assert.equal(await run("undo"), true);
    assert.equal((await take(call)).text, frontmatter + before);
    assert.equal(await run("redo"), true);
    assert.equal((await take(call)).text, frontmatter + taken.text);
  },

  async "a joined undo restores both different breaks around an empty line after first save"({ call, page, run, key }) {
    const before = "One\r\r\nTwo\nThree";
    const frontmatter = `---\nid: ${ID}\n---\n`;
    await open(call, { text: before });
    await page.focus(".cm-content");
    await key("ControlOrMeta+Home");
    await key("End");
    await page.keyboard.press("Delete");
    await page.keyboard.press("Delete");
    const taken = await take(call);
    assert.equal(taken.text, "OneTwo\nThree");
    await call("saved", { session: "s1", revision: taken.revision, id: ID, hash: "with-id", text: frontmatter + taken.text });
    assert.equal(await run("undo"), true);
    assert.equal((await take(call)).text, frontmatter + before);
    assert.equal(await run("redo"), true);
    assert.equal((await take(call)).text, frontmatter + taken.text);
  },

  async "a conflict copy is adopted: the open text belongs to the copy and its undo is kept"({ call, page, settle }) {
    await open(call);
    await typeAtEnd({ page, settle }, "mine");
    await call("adopt", { session: "s1", id: OTHER, title: "Alpha (conflict 2026)", hash: "hc" });
    assert.equal(await page.inputValue("#title"), "Alpha (conflict 2026)");
    await page.focus(".cm-content");
    await page.keyboard.press("ControlOrMeta+z");
    await settle();
    assert.ok(!(await take(call)).text.endsWith("mine"), "undo still works after adopting");
  },

  async "a new id under the same name leaves a half typed title pending"({ call, page, settle }) {
    await open(call);
    await page.fill("#title", "Alp");
    await settle();
    assert.equal((await take(call)).title, "Alp");
    await call("adopt", { session: "s1", id: OTHER, title: "Alpha", hash: "h2" });
    assert.equal(await page.inputValue("#title"), "Alp");
    assert.equal((await take(call)).title, "Alp");
    // The same name under the same id is a rename that cleaned what was typed back to it: that replaces the field.
    await page.fill("#title", "Alpha/");
    await settle();
    await take(call);
    await call("adopt", { session: "s1", id: OTHER, title: "Alpha", hash: "h3" });
    assert.equal(await page.inputValue("#title"), "Alpha");
  },

  async "closing the note empties the editor and makes the session stale"({ call, page }) {
    await open(call);
    assert.equal(await call("close", { session: "s1" }), true);
    assert.equal(await take(call), null);
    assert.ok(await page.evaluate(() => document.documentElement.classList.contains("empty")));
  },

  async "looks: a section look, a picture width and a palette round-trip through the file text"({ call, page, settle, sent }) {
    const text = front(ID) + "# Plan\n\nIntro\n\n## Sea\n\nWaves\n\n## Land\n\nHills\n";
    await open(call, { text });
    await page.focus(".cm-content");
    // A look on the section the caret is in, and one for the whole note, and one for the whole app.
    await page.keyboard.press("ControlOrMeta+End");
    await call("style", { scope: "section", role: "body", property: "weight", value: "bold" });
    await call("style", { scope: "document", role: null, property: "treatment", value: "tinted" });
    await call("style", { scope: "application", role: null, property: "column", value: "wide" });
    assert.ok((await sent("looks")).length >= 3);
    const taken = await take(call);
    const file = JSON.parse(taken.looks);
    assert.equal(file.format, 1);
    assert.equal(file.app.application.column, "wide");
    assert.equal(file.notes[ID].document.treatment, "tinted");
    assert.equal(file.notes[ID].locals[0].kind, "section");
    assert.deepEqual(file.notes[ID].locals[0].heading, { level: 2, text: "Land" });
    // Nothing changed since: no looks to write.
    assert.equal((await take(call)).looks, null);
    // The same text and the file's looks again: exactly as they were.
    await call("open", { session: "s2", id: ID, title: "Alpha", text, hash: "h9", looks: taken.looks });
    const again = await take(call, "s2");
    assert.equal(JSON.parse(again.looks ?? taken.looks).notes[ID].locals[0].at, file.notes[ID].locals[0].at);
    assert.equal(again.looks, null, "opening and taking changes nothing");
  },

  async "looks: when the text changed elsewhere a section look follows its heading, anything else falls back to the note's look"({ call, page }) {
    const text = front(ID) + "# Plan\n\n## Sea\n\nWaves\n\n## Land\n\nHills\n\nA paragraph\n";
    await open(call, { text });
    await page.focus(".cm-content");
    await page.keyboard.press("ControlOrMeta+End");
    await call("style", { scope: "section", role: "body", property: "weight", value: "bold" });
    await call("style", { scope: "paragraph", role: "body", property: "weight", value: "semibold" });
    const { looks } = await take(call);
    // Outside the app a line was added above: the offsets no longer fit, the heading is still there once.
    const moved = front(ID) + "# Plan\n\nA new line above.\n\n## Sea\n\nWaves\n\n## Land\n\nHills\n\nA paragraph\n";
    await call("open", { session: "s2", id: ID, title: "Alpha", text: moved, hash: "h2", looks });
    const next = JSON.parse((await take(call, "s2")).looks);
    const locals = next.notes[ID].locals;
    assert.deepEqual(locals.map(entry => entry.kind), ["section"], "the paragraph look is dropped");
    assert.deepEqual(locals[0].heading, { level: 2, text: "Land" });
    // The heading was renamed: no look follows it.
    await call("open", { session: "s3", id: ID, title: "Alpha", text: moved.replace("## Land", "## Fields"), hash: "h3", looks });
    assert.deepEqual(JSON.parse((await take(call, "s3")).looks).notes[ID].locals, []);
    // Two headings with the same words: ambiguous, so none.
    await call("open", { session: "s4", id: ID, title: "Alpha", text: moved + "\n## Land\n\nMore\n", hash: "h4", looks });
    assert.deepEqual(JSON.parse((await take(call, "s4")).looks).notes[ID].locals, []);
  },

  async "looks: unknown keys are kept, a newer format is never written, an unreadable file is replaced by a fresh one"({ call, page, settle }) {
    const text = front(ID) + "Body\n";
    const known = JSON.stringify({ format: 1, future: { keep: "me" }, app: { extra: 1 }, notes: { [OTHER]: { document: { palette: "x" }, mystery: 5 } } });
    await open(call, { text, looks: known });
    await call("style", { scope: "document", role: null, property: "treatment", value: "tinted" });
    const file = JSON.parse((await take(call)).looks);
    assert.deepEqual(file.future, { keep: "me" });
    assert.equal(file.app.extra, 1);
    assert.deepEqual(file.notes[OTHER], { document: { palette: "x" }, mystery: 5 });
    // Newer: left as it is.
    await call("open", { session: "s2", id: ID, title: "Alpha", text, hash: "h2", looks: JSON.stringify({ format: 2, notes: {} }) });
    await call("style", { scope: "document", role: null, property: "treatment", value: "tinted" });
    assert.equal((await take(call, "s2")).looks, null);
    // Not a looks file: defaults are used, and the next write is a fresh file.
    for (const bad of ["{ not json", "[1,2]", "{\"format\":\"x\"}", "{\"format\":0}", "null"]) {
      await call("open", { session: "s3", id: ID, title: "Alpha", text, hash: "h3", looks: bad });
      await call("style", { scope: "document", role: null, property: "treatment", value: "tinted" });
      const fresh = JSON.parse((await take(call, "s3")).looks);
      assert.equal(fresh.format, 1, bad);
      assert.deepEqual(Object.keys(fresh.notes), [ID], bad);
      await call("style", { scope: "document", role: null, property: "treatment", value: null });
    }
  },

  async "looks: a failure to read them never stops the text: a note with garbage looks still opens and types"({ call, page, settle }) {
    await open(call, { looks: "\u0000\u0001 garbage" });
    await typeAtEnd({ page, settle }, "ok");
    assert.ok((await take(call)).text.endsWith("ok"));
  },

  async "picture widths are kept in the looks, not in the text"({ call, page, settle }) {
    const text = front(ID) + "![A chart](../attachments/chart.png)\n";
    await open(call, { text });
    await page.focus(".cm-content");
    await call("run", { id: "imageSize", args: { position: (front(ID)).length } });
    await call("imageWidth", { position: front(ID).length, width: 55 });
    const taken = await take(call);
    assert.equal(taken.text, text, "the text is untouched");
    assert.deepEqual(JSON.parse(taken.looks).notes[ID].widths, { "../attachments/chart.png": 55 });
    await call("open", { session: "s2", id: ID, title: "Alpha", text, hash: "h2", looks: taken.looks });
    assert.equal(await page.evaluate(() => document.querySelector(".picture")?.style.width), "55%");
  },

  async "take carries a typed title that the app has not been told of, and nothing else changes"({ call, page, settle }) {
    await open(call);
    assert.equal((await take(call)).title, null);
    await page.fill("#title", "New name");
    await settle();
    assert.equal((await take(call)).title, "New name");
    await call("adopt", { session: "s1", id: ID, title: "New name", hash: "h1" });
    assert.equal((await take(call)).title, null);
  },

  async "adopt leaves a title typed after the take alone, and replaces it only when the app really renamed the note"({ call, page, settle }) {
    await open(call);
    await page.fill("#title", "Shopping");
    await settle();
    assert.equal((await take(call)).title, "Shopping");
    await page.focus("#title");
    await page.keyboard.type(" list for the week");
    await call("adopt", { session: "s1", id: ID, title: "Shopping", hash: "h1" });
    const field = await page.evaluate(() => { const f = document.querySelector("#title"); return { value: f.value, caret: f.selectionStart }; });
    assert.deepEqual(field, { value: "Shopping list for the week", caret: 26 }, "nothing typed since the take is lost or moved");
    assert.equal((await take(call)).title, "Shopping list for the week", "and it is still pending");
    // Spacing alone: the person's spacing stays.
    await call("adopt", { session: "s1", id: ID, title: "Shopping list for the week", hash: "h1" });
    await page.fill("#title", "Tea  time");
    await settle();
    await take(call);
    await call("adopt", { session: "s1", id: ID, title: "Tea time", hash: "h1" });
    assert.equal(await page.inputValue("#title"), "Tea  time");
    // The app changed the name itself: the field follows it.
    await page.fill("#title", "Menu");
    await settle();
    await take(call);
    await call("adopt", { session: "s1", id: ID, title: "Menu (conflict)", hash: "h1" });
    assert.equal(await page.inputValue("#title"), "Menu (conflict)");
  },

  async "leaving: a switch or close is refused with behind when the note holds anything newer, and changes nothing"({ call, page, settle }) {
    await open(call);
    const safe = { session: "s1", revision: 0, title: "Alpha" };
    const next = { session: "s2", id: OTHER, title: "Beta", text: front(OTHER) + "B\n", hash: "hb", looks: null };
    await typeAtEnd({ page, settle }, "newer");
    assert.deepEqual(await call("open", { ...next, leaving: safe }), { behind: true });
    assert.deepEqual(await call("close", { session: "s1", leaving: safe }), { behind: true });
    assert.ok((await take(call)).text.endsWith("newer"), "still the same note, with the typing");
    const { revision } = await take(call);
    assert.deepEqual(await call("open", { ...next, leaving: { session: "s1", revision, title: "Alpha" } }), { session: "s2", revision: 0 });
  },

  async "leaving: a title typed after the last save is behind too"({ call, page, settle }) {
    await open(call);
    await page.fill("#title", "Typed title");
    await settle();
    const leaving = { session: "s1", revision: 0, title: "Alpha" };
    assert.deepEqual(await call("close", { session: "s1", leaving }), { behind: true });
    assert.equal(await call("close", { session: "s1", leaving: { ...leaving, title: "Typed title" } }), true);
  },

  async "a file is kept through the app and the link is written only after it answers; an error writes nothing"({ call, page, settle, sent }) {
    await open(call, { text: front(ID) });
    await page.focus(".cm-content");
    const pending = page.evaluate(() => window.commonplace.call("attach", { name: "My Photo.png", type: "image/png", data: btoa("x") }));
    await page.waitForFunction(() => window.sent.some(message => message.type === "attach"));
    const [request] = await sent("attach");
    assert.equal(request.session, "s1");
    assert.equal(request.name, "My Photo.png");
    assert.equal((await take(call)).text, front(ID), "nothing is inserted before the app answers");
    await call("attached", { request: request.request, link: "attachments/My%20Photo.png" });
    await pending;
    await settle();
    assert.ok((await take(call)).text.includes("![My Photo](attachments/My%20Photo.png)"));
    // An error: the app says why; no link.
    const again = page.evaluate(() => window.commonplace.call("attach", { name: "Other.png", type: "image/png", data: btoa("y") }));
    await page.waitForFunction(() => window.sent.filter(message => message.type === "attach").length === 2);
    const second = (await sent("attach"))[1];
    await call("attached", { request: second.request, message: "Not kept" });
    await again;
    assert.ok(!(await take(call)).text.includes("Other"));
    assert.equal((await sent("notice")).at(-1).text, "Not kept");
  },

  async "pictures in the library are read through the attachment address and only that folder's"({ call, page }) {
    await open(call, { text: front(ID) + "![A](../attachments/a%20b.png)\n\n![E](https://example.com/x.png)\n\n![T](../../etc/passwd.png)\n" });
    const sources = await page.evaluate(() => [...document.querySelectorAll(".picture img")].map(image => image.getAttribute("src")));
    assert.deepEqual(sources, ["commonplace-attachment://library/attachments/a%20b.png"]);
  },

  async "A right-click reports the clicked line's Tasks command and runs only what it said"(context) {
    const { text, start, step, rightClick } = tasked(context), { run, key, type, caret } = context;
    // M1: every right-click reports the line clicked, and runs only what it said.
    await start("- [ ] aaaa\n- [ ] bbbb #task");
    assert.equal((await rightClick("bbbb")).tagged, true);
    await caret("aaaa", 4); await key("Enter"); await type("cccc");
    let found = await rightClick("cccc");
    assert.equal(found.tagged, false);
    await step(() => run("tasksTag", { position: found.task }), "- [ ] aaaa\n- [ ] cccc #task\n- [ ] bbbb #task");
    found = await rightClick("cccc");
    assert.equal(found.tagged, true);
    await run("tasksTag", { position: found.task });
    found = await rightClick("cccc");
    assert.equal(found.tagged, false, "offered again after Remove");
    await run("tasksTag", { position: found.task });
    await start("- [ ] aaaa\n- [ ] cccc\n- [ ] bbbb #task");
    assert.equal((await rightClick("cccc")).tagged, false, "another note");
    found = await rightClick("aaaa");
    await caret("aaaa"); await run("tasksTag");
    assert.equal(await run("tasksTag", { position: found.task }), false, "the line no longer matches the label");
    assert.equal(await text(), "- [ ] aaaa #task\n- [ ] cccc\n- [ ] bbbb #task");
  },

  async "Typing in an empty Task goes before its tag, also after a forward Delete"(context) {
    const { text, start, step } = tasked(context), { run, key, type } = context;
    // M2: typing around an empty Task.
    await start("- [ ] ");
    await run("tasksTag"); await type("milk");
    assert.equal(await text(), "- [ ] milk #task");
    await run("undo"); await run("undo"); assert.equal(await text(), "- [ ] ");
    await run("redo"); await run("redo"); assert.equal(await text(), "- [ ] milk #task");
    await start("");
    await run("newTask");
    await step(() => key("Delete"), "- [ ]  #task");
    await type("milk");
    assert.equal(await text(), "- [ ] milk #task");
  },

  async "Backspace on an empty Task takes its tag with the box"(context) {
    const { text, start, step } = tasked(context), { key } = context;
    await start("- [ ] ab #task");
    await key("Enter"); assert.equal(await text(), "- [ ] ab #task\n- [ ]  #task");
    await step(() => key("Backspace"), "- [ ] ab #task\n\n");
  },

  async "Return in a numbered Task starts another with a checkbox"(context) {
    const { text, start } = tasked(context), { run, key, type } = context;
    await start("1. [ ] ab #task");
    await key("Enter"); await type("c");
    assert.equal(await text(), "1. [ ] ab #task\n2. [ ] c #task");
    await run("undo"); await run("undo"); assert.equal(await text(), "1. [ ] ab #task");
    await run("redo"); await run("redo"); assert.equal(await text(), "1. [ ] ab #task\n2. [ ] c #task");
  },

  async "Lines pasted into an empty Task leave its tag on the checkbox line"(context) {
    const { start, step } = tasked(context), { run, page, settle } = context;
    await start("");
    await run("newTask");
    await step(async () => {
      await page.evaluate(() => {
        const data = new DataTransfer();
        data.setData("text/plain", "a\nb");
        document.querySelector(".cm-content").dispatchEvent(new ClipboardEvent("paste", { clipboardData: data, bubbles: true, cancelable: true }));
      });
      await settle();
    }, "- [ ] a #task\nb");
  },

  async "Return after a title ending in bold, code or a link starts the next Task"(context) {
    const { start, step } = tasked(context), { key, caret } = context;
    for (const [title, last] of [["see **bold**", "bold"], ["see `code`", "code"], ["see [link](https://example.com)", "link"]]) {
      await start(`- [ ] ${title} #task`);
      // The end of the words as they are seen, inside the closing marks.
      await caret(last, last.length);
      await step(() => key("Enter"), `- [ ] ${title} #task\n- [ ]  #task`);
    }
  },

  async "Task over several lines skips one with a block id"(context) {
    const { start, step } = tasked(context), { run, page } = context;
    // L3: a block id stays last and as written.
    await start("text ^id\nmore");
    await page.keyboard.press("ControlOrMeta+a");
    await step(() => run("newTask"), "text ^id\n- [ ] more #task");
  },

  async "A Task with a block id can be taken off Tasks"(context) {
    const { start, step } = tasked(context), { run } = context;
    for (const [before, after] of [["- [ ] #task ^id", "- [ ]  ^id"], ["- [ ] a #task ^id", "- [ ] a ^id"]]) {
      await start(before);
      await step(() => run("tasksTag"), after);
      assert.equal(await run("tasksTag"), false, "nothing is added before a block id");
    }
  },

  async "Task and Add to Tasks write only the tag, one Undo step each, in an app that has Tasks"({ call, run, page, key, type, settle, caret, message }) {
    const body = async () => (await take(call)).text.slice(front(ID).length);
    const start = async text => { await open(call, { id: ID, text: front(ID) + text, hash: "t" + text, session: "t" + text, tasks: true }); await page.focus(".cm-content"); await page.keyboard.press("ControlOrMeta+End"); await settle(); };
    const text = async session => (await call("take", { session: "t" + session })).text.slice(front(ID).length);

    await start("");
    await run("newTask"); await type("milk");
    assert.equal(await text(""), "- [ ] milk #task");
    await key("Enter"); await type("eggs");
    assert.equal(await text(""), "- [ ] milk #task\n- [ ] eggs #task");
    await key("Enter"); await key("Enter");
    assert.equal(await text(""), "- [ ] milk #task\n- [ ] eggs #task\n\n");

    await start("\n");
    await type("/task"); await key("Enter");
    assert.equal(await text("\n"), "\n- [ ]  #task");
    await run("undo");
    assert.equal(await text("\n"), "\n/task", "one step");
    await run("redo");
    assert.equal(await text("\n"), "\n- [ ]  #task");

    const lines = "Top\r\n\r\n> - [ ]  quoted  \r\n\r\n- [x] done ✅ 2026-12-01\r\n- [ ] dated 📅 2026-12-25";
    await start(lines);
    await caret("quoted");
    assert.equal(await page.locator(".task-symbol").count(), 0);
    await run("tasksTag");
    assert.equal(await text(lines), lines.replace("quoted", "quoted #task"));
    await run("undo");
    assert.equal(await text(lines), lines);
    await run("redo");
    await caret("Top");
    assert.equal(await page.locator(".task-symbol").count(), 1);
    assert.equal(await page.locator(".task-symbol").getAttribute("aria-label"), "Shows in Tasks");
    await caret("quoted");
    await run("tasksTag");
    assert.equal(await text(lines), lines);
    await caret("done");
    await run("tasksTag");
    assert.equal(await text(lines), lines.replace("done", "done #task"));
    await caret("dated");
    assert.equal(await run("tasksTag"), false);
    assert.equal(await run("newTask"), false);
    assert.equal(await text(lines), lines.replace("done", "done #task"));

    // Text and a plain checklist line become Tasks; an empty Task leaves its level of the list, or its quote.
    for (const [before, after] of [["plain", "- [ ] plain #task"], ["- [ ] box", "- [ ] box #task"], ["one\n\ntwo", "one\n\n- [ ] two #task"]]) {
      await start(before);
      await run("newTask");
      assert.equal(await text(before), after);
    }
    const nested = "- [ ] a #task\n  - [ ] b #task";
    await start(nested);
    await key("Enter"); await key("Enter"); await type("x");
    assert.equal(await text(nested), "- [ ] a #task\n  - [ ] b #task\n- [ ] x");
    await start("> - [ ] q #task");
    await key("Enter"); await type("r");
    assert.equal(await text("> - [ ] q #task"), "> - [ ] q #task\n> - [ ] r #task");
    // Text being composed is not written over.
    await start("- [ ] ime");
    const cdp = await page.context().newCDPSession(page);
    await cdp.send("Input.imeSetComposition", { text: "に", selectionStart: 1, selectionEnd: 1 });
    assert.equal(await run("tasksTag"), false);
    assert.equal(await run("newTask"), false);
    await cdp.send("Input.insertText", { text: "日" });
    await settle();
    assert.equal(await text("- [ ] ime"), "- [ ] ime日");
    // The right-click report names the clicked line's command, and the command runs on that line.
    await start("- [ ] first\n- [ ] second");
    await page.locator(".cm-line", { hasText: "first" }).click({ button: "right", position: { x: 40, y: 5 } });
    await settle();
    const context = await message("context");
    assert.equal(context.tagged, false);
    await run("tasksTag", { position: context.task });
    assert.equal(await text("- [ ] first\n- [ ] second"), "- [ ] first #task\n- [ ] second");

    // A host with no Tasks view shows nothing new.
    await open(call, { text: front(ID) + "- [ ] a #task\n", hash: "none", session: "none" });
    assert.equal(await page.locator(".task-symbol").count(), 0);
    assert.equal(await run("newTask"), false);
    assert.equal(await run("tasksTag"), false);
  },
  async "Typing after Redo of a Task goes in its title, not its tag"({ call, run, page, key, type, clipboard, settle, message }) {
    const { text, start } = tasked({ call, run, page, settle, message });
    const redone = async (action, after) => {
      await action(); await run("undo"); await run("redo"); await type("m");
      assert.equal(await text(), after);
    };
    for (const id of ["newTask", "tasksTag"]) { await start("- [ ] "); await redone(() => run(id), "- [ ] m #task"); }
    await start("x\n\n");
    await type("/task");
    await redone(() => key("Enter"), "x\n\n- [ ] m #task");
    await start("- [ ] ab #task");
    await redone(() => key("Enter"), "- [ ] ab #task\n- [ ] m #task");
  },
  async "Return twice leaves a nested Task list, numbered too"({ call, run, page, key, settle, message }) {
    const { text, start, step } = tasked({ call, run, page, settle, message });
    for (const [body, after] of [["- [ ] a #task\n  - [ ] b #task", "- [ ] a #task\n  - [ ] b #task\n- [ ] "],
      ["1. [ ] a #task\n   1. [ ] b #task", "1. [ ] a #task\n   1. [ ] b #task\n2. [ ] "],
      ["> 1. [ ] a #task\n>    1. [ ] b #task", "> 1. [ ] a #task\n>    1. [ ] b #task\n> 2. [ ] "]]) {
      await start(body);
      await key("Enter");
      await step(() => key("Enter"), after);
      assert.equal(await text(), after);
    }
  },
  async "Lines pasted into a dated Task leave its tag and date on it"({ call, run, page, key, clipboard, settle, message }) {
    const { text, start, step } = tasked({ call, run, page, settle, message });
    for (const tail of [" #task 📅 2026-01-01", " 📅 2026-01-01"]) {
      await start("- [ ] ab" + tail);
      await page.keyboard.press("Home");
      for (let i = 0; i < 2; i++) await key("ArrowRight");
      await step(async () => { await clipboard("paste", "X\nY"); await settle(); }, "- [ ] abX" + tail + "\nY");
    }
  },
  async "Deleting a whole empty Task line above another Task removes it"({ call, run, page, key, settle, message }) {
    const { start, step } = tasked({ call, run, page, settle, message });
    await start("- [ ]  #task\n- [ ] #task");
    await page.keyboard.press("ControlOrMeta+Home");
    await key("Shift+ArrowDown");
    await step(() => key("Backspace"), "- [ ] #task");
  },

  async "A task's dates stay in words while the caret is in its title, however it gets there"({ call, run, page, key, type, settle, message }) {
    const { text, start } = tasked({ call, run, page, settle, message });
    const words = () => page.locator(".cm-content span.task-dates[contenteditable=false]").count();
    const end = process.platform === "darwin" ? "Meta+ArrowRight" : "End";
    const title = "- [ ] ab", dates = " ⏰ 2027-01-04 17:00 📅 2027-01-05", below = "\na longer line below the task";
    const height = () => page.locator(".cm-line").first().evaluate(line => line.getBoundingClientRect().height);
    await start(title + dates + below);
    const tall = await height();
    await page.keyboard.press("ControlOrMeta+Home"); await settle();
    for (const way of [end, "ArrowDown", "ArrowUp"]) { await key(way); assert.equal(await words(), 1, way); }
    await key(end); assert.equal(await height(), tall);
    await type("c d"); assert.equal(await text(), title + "c d" + dates + below); assert.equal(await words(), 1);
    const box = await page.locator(".cm-line").first().boundingBox();
    await page.mouse.click(box.x + box.width - 5, box.y + 8); await settle(); await type("e");
    assert.equal(await text(), title + "c de" + dates + below);
    await key("Enter");
    assert.equal(await text(), title + "c de" + dates + "\n- [ ] " + below, "Return leaves the dates where they are");
  },

  async "A task's dates are chips that stay, passed in one press and selected before they are removed"({ call, run, page, key, type, settle, message, clipboard }) {
    const { text, start } = tasked({ call, run, page, settle, message });
    const chips = () => page.locator(".cm-content span.task-chips[contenteditable=false]").count();
    const selected = () => page.locator(".cm-content span.task-chips[data-selected]").count();
    const dates = " ⏰ 2027-01-04 17:00 📅 2027-01-05 🔁 every week", body = "- [ ] ab" + dates + "\ncd";
    await start(body);
    await page.keyboard.press("ControlOrMeta+Home"); await settle();
    const end = process.platform === "darwin" ? "Meta+ArrowRight" : "End";
    await key(end);
    assert.match(await page.locator(".task-chips").getAttribute("aria-label"), /^Due .*, Reminds .*, Repeats weekly$/);
    // One press passes them both ways, and typing lands in the title.
    await key("ArrowRight"); await type("x"); assert.equal(await text(), "- [ ] ab" + dates + "\nxcd"); assert.equal(await chips(), 1);
    await run("undo");
    await key("ArrowLeft"); await type("y"); assert.equal(await text(), "- [ ] aby" + dates + "\ncd"); assert.equal(await chips(), 1);
    await run("undo");
    // A first Delete selects the chips and changes nothing; copying gives the Markdown.
    await key("ControlOrMeta+Home"); await key(end); await key("Delete");
    assert.equal(await chips(), 1); assert.equal(await selected(), 1); assert.equal(await text(), body);
    assert.equal(await clipboard("copy"), dates);
    for (const [at, press] of [[end, "Delete"], ["ArrowDown", "Backspace"]]) {
      await start(body);
      await page.keyboard.press("ControlOrMeta+Home"); await settle();
      await key(at); if (press === "Backspace") await key("Home");
      await key(press);
      assert.equal(await text(), body, press); assert.equal(await selected(), 1, press);
      await key(press);
      assert.equal(await text(), "- [ ] ab\ncd", press);
      await run("undo"); assert.equal(await text(), body); assert.equal(await chips(), 1);
    }
    // All of it, copied, is the Markdown.
    await start("- [ ] ab" + dates);
    await page.keyboard.press("ControlOrMeta+a"); await settle();
    assert.equal(await clipboard("copy"), "ab" + dates);
    // What cannot be read stays as written.
    await start("- [ ] ab 📅 2027-02-30");
    assert.equal(await chips(), 0);
    assert.match(await page.locator(".cm-line").first().textContent(), /📅 2027-02-30/);
  },

  async "A chip asks the app for its own choices, by click, Return or Space; only Completed is selected by a click"({ call, run, page, key, settle, message, sent }) {
    const { text, start } = tasked({ call, run, page, settle, message });
    const selected = () => page.locator(".cm-content span.task-chips[data-selected]").count();
    const dates = " ⏰ 2027-01-04 17:00 📅 2027-01-05 🔁 every month on the 31st until 2027-03-01, moved from 2027-01-15";
    const body = "- [ ] ab" + dates + "\n- [x] cd 📅 2027-01-05 ✅ 2027-01-05\ncd";
    await start(body);
    // The stored rule is never shown.
    const repeat = page.locator('.task-chip[data-field="repeats"]');
    assert.equal(await repeat.textContent(), "Monthly");
    assert.match(await repeat.getAttribute("aria-label"), /^Repeats monthly, until .*1/);
    for (const field of ["due", "reminder", "repeats"]) {
      const before = (await sent("chip")).length;
      await page.locator(".cm-line").first().locator(`.task-chip[data-field="${field}"]`).click(); await settle();
      const asked = await sent("chip");
      assert.equal(asked.length, before + 1, field);
      const { line, text: written, field: named, rect, session, revision } = asked.at(-1);
      assert.deepEqual([line, written, named], [front(ID).split("\n").length - 1, "- [ ] ab" + dates, field]);
      assert.ok(session && Number.isInteger(revision) && rect.right > rect.left && rect.bottom > rect.top);
      assert.equal(await selected(), 0, field);
    }
    // Return and Space on selected chips open the first one's choices without typing over them.
    await key(process.platform === "darwin" ? "Meta+ArrowRight" : "End"); await key("Delete");
    assert.equal(await selected(), 1);
    for (const press of ["Enter", "Space"]) {
      const before = (await sent("chip")).length;
      await key(press);
      assert.equal((await sent("chip")).length, before + 1, press);
      assert.equal((await sent("chip")).at(-1).field, "due");
      assert.equal(await text(), body, press);
    }
    const before = (await sent("chip")).length;
    await page.locator(".cm-line").nth(1).locator(".task-chip", { hasText: /Jan|January/ }).last().click(); await settle();
    assert.equal((await sent("chip")).length, before, "completed");
    // The clicked line's chips take the selection over from the first line's.
    assert.equal(await selected(), 1);
    assert.equal(await page.locator(".cm-line").nth(1).locator(".task-chips[data-selected]").count(), 1);
    assert.equal(await text(), body);
  },

  async "Typing after a chip is clicked goes into the title and never replaces its date"({ call, run, page, key, type, settle, message, sent }) {
    const { text, start } = tasked({ call, run, page, settle, message });
    const body = "- [ ] ab ⏰ 2027-01-04 17:00 📅 2027-01-05 🔁 every week\ncd";
    const typed = body.replace("ab", "abx");
    const chips = page.locator(".task-chips");
    // The space between the first two chips belongs to neither.
    const gap = async () => {
      const [first, second] = await page.locator(".task-chip").evaluateAll(all => all.map(chip => chip.getBoundingClientRect().toJSON()));
      assert.ok(second.x > first.right, "a gap between chips");
      await page.mouse.click((first.right + second.x) / 2, first.y + first.height / 2); await settle();
    };
    // A tagged Task keeps its tag whole, with a title or without one.
    for (const [doc, after, back] of [["- [ ] ab #task 📅 2027-01-05", "- [ ] abx #task 📅 2027-01-05", "- [ ] a #task 📅 2027-01-05"],
      ["- [ ]  #task 📅 2027-01-05", "- [ ] x #task 📅 2027-01-05", null]]) {
      await start(doc);
      await page.locator(".task-chip").click(); await settle();
      await type("x"); assert.equal(await text(), after);
      if (!back) continue;
      await start(doc);
      await page.locator(".task-chip").click(); await settle();
      await key("Backspace"); assert.equal(await text(), back);
      // Left past the chips lands at the end of the title too.
      await start(doc + "\ncd");
      await key("ControlOrMeta+Home"); await key("ArrowDown"); await key("Home"); await key("ArrowLeft");
      await type("x"); assert.equal(await text(), after + "\ncd");
    }
    // Between the chips: the same, with no choices opened.
    await start(body);
    const asked = (await sent("chip")).length;
    await gap();
    assert.equal(await page.locator(".task-chips[data-selected]").count(), 0);
    assert.equal((await sent("chip")).length, asked);
    await type("x"); assert.equal(await text(), typed);
    // Dragging chips that were selected by the keyboard moves no text, from a chip or from between two.
    for (const from of ["chip", "gap"]) {
      await start(body);
      await key("ControlOrMeta+Home"); await key(process.platform === "darwin" ? "Meta+ArrowRight" : "End"); await key("Delete");
      assert.equal(await page.locator(".task-chips[data-selected]").count(), 1);
      const [first, second] = await page.locator(".task-chip").evaluateAll(all => all.map(chip => chip.getBoundingClientRect().toJSON()));
      const to = await page.locator(".cm-line", { hasText: "cd" }).boundingBox();
      await page.mouse.move(from === "chip" ? first.x + 5 : (first.right + second.x) / 2, first.y + first.height / 2); await page.mouse.down();
      await page.mouse.move(to.x + to.width / 2, to.y + to.height / 2, { steps: 10 }); await page.mouse.up(); await settle();
      assert.equal(await text(), body, from);
      assert.equal(await chips.count(), 1);
    }
    const chip = field => page.locator(`.task-chip[data-field="${field}"]`);
    for (const field of ["due", "reminder", "repeats"]) {
      for (const after of [[], ["Escape"]]) {
        await start(body);
        await chip(field).click(); await settle();
        for (const press of after) await key(press);
        await type("x");
        assert.equal(await text(), typed, [field, ...after].join(" "));
        await run("undo"); assert.equal(await text(), body);
      }
    }
    // Return after a click starts the next task and leaves the dates with their own.
    await start(body);
    await chip("due").click(); await settle();
    await key("Enter"); await type("y");
    assert.equal(await text(), body.replace("\ncd", "\n- [ ] y\ncd"));
    // A date chosen from the chip's own choices, then typing; Undo takes back each in turn.
    await start(body);
    await chip("due").click(); await settle();
    const { session, revision, line, text: written } = (await sent("chip")).at(-1);
    const replacement = written.replace("2027-01-05", "2027-01-09");
    assert.ok((await call("setTaskLine", { session, revision, line, text: written, replacement })).revision);
    await type("x");
    assert.equal(await text(), typed.replace("2027-01-05", "2027-01-09"));
    await run("undo"); assert.equal(await text(), body.replace("2027-01-05", "2027-01-09"));
    await run("undo"); assert.equal(await text(), body);
  },

  async "A repeat the app cannot follow stays as written, with no chips"({ call, run, page, settle, message }) {
    const { text, start } = tasked({ call, run, page, settle, message });
    for (const rule of ["every 2 weeks", "every February on the 30th", "every week until 2027-02-30"]) {
      const body = "- [ ] ab 📅 2027-01-05 🔁 " + rule + "\ncd";
      await start(body);
      assert.equal(await page.locator(".cm-content span.task-chips").count(), 0, rule);
      assert.ok((await page.locator(".cm-line").first().textContent()).includes("🔁 " + rule), rule);
      assert.equal(await text(), body);
    }
  },

  async "Two lines that read alike open nothing, and an answer for a changed line writes nothing"({ call, run, page, key, type, settle, message, sent }) {
    const { text, start } = tasked({ call, run, page, settle, message });
    const twin = "- [ ] ab 📅 2027-01-05";
    await start(twin + "\n" + twin);
    await page.locator(".task-chip").first().click(); await settle();
    assert.equal((await sent("chip")).length, 0);
    assert.match((await sent("notice")).at(-1).text, /reads the same/);
    await start(twin);
    await page.locator(".task-chip").click(); await settle();
    const asked = (await sent("chip")).at(-1);
    await page.keyboard.press("ControlOrMeta+Home"); await type("z");
    await page.keyboard.press("ControlOrMeta+End"); await settle();
    await page.locator(".cm-line").first().click({ position: { x: 2, y: 5 } }); await settle();
    const changed = await text();
    const { session, revision, line, text: written } = asked;
    assert.equal(await call("setTaskLine", { session, revision, line, text: written + " x", replacement: "- [ ] ab 📅 2027-01-09" }), "changed");
    assert.equal(await text(), changed);
  },

  async "Right-click sends the clicked task's own line, tagged or not, and nothing where its dates cannot be chosen"({ call, run, page, key, type, settle, message }) {
    const { text, start, rightClick } = tasked({ call, run, page, settle, message });
    const first = front(ID).split("\n").length - 1;
    const own = ({ session, revision, line, text: written }) => [!!session, Number.isInteger(revision), line, written];
    const none = m => ["session", "revision", "line", "text"].filter(name => name in m);
    const dated = "- [ ] dated 📅 2027-01-05", other = "- [ ] other #task 📅 2027-02-06";
    await start(dated + "\n" + other + "\nplain words");
    // A selection that ends on another task's line: the clicked line is still the one sent.
    await page.keyboard.press("ControlOrMeta+Home"); await page.keyboard.press("Shift+ArrowDown"); await settle();
    let sentMenu = await rightClick("dated");
    assert.deepEqual(own(sentMenu), [true, true, first, dated]);
    assert.deepEqual(own(await rightClick("other")), [true, true, first + 1, other]);
    assert.deepEqual(none(await rightClick("plain words")), []);
    // The line changed after the menu opened: the choice is refused and writes nothing.
    sentMenu = await rightClick("dated");
    await page.keyboard.press("ControlOrMeta+Home"); await key(process.platform === "darwin" ? "Meta+ArrowRight" : "End"); await type("z");
    const changed = await text(), { session, revision, line, text: written } = sentMenu;
    assert.equal(await call("setTaskLine", { session, revision, line, text: written, replacement: "- [ ] dated 📅 2027-01-09" }), "changed");
    assert.equal(await text(), changed);
    // Two lines that read alike offer no dates.
    await start(dated + "\n" + dated);
    assert.deepEqual(none(await rightClick("dated")), []);
    // A host without Tasks is told nothing about the line.
    await open(call, { id: ID, text: front(ID) + dated, hash: "plain", session: "plain" });
    await settle();
    assert.deepEqual(none(await rightClick("dated")), []);
  },

  async "Find shows the written text where a match is hidden under a task's chips"({ call, run, page, settle, message }) {
    const { text, start } = tasked({ call, run, page, settle, message });
    const chips = () => page.locator(".cm-content span.task-chips").count();
    const body = "- [ ] ab 📅 2027-01-05 🔁 every month on the 31st, moved from 2027-01-15\ncd";
    await start(body);
    await call("search", { text: "ab" });
    assert.equal(await chips(), 1, "a match in the title leaves the chips");
    for (const hidden of ["31st", "15"]) {
      await call("search", { text: hidden });
      assert.equal(await chips(), 0, hidden);
      assert.equal(await page.locator(".cm-content .hit").first().textContent(), hidden);
    }
    await call("endSearch");
    assert.equal(await chips(), 1);
    assert.equal(await text(), body);
  },

  async "Typing after Find closes leaves a match hidden under a chip alone"({ call, run, page, type, settle, message }) {
    const { text, start } = tasked({ call, run, page, settle, message });
    const body = "- [ ] ab 📅 2027-01-05 🔁 every month on the 31st\ncd";
    // The caret goes to the end of the title; a match in the title stays selected.
    for (const [hidden, typed] of [["31st", "abx"], ["2027", "abx"], ["ab", "x"]]) {
      await start(body);
      await call("search", { text: hidden });
      await call("hit", { index: 0 });
      await call("endSearch");
      await type("x");
      assert.equal(await text(), body.replace("ab", typed), hidden);
    }
    // A tagged Task keeps its tag whole.
    await start("- [ ] ab #task 📅 2027-01-05");
    await call("search", { text: "2027" });
    await call("hit", { index: 0 });
    await call("endSearch");
    await type("x");
    assert.equal(await text(), "- [ ] abx #task 📅 2027-01-05");
  },

  async "Cut, paste, replace, drag and composed typing keep a chipped task's text"({ call, run, page, key, type, settle, message, clipboard }) {
    const { text, start } = tasked({ call, run, page, settle, message });
    const chips = () => page.locator(".cm-content span.task-chips").count();
    const dates = " 📅 2027-01-05 🔁 every week", body = "- [ ] ab" + dates + "\ncd";
    const home = async () => { await page.keyboard.press("ControlOrMeta+Home"); await settle(); };
    // Cut takes exactly what the chips stand for, and pasting it back gives the line as it was.
    await start(body);
    await home(); await key(process.platform === "darwin" ? "Meta+ArrowRight" : "End"); await key("Delete");
    const cut = await clipboard("cut"); await settle();
    assert.equal(cut, dates); assert.equal(await text(), "- [ ] ab\ncd");
    await clipboard("paste", cut); await settle();
    assert.equal(await text(), body); assert.equal(await chips(), 1);
    // Find and replace changes only what it matched.
    await call("search", { text: "ab" });
    assert.equal(await call("replace", { text: "xy" }), 1); await settle();
    await call("endSearch");
    assert.equal(await text(), "- [ ] xy" + dates + "\ncd");
    await start(body);
    await call("search", { text: "2027-01-05" });
    await call("replace", { text: "2027-02-06" }); await settle();
    await call("endSearch");
    assert.equal(await text(), body.replace("2027-01-05", "2027-02-06")); assert.equal(await chips(), 1);
    // Text composed right before the chips joins the title, not the dates.
    await start(body);
    await home(); await key(process.platform === "darwin" ? "Meta+ArrowRight" : "End");
    const cdp = await page.context().newCDPSession(page);
    await cdp.send("Input.imeSetComposition", { text: "に", selectionStart: 1, selectionEnd: 1 });
    await cdp.send("Input.insertText", { text: "日" }); await settle();
    assert.equal(await text(), "- [ ] ab日" + dates + "\ncd"); assert.equal(await chips(), 1);
    // Dragging from the chips moves no text.
    await start(body);
    await home(); await key(process.platform === "darwin" ? "Meta+ArrowRight" : "End"); await key("Delete");
    const from = await page.locator(".task-chips").boundingBox(), to = await page.locator(".cm-line", { hasText: "cd" }).boundingBox();
    await page.mouse.move(from.x + 5, from.y + from.height / 2); await page.mouse.down();
    await page.mouse.move(to.x + to.width / 2, to.y + to.height / 2, { steps: 10 }); await page.mouse.up(); await settle();
    assert.equal(await text(), body);
  },

  async "A deletion never takes part of what a chip or symbol stands for"({ call, run, page, key, settle, message }) {
    const { text, start } = tasked({ call, run, page, settle, message });
    const symbol = () => page.locator(".cm-content .task-symbol").count();
    const word = process.platform === "darwin" ? "Alt+Delete" : "Control+Delete";
    for (const press of ["Delete", word]) {
      await start("- [ ] ab 📅 2027-01-05");
      await key(press);
      assert.equal(await text(), "- [ ] ab 📅 2027-01-05", press);
      assert.equal(await page.locator(".task-chips[data-selected]").count(), 1, press);
    }
    await start("- [ ] ab #task"); assert.equal(await symbol(), 1);
    await key("Delete");
    assert.equal(await text(), "- [ ] ab #task"); assert.equal(await symbol(), 0, "shown first");
    // A selection over all of them deletes them whole.
    await start("- [ ] ab 📅 2027-01-05");
    await key("Home"); await key("Shift+End"); await key("Backspace");
    assert.equal(await text(), "- [ ] ");
    await run("undo"); assert.equal(await text(), "- [ ] ab 📅 2027-01-05");
  },

  async "Return in a numbered dated title leaves the date on a line with a box"({ call, run, page, key, settle, message }) {
    const { start, step } = tasked({ call, run, page, settle, message });
    for (const tail of [" 📅 2027-01-05", " #task"]) {
      await start("1. [ ] abcd" + tail);
      await key("ArrowLeft"); await key("ArrowLeft");
      await step(() => key("Enter"), "1. [ ] ab\n2. [ ] cd" + tail);
    }
  },

  async "Return near the end of a dated title splits inside it and leaves the dates after closing marks"({ call, run, page, key, type, settle, message }) {
    const { text, start } = tasked({ call, run, page, settle, message });
    const dates = " 📅 2027-01-05", end = process.platform === "darwin" ? "Meta+ArrowRight" : "End";
    await start("- [ ] abc" + dates); await key(end); await key("ArrowLeft"); await key("Enter");
    assert.equal(await text(), "- [ ] ab\n- [ ] c" + dates);
    for (const [title, lefts] of [["a **bc**", 0], ["a [bc](u)", 0], ["a **bc** #task", 0]]) {
      await start("- [ ] " + title + dates); await key(end);
      for (let i = 0; i < lefts; i++) await key("ArrowLeft");
      await key("Enter"); await type("n");
      assert.equal(await text(), "- [ ] " + title + dates + "\n- [ ] n", title);
    }
  },

  async "Keys that delete or swap near the words remove nothing hidden"({ call, run, page, key, type, settle, message }) {
    const { text, start } = tasked({ call, run, page, settle, message });
    const end = process.platform === "darwin" ? "Meta+ArrowRight" : "End", dates = " #task 📅 2027-01-05";
    await start("- [ ] abc def" + dates); await key(end);
    for (let i = 0; i < 3; i++) await key("ArrowLeft");
    if (process.platform === "darwin") {
      await key("Control+k"); await type("x");
      assert.equal(await text(), "- [ ] abc x" + dates);
      await key("Control+t");
      assert.equal(await text(), "- [ ] abc x" + dates);
    }
    await start("- [ ]  #task 📅 2027-01-05"); await key(end); await key("Delete"); await type("m");
    assert.equal(await text(), "- [ ] m #task 📅 2027-01-05");
    await start("- [ ]  📅 2027-01-05"); await key(end); await key("Delete"); await type("m");
    assert.equal(await text(), "- [ ] m 📅 2027-01-05");
    await start("- [ ] ab 📅 2027-01-05"); await key(end);
    await page.evaluate(() => document.execCommand("forwardDelete")); await settle();
    assert.equal(await text(), "- [ ] ab 📅 2027-01-05");
  },

  async "Several lines dropped or dragged into a task go after it and its subtasks, with one line break"({ call, run, page, key, type, settle, message }) {
    const { text, start } = tasked({ call, run, page, settle, message });
    const [edge, top, bottom] = ["ArrowLeft", "ArrowUp", "ArrowDown"].map(arrow => "Meta+" + arrow);
    if (process.platform !== "darwin") return;
    // Each source: the note around the task line, the keys that select what is dragged, and the note expected.
    const sources = {
      outside: { doc: line => line, moved: "Z\nY", want: (line, rest) => line + "\n" + rest },
      above: { doc: line => "qq\nrr\n\n" + line, moved: "qq\nrr", keys: [top, "Shift+ArrowDown", "Shift+Meta+ArrowRight"], want: (line, rest) => "\n\n" + line + "\n" + rest },
      below: { doc: line => line + "\n\nqq\nrr", moved: "qq\nrr", keys: [bottom, "Shift+ArrowUp", "Shift+" + edge], want: (line, rest) => line + "\n" + rest + "\n\n" },
      subtasks: { doc: line => line + "\n  - [ ] k\n  - [ ] j", moved: "  - [ ] k\n  - [ ] j", keys: [bottom, "Shift+ArrowUp", "Shift+" + edge, "Shift+" + edge], want: (line, rest) => line + "\n" + rest + "\n" },
      lineEnd: { doc: line => line + "\n\nqq\nrr", moved: "\nrr", keys: [bottom, "ArrowUp", "Meta+ArrowRight", "Shift+ArrowDown"], want: (line, rest) => line + "\n" + rest + "\n\nqq" },
    };
    for (const [name, source] of Object.entries(sources)) for (const tail of [" 📅 2027-01-05", " #task"]) for (const where of ["title", "words"]) {
      const label = name + " " + where + tail, line = "- [ ] abc def" + tail, doc = source.doc(line);
      await start(doc);
      for (const press of source.keys ?? []) await key(press);
      await page.evaluate(([inTitle, outside]) => {
        const content = document.querySelector(".cm-content"), dataTransfer = new DataTransfer();
        const row = [...content.querySelectorAll(".cm-line")].find(line => line.textContent.includes("abc"));
        if (outside) dataTransfer.setData("text/plain", outside);
        else content.dispatchEvent(new DragEvent("dragstart", { dataTransfer, bubbles: true, cancelable: true }));
        let box, x;
        if (inTitle) {
          const walk = document.createTreeWalker(row, NodeFilter.SHOW_TEXT), range = document.createRange();
          for (let node; (node = walk.nextNode());) if (node.data.includes("def")) { range.setStart(node, node.data.indexOf("def")); break; }
          box = range.getBoundingClientRect(); x = box.x;
        } else { box = [...row.querySelectorAll("[contenteditable=false]")].at(-1).getBoundingClientRect(); x = box.right - 2; }
        content.dispatchEvent(new DragEvent("drop", { clientX: x, clientY: box.y + box.height / 2, dataTransfer, bubbles: true, cancelable: true }));
      }, [where === "title", name === "outside" ? source.moved : null]);
      await settle();
      const lines = source.moved.split("\n"), first = where === "title" ? lines.shift() : "";
      if (where === "words" && !lines[0]) lines.shift();
      const want = source.want("- [ ] abc " + first + "def" + tail, lines.join("\n"));
      assert.equal(await text(), want, label);
      const at = want.indexOf(lines.join("\n")) + lines.join("\n").length;
      await type("x");
      assert.equal(await text(), want.slice(0, at) + "x" + want.slice(at), "typing " + label);
      for (let i = 0; i < 3 && await text() !== doc; i++) await key("ControlOrMeta+z");
      assert.equal(await text(), doc, "Undo " + label);
    }
  },

  async "Deleting to the end of the line inside formatting keeps the marks balanced"({ call, run, page, key, type, settle, message }) {
    if (process.platform !== "darwin") return;
    const { text, start } = tasked({ call, run, page, settle, message });
    const end = "Meta+ArrowRight";
    for (const tail of [" 📅 2027-01-05", " #task"])
      for (const [title, lefts, left] of [["a **bcd**", 1, "a **bc**"], ["a [bcd](u)", 1, "a [bc](u)"], ["a `bcd`", 1, "a `bc`"], ["**bcd** efg", 5, "**bc**"], ["a **b cd**", 2, "a **b**"]])
        for (const press of ["Control+k", "Meta+Delete"]) {
          await start("- [ ] " + title + tail); await key(end);
          for (let i = 0; i < lefts; i++) await key("ArrowLeft");
          await key(press);
          assert.equal(await text(), "- [ ] " + left + tail, press + " " + title + tail);
        }
  },

  async "Forward deletion in an empty Task with a tag and a date keeps both apart from new text"({ call, run, page, key, type, settle, message }) {
    const { text, start } = tasked({ call, run, page, settle, message });
    const doc = "- [ ]  #task 📅 2027-01-05", end = process.platform === "darwin" ? "Meta+ArrowRight" : "End";
    for (const press of [process.platform === "darwin" ? "Alt+Delete" : "Control+Delete", null]) {
      await start(doc); await key(end);
      if (press) await key(press); else { await page.evaluate(() => document.execCommand("forwardDelete")); await settle(); }
      await type("m");
      assert.equal(await text(), "- [ ] m #task 📅 2027-01-05", press ?? "browser");
    }
  },

  async "What is typed in an empty dated Task stays apart from its date"({ call, run, page, type, settle, message }) {
    const { text, start } = tasked({ call, run, page, settle, message });
    await start("- [ ]  📅 2027-01-05");
    await type("m");
    assert.equal(await text(), "- [ ] m 📅 2027-01-05");
  },


  async "a CRLF note keeps every ending through a drag and undo, with front matter untouched"({ call, page, settle, run, key }) {
    const head = `---\r\nid: ${ID}\r\n---\r\n`;
    const text = head + "One.\r\n\r\nTwo.\r\n\r\nThree.\r\n\r\nFour.";
    await call("open", { session: "s1", id: ID, title: "Alpha", text, hash: "h1", looks: null });
    const grip = await startDrag(page, "One.");
    const last = await beside(page, page.locator(".cm-line", { hasText: "Four." }).first());
    await dropBelow(page, grip, last);
    const moved = head + "Two.\r\n\r\nThree.\r\n\r\nFour.\r\n\r\nOne.";
    const taken = await call("take", { session: "s1" });
    assert.equal(taken.text, moved, "front matter untouched, separators are CRLF, no trailing newline added");
    assert.ok(!/\n/.test(taken.text.replace(/\r\n/g, "")), "no lone LF: " + JSON.stringify(taken.text));
    assert.ok(!/\r(?!\n)/.test(taken.text), "no lone CR");
    await run("undo"); await settle();
    assert.equal((await call("take", { session: "s1" })).text, text, "undo is byte-identical");
    await run("redo"); await settle();
    assert.equal((await call("take", { session: "s1" })).text, moved, "redo restores the moved note");
  },

  async "a drag reports one change, writes nothing until the drop, and saves old then final text"({ call, page, settle, sent, run }) {
    const text = front(ID) + "One.\n\nTwo.\n\nThree.";
    await call("open", { session: "s1", id: ID, title: "Alpha", text, hash: "h1", looks: null });
    const grip = await startDrag(page, "Two.");
    const during = await call("take", { session: "s1" });
    assert.equal(during.text, text, "a save during the drag writes the old text");
    assert.equal((await sent("changed")).length, 0, "no change message from the void or slot");
    assert.equal(await page.locator(".dragcard").count(), 1);
    assert.equal(await page.locator(".dropslot").count(), 1);
    const last = await beside(page, page.locator(".cm-line", { hasText: "Three." }).first());
    await dropBelow(page, grip, last);
    const after = await call("take", { session: "s1" });
    assert.equal(after.text, front(ID) + "One.\n\nThree.\n\nTwo.", "the drop is one move");
    assert.equal(after.revision, during.revision + 1, "one revision");
    const changes = await sent("changed");
    assert.deepEqual(changes.map(message => message.revision), [1], "one changed message, not one per frame");
    await run("undo"); await settle();
    assert.equal((await call("take", { session: "s1" })).text, text, "one undo");
  },

  async "a document change from the host or a note switch cancels the drag before anything stale drops"({ call, page, settle, source, run, key }) {
    // The host adds the id line on a first save while a block is being carried.
    const body = "One.\n\nTwo.\n\nThree.";
    await call("open", { session: "s1", id: ID, title: "Alpha", text: body, hash: "h1", looks: null });
    await startDrag(page, "Two.");
    const taken = await call("take", { session: "s1" });
    assert.equal(taken.text, body);
    const savedText = "---\nid: " + ID + "\n---\n\n" + body;
    await call("saved", { session: "s1", revision: taken.revision, id: ID, hash: "h2", text: savedText });
    await page.waitForFunction(() => !document.querySelector(".dragcard"));
    assert.equal(await page.locator(".dropslot").count(), 0, "the slot is gone");
    const last = await beside(page, page.locator(".cm-line", { hasText: "Three." }).first());
    await page.mouse.move(200, last.y + last.height + 30, { steps: 4 });
    await page.mouse.up(); await settle();
    assert.equal((await call("take", { session: "s1" })).text, savedText, "release did not apply a stale move");
    // Switching notes mid-drag cancels first and leaves both notes as they were.
    await call("open", { session: "s2", id: OTHER, title: "Beta", text: front(OTHER) + "Alpha.\n\nBeta.\n\nGamma.", hash: "hb", looks: null });
    await startDrag(page, "Beta.");
    await call("open", { session: "s3", id: ID, title: "Alpha", text: front(ID) + "Back.\n", hash: "h3", looks: null });
    await page.mouse.up(); await settle();
    assert.equal(await page.locator(".dragcard, .dropslot").count(), 0, "nothing of the old drag is left on the new note");
    assert.equal((await call("take", { session: "s3" })).text, front(ID) + "Back.\n", "the new note is untouched");
  },
}, { library: true });

const hoverZone = 56; // dragging.hoverZone in config.mjs
const beside = async (page, locator) => {
  const box = await locator.boundingBox();
  const margin = await page.evaluate(() => parseFloat(getComputedStyle(document.querySelector("#heading")).paddingLeft));
  return { ...box, x: box.x + margin - hoverZone };
};
async function startDrag(page, word) {
  const box = await beside(page, page.locator(".cm-line", { hasText: word }).first());
  await page.mouse.move(box.x + 30, box.y + 5); await page.mouse.move(box.x + 20, box.y + 8);
  await page.waitForSelector(".blockhandle[data-shown]");
  const grip = await page.locator(".blockhandle").boundingBox();
  await page.mouse.move(grip.x + 4, grip.y + 4); await page.mouse.down();
  await page.mouse.move(grip.x + 4, grip.y + 60, { steps: 4 });
  return grip;
}
async function dropBelow(page, grip, target) {
  await page.mouse.move(grip.x + 4, target.y + target.height + 30, { steps: 10 });
  await page.mouse.up();
  await page.evaluate(() => new Promise(done => requestAnimationFrame(() => requestAnimationFrame(() => setTimeout(done)))));
  await page.waitForFunction(() => !document.querySelector(".dragcard"));
}
