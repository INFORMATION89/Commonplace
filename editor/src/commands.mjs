// The semantic command catalogue. Menus, toolbars, the Aa popover, slash
// search, tooltips and shortcut settings on every platform read this list.
// Behaviour is attached by id in editor.mjs; this file has no editor imports.
//
// keys: [Apple, others]. null means deliberately unassigned.
const c = (id, label, category, keys = null, extra = {}) =>
  Object.freeze({ id, label, category, keys: Array.isArray(keys) ? keys : [keys, keys], aliases: [], ...extra });

export const commands = Object.freeze([
  c("bold", "Bold", "Format", "Mod-b", { aliases: ["strong"], node: "StrongEmphasis", marker: "**" }),
  c("italic", "Italic", "Format", "Mod-i", { aliases: ["emphasis", "italics"], node: "Emphasis", marker: "*" }),
  c("strikethrough", "Strikethrough", "Format", "Mod-Shift-x", { aliases: ["strike", "crossed out"], node: "Strikethrough", marker: "~~" }),
  c("code", "Inline Code", "Format", "Mod-Shift-m", { aliases: ["monospace", "snippet"], node: "InlineCode", marker: "`" }),
  c("link", "Link…", "Format", "Mod-Shift-k", { aliases: ["url", "hyperlink", "web address"] }),
  c("paragraph", "Body", "Paragraph", "Mod-Alt-0", { aliases: ["paragraph", "plain", "normal", "text"], block: "" }),
  ...[1, 2, 3, 4, 5, 6].map(n => c("heading" + n, "Heading " + n, "Paragraph", "Mod-Alt-" + n,
    { aliases: ["h" + n, "header " + n, ...(n === 1 ? ["title"] : n === 2 ? ["subtitle"] : [])], block: "#".repeat(n) + " " })),
  c("bullet", "Bulleted List", "Paragraph", "Mod-Shift-8", { aliases: ["unordered", "bullets", "list"], block: "- " }),
  c("number", "Numbered List", "Paragraph", "Mod-Shift-7", { aliases: ["ordered", "numbers"], block: "1. " }),
  // A checklist line in Tasks (D-123). Listed before Checklist, so "task" finds it first.
  c("newTask", "Task", "Insert", null, { insert: true }),
  c("task", "Checklist", "Paragraph", "Mod-Shift-l", { aliases: ["todo", "to-do", "task", "checkbox"], block: "- [ ] " }),
  c("quote", "Block Quote", "Paragraph", "Mod-Shift-.", { aliases: ["quotation", "citation"], block: "> " }),
  c("toggleTask", "Check or Uncheck", "Paragraph", "Mod-Shift-u", { aliases: ["done", "complete"] }),
  // Its title follows the line: "Remove from Tasks" where `active`.
  c("tasksTag", "Add to Tasks", "Task"),
  c("indent", "Increase List Level", "Paragraph", "Mod-]", { aliases: ["indent", "nest"] }),
  c("outdent", "Decrease List Level", "Paragraph", "Mod-[", { aliases: ["outdent", "unindent"] }),
  c("table", "Table", "Insert", "Mod-Alt-t", { aliases: ["grid", "columns"], insert: true }),
  c("codeBlock", "Code Block", "Insert", "Mod-Alt-c", { aliases: ["fence", "program", "snippet"], insert: true }),
  c("divider", "Divider", "Insert", null, { aliases: ["horizontal rule", "line", "separator"], insert: true }),
  c("mention", "Note Mention…", "Insert", undefined, { insert: true }),
  c("attachment", "Attach File…", "Insert", "Mod-Shift-a", { aliases: ["file", "document", "image", "picture", "photo"], insert: true }),
  // The ids stay (the bridge uses them); the titles are what a person reads.
  ...[["Above", "row", "Above"], ["Below", "row", "Below"], ["Before", "column", "Left"], ["After", "column", "Right"]].map(([where, what, side]) =>
    c("table." + what + where, "Insert " + (what === "row" ? "Row " : "Column ") + side, "Table")),
  c("table.rowUp", "Move Row Up", "Table"), c("table.rowDown", "Move Row Down", "Table"),
  c("table.columnLeft", "Move Column Left", "Table"), c("table.columnRight", "Move Column Right", "Table"),
  c("table.alignLeft", "Align Column Left", "Table"), c("table.alignCenter", "Center Column", "Table"),
  c("table.alignRight", "Align Column Right", "Table"),
  c("table.deleteRow", "Delete Row", "Table"), c("table.deleteColumn", "Delete Column", "Table"),
  c("table.delete", "Delete Table", "Table"),
  // The keyboard way into the grips' menu; it holds every line action.
  c("table.rowMenu", "Row Actions…", "Table", null, { aliases: ["row menu", "grip", "header", "duplicate", "clear"] }),
  c("table.columnMenu", "Column Actions…", "Table", null, { aliases: ["column menu", "grip", "header", "duplicate", "clear"] }),
  c("undo", "Undo", "Edit", "Mod-z"), c("redo", "Redo", "Edit", ["Mod-Shift-z", "Mod-y"]),
  // Command-Shift arrows move the block, as in Notion; Option-Shift still extends the text selection.
  c("moveUp", "Move Up", "Edit", ["Mod-Shift-ArrowUp", "Alt-ArrowUp"], { aliases: ["move paragraph up", "move item up"] }),
  c("moveDown", "Move Down", "Edit", ["Mod-Shift-ArrowDown", "Alt-ArrowDown"], { aliases: ["move paragraph down", "move item down"] }),
  // The keyboard route to what the block handle carries, for those who do not drag.
  c("selectBlock", "Select Block", "Edit", null, { aliases: ["select paragraph", "select section", "select item"] }),
  c("pastePlain", "Paste and Match Style", "Edit", ["Mod-Alt-Shift-v", "Mod-Shift-v"], { aliases: ["paste plain"] }),
  c("pasteMarkdown", "Paste as Markdown", "Edit"),
  c("copyMarkdown", "Copy as Markdown", "Edit", "Mod-Alt-Shift-c"),
  c("upperCase", "Make Upper Case", "Edit", null, { aliases: ["capitals", "transform"] }),
  c("lowerCase", "Make Lower Case", "Edit", null, { aliases: ["transform"] }),
  c("capitalize", "Capitalize", "Edit", null, { aliases: ["title case", "transform"] }),
  c("find", "Find in Note", "Find", "Mod-f", { aliases: ["search"] }),
  c("replace", "Find and Replace", "Find", ["Mod-Alt-f", "Mod-h"]),
  c("findNext", "Find Next", "Find", "Mod-g"), c("findPrevious", "Find Previous", "Find", "Mod-Shift-g"),
  c("findSelection", "Use Selection for Find", "Find", "Mod-e"),
  c("commands", "Find Command…", "View", "Mod-k", { aliases: ["palette", "actions"] }),
  c("outline", "Show Outline", "View", "Mod-Alt-o", { aliases: ["headings", "contents"] }),
  c("info", "Show Info", "View", null, { aliases: ["statistics", "word count", "characters"] }),
  c("appearance", "Show Appearance", "View", "Mod-Alt-a", { aliases: ["fonts", "typography", "colors", "palette"] }),
  c("notelist", "Show or Hide Note List", "View", "Mod-Alt-l", { aliases: ["notes", "list", "column"] }),
  c("inspector", "Show or Hide Inspector", "View", "Mod-Alt-i", { aliases: ["sidebar", "panel"] }),
  c("source", "Edit Markdown Source", "View", "Mod-Alt-u", { aliases: ["raw", "markdown"] }),
  c("fold", "Fold or Unfold Heading", "View", "Mod-Alt-.", { aliases: ["collapse", "expand"] }),
  c("foldAll", "Fold All Headings", "View", null, { aliases: ["collapse all"] }),
  c("unfoldAll", "Unfold All Headings", "View", null, { aliases: ["expand all"] }),
  c("codeLines", "Code Line Numbers", "View"),
  c("pictureForm", "Show as File or Picture", "View", null, { aliases: ["card", "attachment"] }),
  c("imageSize", "Image Size…", "View", null, { aliases: ["resize", "width", "percent"] }),
  c("focus.chrome", "Focus Mode", "Focus", null, { aliases: ["distraction free", "full focus"] }),
  c("focus.paragraph", "Emphasize Paragraph", "Focus", null, { aliases: ["dim"] }),
  c("focus.sentence", "Emphasize Sentence", "Focus", null, { aliases: ["dim"] }),
  c("focus.typewriter", "Typewriter Scrolling", "Focus", null, { aliases: ["center line"] }),
  c("focus.off", "Turn Off Focus", "Focus", null, { aliases: ["exit focus"] }),
]);
export const byId = new Map(commands.map(command => [command.id, command]));

// --- Fuzzy matching shared by command search, slash search and settings ---

// Optimal string alignment distance, abandoned once it exceeds the limit.
// With prefix, trailing characters of the term are free.
export function editDistance(a, b, limit, prefix = false) {
  if (a.length - b.length > limit || (!prefix && b.length - a.length > limit)) return Infinity;
  let before = [], row = Array.from({ length: b.length + 1 }, (_, i) => i);
  for (let i = 1; i <= a.length; i++) {
    const next = [i];
    let low = i;
    for (let j = 1; j <= b.length; j++) {
      const swap = i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1] ? before[j - 2] + 1 : Infinity;
      next[j] = Math.min(row[j] + 1, next[j - 1] + 1, row[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1), swap);
      low = Math.min(low, next[j]);
    }
    if (low > limit) return Infinity;
    before = row;
    row = next;
  }
  const best = prefix ? Math.min(...row) : row[b.length];
  return best <= limit ? best : Infinity;
}

// Exact name or alias, prefix, word prefix, substring, then one typing slip.
export function matchingCommands(input, list = commands) {
  const query = input.trim().toLowerCase();
  if (!query) return [...list];
  const words = query.split(/\s+/);
  const score = term => {
    if (term === query) return 0;
    if (term.startsWith(query)) return 1;
    const parts = term.split(/[\s-]+/);
    if (words.every(word => parts.some(part => part.startsWith(word)))) return 2;
    if (query.length > 1 && term.includes(query)) return 3;
    if (query.length >= 3 && words.every(word => parts.some(part =>
      part.startsWith(word) || word.length >= 3 && editDistance(word, part, 1, true) <= 1))) return 4;
    return Infinity;
  };
  return list.map(command => ({ command, rank: Math.min(...[command.label.toLowerCase().replace("…", ""), ...command.aliases].map(score)) }))
    .filter(hit => hit.rank < Infinity).sort((a, b) => a.rank - b.rank).map(hit => hit.command);
}
