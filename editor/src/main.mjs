import { EditorState, Compartment, Transaction } from "@codemirror/state";
import { EditorView, drawSelection, keymap } from "@codemirror/view";
import { history, historyKeymap, defaultKeymap, isolateHistory } from "@codemirror/commands";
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
    const spec = inlineChange(command, range, state.sliceDoc(range.from, range.to), span);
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

const view = new EditorView({
  parent: surface,
  state: EditorState.create({ doc: sample, extensions: [
    history(), markdown({ addKeymap: false }), preserveEndings(sample),
    presentation.of(visual), cursor.of(cursorExtension()), EditorView.lineWrapping,
    EditorView.contentAttributes.of({ "aria-label": "Practice note", spellcheck: "true" }),
    EditorView.updateListener.of(update),
    EditorView.inputHandler.of((v, from, to, text) => {
      if (!pending || raw || v.composing || from !== to || !text.trim()) return false;
      const marker = pending.marker;
      pending = null;
      v.dispatch({ changes: { from, to, insert: marker + text + marker },
        selection: { anchor: from + marker.length + text.length },
        annotations: Transaction.userEvent.of("input.type"), scrollIntoView: true });
      return true;
    }),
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
      active: c => !raw && (pending === c || spanAt(state, c, range.head) || block?.raw === c.block && !!block),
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

ui = controls({ commands, run, focus: () => view.focus(), refresh,
  toggleSource(value) {
    const snapshot = view.scrollSnapshot();
    raw = value;
    pending = slashStart = painted = null;
    surface.classList.toggle("raw", raw);
    view.dispatch({ effects: [presentation.reconfigure(raw ? [] : visual), snapshot] });
  },
});
for (const query of [touch, reduced]) query.addEventListener("change", () =>
  view.dispatch({ effects: cursor.reconfigure(cursorExtension()) }));
view.scrollDOM.addEventListener("scroll", () => { moved = true; refresh(); });
if (!touch.matches) view.focus();
refresh();
