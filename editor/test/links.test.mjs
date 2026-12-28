import test from "node:test";
import assert from "node:assert/strict";
import { safeUrl, linkAt, linkChange, linkDraft, unlink, label, unlabel, readableLabel, addressParts, openDestination } from "../src/links.mjs";
import { Slash } from "../src/slash.mjs";
import { LinkHover } from "../src/hover.mjs";
import { visual } from "../src/markdown.mjs";
import { documentState, change } from "./support.mjs";

test("only web and mail addresses open", () => {
  assert.equal(safeUrl("example.com/a"), "https://example.com/a");
  assert.equal(safeUrl("me@example.com"), "mailto:me@example.com");
  for (const bad of ["javascript:alert(1)", "file:///etc/passwd", "data:text/html,x", "JaVaScRiPt:x", "", "two words", "https://a\nb", "word"]) assert.equal(safeUrl(bad), null, bad);
});
test("editing keeps the title and label formatting", () => {
  const text = '[**a** b](https://x.example "Title")', state = documentState(text, 3);
  const draft = linkDraft(state);
  assert.equal(change(state, linkChange(state, draft, draft.text, "https://y.example/(1)").changes), '[**a** b](<https://y.example/(1)> "Title")');
});
test("a removed automatic link stays plain text", () => {
  for (const text of ["see https://example.com ok", "www.example.com", "me@example.com"]) {
    const state = documentState(text), link = linkAt(state, text.indexOf(".") - 1);
    assert.equal(documentState(change(state, unlink(state, link))).field(visual).links.length, 0, text);
  }
});
test("backslashes before a bracket or the end survive editing twice", () => {
  for (let count = 0; count <= 4; count++) for (const tail of ["[", "]", ""]) {
    const typed = "a" + "\\".repeat(count) + tail;
    assert.equal(unlabel(label(typed)), typed, JSON.stringify(typed));
    let text = "[x](https://x.example)";
    for (let save = 0; save < 2; save++) {
      const state = documentState(text, 1), draft = linkDraft(state);
      assert.ok(draft.existing, "still a link: " + text);
      if (save) assert.equal(draft.text, typed, text);
      text = change(state, linkChange(state, draft, typed, draft.url).changes);
    }
    assert.equal(documentState(text).field(visual).links.length, 1, text);
  }
});

test("generated labels are readable and never change the address", () => {
  const cases = [
    ["https://www.example.com/", "example.com"],
    ["https://example.com/guides/getting-started.html?utm=x#part", "Getting started"],
    ["https://example.com/p/8f3a9c2b7d1e", "example.com"],
    ["https://example.com/12345", "example.com"],
    ["https://example.com/%D9%85%D9%82%D8%A7%D9%84", "مقال"],
    ["HTTPS://WWW.Example.com/", "example.com"],
    ["mailto:a@example.com", "a@example.com"],
  ];
  for (const [url, expected] of cases) assert.equal(readableLabel(url), expected, url);
  assert.equal(readableLabel("https://example.com/a", "  A page\n title "), "A page title");
  assert.equal(readableLabel("https://example.com/", "https://example.com/"), "example.com");
  // A site name repeated at an end of a title goes; anything else stays.
  assert.equal(readableLabel("https://www.github.com/a", "A page - GitHub"), "A page");
  assert.equal(readableLabel("https://github.com/a", "GitHub - owner/repo"), "owner/repo");
  assert.equal(readableLabel("https://example.com/a", "A page | Another Site"), "A page | Another Site");
  assert.equal(readableLabel("https://github.com/", "GitHub"), "GitHub");
  // The default display shapes only new names; queries never appear.
  const long = "https://www.example.com/guides/getting-started?ref=1#top";
  assert.equal(readableLabel(long, "", "siteTitle"), "example.com / Getting started");
  assert.equal(readableLabel(long, "Start here", "siteTitle"), "example.com / Start here");
  assert.equal(readableLabel(long, "Start here", "address"), "example.com/guides/getting-started");
  assert.equal(readableLabel("https://example.com/", "", "siteTitle"), "example.com");
  assert.equal(readableLabel("mailto:a@example.com", "", "siteTitle"), "a@example.com");
  assert.deepEqual(addressParts("https://example.com/a?b=1"), ["example.com", "/a?b=1"]);
});
test("an address typed inside a link is not wrapped again", () => {
  assert.equal(openDestination(documentState("see [a]("), 8), true);
  assert.equal(openDestination(documentState("see <"), 5), true);
  assert.equal(openDestination(documentState("see "), 4), false);
});
test("moving the slash list keeps its current row, and a list out of view takes no keys", () => {
  const list = new Slash({ available: () => [{ id: "heading1", label: "Heading 1", aliases: [] }, { id: "heading2", label: "Heading 2", aliases: [] }], run() {}, changed() {} });
  list.update({ query: "/head", range: { from: 0, to: 5 } });
  list.hover(1);
  list.move();
  assert.equal(list.index, 1);
  list.hidden = true;
  assert.equal(list.key({ key: "Enter" }), false);
});

test("a mention's address gets no card, a web address still does", () => {
  const measured = url => {
    let asked = false;
    LinkHover.prototype.show.call({ busy: () => false }, { isConnected: true, dataset: { url }, getClientRects: () => (asked = true, []) });
    return asked;
  };
  assert.equal(measured("commonplace:note/11111111-1111-4111-8111-111111111111"), false);
  assert.equal(measured("https://example.com"), true);
});
