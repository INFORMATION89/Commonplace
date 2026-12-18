import { Compartment, EditorState, Facet } from "@codemirror/state";
import { Decoration, EditorView, ViewPlugin } from "@codemirror/view";
import { motion } from "./config.mjs";

// Presentation only. Nothing here changes text, selection or undo.
const emphasis = Facet.define({ combine: values => values[0] ?? "off" });
const sentences = new Intl.Segmenter(undefined, { granularity: "sentence" });
const dimLine = Decoration.line({ class: "dim" }), dimText = Decoration.mark({ class: "dim" });

function activeRange(state, mode) {
  const { doc } = state, { from, to } = state.selection.main;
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

const dimming = ViewPlugin.fromClass(class {
  constructor(view) { this.decorations = this.build(view); }
  update(update) {
    if (update.docChanged || update.selectionSet || update.viewportChanged || update.startState.facet(emphasis) !== update.state.facet(emphasis))
      this.decorations = this.build(update.view);
  }
  build({ state, visibleRanges }) {
    const mode = state.facet(emphasis);
    if (mode === "off") return Decoration.none;
    const { paragraph, sentence } = activeRange(state, mode), ranges = [];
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
  const delta = (box.top + box.bottom) / 2 - innerHeight / 2;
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
  update(update) {
    if (!(update.docChanged || update.selectionSet) || update.transactions.some(tr => tr.isUserEvent("select.pointer")) || !update.state.selection.main.empty) return;
    requestAnimationFrame(() => glideToCaret(update.view));
  }
});

export function focusModes() {
  const dim = new Compartment(), typewriter = new Compartment();
  return {
    extension: [dim.of(emphasis.of("off")), typewriter.of([]), dimming],
    effects: ({ emphasis: mode, typewriter: on }) => [dim.reconfigure(emphasis.of(mode)), typewriter.reconfigure(on ? centered : [])],
  };
}
