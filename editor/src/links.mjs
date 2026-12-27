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
// A domain on its own counts too, when it is plainly one: "www." or a known ending.
const bareDomain = /^(?:[a-z\d](?:[a-z\d-]*[a-z\d])?\.)+([a-z]{2,})(?::\d+)?(?:[/?#]\S*)?$/i;
export const pastedUrl = text => {
  const value = text.trim(), domain = bareDomain.exec(value);
  const address = /^(https?:\/\/|mailto:)\S+$/i.test(value) || (!!domain && (/^www\./i.test(value) || rules.pastedEndings.includes(domain[1].toLowerCase())));
  return address ? safeUrl(value) : null;
};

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

const decoded = text => { try { return decodeURIComponent(text); } catch { return text; } };
// An identifier no one reads: digits, long hex, or letters and digits run together.
const opaque = word => !/\p{L}/u.test(word) || /^[\da-f-]{8,}$/i.test(word) || (/^[A-Za-z\d]{10,}$/.test(word) && /\d/.test(word) && /[A-Za-z]/.test(word));
export const siteName = url => {
  try { const parsed = new URL(url); return parsed.protocol === "mailto:" ? decoded(parsed.pathname) : parsed.hostname.replace(/^www\./i, ""); }
  catch { return url; }
};
// The readable part of an address's path, or nothing when there is none.
export function pageName(url) {
  try {
    const parsed = new URL(url);
    if (parsed.protocol === "mailto:") return "";
    const last = decoded(parsed.pathname.split("/").filter(Boolean).at(-1) ?? "").replace(/\.(html?|php|aspx?|jsp)$/i, "");
    if (!last || /^(index|home|default)$/i.test(last) || opaque(last)) return "";
    const words = last.replace(/[-_+]+/g, " ").trim();
    return words.charAt(0).toLocaleUpperCase() + words.slice(1);
  } catch { return ""; }
}
// A page title often repeats the site at one end ("Page - GitHub"). The repeat
// goes only when it is plainly the address's own name.
function withoutSite(title, url) {
  let host;
  try { host = new URL(url).hostname.replace(/^www\./i, "").toLowerCase(); }
  catch { return title; }
  if (!host) return title;
  const names = [host, host.split(".").at(-2)].filter(Boolean);
  const isSite = part => names.includes(part.toLowerCase().replace(/\s+/g, ""));
  const parts = title.split(/( [-–—|·] )/);
  if (parts.length > 2 && isSite(parts.at(-1))) parts.splice(-2);
  if (parts.length > 2 && isSite(parts[0])) parts.splice(0, 2);
  return parts.join("");
}
// A short name made from the address alone, or from a title already on the
// clipboard, in the shape chosen as the default display. Queries never appear in
// it; the address itself is not changed.
export function readableLabel(url, title = "", display = "title") {
  let given = title.replace(/\s+/g, " ").trim();
  given = given && !/^[a-z]+:\S*$/i.test(given) ? withoutSite(given, url) : "";
  const site = siteName(url), name = given || pageName(url);
  if (display !== "title") {
    let parsed;
    try { parsed = new URL(url); } catch { return name || site; }
    if (parsed.protocol === "mailto:") return site;
    if (display === "address") return site + (parsed.pathname === "/" ? "" : decoded(parsed.pathname));
    return name ? site + " / " + name : site;
  }
  return name || site;
}
// The words of the one link on the clipboard that points at this address. The
// markup is only parsed, never shown, so nothing in it is fetched.
export function pastedTitle(data, url) {
  const html = data?.getData("text/html");
  if (!html || typeof DOMParser === "undefined") return "";
  const anchors = new DOMParser().parseFromString(html, "text/html").querySelectorAll("a[href]");
  return anchors.length === 1 && anchors[0].getAttribute("href") === url ? anchors[0].textContent : "";
}
// The caret sits where a link's address is being written.
export const openDestination = (state, pos) => /(\]\(|<)$/.test(state.sliceDoc(state.doc.lineAt(pos).from, pos));
// What hovering shows: the site first, then what follows it in the address.
export function addressParts(url) {
  const host = siteName(url);
  try {
    const parsed = new URL(url);
    if (parsed.protocol === "mailto:") return [host, ""];
    const rest = decoded(parsed.pathname + parsed.search + parsed.hash);
    return [host, rest === "/" ? "" : rest];
  } catch { return [host, ""]; }
}

export function linkAt(state, pos) {
  return state.field(visual, false)?.links.find(link => link.from <= pos && pos <= link.to) ?? null;
}
// The link that begins exactly here: linkAt() also answers with one that merely ends here.
export const linkFrom = (state, from) => state.field(visual, false)?.links.find(link => link.from === from) ?? null;
// What ⌘K starts with: the link under the caret, or the selected words.
export function linkDraft(state) {
  const range = state.selection.main;
  // Selected words beside a link are not that link.
  let link = linkAt(state, range.head);
  if (link && !range.empty && (range.to <= link.from || range.from >= link.to)) link = null;
  if (link) return { from: link.from, to: link.to, text: unlabel(state.sliceDoc(link.labelFrom, link.labelTo)), url: link.url, existing: true, auto: !!link.auto };
  // Leave block markers and half-selected styles outside the link.
  const { from, to } = range.empty ? range : formatting(state).selection, text = state.sliceDoc(from, to);
  if (/\n/.test(text)) return null;
  return { from, to, text, url: pastedUrl(text) ?? "", existing: false };
}
export function linkChange(state, draft, text, address) {
  const url = safeUrl(address);
  if (!url) return null;
  const { from, to } = draft, link = draft.existing && linkFrom(state, from);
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

// A mention is an ordinary link to a note's id (D-141). The id is untrusted text: only a UUID counts.
export const mentionId = url => /^commonplace:note\/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$/i.exec(url)?.[1].toLowerCase() ?? null;
// The title as the link's words. Marks that could end the label early or restyle it elsewhere are escaped too.
// The four task symbols are written as character references: as they are, a title holding one would be read as the
// date of the task line the mention sits in.
export const mention = (title, id) => `[${label(title).replace(/[&`<*_~$]/g, "\\$&")
  .replace(/[📅⏰🔁✅]/gu, symbol => `&#${symbol.codePointAt(0)};`)}](commonplace:note/${id})`;
// The words as a person reads them.
export const mentionWords = written => written.replace(/&#(128197|9200|128257|9989);|\\([!-/:-@[-`{-~])/g,
  (_, code, mark) => code ? String.fromCodePoint(+code) : mark);
// The `[[Name]]` links in some text. Embeds are not links to open.
export function* wikiLinks(text) {
  for (const found of text.matchAll(/(!?)\[\[([^\[\]|#^\n]+)(?:[#^][^\[\]|\n]*)?(?:\|[^\[\]\n]*)?\]\]/g)) {
    const name = found[2].trim();
    if (!found[1] && name) yield { name, from: found.index, to: found.index + found[0].length };
  }
}
