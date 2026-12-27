import { covered } from "./covered.mjs";
import { Compartment, EditorState, Facet, StateEffect, StateField } from "@codemirror/state";
import { Decoration, EditorView, ViewPlugin } from "@codemirror/view";
import { motion } from "./config.mjs";

// Presentation only. Nothing here changes text, selection or undo.
const emphasis = Facet.define({ combine: values => values[0] ?? "off" });
const sentences = new Intl.Segmenter(undefined, { granularity: "sentence" });
const dimLine = Decoration.line({ class: "dim" }), dimText = Decoration.mark({ class: "dim" });

function activeRange(state, mode, from = state.selection.main.from, to = state.selection.main.to) {
  const { doc } = state;
  let first = doc.lineAt(from), last = doc.lineAt(to);
  while (first.text.trim() && first.number > 1 && doc.line(first.number - 1).text.trim()) first = doc.line(first.number - 1);
  while (last.text.trim() && last.number < doc.lines && doc.line(last.number + 1).text.trim()) last = doc.line(last.number + 1);
  const paragraph = { from: first.from, to: last.to };
  if (mode !== "sentence") return { paragraph, sentence: null };
  let start = paragraph.from, end = paragraph.to;
  for (const { index, segment } of sentences.segment(doc.sliceString(paragraph.from, paragraph.to))) {
    const a = paragraph.from + index, b = a + segment.length;
    if (a <= from) start = a;
    if (b >= to) { end = Math.max(b, to); break; }
  }
  return { paragraph, sentence: { from: start, to: end } };
}

const setHover = StateEffect.define();
const hovered = StateField.define({
  create: () => null,
  update(value, tr) {
    if (tr.docChanged || tr.selectionSet) value = null;
    for (const effect of tr.effects) if (effect.is(setHover)) value = effect.value;
    return value;
  },
});

const dimming = ViewPlugin.fromClass(class {
  constructor(view) {
    this.view = view;
    this.decorations = this.build();
    this.onMove = event => this.point(event);
    this.onLeave = () => this.leave();
    view.dom.addEventListener("pointermove", this.onMove, { passive: true });
    view.dom.addEventListener("pointerleave", this.onLeave);
  }
  destroy() {
    this.view.dom.removeEventListener("pointermove", this.onMove);
    this.view.dom.removeEventListener("pointerleave", this.onLeave);
  }
  // In focus mode the bright part follows the pointer over a paragraph, without
  // moving the selection or the text.
  point(event) {
    const { view } = this;
    if (view.state.facet(emphasis) === "off" || !view.state.selection.main.empty) return;
    const pos = view.posAtCoords({ x: event.clientX, y: event.clientY });
    const at = pos === null ? null : view.state.doc.lineAt(pos).from;
    if (at !== view.state.field(hovered)) view.dispatch({ effects: setHover.of(at) });
  }
  leave() { if (this.view.state.field(hovered) !== null) this.view.dispatch({ effects: setHover.of(null) }); }
  update(update) {
    if (update.docChanged || update.selectionSet || update.viewportChanged || update.state.field(hovered) !== update.startState.field(hovered)
      || update.startState.facet(emphasis) !== update.state.facet(emphasis)) this.decorations = this.build();
  }
  build() {
    const { view: { state, visibleRanges } } = this, mode = state.facet(emphasis);
    if (mode === "off") return Decoration.none;
    const hover = state.field(hovered), at = hover ?? state.selection.main.from;
    const { paragraph, sentence } = activeRange(state, mode, at, hover ?? state.selection.main.to), ranges = [];
    const seen = new Set();
    for (const { from, to } of visibleRanges) for (let line = state.doc.lineAt(from); ; line = state.doc.line(line.number + 1)) {
      if (!seen.has(line.from)) {
        seen.add(line.from);
        if (line.to < paragraph.from || line.from > paragraph.to) ranges.push(dimLine.range(line.from));
        else if (sentence) {
          if (line.from < sentence.from) ranges.push(dimText.range(line.from, Math.min(line.to, sentence.from)));
          if (line.to > sentence.to) ranges.push(dimText.range(Math.max(line.from, sentence.to), line.to));
        }
      }
      if (line.to >= to || line.number === state.doc.lines) break;
    }
    return Decoration.set(ranges.filter(range => range.value === dimLine || range.from < range.to), true);
  }
}, { decorations: plugin => plugin.decorations });

// Keep the caret's line centred while writing, gliding there. Pointer selection stays put.
const reduced = matchMedia("(prefers-reduced-motion: reduce)");
let glide = 0;
export function glideToCaret(view) {
  cancelAnimationFrame(glide);
  const box = view.coordsAtPos(view.state.selection.main.head);
  if (!box) return;
  const delta = (box.top + box.bottom) / 2 - (covered.top + innerHeight) / 2;
  if (Math.abs(delta) < 1) return;
  if (reduced.matches || motion.typewriterMs <= 0) return scrollBy(0, delta);
  const began = performance.now();
  let done = 0;
  const step = now => {
    const t = Math.min(1, (now - began) / motion.typewriterMs), want = delta * (1 - (1 - t) ** 3);
    scrollBy(0, want - done);
    done = want;
    if (t < 1) glide = requestAnimationFrame(step);
  };
  glide = requestAnimationFrame(step);
}
const centered = ViewPlugin.fromClass(class {
  constructor(view) { this.line = view.state.doc.lineAt(view.state.selection.main.head).from; }
  update(update) {
    // An edit elsewhere (a box checked above) moves the caret's line without the caret leaving it.
    this.line = update.changes.mapPos(this.line, -1);
    if (!(update.docChanged || update.selectionSet) || update.transactions.some(tr => tr.isUserEvent("select.pointer")) || !update.state.selection.main.empty) return;
    // Centre the caret's line when it changes. Typing on the line, or letting it
    // wrap, keeps the line still: only moving to another line glides.
    const at = update.state.doc.lineAt(update.state.selection.main.head).from;
    if (at === this.line) return;
    this.line = at;
    requestAnimationFrame(() => glideToCaret(update.view));
  }
});

// Focus mode takes the side columns away and the page grows into their place.
// The room for text stays what it was, so nothing re-wraps: --held-room caps it
// (appearance.mjs). A narrower window still wins. Afterwards the cap stays until
// the page is no wider than it, or has stopped resizing because the window itself grew.
export function columnHold(main, root = document.documentElement) {
  let watch = null, timer = 0;
  const probe = document.createElement("div");
  probe.className = "roomprobe";
  const room = () => {
    main.append(probe);
    const { width } = probe.getBoundingClientRect();
    probe.remove();
    return width;
  };
  const stop = () => { watch?.disconnect(); watch = null; clearTimeout(timer); };
  const release = () => { stop(); root.style.removeProperty("--held-room"); };
  return on => {
    stop();
    const held = parseFloat(root.style.getPropertyValue("--held-room"));
    // Entered again while the side columns were still coming back: keep the first width.
    if (on) { if (!held) root.style.setProperty("--held-room", room() + "px"); return; }
    if (!held) return;
    if (room() <= held) return release();
    let width = main.clientWidth;
    watch = new ResizeObserver(() => {
      if (main.clientWidth === width) return;
      width = main.clientWidth;
      clearTimeout(timer);
      if (room() <= held) release(); else timer = setTimeout(release, motion.columnSettleMs);
    });
    watch.observe(main);
  };
}

export function focusModes() {
  const dim = new Compartment(), typewriter = new Compartment();
  return {
    extension: [hovered, dim.of(emphasis.of("off")), typewriter.of([]), dimming],
    effects: ({ emphasis: mode, typewriter: on }) => [dim.reconfigure(emphasis.of(mode)), typewriter.reconfigure(on ? centered : [])],
  };
}
