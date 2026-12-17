// Measurements, not checks: how long the page takes for the things a writer waits for.
// Run by hand: node test/perf.cjs. Chromium here, so these are the page's own cost, not WebKit's.
const { open } = require("./harness.cjs");

const id = "11111111-1111-4111-8111-111111111111";
const front = `---\nid: ${id}\n---\n`;
// Paragraphs, as writing has them: one unbroken 1 MB paragraph is a case no note is.
const line = "A paragraph of ordinary words, long enough to count as a few sentences.\n\n";

(async () => {
  const { page, call, browser, settle } = await open({ library: true });
  const time = async (label, work) => {
    const start = Date.now();
    await work();
    console.log(label.padEnd(46), String(Date.now() - start).padStart(6), "ms");
  };
  const heap = async () => (await page.evaluate(() => performance.memory?.usedJSHeapSize ?? 0)) / 1048576;
  await time("open a small note", () => call("open", { session: "s0", id, title: "Small", text: front + line, hash: "h" }));
  const big = front + line.repeat(Math.ceil(1048576 / line.length));
  await time("open a 1 MB note", () => call("open", { session: "s1", id, title: "Big", text: big, hash: "hb" }));
  await time("take (the text of the 1 MB note)", () => call("take", { session: "s1" }));
  await page.focus(".cm-content");
  await page.keyboard.press("ControlOrMeta+End");
  const keys = 100;
  await time(`type ${keys} letters into the 1 MB note`, async () => { await page.keyboard.type("x".repeat(keys)); await settle(); });
  await call("open", { session: "s2", id, title: "Small", text: front + line, hash: "h" });
  await page.focus(".cm-content");
  await time(`type ${keys} letters into a small note`, async () => { await page.keyboard.type("x".repeat(keys)); await settle(); });
  const before = await heap();
  await time("100 switches between 3 notes", async () => {
    for (let n = 0; n < 100; n++) {
      const k = n % 3, other = `0000000${k}-0000-4000-8000-000000000000`;
      await call("open", { session: "w" + n, id: other, title: "N" + k, text: `---\nid: ${other}\n---\n` + line.repeat(200), hash: "h" + k });
    }
  });
  console.log("page memory before / after 100 switches".padEnd(46), before.toFixed(1), "/", (await heap()).toFixed(1), "MB");
  await browser.close();
})();
