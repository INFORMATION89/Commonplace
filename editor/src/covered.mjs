import { EditorSelection } from "@codemirror/state";
import { EditorView } from "@codemirror/view";

// The parts of the page the app's own toolbar and panels lie over, in CSS pixels
// (EDITOR_HOST.md, `covered`). A host that never says so keeps all three at zero.
export const covered = { top: 0, left: 0, right: 0 };

// True when something changed. writing.css lays the page out from the same numbers.
export function setCovered(value, root = globalThis.document?.documentElement) {
  let changed = false;
  for (const side of Object.keys(covered)) {
    const size = Number.isFinite(value?.[side]) && value[side] > 0 ? value[side] : 0;
    if (size === covered[side]) continue;
    covered[side] = size;
    root?.style.setProperty("--covered-" + side, size + "px");
    changed = true;
  }
  return changed;
}

// The caret, find results and jumps stay below the covered top.
export const clearOfCovered = EditorView.scrollMargins.of(() => covered.top ? { top: covered.top } : null);

// CodeMirror pages by the whole window when the window scrolls, which would pass
// over the covered lines. A page here is what can be seen, less one line.
const page = (forward, extend) => view => {
  if (!covered.top) return false;
  const height = Math.max(view.defaultLineHeight, innerHeight - covered.top - view.defaultLineHeight);
  const { selection } = view.state;
  view.dispatch({ scrollIntoView: true, userEvent: "select", selection: EditorSelection.create(selection.ranges.map(range => {
    if (!extend && !range.empty) return EditorSelection.cursor(forward ? range.to : range.from);
    const moved = view.moveVertically(range, forward, height);
    return extend ? EditorSelection.range(range.anchor, moved.head, moved.goalColumn) : moved;
  }), selection.mainIndex) });
  return true;
};
export const pageKeys = [
  { key: "PageUp", run: page(false, false), shift: page(false, true) },
  { key: "PageDown", run: page(true, false), shift: page(true, true) },
  { mac: "Ctrl-v", run: page(true, false) },
];
