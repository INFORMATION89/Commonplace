import { covered } from "./covered.mjs";
import { StateEffect, StateField, Prec } from "@codemirror/state";
import { Decoration, EditorView, WidgetType } from "@codemirror/view";
import { dragging, motion } from "./config.mjs";

// What a drag looks like inside the note. While a block is carried, CodeMirror
// itself lays the note out: the carried run is replaced by a block of no
// height (or by an empty slot where it started), and an empty slot opens at the
// landing place. The text of the note is never touched; neighbours only slide
// aside. The card that follows the pointer is a page overlay.

// null, or { from, to, at, end, own, run, height }: the carried run as whole
// lines, the landing position, whether it is the end of the note, whether the
// landing place is the run's own, the run's height and the slot's height.
export const setDrag = StateEffect.define();

class Gap extends WidgetType {
  constructor(height, slot, depth = 0) { super(); Object.assign(this, { height, slot, depth }); }
  eq(other) { return other.height === this.height && other.slot === this.slot && other.depth === this.depth; }
  get estimatedHeight() { return this.height; }
  toDOM() {
    const node = document.createElement("div");
    node.className = this.slot ? "dropslot" : "dragvoid";
    node.style.height = this.height + "px";
    if (this.slot) node.style.marginInlineStart = `calc(var(--column) + ${this.depth} * var(--indent))`;
    node.setAttribute("aria-hidden", "true");
    return node;
  }
  ignoreEvent() { return true; }
}

export const dragField = StateField.define({
  create: () => null,
  update(value, tr) {
    // The text changing under a drag ends it.
    if (tr.docChanged) value = null;
    for (const effect of tr.effects) if (effect.is(setDrag)) value = effect.value;
    return value;
  },
  provide: field => Prec.highest(EditorView.decorations.from(field, drag => {
    if (!drag) return Decoration.none;
    const list = [Decoration.replace({ widget: new Gap(drag.own ? drag.run : 0, drag.own, drag.depth), block: true }).range(drag.from, drag.to)];
    if (!drag.own) list.push(Decoration.widget({ widget: new Gap(drag.height, true, drag.depth), block: true, side: drag.end ? 1 : -1 }).range(drag.at));
    return Decoration.set(list, true);
  })),
});

// The top of a landing place in the layout that has neither the carried run
// nor the slot in it. That y stays the same for the whole drag, whatever the
// slot is doing, which is what keeps the choice from flickering.
export function landingTop(view, point, drag) {
  const block = view.lineBlockAt(point.pos), end = point.slot === point.count || point.after;
  let y = end ? block.bottom : block.top;
  if (point.pos > drag.to) y -= drag.own ? drag.run : 0;
  if (!drag.own && (drag.at < point.pos || (end && drag.at === point.pos))) y -= drag.height;
  return view.documentTop + y;
}

// A picture of the run as the note draws it: the rendered lines, cloned into
// an inert overlay that carries the editor's classes so the same styles apply.
export function makeCard(view, run) {
  const lines = [...view.contentDOM.children].filter(node => {
    if (node.matches(".cm-gap, .dropslot, .dragvoid")) return false;
    try { const pos = view.posAtDOM(node); return pos >= run.from && pos <= run.to; } catch { return false; }
  });
  const editor = document.createElement("div"), content = document.createElement("div"), box = view.contentDOM.getBoundingClientRect();
  editor.className = view.dom.className.replace(/\bcm-focused\b/, "").trim();
  content.className = view.contentDOM.className;
  content.append(...lines.map(node => node.cloneNode(true)));
  const scroller = document.createElement("div");
  scroller.className = "cm-scroller";
  scroller.append(content);
  editor.append(scroller);
  const card = document.createElement("div");
  card.className = "dragcard";
  card.setAttribute("aria-hidden", "true");
  card.inert = true;
  card.style.width = box.width + "px";
  // The card hangs from the body, outside the writing area that sizes the column: carry the live one.
  card.style.setProperty("--column", getComputedStyle(document.getElementById("editor")).getPropertyValue("--column"));
  card.append(editor);
  document.body.append(card);
  const natural = card.offsetHeight, capped = natural > dragging.cardMax;
  card.classList.toggle("capped", capped);
  return { card, left: box.left, height: Math.min(natural, dragging.cardMax) };
}
export const moveCard = (card, left, top) => { card.style.transform = `translate(${left}px, ${top}px) scale(${dragging.cardScale})`; };

// Read only in a page; the unit tests have no window.
const reduced = globalThis.matchMedia?.("(prefers-reduced-motion: reduce)");
export const still = () => !!reduced?.matches;

// Change the layout and let what was drawn glide to where it now is. Only
// transforms are animated, so the DOM CodeMirror watches is never touched.
const running = new Set();
export function slide(view, change, ms = dragging.slideMs) {
  const drawn = () => new Map([...view.contentDOM.children].map(node => [node, node.getBoundingClientRect().top]));
  // Where each row is drawn now, running animations included; then start fresh.
  const from = still() ? null : drawn();
  for (const animation of running) animation.cancel();
  running.clear();
  change();
  if (!from) return;
  for (const [node, top] of drawn()) {
    const before = from.get(node);
    if (before === undefined || Math.abs(before - top) < 0.5) continue;
    const animation = node.animate([{ transform: `translateY(${before - top}px)` }, { transform: "none" }], { duration: ms, easing: motion.easing });
    running.add(animation);
    animation.onfinish = animation.oncancel = () => running.delete(animation);
  }
}
export const settle = () => { for (const animation of running) animation.cancel(); running.clear(); };

// Run a change and keep the line at the top of the window where it was.
export function holdReading(view, change) {
  const pos = view.lineBlockAtHeight(covered.top - view.documentTop).from, before = view.documentTop + view.lineBlockAt(pos).top;
  change();
  view.measure();
  const after = view.documentTop + view.lineBlockAt(pos).top;
  if (Math.abs(after - before) >= 0.5) scrollBy(0, after - before);
}
