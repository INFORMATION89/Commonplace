const assert = require("node:assert/strict");
const { suite } = require("./harness.cjs");
const artifact = process.env.COMMONPLACE_ANDROID_EDITOR;
if (!artifact) throw Error("Set COMMONPLACE_ANDROID_EDITOR to the A2 index.html");

const token = "evaluation-session";
const id = "11111111-1111-4111-8111-111111111111";
const header = "\uFEFF---\r\nid: " + id + "\r\n---\r\n";
const text = header + "Packing list\r\n\nSpare charger\r";
const open = call => call("open", { session: token, id, text, title: "Trip", hash: "base", looks: null });
const take = call => call("take", { session: token });

suite({
  async "Android starts with no notes, takes exact mixed endings and rejects a stale close"({ call, message }) {
    assert.deepEqual((await message("ready")).notes, []);
    assert.deepEqual(await open(call), { session: token, revision: 0 });
    assert.equal((await take(call)).text, text);
    assert.equal(await call("close", { session: "old" }), null);
    assert.equal((await take(call)).text, text);
  },
  async "the title owns editing while naming, and a late revision cannot close the page"({ call, run, page, key }) {
    await open(call);
    await page.focus(".cm-content");
    await key("ControlOrMeta+End");
    await key("ArrowUp");
    await key("Shift+Home");
    await page.locator("#title").fill("Work trip");
    assert.equal(await run("bold"), false);
    assert.equal((await take(call)).text, text);
    assert.equal((await take(call)).title, "Work trip");
    assert.deepEqual(await call("close", { session: token, leaving: { session: token, revision: 0, title: "Trip" } }), { behind: true });
    const before = await take(call);
    await page.focus(".cm-content");
    await key("ControlOrMeta+End");
    await page.keyboard.type("!");
    assert.deepEqual(await call("close", { session: token, leaving: { session: token, revision: before.revision, title: "Work trip" } }), { behind: true });
    assert.equal((await take(call)).text, text + "!");
  },
  async "an unsupported typed slash stays literal and Enter inserts a newline"({ call, page, key, sent }) {
    await open(call);
    await page.focus(".cm-content");
    await key("ControlOrMeta+End");
    await page.keyboard.type("/bo");
    await key("Enter");
    assert.deepEqual(await sent("slash"), []);
    assert.match((await take(call)).text, /\/bo[\r\n]+(?:Packing list|$)/);
  },
}, { androidArtifact: artifact });
