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
