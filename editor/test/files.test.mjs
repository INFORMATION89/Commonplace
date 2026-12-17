import test from "node:test";
import assert from "node:assert/strict";
import { managedName, refusal } from "../src/files.mjs";

test("stored names are safe on every desktop system and keep their extension", () => {
  assert.equal(managedName("photo\\.png"), "photo-.png");
  assert.equal(managedName('a/b:c*d?e"f<g>h|i.txt'), "a-b-c-d-e-f-g-h-i.txt");
  assert.equal(managedName("..hidden.txt"), "hidden.txt");
  assert.equal(managedName("trailing. . "), "trailing");
  assert.equal(managedName("CON.txt"), "_CON.txt");
  assert.equal(managedName("lpt9"), "_lpt9");
  assert.equal(managedName("evil‮gnp.exe\u0007"), "evilgnp.exe");
  assert.equal(managedName("..."), "file");
  assert.equal(managedName("Café.pdf"), "Café.pdf");
  const long = managedName("x".repeat(300) + ".pdf");
  assert.ok(long.length <= 120 && long.endsWith(".pdf"));
});
test("programs, scripts, installers and unknown kinds are refused, large files too", () => {
  for (const name of ["Game.app", "run.sh", "setup.exe", "pkg.pkg", "script.js", "folder", "x.dmg"]) assert.match(refusal(name, 1), /only pictures, documents/, name);
  assert.match(refusal("big.pdf", 11 * 1024 * 1024), /larger than 10 MB/);
  assert.equal(refusal("Report.PDF", 100), null);
});

test("the picker's file types are the ones the core keeps", async () => {
  const { readFile } = await import("node:fs/promises");
  const source = await readFile(new URL("../../core/crates/commonplace-core/src/config.rs", import.meta.url), "utf8");
  const list = source.match(/ATTACHMENT_EXTENSIONS: &\[&str\] = &\[([^\]]*)\]/)[1].match(/"([a-z0-9]+)"/g).map(item => item.slice(1, -1));
  const { assets } = await import("../src/config.mjs");
  assert.deepEqual([...assets.extensions].sort(), [...list].sort());
  assert.equal(assets.maxBytes, Number(source.match(/MAX_ATTACHMENT_BYTES: usize = (\d+) \* 1024 \* 1024/)[1]) * 1024 * 1024);
});
