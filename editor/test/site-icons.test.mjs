import { test } from "node:test";
import assert from "node:assert/strict";
import { sites, siteOf, symbols, symbolOf } from "../src/site-icons.mjs";

test("listed hosts match whatever their case, www, trailing dot, port or path", () => {
  for (const [site, list] of Object.entries(sites)) for (const host of list) assert.equal(siteOf(`https://${host}/a?b#c`), site, host);
  for (const url of ["HTTPS://GitHub.COM/x", "https://www.github.com", "https://github.com./x", "http://github.com:8080/x"]) assert.equal(siteOf(url), "github", url);
});
test("anything else keeps the globe", () => {
  for (const url of ["https://notgithub.com", "https://github.com.evil.example", "https://user:pass@github.com", "https://github.com@evil.example",
    "https://g\u0456thub.com", "https://xn--gthub-n4a.com", "https://someone.github.io", "https://sites.google.com/view/x", "https://a.notion.site",
    "https://sub.github.com", "https://linkedin.com", "ftp://github.com", "mailto:a@github.com", "github.com", "not an address"]) assert.equal(siteOf(url), null, url);
});
test("no host is listed twice", () => {
  const all = Object.values(sites).flat();
  assert.equal(new Set(all).size, all.length);
});
test("every bundled symbol belongs to a listed site and is plain path data", () => {
  assert.deepEqual(Object.keys(symbols), ["github", "figma"]);
  for (const [site, path] of Object.entries(symbols)) {
    assert.match(path, /^M[MmZzLlHhVvCcSsQqTtAa0-9 .,-]+$/, site);
    assert.ok(symbolOf(`https://${sites[site][0]}/x`).includes(path), site);
  }
});
test("look-alikes and sites without a symbol keep the globe", () => {
  for (const url of ["https://notgithub.com", "https://figma.com.evil.example", "https://youtube.com/x", "https://apple.com", "https://example.com", "not an address"]) assert.equal(symbolOf(url), null, url);
});
