import { EditorState, Compartment, Transaction } from "@codemirror/state";
import { Direction, EditorView, drawSelection, keymap } from "@codemirror/view";
import { history, historyKeymap, standardKeymap, deleteGroupBackward, isolateHistory, undo, redo } from "@codemirror/commands";
import { markdown } from "@codemirror/lang-markdown";
import { commands, blockChange, formatting, toggleInline } from "./format.mjs";
import { structureEdit } from "./structure.mjs";
import { visual, boundaryDelete, protectedAt, preserveEndings } from "./markdown.mjs";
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
let pending = null, frame = 0, ui, slashStart = null;
let painted, animation, moved = false;
const main = () => view.state.selection.main;
const sourceMode = state => !state.field(visual, false);

function dispatch(spec) {
  view.dispatch({ ...spec, annotations: isolateHistory.of("full"), userEvent: "input",
    scrollIntoView: true });
}

function run(command, slash) {
  if (sourceMode(view.state) || view.composing) return false;
  const { state } = view;
  const range = main(), context = formatting(state);
  const { enabled, active, span } = context.status(command);
  if (!enabled && !(slash && command.block === "")) return false;
  if (command.marker) {
    if (slash || (range.empty && !span)) {
      pending = pending === command ? null : command;
      if (slash) dispatch({ changes: slash, selection: { anchor: slash.from } });
      refresh();
      return true;
    }
    pending = null;
    const spec = toggleInline(state, command, context);
    if (!spec) return false;
    const tr = state.update(spec, { annotations: isolateHistory.of("full"),
      userEvent: "input", scrollIntoView: true });
    // Refuse delimiter collisions that Markdown cannot parse as requested.
    if (tr.docChanged && formatting(tr.state).status(command).active !== (active !== true)) return false;
    view.dispatch(tr);
  } else {
    pending = null;
    const changes = context.lines.map(({ line, block }) =>
      blockChange(line, command, slash, block ?? null, active === true));
    dispatch({ changes, selection: range.empty ?
      { anchor: changes[0].from + changes[0].insert.length +
        Math.max(0, range.head - changes[0].to) } : undefined });
  }
  return true;
}

function edit(key) {
  if (sourceMode(view.state) || view.composing) return false;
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

// A replacement is an atomic stop for CodeMirror. When extending across
// hidden syntax alone, include the next visible grapheme in the same step.
function extendAcrossMarker(right) {
  const range = main(), { state } = view;
  if (sourceMode(state) || view.composing) return false;
  const forward = right === (view.textDirectionAt(range.head) === Direction.LTR);
  const { atomic } = state.field(visual);
  let current = range;
  while (true) {
    const next = view.moveByChar(current, forward);
    const low = Math.min(current.head, next.head), high = Math.max(current.head, next.head);
    if (next.head === current.head || next.head === range.head) return false;
    let hidden = false;
    atomic.between(low, high, (from, to, decoration) => {
      if (from === low && to === high && !decoration.spec.widget) hidden = true;
    });
    if (!hidden) {
      if (current === range) return false;
      view.dispatch({ selection: { anchor: range.empty ? current.head : range.anchor, head: next.head },
        scrollIntoView: true, userEvent: "select" });
      return true;
    }
    current = next;
  }
}

// Word deletion should reach the word, even just after a closing marker.
// Leave word boundaries and platform conventions to CodeMirror.
function deleteStyledWord(view) {
  const range = main();
  if (!range.empty || sourceMode(view.state) || view.composing) return false;
  let head = range.head;
  for (const { close } of view.state.field(visual).spans) {
    if (close.to === head) head = close.from;
  }
  if (head === range.head) return false;
  view.dispatch({ selection: { anchor: head } });
  return deleteGroupBackward(view);
}

function update(update) {
  if (!ui) return;
  const { state, startState } = update;
  const raw = sourceMode(state);
  if (update.transactions.some(tr => tr.isUserEvent("select.pointer")) ||
      update.geometryChanged || !state.selection.main.empty || update.view.composing) {
    animation?.cancel();
    painted = null;
  }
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
  if (sourceMode(v.state) || v.composing || from !== to || !text) return false;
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
    history(),
    // A word or line deletion must undo independently of the preceding typing.
    EditorState.transactionExtender.of(tr => {
      if (!tr.isUserEvent("delete") || tr.startState.doc.length - tr.newDoc.length <= 1) return null;
      return { annotations: isolateHistory.of("full") };
    }),
    markdown({ addKeymap: false }), preserveEndings(sample),
    presentation.of(visual), cursor.of(cursorExtension()), EditorView.lineWrapping,
    EditorView.contentAttributes.of({ "aria-label": "Practice note", spellcheck: "true" }),
    EditorView.updateListener.of(update),
    EditorView.inputHandler.of(styledInput),
    keymap.of([
      ...commands.filter(c => c.key).map(c => ({ key: c.key, run: () => run(c) || !sourceMode(view.state) })),
      ...["Enter", "Backspace", "Delete"].map(key => ({ key, run: () => edit(key) })),
      { key: "Mod-/", run: () => { document.getElementById("commands").click(); return true; } },
      { key: "Shift-ArrowRight", run: () => extendAcrossMarker(true) },
      { key: "Shift-ArrowLeft", run: () => extendAcrossMarker(false) },
      { key: "Mod-Backspace", mac: "Alt-Backspace", run: deleteStyledWord },
      ...historyKeymap, ...standardKeymap,
    ]),
  ] }),
});

function refresh() {
  if (frame) return;
  frame = requestAnimationFrame(() => {
    frame = 0;
    const range = main(), { state } = view;
    const a = view.coordsAtPos(range.from, 1), b = view.coordsAtPos(range.to, range.empty ? 1 : -1);
    const selection = a && b && { top: a.top, bottom: b.bottom,
      left: Math.min(a.left, b.left), right: Math.max(a.right, b.right) };
    const context = sourceMode(state) ? null : formatting(state);
    ui.position({ selection, empty: range.empty, focused: view.hasFocus, source: !context,
      active: c => pending === c || context?.status(c).active,
      enabled: c => context?.status(c).enabled,
    });
    const caret = view.dom.querySelector(".cm-cursor");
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

ui = controls({ commands, run,
  available: () => {
    const context = formatting(view.state);
    return commands.filter(c => context.status(c).enabled);
  },
  cancelSlash: () => { slashStart = null; }, focus: () => view.focus(), refresh,
  toggleSource() {
    const value = !sourceMode(view.state);
    const snapshot = view.scrollSnapshot();
    slashStart = painted = pending = null;
    surface.classList.toggle("raw", value);
    view.dispatch({ effects: [presentation.reconfigure(value ? [] : visual), snapshot] });
    return sourceMode(view.state);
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
