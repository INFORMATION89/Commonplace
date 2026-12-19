import { EditorState, Compartment } from "@codemirror/state";
import { history } from "@codemirror/commands";
import { markdown, markdownLanguage } from "@codemirror/lang-markdown";
import { dialect } from "../src/inline.mjs";
import { visual, preserveEndings } from "../src/markdown.mjs";
import { byId } from "../src/commands.mjs";

export const command = id => byId.get(id);
export function documentState(doc, anchor = 0, head = anchor, mode = new Compartment()) {
  return EditorState.create({ doc, selection: { anchor, head }, extensions: [
    markdown({ base: markdownLanguage, extensions: dialect }), history(), preserveEndings(doc), mode.of(visual),
  ] });
}
export const change = (state, changes) => state.update({ changes }).state.doc.toString();
