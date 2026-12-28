import { isolateHistory } from "@codemirror/commands";
import { linkAt, mention, mentionId, wikiLinks } from "./links.mjs";
import { protectedAt, rerender } from "./markdown.mjs";

// What may stand in front of "@" for it to start a mention. A letter, digit, dot or the like means an email address.
const opening = /(?:^|[\s([{"'“‘«—–*~,:;!?>])$/u;
const longest = 100;

// Note mentions: the typed search, the list the app draws for it, and the current titles of the notes mentioned.
// The app finds notes and writes ids; the page only ever changes the open note, and only when a note is chosen.
export class Mentions {
  constructor(writing) {
    this.writing = writing;
    this.titles = new Map();
    this.unknown = new Set();
    this.sent = 0;
    this.clear();
  }
  get on() { return !!this.writing.app?.mentions; }
  clear() { Object.assign(this, { at: null, notes: [], index: 0, answered: false, hidden: false, pending: null }); }
  send(message) { this.writing.host.mention?.({ ...message, session: this.writing.app.session }); }

  // Another note, or the same one read again: nothing asked before this still counts.
  opened() {
    this.close();
    this.pending = null;
    this.titles.clear();
    this.unknown.clear();
    // A note taken up where it was left was drawn with the titles of then.
    if (this.on) this.writing.view.dispatch({ effects: rerender.of(null) });
  }

  // --- The titles on screen ---

  // The current title, null when no note has the id, undefined until the app says.
  title(id) {
    if (!this.on) return undefined;
    if (this.titles.has(id)) return this.titles.get(id);
    if (!this.unknown.size) queueMicrotask(() => this.askTitles());
    this.unknown.add(id);
    return undefined;
  }
  askTitles() {
    if (!this.unknown.size || !this.on) return;
    const ids = [...this.unknown];
    this.unknown.clear();
    this.send({ type: "titles", ids });
  }
  titled({ session, titles }) {
    if (!this.writing.app?.current(session) || !titles || typeof titles !== "object") return false;
    for (const [id, title] of Object.entries(titles)) this.titles.set(id, typeof title === "string" ? title : null);
    this.writing.view.dispatch({ effects: rerender.of(null) });
    return true;
  }

  // --- The typed search ---

  // Every change of the text or caret. Only typing starts a search, and typing or deleting keeps its list open.
  update(update) {
    if (!this.on) return;
    const { state } = update, range = state.selection.main;
    if (update.docChanged && this.at) {
      if (this.at.swap) return this.close();
      this.at.from = update.changes.mapPos(this.at.from, -1);
    }
    const typed = update.docChanged && update.transactions.some(tr => tr.isUserEvent("input.type") || tr.isUserEvent("delete"));
    if (update.transactions.some(tr => tr.isUserEvent("input.type")) && range.empty) this.start(state, range.head);
    if (!this.at || this.at.swap) return;
    const { from, mark } = this.at, head = range.head, line = state.doc.lineAt(Math.min(from, state.doc.length));
    const query = state.sliceDoc(from + mark.length, Math.max(head, from + mark.length));
    if (state.sliceDoc(from, from + mark.length) !== mark || head < from + mark.length || head > line.to
      || /^\s/.test(query) || query.length > longest || (mark === "[[" && query.includes("]"))) return this.close();
    if (!typed || !range.empty) return this.hide();
    this.at.to = head;
    this.ask(query);
  }
  start(state, head) {
    const last = state.sliceDoc(Math.max(0, head - 1), head);
    let mark = null;
    if ((last === "@" || last === "＠") && opening.test(state.sliceDoc(state.doc.lineAt(head).from, head - 1))) mark = last;
    else if (state.sliceDoc(Math.max(0, head - 2), head) === "[[" && state.sliceDoc(Math.max(0, head - 3), head - 2) !== "!") mark = "[[";
    if (!mark || protectedAt(state, head)) return;
    this.close();
    this.at = { from: head - mark.length, to: head, mark, query: null };
  }
  ask(query) {
    if (query === this.at.query) { if (this.answered) this.show(); return; }
    this.at.query = query;
    this.at.request = ++this.sent;
    this.send({ type: "find", request: this.sent, query });
  }
  found({ session, request, notes }) {
    if (!this.writing.app?.current(session) || !this.at || request !== this.at.request || !Array.isArray(notes)) return false;
    // Words with a space that match nothing are a sentence, not a title.
    if (!notes.length && !this.at.swap && this.at.query.includes(" ")) { this.close(); return true; }
    Object.assign(this, { notes, index: 0, answered: true, hidden: false });
    this.show();
    return true;
  }
  show() {
    const { at, writing } = this;
    if (!at || !this.answered) return;
    this.hidden = false;
    writing.host.mentionList?.({ notes: this.notes, index: this.index, rect: () => writing.rect(at.from, at.to),
      ...(at.swap ? { query: at.query } : {}) }, this);
  }
  // Out of sight until the next typing.
  hide() {
    if (!this.answered || this.hidden) return;
    this.hidden = true;
    this.writing.host.mentionList?.(null, this);
  }
  close() {
    const shown = this.answered && !this.hidden;
    this.at?.field?.remove();
    Object.assign(this, { at: null, notes: [], index: 0, answered: false, hidden: false });
    if (shown) this.writing.host.mentionList?.(null, this);
  }
  get open() { return !!this.at && this.answered && !this.hidden; }
  // A click, or the keyboard going to the title, a table cell or a search field: the person has moved on.
  leave(target) {
    if (this.at && (!target || (target !== this.writing.view.contentDOM && target !== this.at.field?.target))) this.close();
  }
  move() { if (this.open) this.show(); }
  hover(index) {
    if (!this.open || index === this.index || !this.notes[index]) return false;
    this.index = index;
    this.show();
    return true;
  }
  // Returns true when the key belongs to the list.
  key(event) {
    if (!this.open || this.outOfView || event.isComposing) return false;
    const step = { ArrowUp: -1, ArrowDown: 1 }[event.key], count = this.notes.length;
    if (step) { if (count) { this.index = (this.index + step + count) % count; this.show(); } }
    else if ((event.key === "Enter" || event.key === "Tab") && count) this.choose();
    else if (event.key === "Escape") this.close();
    else return false;
    event.preventDefault();
    event.stopPropagation();
    return true;
  }

  // --- Choosing ---

  // The menu's Note Mention: types the "@" for the person.
  begin() {
    const { view } = this.writing, { to } = view.state.selection.main;
    const before = view.state.sliceDoc(view.state.doc.lineAt(to).from, to), insert = opening.test(before) ? "@" : " @";
    view.focus();
    view.dispatch({ changes: { from: to, insert }, selection: { anchor: to + insert.length }, userEvent: "input.type", scrollIntoView: true });
    return true;
  }
  // Choose Another Note… for a mention whose note is not found.
  swap(position) {
    const link = linkAt(this.writing.view.state, position);
    if (!link || !mentionId(link.url)) return false;
    this.close();
    this.at = { from: link.from, to: link.to, swap: true, query: null };
    // What is typed narrows the list from a field of its own, so no key, dead or composing ones included, reaches the note.
    this.at.field = this.writing.host.mentionField?.(this.writing.rect(link.from, link.to),
      value => { if (this.at?.swap) this.ask(value); });
    this.at.field?.focus();
    this.ask("");
    return true;
  }
  // Holds the typed words and asks the app to give the note an id. Nothing is inserted until it says it did.
  choose(index = this.index) {
    const note = this.notes[index], { at, writing } = this;
    if (!this.open || !note) return false;
    const { state } = writing.view;
    let { from, to } = at;
    if (at.mark === "[[" && state.sliceDoc(to, to + 2) === "]]") to += 2;
    const request = ++this.sent;
    writing.hold("mention", from, to, request);
    this.pending = request;
    this.close();
    this.send({ type: "mention", request, id: note.id });
    return true;
  }
  add({ session, request, id, title }) {
    const { writing } = this, { view } = writing;
    if (!writing.app?.current(session) || request !== this.pending) return false;
    this.pending = null;
    const held = writing.places.find(["mention"], request, view.state.doc);
    const insert = typeof title === "string" && typeof id === "string" ? mention(title, id) : null;
    if (!held || !insert || !mentionId(insert.slice(insert.lastIndexOf("(") + 1, -1))) return false;
    this.titles.set(id.toLowerCase(), title);
    const head = view.state.selection.main.head;
    view.dispatch({ changes: { from: held.from, to: held.to, insert }, userEvent: "input.complete", annotations: isolateHistory.of("full"),
      // The caret follows the mention only if it is still where the words were.
      ...(head >= held.from && head <= held.to ? { selection: { anchor: held.from + insert.length }, scrollIntoView: true } : {}) });
    return true;
  }

  // A plain click on an old `[[Name]]`: the app opens the note if exactly one has that name.
  clickedName(position) {
    if (!this.on) return false;
    const line = this.writing.view.state.doc.lineAt(position), at = position - line.from;
    for (const found of wikiLinks(line.text)) {
      if (at >= found.from && at <= found.to) { this.send({ type: "openNote", name: found.name }); return true; }
    }
    return false;
  }
}
