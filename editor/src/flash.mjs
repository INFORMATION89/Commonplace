// A line marked for a moment, after the app asked to show it.
import { StateEffect, StateField } from "@codemirror/state";
import { Decoration, EditorView } from "@codemirror/view";

export const flashLine = StateEffect.define();
export const flashField = StateField.define({
  create: () => Decoration.none,
  update(marks, tr) {
    marks = marks.map(tr.changes);
    for (const effect of tr.effects) if (effect.is(flashLine)) marks = effect.value === null ? Decoration.none : Decoration.set([Decoration.line({ class: "flash" }).range(effect.value)]);
    return marks;
  },
  provide: field => EditorView.decorations.from(field),
});
