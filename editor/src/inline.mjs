import { markdownLanguage } from "@codemirror/lang-markdown";
import { element } from "./widgets.mjs";

// GFM without the sub/superscript and emoji extras that package bundles:
// those are not part of CommonMark or GFM, so they stay literal.
export const dialect = { remove: ["Subscript", "Superscript", "Emoji"] };
const parser = markdownLanguage.parser.configure(dialect);

const tags = { StrongEmphasis: "strong", Emphasis: "em", InlineCode: "code", Strikethrough: "s", Link: "a", Autolink: "a" };
const skip = /^(EmphasisMark|CodeMark|LinkMark|StrikethroughMark|URL|LinkTitle|HeaderMark|ListMark|QuoteMark|TaskMarker)$/;

// Visible pieces of one line or cell: [{ from, text, tags }].
export function inlinePieces(text) {
  const pieces = [], stack = [];
  const add = (from, to) => { if (from < to) pieces.push({ from, text: text.slice(from, to), tags: stack.map(entry => entry.tag) }); };
  let at = 0;
  parser.parse(text).iterate({
    enter(node) {
      const { name, from, to } = node;
      if (name === "Escape") { add(at, from); at = from + 1; return false; }
      if (name === "URL" && node.node.parent?.name !== "Link" && node.node.parent?.name !== "Image") return;
      if (skip.test(name)) { add(at, from); at = Math.max(at, to); return false; }
      if (tags[name]) { add(at, from); at = from; stack.push({ tag: tags[name], to }); }
    },
    leave(node) {
      if (tags[node.name]) { add(at, node.to); at = Math.max(at, node.to); stack.pop(); }
    },
  });
  add(at, text.length);
  return pieces;
}
export const plainText = text => inlinePieces(text).map(piece => piece.text).join("");

export function inlineNodes(text) {
  return inlinePieces(text).map(piece => piece.tags.reduceRight((child, tag) =>
    element(tag === "a" ? "span" : tag, tag === "a" ? { class: "link" } : tag === "code" ? { class: "code" } : {}, child), piece.text));
}
