// The browser harness and Android preview draw their own controls.
const assert = require("node:assert/strict");
const { suite } = require("./harness.cjs");
const fresh = async page => {
  await page.selectOption("#note", "blank", { force: true }).catch(() => {});
  await page.evaluate(() => { document.getElementById("note").value = "blank"; document.getElementById("note").onchange({ target: { value: "blank" } }); });
  await page.focus(".cm-content");
};
const shown = page => page.evaluate(() => [...document.querySelectorAll(".cm-line")].map(line => line.textContent).join("\n"));
async function source(page, press = "click") {
  await page[press]("#options"); await page[press]("#source");
  const text = await shown(page);
  await page[press]("#options"); await page[press]("#source");
  return text;
}

(async () => {
  await suite({
    async "toolbar, command list and focus"({ page, settle }) {
      await fresh(page);
      await page.keyboard.type("plain"); await page.keyboard.press("ControlOrMeta+a");
      await page.waitForSelector("#tools:visible");
      await page.click('#tools [data-command="bold"]'); await settle();
      assert.equal(await source(page), "**plain**");
      await page.keyboard.press("ControlOrMeta+/"); await page.fill("#filter", "bulet");
      assert.match(await page.locator("#results .current").innerText(), /Bulleted List/);
      await page.keyboard.press("Enter"); await settle();
      assert.equal(await source(page), "- **plain**");
      await page.focus(".cm-content"); await page.keyboard.press("ArrowRight"); await settle();
      await page.getByRole("button", { name: "Formatting", exact: true }).focus();
      await page.keyboard.press("Enter"); await settle();
      assert.ok(await page.evaluate(() => document.activeElement.closest("#tools")));
      await page.keyboard.press("Escape"); await settle();
      assert.ok(await page.evaluate(() => document.activeElement.classList.contains("cm-content")));
    },
    async "slash list and link form"({ page, settle }) {
      await fresh(page);
      await page.keyboard.type("/h2"); await page.waitForSelector("#palette:visible");
      await page.keyboard.press("Enter"); await page.keyboard.type("Shore"); await settle();
      assert.equal(await source(page), "## Shore");
      await page.keyboard.press("ControlOrMeta+a"); await page.keyboard.press("ControlOrMeta+k"); await page.waitForSelector("#linkform:visible");
      await page.fill("#linkurl", "example.com"); await page.click("#linkform button"); await settle();
      assert.equal(await source(page), "## [Shore](https://example.com)");
    },
    async "find and replace"({ page, settle }) {
      await fresh(page);
      await page.keyboard.type("red rde red"); await page.click("#findopen"); await page.fill("#query", "red"); await settle();
      assert.equal(await page.locator("#hits button").count(), 2);
      await page.fill("#replacement", "blue"); await page.click("#replaceall"); await settle(); await page.click("#findclose");
      assert.equal(await source(page), "blue rde blue");
    },
  }, { native: false });
  await suite({
    async "touch, rotation, dark and large text stay within the screen"({ page, settle }) {
      await fresh(page);
      await page.keyboard.insertText("日本語 café 🌱"); await page.tap(".cm-line"); await settle();
      await page.keyboard.press("ControlOrMeta+a"); await page.waitForSelector("#tools:visible");
      await page.tap('#tools [data-command="bold"]');
      await page.setViewportSize({ width: 700, height: 320 });
      assert.equal(await source(page, "tap"), "**日本語 café 🌱**");
      await page.evaluate(() => { document.documentElement.style.fontSize = "200%"; });
      await page.setViewportSize({ width: 360, height: 540 }); await settle();
      assert.ok(await page.evaluate(() => document.body.scrollWidth <= innerWidth));
      assert.ok(await page.evaluate(() => [...document.querySelectorAll("header button")].every(button => button.getBoundingClientRect().height >= 44)));
      assert.equal(await page.evaluate(() => !!document.querySelector(".cm-cursorLayer")), false);
    },
  }, { native: false, hasTouch: true, isMobile: true, viewport: { width: 360, height: 540 }, colorScheme: "dark" });
})();
