import { visibleLines } from "./text.mjs";
import { inlineNodes } from "./inline.mjs";
import { element } from "./widgets.mjs";

// The selection as readers see it, without Markdown characters.
function visibleSelection(state) {
  const { from, to } = state.selection.main;
  let lines = visibleLines(state), out = [], last = null;
  for (const line of lines) {
    let text = "";
    for (const piece of line.pieces) {
      const a = Math.max(from, piece.from), b = Math.min(to, piece.from + piece.length);
      if (a < b) text += line.text.slice(piece.at + a - piece.from, piece.at + b - piece.from);
    }
    if (!text) continue;
    const here = state.doc.lineAt(line.pieces[0].from).number;
    const sameRow = line.cell && last?.cell && line.cell.table === last.cell.table && line.cell.row === last.cell.row;
    if (last) out.push(sameRow ? "\t" : "\n".repeat(line.cell ? 1 : Math.min(2, Math.max(1, here - last.number))));
    out.push(text);
    last = { cell: line.cell, number: here };
  }
  return out.join("");
}

// Enough HTML for other apps to keep headings, emphasis and lists. Built
// with DOM nodes, so document text can never become markup.
function htmlSelection(state) {
  const { from, to } = state.selection.main, root = element("div");
  const first = state.doc.lineAt(from).number, last = state.doc.lineAt(to).number;
  if (first === last) root.append(...inlineNodes(state.sliceDoc(from, to)));
  else for (let n = first; n <= last; n++) {
    const line = state.doc.line(n), text = state.sliceDoc(Math.max(from, line.from), Math.min(to, line.to));
    if (!text.trim()) continue;
    const heading = /^(#{1,6})[ \t]+/.exec(text), item = /^[ \t]*(?:[-+*]|\d+[.)])[ \t]+(?:\[[ xX]\][ \t]+)?/.exec(text), quote = /^(?:>[ \t]?)+/.exec(text);
    const mark = heading ?? item ?? quote;
    root.append(element(heading ? "h" + heading[1].length : item ? "li" : quote ? "blockquote" : "p", {}, ...inlineNodes(text.slice(mark?.[0].length ?? 0))));
  }
  return root.innerHTML;
}

// Copy writes readable text for other apps. Within Commonplace the Markdown
// of that same copy is remembered, so nothing is lost on paste.
export class Clipboard {
  constructor() { this.last = null; }
  copy(event, state) {
    if (state.selection.main.empty || !event.clipboardData) return null;
    const { from, to } = state.selection.main, markdown = state.sliceDoc(from, to), plain = visibleSelection(state);
    event.clipboardData.setData("text/plain", plain || markdown);
    event.clipboardData.setData("text/html", htmlSelection(state));
    this.last = { plain: plain || markdown, markdown };
    event.preventDefault();
    return { from, to };
  }
  markdownFor(text) {
    const normal = value => value.replace(/\r\n?/g, "\n");
    return this.last && normal(text) === normal(this.last.plain) ? this.last.markdown : null;
  }
}

// Lists that other apps copy without Markdown: plain text whose lines start with a bullet glyph (Preview and PDF viewers
// do this), or rich text with real list elements. Returns Markdown, or null when the text is not a list.
const glyph = /^([ \t]*)[•◦▪▫‣⁃·●○■□–—][ \t]+(\S.*)$/;
export function pastedList(data) {
  const text = data.getData("text/plain").replace(/\r\n?/g, "\n");
  const lines = text.split("\n").filter(line => line.trim());
  if (lines.length && lines.every(line => glyph.test(line))) {
    return lines.map(line => { const [, lead, rest] = glyph.exec(line); return " ".repeat(Math.floor(lead.replace(/\t/g, "  ").length / 2) * 2) + "- " + rest.trim(); }).join("\n");
  }
  const html = data.getData("text/html");
  if (!html || /^\s*(?:[-*+]|\d+[.)])\s/m.test(text) || !/<li[\s>]/i.test(html)) return null;
  const doc = new DOMParser().parseFromString(html, "text/html"), out = [];
  const walk = (list, depth) => {
    let number = 1;
    for (const item of list.children) {
      if (item.tagName !== "LI") continue;
      const own = [...item.childNodes].filter(node => !/^(UL|OL)$/.test(node.nodeName)).map(node => node.textContent).join("").replace(/\s+/g, " ").trim();
      out.push("  ".repeat(depth) + (list.tagName === "OL" ? number++ + ". " : "- ") + own);
      for (const inner of item.children) if (/^(UL|OL)$/.test(inner.tagName)) walk(inner, depth + 1);
    }
  };
  for (const list of doc.body.querySelectorAll("ul, ol")) if (!list.parentElement.closest("li")) walk(list, 0);
  return out.length && out.every(line => line.trim().length > 2) ? out.join("\n") : null;
}
