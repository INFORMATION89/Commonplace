const { chromium } = require("playwright");
const { readFileSync } = require("node:fs");
const assert = require("node:assert/strict");
(async () => {
  const browser = await chromium.launch({executablePath:process.env.CHROMIUM || "/usr/bin/chromium"});
  try {
    const page = await browser.newPage({offline:true,viewport:{width:1100,height:780}});
    const errors = [];
    page.on("pageerror", e => { errors.push(e.message); console.log(e.message); });
    page.on("request", req => { if(!req.url().startsWith("file:")) errors.push(req.url()); });
    page.on("console", m => { if(m.type()==="error") console.log(m.text().slice(0,180)); });
    page.setDefaultTimeout(2400);
    await page.setContent(readFileSync("dist/index.html","utf8"));
    const content = page.locator(".cm-content"), key = k => page.keyboard.press(k);
    const text = () => content.innerText();
    const type = t => page.keyboard.type(t);
    async function source() {
      await page.click("#options");
      await page.click("#source");
    }
    await content.waitFor();
    await page.screenshot({path:"/tmp/w1.png"});
    assert.ok((await text()).includes("thin line of white"));
    assert.ok(!(await text()).includes("**"));
    await key("Control+a"); await key("Backspace");
    await type("**word**!");
    assert.equal(await text(),"word!");
    await key("ArrowLeft"); await key("Backspace");
    await source(); assert.equal(await text(),"**wor**!");
    await key("Control+z"); assert.equal(await text(),"**word**!");
    await source();
    await key("Control+a"); await key("Backspace");
    await type("- abc"); await key("Enter"); await type("second");
    await key("Enter"); await key("Enter"); await type("end");
    await source(); assert.equal(await text(),"- abc\n- second\nend");
    await source(); await key("Enter"); await type("/hea");
    await page.waitForSelector("#palette:visible"); await key("Enter"); await type("Next");
    await source(); assert.ok((await text()).endsWith("## Next"));
    await source(); await key("Enter"); await type("/"); await key("Escape"); await type("usr/bin");
    await source(); assert.ok((await text()).endsWith("/usr/bin"));
    await source(); await key("Enter"); await key("Control+b"); await type("bold"); await key("Control+b"); await type("!");
    await source(); assert.ok((await text()).endsWith("**bold**!"),await text());
    assert.deepEqual(errors,[]);
    console.log("Browser interactions passed");
  } finally { await browser.close(); }
})().catch(e=>{console.error(e);process.exitCode=1});
