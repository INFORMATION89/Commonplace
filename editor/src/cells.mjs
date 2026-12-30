import { EditorState, Transaction } from "@codemirror/state";
import { EditorView, drawSelection, keymap } from "@codemirror/view";
import { standardKeymap } from "@codemirror/commands";
import { visual, inlineOnly } from "./markdown.mjs";
import { openMenu, parseTabular, tableEdit } from "./table.mjs";

const synced = Transaction.addToHistory.of(false);

// One table cell at a time is a small editor over the same Markdown. Each
// change goes straight to the document, which owns the only undo history.
export class Cells {
  constructor({ main, language, keys, input, changed, undo, redo, touch }) {
    Object.assign(this, { main, language, keys, input, changed, undo, redo, touch });
    this.active = null;
  }
  get view() { return this.active?.view ?? null; }
  position() {
    if (!this.active) return null;
    const { wrap, cell } = this.active;
    return { wrap, from: this.main().posAtDOM(wrap), row: cell.parentNode.rowIndex, column: cell.cellIndex };
  }

  open(main, wrap, cell, point, end = false) {
    this.active?.close();
    const self = this;
    let applying = false;
    const step = (rows, columns) => () => self.step(rows, columns);
    const text = cell.source ?? "";
    cell.replaceChildren();
    const view = new EditorView({ parent: cell, state: EditorState.create({ doc: text, extensions: [
      keymap.of([
        { key: "Tab", run: step(0, 1), shift: step(0, -1) }, { key: "Enter", run: step(1, 0) },
        { key: "Mod-z", run: () => self.undo(main) }, { key: "Mod-Shift-z", run: () => self.redo(main) }, { key: "Mod-y", run: () => self.redo(main) },
        { key: "ArrowUp", run: () => self.edge(-1) }, { key: "ArrowDown", run: () => self.edge(1) },
        { key: "ArrowLeft", run: v => v.state.selection.main.empty && v.state.selection.main.head === 0 && self.step(0, -1) },
        { key: "ArrowRight", run: v => v.state.selection.main.empty && v.state.selection.main.head === v.state.doc.length && self.step(0, 1) },
        { key: "Escape", run: () => self.leave(1) },
      ]),
      ...this.keys(), keymap.of(standardKeymap), this.language(), inlineOnly.of(true), visual,
      this.touch() ? [] : drawSelection(), EditorView.lineWrapping,
      EditorView.contentAttributes.of({ "aria-label": "Table cell", spellcheck: "true" }),
      // A cell is one line of source. A pipe in its text must stay escaped.
      EditorState.transactionFilter.of(tr => {
        if (!tr.docChanged || applying) return tr;
        let unsafe = false;
        tr.changes.iterChanges((_a, _b, _c, _d, inserted) => { unsafe ||= inserted.lines > 1 || /(^|[^\\])\|/.test(inserted.toString()); });
        if (!unsafe) return tr;
        const changes = [];
        tr.changes.iterChanges((from, to, _a, _b, inserted) => changes.push({ from, to, insert: inserted.toString().replace(/\n/g, " ").replace(/\\?\|/g, "\\|") }));
        const set = tr.startState.changes(changes);
        return { changes: set, selection: { anchor: set.mapPos(tr.startState.selection.main.to, 1) }, userEvent: "input.type" };
      }),
      EditorView.domEventHandlers({ paste: event => {
        const rows = parseTabular(event.clipboardData?.getData("text/plain") ?? "");
        if (!rows) return false;
        event.preventDefault();
        return self.edit("paste", rows);
      } }),
      EditorView.inputHandler.of(this.input),
      EditorView.updateListener.of(update => {
        if (update.docChanged && !applying) self.write(update.transactions);
        self.changed(update);
      }),
    ] }) });
    cell.classList.add("editing");
    // The note's own caret and selection are put away while a cell is edited, so none shows outside the table (E3).
    main.dom.setAttribute("data-in-cell", "");
    this.active = cell.editor = {
      view, wrap, cell,
      sync: value => {
        const current = view.state.doc.toString();
        if (current.trim() === value) return;
        applying = true;
        view.dispatch({ changes: { from: 0, to: current.length, insert: value }, annotations: synced });
        applying = false;
      },
      close: () => {
        if (cell.editor !== self.active) return;
        self.active = cell.editor = null;
        cell.classList.remove("editing");
        if (!self.active) main.dom.removeAttribute("data-in-cell");
        cell.source = null; // force a fresh rendering of the final text
        view.destroy();
        queueMicrotask(() => { if (wrap.isConnected) self.refresh(main, wrap); });
      },
    };
    view.contentDOM.addEventListener("blur", () => queueMicrotask(() => {
      // Menus and popovers may hold focus for a moment. Only another place
      // in the document ends cell editing.
      if (document.activeElement !== view.contentDOM && document.hasFocus() && main.contentDOM.contains(document.activeElement)) cell.editor?.close();
    }));
    const at = point ? view.posAtCoords(point, false) : end ? view.state.doc.length : 0;
    view.focus();
    view.dispatch({ selection: { anchor: at ?? 0 } });
    return true;
  }
  // Redraw a finished cell from the current source.
  refresh(main, wrap) {
    const widget = wrap.widgetFill;
    if (widget) widget();
    this.changed(null);
  }
  table() {
    const at = this.position(), main = this.main();
    return at && { ...at, source: at.wrap.source, main };
  }
  write(transactions) {
    const at = this.table();
    if (!at) return;
    const value = this.view.state.doc.toString().trim();
    const result = tableEdit(at.source, "cell", at.row, at.column, value);
    const event = transactions.find(tr => tr.docChanged)?.annotation(Transaction.userEvent) ?? "input.type";
    if (result) this.apply(at, result, event);
  }
  apply({ from, main }, result, userEvent = "input") {
    main.dispatch({ changes: result.changes.map(change => ({ ...change, from: from + change.from, to: change.to === undefined ? undefined : from + change.to })),
      annotations: Transaction.userEvent.of(userEvent) });
  }
  // Structural actions: rows, columns, alignment and spreadsheet paste.
  edit(action, value) {
    const at = this.table();
    if (!at) return false;
    const result = tableEdit(at.source, action, at.row, at.column, value);
    if (!result) return false;
    this.apply(at, result);
    this.focus(at.from, result.row, result.column);
    return true;
  }
  // The "+" at the table's edge: one more column or row at the end, then the new cell is ready for typing.
  append(wrap, action) {
    const main = this.main(), grid = wrap.firstChild, from = main.posAtDOM(wrap);
    const result = tableEdit(wrap.source, action, grid.rows.length - 1, grid.rows[0].cells.length - 1);
    if (!result) return false;
    this.active?.close();
    this.apply({ from, main }, result);
    return this.focus(from, result.row, action === "rowBelow" ? 0 : result.column);
  }
  // A whole row or column from its grip or menu: insert, duplicate, clear, delete
  // or move it, as one undo step.
  line(wrap, op, kind, index, target) {
    const main = this.main(), from = main.posAtDOM(wrap), row = kind === "row";
    const action = {
      delete: row ? "deleteRow" : "deleteColumn", move: row ? "rowTo" : "columnTo",
      insert: row ? (target === "above" ? "rowAbove" : "rowBelow") : (target === "before" ? "columnBefore" : "columnAfter"),
      duplicate: row ? "duplicateRow" : "duplicateColumn", clear: row ? "clearRow" : "clearColumn", header: "headerRow",
    }[op];
    if (!action) return false;
    const result = tableEdit(wrap.source, action, row ? index : 0, row ? 0 : index, target);
    if (!result) return false;
    this.active?.close();
    this.apply({ from, main }, result);
    // Typing goes on in the new or copied line; the other actions leave the grip in charge.
    if (op === "insert" || op === "duplicate") return this.focus(from, result.row, row ? 0 : result.column);
    return true;
  }
  // The menu the grips open, for the keyboard: on the line of the cell being edited.
  menu(kind) {
    const at = this.table();
    if (!at) return false;
    openMenu(at.wrap, this.main(), kind, kind === "row" ? at.row : at.column, { focus: true });
    return true;
  }
  focus(from, row, column, end = false) {
    const main = this.main();
    const wrap = [...main.contentDOM.querySelectorAll(".tablewrap")].find(node => main.posAtDOM(node) === from);
    const cell = wrap?.firstChild.rows[row]?.cells[column];
    if (!cell) return false;
    if (cell.editor) { cell.editor.view.focus(); return true; }
    this.open(main, wrap, cell, null, end);
    cell.scrollIntoView({ block: "nearest", inline: "nearest" });
    return true;
  }
  step(rows, columns) {
    const at = this.table();
    if (!at) return false;
    const grid = at.wrap.firstChild, width = grid.rows[0].cells.length;
    let row = at.row + rows, column = at.column + columns;
    if (column < 0) { column = width - 1; row--; }
    if (column >= width) { column = 0; row++; }
    if (row < 0) return this.leave(-1);
    if (row >= grid.rows.length) return this.edit("rowBelow") && this.focus(at.from, grid.rows.length - 1, columns ? 0 : at.column);
    return this.focus(at.from, row, column, columns < 0);
  }
  // Up and Down move within a wrapped cell first.
  edge(direction) {
    const view = this.view, range = view.state.selection.main;
    const next = view.moveVertically(range, direction > 0);
    if (next.head !== range.head && view.coordsAtPos(next.head)?.top !== view.coordsAtPos(range.head)?.top) return false;
    const at = this.table(), row = at.row + direction;
    return row < 0 || row >= at.wrap.firstChild.rows.length ? this.leave(direction) : this.focus(at.from, row, at.column);
  }
  leave(direction) {
    const at = this.table();
    if (!at) return false;
    const { main, from, source } = at, { doc } = main.state;
    this.active.close();
    const to = from + source.length;
    let anchor = direction < 0 ? from - 1 : to + 1, changes;
    if (anchor < 0) { changes = { from: 0, insert: "\n" }; anchor = 0; }
    else if (anchor > doc.length) changes = { from: doc.length, insert: "\n" };
    main.focus();
    main.dispatch({ changes, selection: { anchor }, scrollIntoView: true, userEvent: changes ? "input" : "select" });
    return true;
  }
}
