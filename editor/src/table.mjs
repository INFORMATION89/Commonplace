import { WidgetType } from "@codemirror/view";
import { element, environment } from "./widgets.mjs";
import { inlineNodes } from "./inline.mjs";
import { table as defaults } from "./config.mjs";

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
    case "deleteRow": {
      if (row < 1) return null;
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
    dom.source = this.source;
    dom.widgetFill = () => this.fill(dom, view);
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
  destroy(dom) { for (const cell of dom.querySelectorAll("td,th")) cell.editor?.close(); }
  ignoreEvent() { return true; }
}

// --- Row and column grips: hover shows one at a row's left and one at a column's top; click selects the line,
// Delete removes it, dragging moves it. The page draws them; they are never part of the Markdown. ---

const grid = dom => dom.firstChild;
function cellOf(dom, kind, index) { const g = grid(dom); return kind === "row" ? g.rows[index]?.cells[0] : g.rows[0]?.cells[index]; }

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
    const grip = element("button", { class: "tablegrip " + kind, type: "button", tabindex: "-1", contenteditable: "false",
      "aria-label": kind === "row" ? "Row: click to select, drag to move" : "Column: click to select, drag to move", title: kind === "row" ? "Select or move this row" : "Select or move this column" });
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
        else { dom.picked = { kind, index }; markPicked(dom); grip.focus(); }
      };
      grip.addEventListener("pointermove", over); grip.addEventListener("pointerup", done); grip.addEventListener("pointercancel", done);
    });
    grip.addEventListener("keydown", event => {
      if (/^(Backspace|Delete)$/.test(event.key) && dom.picked) { event.preventDefault(); const { kind: k, index } = dom.picked; dom.picked = null; call("delete", k, index); markPicked(dom); }
      else if (event.key === "Escape" && dom.picked) { event.preventDefault(); event.stopPropagation(); dom.picked = null; markPicked(dom); }
    });
    grip.addEventListener("blur", () => { if (dom.picked) { dom.picked = null; markPicked(dom); } });
    return grip;
  };
  const row = make("row"), column = make("column");
  dom.append(row, column);
  // The grips follow the cell under the pointer.
  dom.addEventListener("mousemove", event => {
    const cell = event.target.closest?.("td,th");
    if (!cell || dom.querySelector(".tablegrip:active")) return;
    const g = grid(dom), box = dom.getBoundingClientRect(), table = g.getBoundingClientRect(), line = cell.parentNode.getBoundingClientRect(), at = cell.getBoundingClientRect();
    const size = defaults.grip, gap = defaults.gripGap;
    row.dataset.index = cell.parentNode.rowIndex; row.dataset.row = cell.parentNode.rowIndex; row.dataset.column = 0;
    column.dataset.index = cell.cellIndex; column.dataset.row = 0; column.dataset.column = cell.cellIndex;
    Object.assign(row.style, { left: table.left - box.left + dom.scrollLeft - gap + "px", top: line.top - box.top + dom.scrollTop + "px", width: size + "px", height: line.height + "px" });
    Object.assign(column.style, { left: at.left - box.left + dom.scrollLeft + "px", top: table.top - box.top + dom.scrollTop - size / 2 + "px", width: at.width + "px", height: size + "px" });
  });
}
