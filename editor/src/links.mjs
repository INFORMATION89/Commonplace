import { visual } from "./markdown.mjs";
import { formatting } from "./format.mjs";
import { links as rules } from "./config.mjs";

// Accept ordinary web and mail addresses. Anything else, including script
// and file addresses, is never opened.
export function safeUrl(text) {
  const value = text.trim();
  if (!value || /[\s\u0000-\u001f]/.test(value)) return null;
  const candidate = /^[a-z][a-z\d+.-]*:/i.test(value) ? value
    : /^[^@/]+@[^@/]+\.[^@/]+$/.test(value) ? "mailto:" + value : "https://" + value;
  try {
    const url = new URL(candidate);
    if (!rules.schemes.includes(url.protocol)) return null;
    return url.protocol === "mailto:" || url.hostname.includes(".") || url.hostname === "localhost" ? candidate : null;
  } catch { return null; }
}
export const pastedUrl = text => /^(https?:\/\/|mailto:)\S+$/i.test(text.trim()) ? safeUrl(text) : null;

// One way to write an address, a label and a title into Markdown, for links,
// pictures and files alike.
export const destination = url => {
  const safe = url.replace(/&(?=#?\w+;)/g, "\\&").replace(/\\(?!&)/g, "\\\\");
  return /[()\s<>]/.test(safe) ? "<" + safe.replace(/[<>]/g, encodeURIComponent) + ">" : safe;
};
// A typed label may hold formatting, so only what would end it early is escaped.
export const label = text => text.replace(/[\r\n]+/g, " ").replace(/\\+(?=[[\]]|$)/g, run => run + run).replace(/[[\]]/g, "\\$&");
// Exactly what label() added comes off again.
export const unlabel = text => text.replace(/\\+(?=[[\]]|$)/g, run => run.slice(0, Math.floor(run.length / 2)));
export const quoted = text => text.replace(/[\r\n]+/g, " ").replace(/[\\"]/g, "\\$&");

export function linkAt(state, pos) {
  return state.field(visual, false)?.links.find(link => link.from <= pos && pos <= link.to) ?? null;
}
// What ⌘K starts with: the link under the caret, or the selected words.
export function linkDraft(state) {
  const range = state.selection.main, link = linkAt(state, range.head);
  if (link) return { from: link.from, to: link.to, text: unlabel(state.sliceDoc(link.labelFrom, link.labelTo)), url: link.url, existing: true, auto: !!link.auto };
  // Leave block markers and half-selected styles outside the link.
  const { from, to } = range.empty ? range : formatting(state).selection, text = state.sliceDoc(from, to);
  if (/\n/.test(text)) return null;
  return { from, to, text, url: pastedUrl(text) ?? "", existing: false };
}
export function linkChange(state, draft, text, address) {
  const url = safeUrl(address);
  if (!url) return null;
  const { from, to } = draft, link = draft.existing && linkAt(state, from);
  const current = state.sliceDoc(from, to);
  const shown = text.trim() || url;
  // Replace only what changed, so formatting inside the label survives.
  if (link && !link.auto) {
    const changes = [];
    if (shown !== draft.text) changes.push({ from: link.labelFrom, to: link.labelTo, insert: label(shown) });
    if (url !== link.url) {
      const title = link.title ? ` "${link.title}"` : "";
      changes.push({ from: link.labelTo, to: link.to, insert: "](" + destination(url) + title + ")" });
    }
    return { changes, selection: undefined };
  }
  const inside = !draft.existing && shown === draft.text.trim() ? current : label(shown);
  const insert = "[" + inside + "](" + destination(url) + ")";
  return { changes: { from, to, insert }, selection: { anchor: from + insert.length } };
}
export function unlink(state, link) {
  if (link.auto) {
    // A bare address links itself. An escaped separator looks the same to a
    // reader and is the portable way to keep it plain text.
    const text = state.sliceDoc(link.labelFrom, link.labelTo);
    return { from: link.from, to: link.to, insert: text.replace(/:(?=\/\/)|(?<=^mailto):|@|(?<=^www)\./, "\\$&") };
  }
  return [{ from: link.from, to: link.labelFrom }, { from: link.labelTo, to: link.to }];
}
