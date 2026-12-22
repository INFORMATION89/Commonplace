import test from "node:test";
import assert from "node:assert/strict";
// The host's modules read the window's media settings as they load.
globalThis.matchMedia ??= () => ({ matches: false, addEventListener() {} });
const { NativeHost } = await import("../src/host.mjs");

function host(android = false) {
  const posted = [];
  const page = Object.assign(Object.create(NativeHost.prototype), { android, post: message => posted.push(message), slashList: { open: false, update() {}, key: () => false }, writing: { view: {}, flags: {} } });
  const shown = () => { page.place({ selection: { left: 0, right: 10, top: 1, bottom: 2 }, empty: false, focused: true, source: false }); return !!page.tools; };
  return { page, shown };
}
const rightClick = { target: {} };

test("the selection a right-click makes does not bring the bar back over the menu", () => {
  globalThis.innerHeight = 800;
  for (const next of [page => page.pressed(), page => page.keydown({ key: "ArrowRight", shiftKey: false })]) {
    const { page, shown } = host();
    page.context(rightClick);
    page.selectionChanged();
    assert.equal(shown(), false);
    next(page);
    page.selectionChanged();
    page.dragging = false;
    assert.equal(shown(), true);
  }
});

test("Escape still hides the bar until the selection changes, and a long press still shows Android's", () => {
  globalThis.innerHeight = 800;
  const { page, shown } = host();
  assert.equal(shown(), true);
  page.keydown({ key: "Escape" });
  assert.equal(shown(), false);
  page.selectionChanged();
  assert.equal(shown(), true);
  const android = host(true);
  android.page.context(rightClick);
  android.page.selectionChanged();
  assert.equal(android.shown(), true);
});
