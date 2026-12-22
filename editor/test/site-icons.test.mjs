import { test } from "node:test";
import assert from "node:assert/strict";
import { sites, siteOf } from "../src/site-icons.mjs";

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
