// Shared set-up for the browser suites. With native:true the page talks to a
// recorded stand-in for the Mac window, so its protocol is tested too.
const { chromium } = require("playwright");
const assert = require("node:assert/strict");
const path = require("node:path");
const { existsSync } = require("node:fs");
const candidates = [process.env.CHROMIUM, "/usr/bin/chromium", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"];

async function open({ native = true, library = false, androidArtifact = null, ...options } = {}) {
  const browser = await chromium.launch({ executablePath: candidates.find(file => file && existsSync(file)) });
  const page = await browser.newPage({ offline: true, viewport: { width: 1100, height: 800 }, ...options });
  page.setDefaultTimeout(4000);
  const errors = [];
  page.on("pageerror", error => errors.push(error.stack ?? error.message));
  // A library window draws attachment pictures from the app's own address, which a browser cannot open.
  const own = /^commonplace-attachment:/;
  page.on("console", message => { if (message.type() === "error" && !(library && /ERR_UNKNOWN_URL_SCHEME/.test(message.text()))) errors.push(message.text().slice(0, 300)); });
  page.on("request", request => { if (!/^(file|blob|data):/.test(request.url()) && !(library && own.test(request.url()))) errors.push("request " + request.url()); });
  if (library) await page.addInitScript(() => { window.commonplaceLibrary = true; });
  if (native) await page.addInitScript(android => {
    window.sent = [];
    window.native = { state: {} };
    const post = message => {
      window.sent.push(message);
      if (message.type === "state") Object.assign(window.native.state, message.state);
      else window.native[message.type] = message;
    };
    if (android) window.commonplaceAndroid = { postMessage: wire => post(JSON.parse(wire)) };
    else window.webkit = { messageHandlers: { commonplace: { postMessage: post } } };
  }, !!androidArtifact);
  await page.goto("file://" + (androidArtifact ?? path.resolve(__dirname, "../dist/index.html")));
  await page.waitForSelector(".cm-content", { state: "attached" });
  const settle = () => page.evaluate(() => new Promise(done => requestAnimationFrame(() => requestAnimationFrame(() => setTimeout(done)))));
  const call = async (name, value) => { const result = await page.evaluate(([n, v]) => window.commonplace.call(n, v), [name, value]); await settle(); return result; };
  const run = (id, args) => call("run", { id, args });
  const state = async () => { await settle(); return page.evaluate(() => window.native.state); };
  const message = type => page.evaluate(name => window.native[name], type);
  // Replace the note's source through the source view, as a person could.
  const source = async () => {
    await run("source");
    const text = await page.evaluate(() => [...document.querySelector(".cm-editor").querySelectorAll(".cm-line")].map(line => line.textContent).join("\n"));
    await run("source");
    return text;
  };
  // Messages the page has posted of one kind, in order.
  const sent = type => page.evaluate(name => window.sent.filter(message => message.type === name), type);
  const key = async name => { await page.keyboard.press(name); await settle(); };
  const type = async text => { await page.keyboard.type(text); await settle(); };
  const load = async text => {
    await call("note", { id: "blank" });
    await page.focus(".cm-content");
    await run("source");
    await page.keyboard.press("ControlOrMeta+a");
    await page.keyboard.press("Backspace");
    if (text) await page.keyboard.insertText(text);
    await run("source");
    await settle();
  };
  const caret = async (text, offset = 0) => {
    // Click the start of a visible string, then step right.
    const point = await page.evaluate(needle => {
      const walker = document.createTreeWalker(document.querySelector(".cm-content"), NodeFilter.SHOW_TEXT);
      for (let node; (node = walker.nextNode());) {
        const at = node.data.indexOf(needle);
        if (at < 0) continue;
        node.parentElement.scrollIntoView({ block: "center" });
        const range = document.createRange();
        range.setStart(node, at);
        range.setEnd(node, at + 1);
        const box = range.getBoundingClientRect();
        return [box.left + 1, box.top + box.height / 2];
      }
      return null;
    }, text);
    if (!point) throw Error("Not visible: " + text);
    await page.mouse.click(...point);
    for (let i = 0; i < offset; i++) await page.keyboard.press("ArrowRight");
    await settle();
  };
  // Clipboard events carry private test data. The system clipboard is never used.
  const clipboard = (action, text) => page.evaluate(([name, value]) => {
    const data = new DataTransfer();
    if (value !== undefined) data.setData("text/plain", value);
    document.activeElement.dispatchEvent(new ClipboardEvent(name, { clipboardData: data, bubbles: true, cancelable: true }));
    return data.getData("text/plain");
  }, [action, text]);
  return { browser, page, clipboard, errors, call, run, state, message, sent, source, key, type, load, caret, settle };
}

// Each case gets a fresh page. A page error fails it.
async function suite(cases, options) {
  const only = process.argv[2];
  let failed = 0;
  for (const [name, body] of Object.entries(cases)) {
    if (only && !name.includes(only)) continue;
    const kit = await open(options);
    try {
      await body(kit);
      assert.deepEqual(kit.errors, []);
      console.log("✓", name);
    } catch (error) {
      failed++;
      console.log("✗", name, "\n ", String(error.stack ?? error).slice(0, 1200), kit.errors.slice(0, 2));
    } finally { await kit.browser.close(); }
  }
  if (failed) process.exitCode = 1;
}
module.exports = { open, suite };
