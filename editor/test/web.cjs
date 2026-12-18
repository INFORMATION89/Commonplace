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
      await page.keyboard.press("ControlOrMeta+k"); await page.fill("#filter", "bulet");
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
      await page.keyboard.press("ControlOrMeta+a"); await page.keyboard.press("ControlOrMeta+Shift+K"); await page.waitForSelector("#linkform:visible");
      await page.fill("#linkurl", "example.com"); await page.click("#linkform button"); await settle();
      assert.equal(await source(page), "## [Shore](https://example.com)");
    },
    async "the picture size menu offers the named sizes, with no number field, and a choice applies"({ page, settle }) {
      await fresh(page);
      await page.keyboard.insertText("![Waves](assets/tide-chart.svg)"); await page.keyboard.press("Enter"); await settle();
      await page.waitForSelector(".picture.solo");
      await page.locator(".picture").hover();
      await page.dblclick(".grip:not(.left)"); await settle();
      const labels = await page.locator("#results button").allTextContents();
      assert.deepEqual(labels, ["Automatic", "Small, 40%", "Medium, 70%", "Full, 100%"]);
      assert.equal(await page.locator("#results input").count(), 0, "no number field");
      assert.equal(await page.locator("#results .current").textContent(), "Automatic");
      await page.click("#results button:has-text('Medium')"); await settle();
      assert.equal(await page.locator(".picture").evaluate(node => node.style.width), "70%");
      await page.locator(".picture").hover(); await page.dblclick(".grip:not(.left)"); await settle();
      assert.equal(await page.locator("#results .current").textContent(), "Medium, 70%");
      await page.click("#results button:has-text('Full')"); await settle();
      assert.equal(await page.locator(".picture").evaluate(node => node.style.width), "100%");
    },
    async "the browser appearance sheet draws one choice per look from the catalogue"({ page }) {
      await page.click("#options"); await page.click("#appearance").catch(() => {});
      const names = await page.evaluate(() => [...document.querySelectorAll("#looks select")].map(select => [select.id, [...select.options].map(option => option.textContent)]));
      assert.deepEqual(names, [["column", ["Narrow", "Regular", "Wide"]], ["lineSpacing", ["Tight", "Regular", "Loose"]], ["paragraphSpacing", ["Small", "Regular", "Large"]]]);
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
