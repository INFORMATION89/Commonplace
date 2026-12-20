import { MapMode, StateEffect, StateField } from "@codemirror/state";
import { EditorView, WidgetType } from "@codemirror/view";
import { invertedEffects } from "@codemirror/commands";
import { element, environment } from "./widgets.mjs";
import { inlineNodes } from "./inline.mjs";
import { placement, table as defaults } from "./config.mjs";

// --- Source model. Offsets are relative to the start of the table. ---

function splitRow(text, from) {
  const cells = [];
  let start = 0, index = /^[ \t]*\|?/.exec(text)[0].length;
  start = index;
  const open = text.slice(0, index).includes("|");
  let close = false;
  for (; index < text.length; index++) {
    if (text[index] === "\\") { index++; continue; }
    if (text[index] !== "|") continue;
    cells.push([start, index]);
    start = index + 1;
    close = true;
  }
  if (text.slice(start).trim() || !cells.length) { cells.push([start, text.length]); close = false; }
  return { from, to: from + text.length, text, open, close, cells: cells.map(([a, b]) => {
    const raw = text.slice(a, b), lead = raw.length - raw.trimStart().length;
    const body = raw.trim();
    // An empty cell keeps its insertion point after one padding space.
    const at = from + a + (body ? lead : Math.min(1, raw.length));
    return { from: at, to: at + body.length, text: body, start: from + a, end: from + b };
  }) };
}
const alignment = text => (text.startsWith(":") ? (text.endsWith(":") ? "center" : "left") : text.endsWith(":") ? "right" : null);

export function parseTable(source) {
  let at = 0;
  const lines = source.split("\n").map(text => { const row = splitRow(text, at); at += text.length + 1; return row; });
  if (lines.length < 2 || !lines[1].cells.every(cell => /^:?-+:?$/.test(cell.text))) return null;
  const [header, rule, ...body] = lines;
  return { header, rule, rows: [header, ...body], lines, columns: header.cells.length, align: rule.cells.map(cell => alignment(cell.text)) };
}

const escapeCell = text => text.replace(/\r\n?|\n/g, " ").replace(/\\?\|/g, "\\|").trim();
const rowText = cells => "| " + cells.join(" | ") + " |";
const ruleCell = align => (align === "left" ? ":--" : align === "right" ? "--:" : align === "center" ? ":-:" : "---");

export function newTable(rows = defaults.rows, columns = defaults.columns, values = []) {
  const line = row => rowText(Array.from({ length: columns }, (_, i) => escapeCell(values[row]?.[i] ?? "")));
  return [line(0), rowText(Array(columns).fill("---")), ...Array.from({ length: rows }, (_, i) => line(i + 1))].join("\n");
}

// Tab-separated text, as spreadsheets put on the clipboard.
export function parseTabular(text) {
  if (!text.includes("\t")) return null;
  const rows = [];
  let row = [], value = "", quoted = false;
  const source = text.replace(/\r\n?/g, "\n").replace(/\n$/, "");
  for (let i = 0; i <= source.length; i++) {
    const char = source[i];
    if (quoted) {
      if (char === undefined) return null;
      if (char === '"' && source[i + 1] === '"') { value += '"'; i++; }
      else if (char === '"') quoted = false;
      else value += char;
    } else if (char === '"' && !value) quoted = true;
    else if (char === "\t" || char === "\n" || char === undefined) {
      row.push(value);
      value = "";
      if (char !== "\t") { rows.push(row); row = []; }
    } else value += char;
  }
  const width = Math.max(...rows.map(cells => cells.length));
  if (rows.length * width > defaults.maxPaste) return null;
  return rows.map(cells => [...cells, ...Array(width - cells.length).fill("")]);
}

// Rewrite one row in the regular form. Only rows that change use this.
function rebuild(row, columns, edit) {
  const cells = row.cells.map(cell => cell.text);
  while (cells.length < columns) cells.push("");
  return { from: row.from, to: row.to, insert: rowText(edit(cells)) };
}
const move = (list, from, to) => { const next = [...list]; next.splice(to, 0, ...next.splice(from, 1)); return next; };

// Returns { changes, row, column } in table-relative offsets, or null when
// the action does not apply. Row 0 is the header.
export function tableEdit(source, action, row, column, value) {
  const model = parseTable(source);
  if (!model) return null;
  const { lines, rows, columns } = model;
  const columnWise = edit => lines.map((line, i) => rebuild(line, columns, cells => edit(cells, i)));
  const lineOf = index => index === 0 ? 0 : index + 1;
  const blank = rowText(Array(columns).fill(""));
  switch (action) {
    case "cell": {
      const cell = rows[row]?.cells[column];
      if (cell && !(cell.start === cell.end)) return { changes: [{ from: cell.from, to: cell.to, insert: value }], row, column };
      // The row is shorter than the header, or has no room between pipes.
      return { changes: [rebuild(rows[row], columns, cells => cells.with(column, value))], row, column };
    }
    case "rowAbove": case "rowBelow": {
      // A header is always first, so the new row starts the body.
      const at = row === 0 ? 1 : lineOf(action === "rowAbove" ? row - 1 : row);
      const after = lines[Math.max(1, at)];
      return { changes: [{ from: after.to, insert: "\n" + blank }], row: row === 0 ? 1 : action === "rowAbove" ? row : row + 1, column };
    }
    case "columnBefore": case "columnAfter": {
      const at = column + (action === "columnAfter");
      return { changes: columnWise((cells, i) => cells.toSpliced(at, 0, i === 1 ? "---" : "")), row, column: at };
    }
    case "rowUp": case "rowDown": {
      const other = row + (action === "rowUp" ? -1 : 1);
      if (row < 1 || other < 1 || other >= rows.length) return null;
      const [a, b] = [rows[Math.min(row, other)], rows[Math.max(row, other)]];
      return { changes: [{ from: a.from, to: b.to, insert: b.text + "\n" + a.text }], row: other, column };
    }
    case "columnLeft": case "columnRight": {
      const other = column + (action === "columnLeft" ? -1 : 1);
      if (other < 0 || other >= columns) return null;
      return { changes: columnWise(cells => move(cells, column, other)), row, column: other };
    }
    case "alignLeft": case "alignCenter": case "alignRight": {
      const wanted = action.slice(5).toLowerCase();
      const next = model.align[column] === wanted ? null : wanted;
      const cell = model.rule.cells[column];
      return cell ? { changes: [{ from: cell.from, to: cell.to, insert: ruleCell(next) }], row, column } : null;
    }
    case "rowTo": {
      // Move a body row to another place in the body: one change, so one undo step.
      const to = value;
      if (row < 1 || to < 1 || to >= rows.length || to === row) return null;
      const body = move(rows.slice(1).map(line => line.text), row - 1, to - 1);
      return { changes: [{ from: rows[1].from, to: rows.at(-1).to, insert: body.join("\n") }], row: to, column };
    }
    case "columnTo": {
      if (value < 0 || value >= columns || value === column) return null;
      return { changes: columnWise(cells => move(cells, column, value)), row, column: value };
    }
    case "duplicateRow": {
      // A header's copy starts the body, after the alignment line.
      const line = rows[row], at = row === 0 ? lines[1] : line;
      return { changes: [{ from: at.to, insert: "\n" + line.text }], row: row + 1, column };
    }
    case "duplicateColumn":
      return { changes: columnWise(cells => cells.toSpliced(column + 1, 0, cells[column] ?? "")), row, column: column + 1 };
    // Clearing empties each cell in place: no pipe or untouched cell is rewritten.
    case "clearRow": {
      const changes = rows[row].cells.filter(cell => cell.text).map(cell => ({ from: cell.start, to: cell.end, insert: " " }));
      return { changes, row, column };
    }
    case "clearColumn": {
      const changes = [];
      lines.forEach((line, i) => {
        const cell = i === 1 ? null : line.cells[column];
        if (cell?.text) changes.push({ from: cell.start, to: cell.end, insert: " " });
      });
      return { changes, row, column };
    }
    case "headerRow": {
      // The first row is the header in Markdown: swap the line with it.
      if (row < 1) return null;
      const header = rows[0], line = rows[row];
      return { changes: [{ from: header.from, to: header.to, insert: line.text }, { from: line.from, to: line.to, insert: header.text }], row: 0, column };
    }
    case "deleteRow": {
      // The header stays, and so does the last row: a table keeps one.
      if (row < 1 || rows.length <= 2) return null;
      const line = rows[row];
      return { changes: [{ from: line.from - 1, to: line.to }], row: Math.max(0, Math.min(row, rows.length - 2)), column };
    }
    case "deleteColumn":
      if (columns < 2) return null;
      return { changes: columnWise(cells => cells.toSpliced(column, 1)), row, column: Math.min(column, columns - 2) };
    case "paste": {
      const width = Math.max(columns, column + value[0].length), height = Math.max(rows.length, row + value.length);
      const changes = [];
      const fill = (cells, r) => {
        const next = [...cells, ...Array(Math.max(0, width - cells.length)).fill("")];
        value[r - row]?.forEach((text, i) => { next[column + i] = escapeCell(text); });
        return next;
      };
      lines.forEach((line, i) => {
        if (i === 1) { if (width > columns) changes.push(rebuild(line, columns, cells => [...cells, ...Array(width - columns).fill("---")])); }
        else {
          const r = i === 0 ? 0 : i - 1;
          if (width > columns || (r >= row && r < row + value.length)) changes.push(rebuild(line, columns, cells => fill(cells, r)));
        }
      });
      const added = Array.from({ length: height - rows.length }, (_, i) => "\n" + rowText(fill(Array(width).fill(""), rows.length + i)));
      if (added.length) changes.push({ from: source.length, insert: added.join("") });
      return { changes, row, column };
    }
  }
  return null;
}

// --- Cell looks: a row's or column's colour or header mark, kept beside the
// text (never in the Markdown), undone with the edits around it and lasting as
// long as this editing session. An entry sits at the start of a cell's text. ---

export const setCellLook = StateEffect.define();
export const cellLooks = StateField.define({
  create: () => new Map(),
  update(looks, tr) {
    for (const effect of tr.effects) if (effect.is(setCellLook)) {
      looks = new Map(looks);
      const { pos, look } = effect.value;
      if (look) looks.set(pos, look); else looks.delete(pos);
    }
    if (!tr.docChanged) return looks;
    // A look whose cell was rewritten away is dropped, never moved onto another cell.
    const moved = new Map();
    for (const [pos, look] of looks) {
      const at = tr.changes.mapPos(pos, 1, MapMode.TrackDel);
      if (at !== null) moved.set(at, look);
    }
    return moved;
  },
  provide: field => invertedEffects.of(tr => tr.effects.filter(effect => effect.is(setCellLook))
    .map(({ value: { pos } }) => setCellLook.of({ pos, look: tr.startState.field(field).get(pos) ?? null }))),
});
// Undo or a command can change a look without changing the table's text: draw again.
export const cellLooksRedraw = EditorView.updateListener.of(update => {
  if (update.startState.field(cellLooks) === update.state.field(cellLooks)) return;
  queueMicrotask(() => { for (const wrap of update.view.contentDOM.querySelectorAll(".tablewrap")) wrap.widgetFill?.(); });
});

// --- Widget. The focused cell hosts a small editor over the same source. ---

export class TableWidget extends WidgetType {
  constructor(source) { super(); this.source = source; }
  eq(other) { return other.source === this.source; }
  get estimatedHeight() { return this.source.split("\n").length * 36; }
  toDOM(view) {
    const body = element("table", {});
    const dom = element("div", { class: "tablewrap" }, body);
    dom.addEventListener("focusin", event => {
      const cell = event.target.closest?.("td,th");
      if (cell && !cell.editor) view.state.facet(environment).openCell?.(view, dom, cell);
    });
    // Put the caret where the text was pressed, as in ordinary writing.
    dom.addEventListener("mousedown", event => {
      const cell = event.target.closest?.("td,th");
      if (!cell || cell.editor || event.button !== 0) return;
      event.preventDefault();
      view.state.facet(environment).openCell?.(view, dom, cell, { x: event.clientX, y: event.clientY });
    });
    // A "+" at the right and bottom edges adds a column or a row. They are drawn by the page, never part of the Markdown.
    for (const [name, action, label] of [["column", "columnAfter", "Add column"], ["row", "rowBelow", "Add row"]]) {
      const add = element("button", { class: "tableadd " + name, type: "button", tabindex: "-1", "aria-label": label, title: label, contenteditable: "false" }, "+");
      add.addEventListener("mousedown", event => event.preventDefault());
      add.addEventListener("click", () => view.state.facet(environment).addToTable?.(dom, action));
      dom.append(add);
    }
    grips(dom, view);
    this.fill(dom, view);
    return dom;
  }
  updateDOM(dom, view) {
    this.fill(dom, view);
    return true;
  }
  fill(dom, view) {
    const model = parseTable(this.source), grid = dom.firstChild;
    if (dom.tableMenu && dom.tableMenu.source !== this.source) closeMenu();
    dom.source = this.source;
    dom.widgetFill = () => this.fill(dom, view);
    const start = tableStart(view, dom), looks = start === null ? null : view.state.field(cellLooks, false);
    while (grid.rows.length > model.rows.length) {
      for (const cell of grid.rows[grid.rows.length - 1].cells) cell.editor?.close();
      grid.deleteRow(-1);
    }
    model.rows.forEach((row, r) => {
      const line = grid.rows[r] ?? grid.insertRow();
      while (line.cells.length > model.columns) {
        line.cells[line.cells.length - 1].editor?.close();
        line.deleteCell(-1);
      }
      for (let c = 0; c < model.columns; c++) {
        const cell = line.cells[c] ?? line.appendChild(element(r ? "td" : "th", { tabindex: "-1", ...(r ? {} : { scope: "col" }) }));
        const text = row.cells[c]?.text ?? "";
        cell.style.textAlign = model.align[c] ?? "";
        if (cell.editor) cell.editor.sync(text);
        else if (cell.source !== text) cell.replaceChildren(...inlineNodes(text));
        cell.source = text;
        const look = looks && row.cells[c] ? lookIn(looks, start + row.cells[c].from, start + row.cells[c].to) : null;
        cell.style.color = look?.color ?? "";
        cell.classList.toggle("headerlook", !!look?.header);
      }
    });
    markPicked(dom);
    // Put the "+" buttons against the table's own edges, once the table is on the page.
    view.requestMeasure({
      key: dom,
      read: () => ({ left: grid.offsetLeft, top: grid.offsetTop, width: grid.offsetWidth, height: grid.offsetHeight }),
      write: ({ left, top, width, height }) => {
        const [column, row] = dom.querySelectorAll(".tableadd");
        if (!column || !row) return;
        Object.assign(column.style, { left: left + width + "px", top: top + "px", height: height + "px" });
        Object.assign(row.style, { left: left + "px", top: top + height + "px", width: width + "px" });
      },
    });
  }
  destroy(dom) { if (dom.tableMenu) closeMenu(); for (const cell of dom.querySelectorAll("td,th")) cell.editor?.close(); }
  ignoreEvent() { return true; }
}

// --- Row and column grips: hover shows one at a row's left and one at a column's top; click selects the line,
// Delete removes it, dragging moves it. The page draws them; they are never part of the Markdown. ---

const grid = dom => dom.firstChild;
function cellOf(dom, kind, index) { const g = grid(dom); return kind === "row" ? g.rows[index]?.cells[0] : g.rows[0]?.cells[index]; }

// Put a grip against the cell it belongs to.
function follow(dom, cell) {
  if (!cell) return;
  const g = grid(dom), box = dom.getBoundingClientRect(), table = g.getBoundingClientRect(), line = cell.parentNode.getBoundingClientRect(), at = cell.getBoundingClientRect();
  const size = defaults.grip, gap = defaults.gripGap;
  const row = dom.querySelector(".tablegrip.row"), column = dom.querySelector(".tablegrip.column");
  row.dataset.index = cell.parentNode.rowIndex; row.dataset.row = cell.parentNode.rowIndex; row.dataset.column = 0;
  column.dataset.index = cell.cellIndex; column.dataset.row = 0; column.dataset.column = cell.cellIndex;
  Object.assign(row.style, { left: table.left - box.left + dom.scrollLeft - gap + "px", top: line.top - box.top + dom.scrollTop + "px", width: size + "px", height: line.height + "px" });
  Object.assign(column.style, { left: at.left - box.left + dom.scrollLeft + "px", top: table.top - box.top + dom.scrollTop - size / 2 + "px", width: at.width + "px", height: size + "px" });
}

// Highlight the selected row or column; it follows the table as it is redrawn.
function markPicked(dom) {
  const g = grid(dom), picked = dom.picked;
  if (picked && (picked.kind === "row" ? picked.index >= g.rows.length : picked.index >= g.rows[0].cells.length)) dom.picked = null;
  for (const [r, row] of [...g.rows].entries()) for (const [c, cell] of [...row.cells].entries())
    cell.classList.toggle("picked", !!dom.picked && (dom.picked.kind === "row" ? dom.picked.index === r : dom.picked.index === c));
}

function grips(dom, view) {
  const call = (...args) => view.state.facet(environment).tableLine?.(dom, ...args);
  const make = kind => {
    const grip = element("button", { class: "tablegrip " + kind, type: "button", tabindex: "0", contenteditable: "false", "aria-haspopup": "dialog",
      "aria-label": kind === "row" ? "Row actions: click to select, open the menu or drag to move" : "Column actions: click to select, open the menu or drag to move",
      title: kind === "row" ? "Select, edit or move this row" : "Select, edit or move this column" });
    grip.dataset.kind = kind;
    grip.addEventListener("mousedown", event => event.preventDefault());
    grip.addEventListener("pointerdown", event => {
      if (event.button !== 0) return;
      const start = { x: event.clientX, y: event.clientY }, index = +grip.dataset.index;
      let target = index, moved = false;
      grip.setPointerCapture(event.pointerId);
      const over = e => {
        if (!moved && Math.hypot(e.clientX - start.x, e.clientY - start.y) < defaults.gripDrag) return;
        moved = true;
        const g = grid(dom), hit = [...(kind === "row" ? g.rows : g.rows[0].cells)].findIndex(node => { const b = node.getBoundingClientRect(); return kind === "row" ? e.clientY < b.bottom : e.clientX < b.right; });
        target = hit < 0 ? (kind === "row" ? g.rows.length : g.rows[0].cells.length) - 1 : hit;
        for (const [r, row] of [...g.rows].entries()) for (const [c, cell] of [...row.cells].entries()) cell.classList.toggle("dropto", moved && (kind === "row" ? r === target : c === target) && target !== index);
      };
      const done = e => {
        grip.removeEventListener("pointermove", over); grip.removeEventListener("pointerup", done); grip.removeEventListener("pointercancel", done);
        for (const cell of dom.querySelectorAll(".dropto")) cell.classList.remove("dropto");
        if (e.type === "pointercancel") return;
        if (moved) { if (target !== index) { dom.picked = null; call("move", kind, index, target); } }
        else { dom.picked = { kind, index }; markPicked(dom); grip.focus(); openMenu(dom, view, kind, index, { focus: false }); }
      };
      grip.addEventListener("pointermove", over); grip.addEventListener("pointerup", done); grip.addEventListener("pointercancel", done);
    });
    // A press from the keyboard (Enter or Space) opens the menu with its search ready.
    grip.addEventListener("click", event => {
      if (event.detail !== 0) return;
      const index = Number.isInteger(+grip.dataset.index) ? +grip.dataset.index : 0;
      dom.picked = { kind, index }; markPicked(dom);
      openMenu(dom, view, kind, index, { focus: true });
    });
    grip.addEventListener("keydown", event => {
      if (/^(Backspace|Delete)$/.test(event.key) && dom.picked) { event.preventDefault(); const { kind: k, index } = dom.picked; dom.picked = null; call("delete", k, index); markPicked(dom); }
      else if (event.key === "Escape" && dom.picked) { event.preventDefault(); event.stopPropagation(); dom.picked = null; markPicked(dom); }
    });
    // A menu holds the selection while it has the keyboard.
    grip.addEventListener("blur", () => { if (dom.picked && !dom.tableMenu) { dom.picked = null; markPicked(dom); } });
    return grip;
  };
  const row = make("row"), column = make("column");
  dom.append(row, column);
  // The grips follow the cell under the pointer, standing still while a menu is open.
  dom.addEventListener("mousemove", event => {
    const cell = event.target.closest?.("td,th");
    if (!cell || dom.tableMenu || dom.querySelector(".tablegrip:active")) return;
    follow(dom, cell);
  });
}

// --- The grip menu. A row or column grip opens it; it starts with a search field
// and offers the line's actions in a fixed order. The page draws it, so every host
// gets the same menu, and every entry is reachable by keyboard. ---

let shownMenu = null, menus = 0;

// The table's own place in the note, or null while it is not on the page yet.
function tableStart(view, dom) {
  try { return view.posAtDOM(dom); } catch { return null; }
}
function lookIn(looks, from, to) {
  for (const [pos, look] of looks) if (from <= pos && pos <= to) return look;
  return null;
}

function closeMenu({ focus = null } = {}) {
  if (!shownMenu) return;
  const { node, listeners, grip, view, dom } = shownMenu;
  shownMenu = null;
  if (dom.tableMenu === node) dom.tableMenu = null;
  node.remove();
  for (const [target, type, run, capture] of listeners) target.removeEventListener(type, run, capture);
  if (focus === "grip") grip.focus();
  else if (focus === "note") view.focus();
}

export function openMenu(dom, view, kind, index, { focus = true } = {}) {
  closeMenu();
  const model = parseTable(dom.source ?? ""), grip = dom.querySelector(".tablegrip." + kind);
  if (!model || !grip) return;
  follow(dom, cellOf(dom, kind, index));
  const row = kind === "row", id = "tablemenu-" + (++menus);
  const menu = element("div", { class: "tablemenu", role: "dialog", "aria-label": row ? "Row actions" : "Column actions" });
  const search = element("input", { type: "search", class: "tablesearch", placeholder: "Search", "aria-label": "Search actions", role: "combobox",
    "aria-expanded": "true", "aria-autocomplete": "list", "aria-controls": id, autocomplete: "off", spellcheck: "false" });
  const list = element("div", { class: "tablelist", id, role: "listbox", "aria-label": "Actions" });
  menu.append(search, list);
  document.body.append(menu);

  const palette = view.state.facet(environment).palette?.() ?? [];
  const state = { colour: false, query: "", at: 0 };

  // The cells a look lands on: the whole line, including the header row.
  const lineCells = () => row ? model.rows[index]?.cells ?? [] : model.rows.map(line => line.cells[index]).filter(Boolean);
  const looksNow = () => {
    const at = tableStart(view, dom), looks = view.state.field(cellLooks, false);
    if (at === null || !looks) return [];
    return lineCells().map(cell => lookIn(looks, at + cell.from, at + cell.to));
  };
  // One dispatch, so one undo step, for every cell of the line.
  const setLooks = change => {
    const at = tableStart(view, dom), cells = lineCells(), now = looksNow();
    if (at === null) return;
    view.dispatch({ effects: cells.map((cell, i) => {
      const look = change({ ...(now[i] ?? {}) });
      return setCellLook.of({ pos: at + cell.from, look: Object.keys(look).length ? look : null });
    }) });
    dom.widgetFill?.();
  };
  const colour = hex => {
    const on = !looksNow().every(look => look?.color === hex);
    setLooks(look => { if (on) look.color = hex; else delete look.color; return look; });
    closeMenu({ focus: "grip" });
  };
  const headerColumn = () => {
    const on = !looksNow().every(look => look?.header);
    setLooks(look => { if (on) look.header = true; else delete look.header; return look; });
    closeMenu({ focus: "grip" });
  };
  const act = (op, target) => {
    if (op === "delete") { dom.picked = null; markPicked(dom); }
    if (op === "header") dom.picked = { kind, index: 0 };
    closeMenu({ focus: op === "insert" || op === "duplicate" ? null : "grip" });
    view.state.facet(environment).tableLine?.(dom, op, kind, index, target);
    if (op === "header") markPicked(dom);
  };

  const entries = () => {
    if (state.colour) {
      const colors = palette.filter(({ name, hex }) => !state.query || name?.toLowerCase().includes(state.query) || hex.includes(state.query));
      return [...colors.map(({ name, hex }) => ({ id: "colour-" + hex, label: name || hex, swatch: hex, run: () => colour(hex) })),
        { id: "back", label: "Back", run: () => { state.colour = false; state.query = ""; search.value = ""; draw(); search.focus(); } }];
    }
    const source = dom.source ?? "", canDelete = tableEdit(source, row ? "deleteRow" : "deleteColumn", row ? index : 0, row ? 0 : index) !== null;
    const all = row ? [
      { id: "header", label: "Make Header Row", enabled: index > 0, hint: "the first row is the header", run: () => act("header") },
      { id: "colour", label: "Colour…", enabled: palette.length > 0, hint: "this note has no palette", run: () => { state.colour = true; state.query = ""; search.value = ""; draw(); search.focus(); } },
      { id: "above", label: "Insert Row Above", run: () => act("insert", "above") },
      { id: "below", label: "Insert Row Below", run: () => act("insert", "below") },
      { id: "duplicate", label: "Duplicate Row", run: () => act("duplicate") },
      { id: "clear", label: "Clear Contents", run: () => act("clear") },
      { id: "delete", label: "Delete Row", enabled: canDelete, hint: index === 0 ? "the header row stays" : "the last row stays", run: () => act("delete") },
    ] : [
      { id: "header", label: "Make Header Column", enabled: index > 0, hint: "the first column is the header", run: headerColumn },
      { id: "colour", label: "Colour…", enabled: palette.length > 0, hint: "this note has no palette", run: () => { state.colour = true; state.query = ""; search.value = ""; draw(); search.focus(); } },
      { id: "before", label: "Insert Column Left", run: () => act("insert", "before") },
      { id: "after", label: "Insert Column Right", run: () => act("insert", "after") },
      { id: "duplicate", label: "Duplicate Column", run: () => act("duplicate") },
      { id: "clear", label: "Clear Contents", run: () => act("clear") },
      { id: "delete", label: "Delete Column", enabled: canDelete, hint: "the last column stays", run: () => act("delete") },
    ];
    return all.filter(entry => !state.query || entry.label.toLowerCase().includes(state.query));
  };

  const place = () => {
    const at = grip.getBoundingClientRect(), box = menu.getBoundingClientRect(), edge = placement.edge, gap = defaults.menuGap;
    let left = row ? at.right + gap : at.left;
    let top = row ? at.top : at.bottom + gap;
    if (left + box.width > innerWidth - edge) left = Math.max(edge, at.left - box.width - gap);
    if (top + box.height > innerHeight - edge) top = Math.max(edge, at.top - box.height - gap);
    Object.assign(menu.style, { left: left + "px", top: top + "px" });
  };

  const draw = () => {
    const items = entries(), usable = items.filter(entry => entry.enabled !== false);
    state.at = Math.min(state.at, Math.max(0, usable.length - 1));
    let number = 0;
    const nodes = items.map(entry => {
      const disabled = entry.enabled === false, current = !disabled && number === state.at;
      if (!disabled) number++;
      const node = element("button", { type: "button", role: "option", id: id + "-" + entry.id, "aria-selected": String(current), "aria-disabled": disabled ? "true" : null,
        class: current ? "current" : null, ...(disabled ? { disabled: true } : {}) },
        entry.swatch ? element("span", { class: "tableswatch", style: "background:" + entry.swatch, "aria-hidden": "true" }) : null,
        element("span", { class: "tablelabel" }, entry.label),
        disabled && entry.hint ? element("span", { class: "tablehint" }, entry.hint) : null);
      node.addEventListener("mousedown", event => event.preventDefault());
      node.addEventListener("click", () => entry.run());
      return node;
    });
    list.replaceChildren(...nodes.length ? nodes : [element("p", { class: "tableempty" }, "No matching actions")]);
    search.setAttribute("aria-activedescendant", usable[state.at] ? id + "-" + usable[state.at].id : "");
    place();
  };

  search.addEventListener("input", () => { state.query = search.value.trim().toLowerCase(); state.at = 0; draw(); });
  menu.addEventListener("keydown", event => {
    if (event.key === "Enter" && event.target === search) { event.preventDefault(); list.querySelector("button.current")?.click(); return; }
    if (event.key !== "ArrowDown" && event.key !== "ArrowUp") return;
    const usable = entries().filter(entry => entry.enabled !== false);
    if (!usable.length) return;
    event.preventDefault();
    state.at = (state.at + (event.key === "ArrowDown" ? 1 : -1) + usable.length) % usable.length;
    draw();
  });

  const listeners = [];
  const listen = (target, type, run, capture = false) => { target.addEventListener(type, run, capture); listeners.push([target, type, run, capture]); };
  // A press anywhere else, or a scroll of the page or table, closes it.
  listen(document, "pointerdown", event => {
    if (menu.contains(event.target)) return;
    dom.picked = null; markPicked(dom);
    closeMenu();
  }, true);
  listen(document, "scroll", event => { if (!menu.contains(event.target)) closeMenu(); }, true);
  listen(window, "resize", () => closeMenu());
  // Escape closes it and puts the key back to the note.
  listen(document, "keydown", event => {
    if (event.key !== "Escape" || !shownMenu) return;
    event.preventDefault(); event.stopPropagation();
    dom.picked = null; markPicked(dom);
    closeMenu({ focus: "note" });
  }, true);

  shownMenu = { node: menu, listeners, grip, view, dom };
  // The table's text as it was when the menu opened: a change closes it.
  menu.source = dom.source;
  dom.tableMenu = menu;
  draw();
  if (focus) search.focus();
}
