import { EditorState, Compartment, Transaction } from "@codemirror/state";
import { EditorView, drawSelection, keymap } from "@codemirror/view";
import { history, historyKeymap, defaultKeymap, isolateHistory, undo, redo } from "@codemirror/commands";
import { markdown } from "@codemirror/lang-markdown";
import { commands, blockChange, inlineChange } from "./format.mjs";
import { structureEdit } from "./structure.mjs";
import { visual, spanAt, boundaryDelete, protectedAt, preserveEndings } from "./markdown.mjs";
import { controls } from "./controls.mjs";
import { caretMotion } from "./interaction.mjs";

const sample = `# At the water’s edge

The morning ferry slipped out before the fog lifted. By the time I reached the pier, only a **thin line of white** marked its path.

> The tide keeps a different clock.

## A walk along the shore

- Follow the old railway path
- Find the steps down to the beach
- Take a pencil and a small notebook

The first word I wrote was *stillness*. Then the gulls arrived.

## Field notes

At low tide, a whole second landscape appears. The rocks are slick and dark, the pools bright as little mirrors.

Try a new line below. Type / for commands or select a few words to format them.

`;
// CodeMirror can import dropped files with FileReader. This practice note
// accepts text editing only, even when the drop is outside the editor.
window.addEventListener("drop", event => {
  if (!event.dataTransfer?.files.length) return;
  event.preventDefault();
  event.stopPropagation();
}, true);

const surface = document.getElementById("editor");
const presentation = new Compartment(), cursor = new Compartment();
const reduced = matchMedia("(prefers-reduced-motion: reduce)");
const touch = matchMedia("(any-pointer: coarse)");
const cursorExtension = () => reduced.matches || touch.matches ? [] : drawSelection();
let raw = false, pending = null, frame = 0, ui, slashStart = null;
let painted, animation, moved = false;
const main = () => view.state.selection.main;

function dispatch(spec) {
  view.dispatch({ ...spec, annotations: isolateHistory.of("full"), userEvent: "input",
    scrollIntoView: true });
}

function run(command, slash) {
  if (raw || view.composing) return false;
  const { state } = view;
  const range = main(), line = state.doc.lineAt(range.from);
  const span = spanAt(state, command, range.from);
  if (protectedAt(state, range.from) && !span) return false;
  if (command.marker) {
    if (slash || (range.empty && !span)) {
      pending = pending === command ? null : command;
      if (slash) dispatch({ changes: slash, selection: { anchor: slash.from } });
      refresh();
      return true;
    }
    pending = null;
    const spec = inlineChange(command, range, state.sliceDoc(range.from, range.to), span, state.doc);
    if (!spec) return false;
    dispatch(spec);
  } else {
    pending = null;
    const changes = [];
    for (let n = line.number; n <= state.doc.lines; n++) {
      const current = state.doc.line(n);
      if (n !== line.number && current.from >= range.to) break;
      if (!protectedAt(state, current.from)) changes.push(blockChange(current, command, slash));
    }
    if (!changes.length) return false;
    dispatch({ changes, selection: range.empty ?
      { anchor: changes[0].from + changes[0].insert.length +
        Math.max(0, range.head - changes[0].to) } : undefined });
  }
  return true;
}

function edit(key) {
  if (raw || view.composing) return false;
  const { state } = view, range = main(), line = state.doc.lineAt(range.head);
  if (range.empty && state.field(visual).blocks.has(line.from)) {
    const change = structureEdit(line, range.head, key);
    if (change) {
      dispatch({ changes: change, selection: { anchor: change.from + change.insert.length } });
      return true;
    }
  }
  if (key === "Enter") return false;
  const changes = boundaryDelete(state, key === "Backspace");
  if (changes === null) return false;
  if (changes) view.dispatch({ changes, userEvent: "delete", scrollIntoView: true });
  return true;
}

function update(update) {
  if (!ui) return;
  const { state, startState } = update;
  if (update.selectionSet || update.docChanged) ui.selectionChanged();
  if (raw && (update.docChanged || update.selectionSet)) pending = null;
  if (!raw && !update.view.composing && (update.docChanged || update.selectionSet)) {
    const range = state.selection.main;
    const line = state.doc.lineAt(range.head);
    const previous = startState.doc.lineAt(startState.selection.main.head);
    if (update.docChanged && line.text === "/" && !previous.length && range.head === line.to &&
        update.transactions.some(tr => tr.isUserEvent("input.type"))) slashStart = line.from;
    if (slashStart !== null) {
      const valid = update.docChanged && line.from === slashStart && range.empty &&
        range.head === line.to && line.text.startsWith("/");
      ui.slash(line.text, { emptyParagraph: valid, code: protectedAt(state, range.head) },
        { from: line.from, to: line.to });
      if (!valid) slashStart = null;
    }
    if (update.transactions.some(tr => tr.isUserEvent("select") || tr.isUserEvent("undo"))) pending = null;
  }
  moved ||= update.viewportChanged && !update.docChanged;
  refresh();
}

// Markdown emphasis cannot end in whitespace. While a toggle is on,
// keep spaces outside the closing marker until the next word arrives.
function styledInput(v, from, to, text) {
  if (raw || v.composing || from !== to || !text) return false;
  const state = v.state;
  const trailing = state.field(visual).spans.find(s => s.close.from === from);
  if (trailing && !text.trim() && trailing.name !== "InlineCode") {
    pending = commands.find(c => c.node === trailing.name);
    const after = trailing.close.to;
    v.dispatch({ changes: { from: after, insert: text },
      selection: { anchor: after + text.length }, userEvent: "input.type", scrollIntoView: true });
    return true;
  }
  if (!pending || !text.trim()) return false;
  const line = state.doc.lineAt(from);
  const spaces = line.text.slice(0, from - line.from).match(/[ \t]+$/)?.[0];
  const previous = spaces && state.field(visual).spans.find(s =>
    s.name === pending.node && s.close.to === from - spaces.length);
  const marker = previous ? state.sliceDoc(previous.close.from, previous.close.to) : pending.marker;
  const start = previous ? previous.close.from : from;
  const content = (previous ? spaces : marker) + text;
  pending = null;
  v.dispatch({ changes: { from: start, to, insert: content + marker },
    selection: { anchor: start + content.length },
    annotations: Transaction.userEvent.of("input.type"), scrollIntoView: true });
  return true;
}

const view = new EditorView({
  parent: surface,
  state: EditorState.create({ doc: sample, extensions: [
    history(), markdown({ addKeymap: false }), preserveEndings(sample),
    presentation.of(visual), cursor.of(cursorExtension()), EditorView.lineWrapping,
    EditorView.contentAttributes.of({ "aria-label": "Practice note", spellcheck: "true" }),
    EditorView.updateListener.of(update),
    EditorView.inputHandler.of(styledInput),
    keymap.of([
      ...commands.filter(c => c.key).map(c => ({ key: c.key, run: () => run(c) })),
      ...["Enter", "Backspace", "Delete"].map(key => ({ key, run: () => edit(key) })),
      { key: "Mod-/", run: () => { document.getElementById("commands").click(); return true; } },
      ...historyKeymap, ...defaultKeymap,
    ]),
  ] }),
});

function refresh() {
  if (frame) return;
  frame = requestAnimationFrame(() => {
    frame = 0;
    const range = main(), { state } = view;
    const a = view.coordsAtPos(range.from), b = view.coordsAtPos(range.to);
    const selection = a && b && { top: a.top, bottom: b.bottom,
      left: Math.min(a.left, b.left), right: Math.max(a.right, b.right) };
    const block = !raw && state.field(visual).blocks.get(state.doc.lineAt(range.head).from);
    ui.position({ selection, empty: range.empty, focused: view.hasFocus,
      active: c => !raw && (pending === c || spanAt(state, c, range.head) || (block && (block.raw === c.block || (block.number && c.block === "1. ") || (block.kind === "heading" && c.block === "## ")))),
      enabled: c => !raw && (protectedAt(state, range.head) ? !!spanAt(state, c, range.head) :
        c.block !== "" || !!block),
    });
    const caret = view.dom.querySelector(".cm-cursor-primary");
    if (caret && view.hasFocus && range.empty) {
      animation?.cancel();
      const rect = caret.getBoundingClientRect();
      const args = caretMotion(painted, rect, view.defaultLineHeight, {
        reduced: reduced.matches, composing: view.composing, viewportChanged: moved,
      });
      if (args) animation = caret.animate(...args);
      painted = rect;
    } else painted = null;
    moved = false;
  });
}

ui = controls({ commands, run, cancelSlash: () => { slashStart = null; }, focus: () => view.focus(), refresh,
  toggleSource(value) {
    const snapshot = view.scrollSnapshot();
    raw = value;
    slashStart = painted = null;
    surface.classList.toggle("raw", raw);
    view.dispatch({ effects: [presentation.reconfigure(raw ? [] : visual), snapshot] });
  },
});
for (const query of [touch, reduced]) query.addEventListener("change", () =>
  view.dispatch({ effects: cursor.reconfigure(cursorExtension()) }));
view.scrollDOM.addEventListener("scroll", () => { moved = true; refresh(); });
for (const [id, command] of Object.entries({ undo, redo })) {
  document.getElementById(id).onclick = () => {
    ui.dismiss();
    view.focus();
    command(view);
  };
}
if (!touch.matches) view.focus();
refresh();
