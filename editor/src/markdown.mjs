import { EditorState, StateEffect, StateField, findClusterBreak } from "@codemirror/state";
import { Decoration, EditorView, WidgetType } from "@codemirror/view";
import { invertedEffects } from "@codemirror/commands";
import { syntaxTree } from "@codemirror/language";
import { prefix, separators, mapSeparators } from "./structure.mjs";

const restore = StateEffect.define();
const endings = StateField.define({
  create: () => [],
  update(value, tr) {
    const saved = tr.effects.find(effect => effect.is(restore));
    return saved ? saved.value : tr.docChanged ? mapSeparators(value, tr) : value;
  },
});
export function preserveEndings(text) {
  return [endings.init(() => separators(text)), invertedEffects.of(tr =>
    tr.docChanged ? [restore.of(tr.startState.field(endings))] : [])];
}
export function markdownText(state) {
  const breaks = state.field(endings);
  let index = 0;
  return state.doc.toString().replace(/\n/g, () => breaks[index++]);
}

class Bullet extends WidgetType {
  toDOM() {
    const span = document.createElement("span");
    span.className = "bullet";
    span.textContent = "•";
    return span;
  }
}
const roles = { StrongEmphasis: "strong", Emphasis: "emphasis", InlineCode: "code" };
function render(state) {
  const marks = [], hidden = [], spans = [], blocks = new Map(), protectedRanges = [];
  const doc = state.doc;
  const metadata = /^\uFEFF?---\n[\s\S]*?\n(?:---|\.\.\.)(?=\n|$)/.exec(doc.toString());
  const end = metadata?.[0].length ?? 0;
  if (end) protectedRanges.push({ from: 0, to: end });
  function hide(from, to, widget) {
    hidden.push(Decoration.replace({ widget }).range(from, to));
  }
  syntaxTree(state).iterate({ enter(node) {
    const { from, to, name } = node;
    if (name === "Document") return;
    if (to <= end) return false;
    if (/^(FencedCode|CodeBlock|HTMLBlock|Link|Image|CommentBlock)$/.test(name)) {
      protectedRanges.push({ from, to });
      return false;
    }
    if (from < end) return;
    if (Object.hasOwn(roles, name)) {
      const first = node.node.firstChild, last = node.node.lastChild;
      if (!first || !last || first.to >= last.from) return;
      let start = first.to, end = last.from;
      // CommonMark removes one padding space on both sides of nonblank code.
      if (name === "InlineCode") {
        const literal = doc.sliceString(start, end);
        if (literal.startsWith(" ") && literal.endsWith(" ") && literal.trim()) {
          start++;
          end--;
        }
        protectedRanges.push({ from, to: to - 1, inline: true });
      }
      spans.push({ name, open: { from, to: start }, close: { from: end, to } });
      hide(from, start);
      hide(end, to);
      marks.push(Decoration.mark({ class: roles[name] }).range(start, end));
    }
    if (!["HeaderMark", "ListMark", "QuoteMark"].includes(name)) return;
    const line = doc.lineAt(from), block = prefix(line.text);
    if (!block || line.from + block.indent.length !== from || block.marker.length !== to - from) return;
    blocks.set(line.from, block);
    if (block.number) return;
    hide(from, to + 1, block.kind === "list" ? new Bullet() : undefined);
    const role = block.kind === "heading" && block.marker.length > 2 ? "subhead" : block.kind;
    marks.push(Decoration.line({ class: role }).range(line.from));
  }});
  return { decorations: Decoration.set([...marks, ...hidden], true),
    atomic: Decoration.set(hidden, true), spans, blocks, protectedRanges };
}

export const visual = StateField.define({
  create: render,
  update(value, tr) {
    return tr.docChanged || syntaxTree(tr.startState) !== syntaxTree(tr.state) ? render(tr.state) : value;
  },
  provide: field => [
    EditorView.decorations.from(field, value => value.decorations),
    // Native cut/paste and platform word/line deletion can cross one side
    // of a pair. Only repair a single replacement, never composition or undo.
    EditorState.transactionFilter.of(tr => {
      const state = tr.startState, range = state.selection.main;
      const deletion = tr.isUserEvent("delete.backward") || tr.isUserEvent("delete.forward") ||
        tr.isUserEvent("delete.selection");
      if (!tr.docChanged || tr.isUserEvent("input.type.compose") ||
          !(deletion || tr.isUserEvent("input.type") || tr.isUserEvent("input.paste") ||
            tr.isUserEvent("delete.cut"))) return tr;
      let repairs = [];
      tr.changes.iterChanges((from, to, _a, _b, inserted) => {
        if (deletion || (!range.empty && from === range.from && to === range.to)) {
          repairs = markerRepairs(state, from, to, !inserted.length);
        }
      });
      return repairs.length ? [tr, { changes: repairs }] : tr;
    }),
    EditorView.atomicRanges.of(view => view.state.field(field).atomic),
  ],
});
export function protectedAt(state, pos) {
  return state.field(visual).protectedRanges.some(r => r.from <= pos && pos <= r.to);
}
// Both ends of a selection can cross different pairs, including nested
// emphasis. Collect all stranded partners in original document coordinates.
function markerRepairs(state, from, to, removing) {
  const { spans } = state.field(visual);
  const extra = [];
  for (const { name, open, close } of spans) {
    // Removing the first or last word may leave a space against a marker,
    // making it literal. Keep that space outside emphasis. Code is literal.
    if (removing && name !== "InlineCode" && from >= open.to && to <= close.from) {
      if (to === close.from && from > open.to) {
        const left = state.sliceDoc(open.to, from);
        if (left.trimEnd() !== left) {
          extra.push({ from: open.to + left.trimEnd().length, insert: state.sliceDoc(close.from, close.to) }, close);
        }
      } else if (from === open.to && to < close.from) {
        const right = state.sliceDoc(to, close.from);
        if (right.trimStart() !== right) {
          extra.push(open, { from: close.from - right.trimStart().length, insert: state.sliceDoc(open.from, open.to) });
        }
      }
    }
    const coversOpen = from <= open.from && to >= open.to;
    const coversClose = from <= close.from && to >= close.to;
    const empties = removing && from <= open.to && to >= close.from;
    if (!coversOpen && (coversClose || empties) && from >= open.to) extra.push(open);
    if (!coversClose && (coversOpen || empties) && to <= close.from) extra.push(close);
  }
  return extra;
}

// Cross an invisible delimiter before deleting a grapheme. Remove both
// delimiters together when their entire content disappears.
export function boundaryDelete(state, backward) {
  const { spans, blocks } = state.field(visual);
  const range = state.selection.main;
  let { from, to } = range;
  const line = state.doc.lineAt(from);
  if (range.empty) {
    const block = blocks.get(line.from);
    if (backward && block && from === line.from + block.raw.length) {
      return { from: line.from, to: from };
    }
    if (!backward && block && from === line.from + block.indent.length) {
      from = to = line.from + block.raw.length;
    }
    for (const s of spans) {
      if (backward && from === s.close.to) from = to = s.close.from;
      if (!backward && from === s.open.from) from = to = s.open.to;
      if ((backward && from === s.open.to) || (!backward && from === s.close.from)) {
        from = to = backward ? s.open.from : s.close.to;
      }
    }
    const next = line.from + findClusterBreak(line.text, from - line.from, !backward);
    if (next === from) return from === range.from ? null : false;
    if (backward) from = next;
    else to = next;
  }
  const extra = markerRepairs(state, from, to, true);
  if (extra.length) return [...extra, { from, to }].sort((a, b) => a.from - b.from);
  return from === range.from && to === range.to ? null : { from, to };
}
