import { EditorSelection, Transaction } from "@codemirror/state";
import { isolateHistory } from "@codemirror/commands";
import { library as limits, motion } from "./config.mjs";
import { still } from "./dropslot.mjs";
import { markdownText, trusted, visual, endingsAt } from "./markdown.mjs";
import { imageSizes, resizeImage } from "./widgets.mjs";
import { localStyles, setLocals } from "./styles.mjs";
import { outline } from "./search.mjs";
import { readLooks, writeLooks, textHash, storeLocals, placeLocals } from "./looks.mjs";
import { separators } from "./structure.mjs";
import { attachmentPath } from "./files.mjs";

import { taskAt, findTask, lineChange } from "./tasks.mjs";
import { tasks } from "./config.mjs";

// The app's sticky paper and notebook colors for this page, or none. Anything that is not a colour is none.
const color = value => typeof value === "string" && /^#[0-9a-f]{6}$/i.test(value);
const stickyOf = (paper, strong) => color(paper) ? { paper, strong: strong === true } : null;
const notebookOf = value => color(value?.cover) && color(value?.band) ? { cover: value.cover, band: value.band } : null;

const kinds = { png: "image/png", jpg: "image/jpeg", jpeg: "image/jpeg", gif: "image/gif", webp: "image/webp", svg: "image/svg+xml", pdf: "application/pdf" };

// The editor's side of the notes contract (docs/specs/EDITOR_HOST.md). The app owns which note is open and when
// to save; the page owns the text while it is open. Every message about text carries the session the app made
// when it opened the note, and a message for any other session changes nothing.

const plain = value => value !== null && typeof value === "object" && !Array.isArray(value);

export class Library {
  constructor(writing, post) {
    Object.assign(this, { writing, post });
    this.session = null;
    this.revision = 0;
    this.id = null;
    // For each revision taken and not yet saved: its text, and what was typed since, so the saved difference can be placed.
    this.taken = new Map();
    this.looksText = "";
    this.looks = readLooks("");
    this.sent = null;
    this.requests = 0;
    this.waiting = new Map();
  }

  // --- App to page ---

  // Opens a note: reuses what was left of it only if the file is the version it was left on.
  open({ session, id, title, text, hash, looks, place = null, leaving = null, completes = false, tasks = false, paper = null, strong = false, notebook = null, mentions = false }) {
    const { writing } = this;
    if (typeof session !== "string" || typeof id !== "string" || typeof text !== "string") return null;
    if (this.behind(leaving)) return { behind: true };
    const previous = this.id ?? null;
    this.leave();
    this.answered();
    // Only an app that says so is asked to complete repeating tasks; for any other, a box is just a box.
    this.completes = completes === true;
    this.tasks = tasks === true;
    this.mentions = mentions === true;
    writing.styles.sticky = stickyOf(paper, strong);
    writing.styles.book = notebookOf(notebook);
    this.session = session;
    this.revision = 0;
    this.id = id;
    this.taken.clear();
    this.readFile(looks);
    const arrive = this.arrival(previous !== null && previous !== id);
    const known = writing.notes.get(id);
    // Only a note that was left exactly as the file is now: anything else starts fresh from the file.
    const reuse = known?.state && known.hash === hash && known.leftText === text;
    const note = reuse ? known : { id, text, state: null, top: null };
    Object.assign(note, { title: title || limits.untitled, hash, text, committed: title || limits.untitled });
    writing.notes.delete(id);
    writing.notes.set(id, note);
    writing.styles.adopt(note, this.entry(id));
    writing.empty(false);
    writing.show(id);
    if (!reuse) this.applyLooks(note, text);
    writing.mentions.opened();
    if (place && !reuse) this.restorePlace(place);
    else if (!reuse) this.startOfBody();
    arrive();
    this.forget();
    return { session, revision: 0 };
  }

  // Another note fades in, and its paper colour comes from the last one's, so neither jumps. Only opacity
  // and the background move, so the page takes typing and scrolling at once. Called before the note is
  // shown; the returned function starts the fade after. A newer note takes over from where this one got to.
  arrival(changing) {
    const root = document.documentElement, nodes = [document.getElementById("heading"), this.writing.view.dom];
    const running = this.arriving ?? [], busy = running.some(animation => animation.playState === "running");
    const paper = changing && getComputedStyle(root).backgroundColor;
    const opacity = busy ? getComputedStyle(nodes[1]).opacity : 0;
    return () => {
      if (!changing) return;
      for (const animation of running) animation.cancel();
      const timing = { duration: motion.arriveMs, easing: motion.arriveEasing };
      this.arriving = still() ? [] : [root.animate([{ backgroundColor: paper, offset: 0 }], timing),
        ...nodes.map(node => node.animate([{ opacity, offset: 0 }], timing))];
    };
  }

  // The open sticky's paper changed, or it stopped being a sticky. Only the colours change: not the text,
  // the revision, the caret, the scroll position or Undo.
  setPaper({ session, paper = null, strong = false }) {
    if (!this.current(session)) return null;
    this.writing.styles.sticky = stickyOf(paper, strong);
    this.writing.restyle();
    return true;
  }

  // The note moved to another notebook, or its notebook changed color. Only the colours change, as for paper.
  setNotebook({ session, notebook = null }) {
    if (!this.current(session)) return null;
    this.writing.styles.book = notebookOf(notebook);
    this.writing.restyle();
    return true;
  }

  // The text exactly as it would be saved, with the looks that belong to it, for this session only.
  take({ session }) {
    if (!this.current(session)) return null;
    const { writing } = this, text = markdownText(writing.view.state);
    this.taken.set(this.revision, { text, since: null });
    // What the title field held at this moment: a later adopt must not overwrite anything typed after it.
    this.fieldTaken = writing.titleField.value;
    const looks = this.pendingLooks(text);
    return { session, revision: this.revision, text, looks, place: this.place(), title: this.pendingTitle() };
  }

  // The title the person has typed that the app has not been told of: not yet finished with Return, or still being edited.
  pendingTitle() {
    if (!this.session) return null;
    const clean = this.writing.titleField.value.replace(/\s+/g, " ").trim();
    return clean && clean !== this.writing.note.committed ? clean : null;
  }
  // Whether the open note holds anything newer than what the app says it made safe (`leaving`). Checked and acted on
  // in one step, so nothing typed between the last save and the switch can be lost.
  behind(leaving) {
    if (!leaving || !this.current(leaving.session)) return false;
    const title = this.pendingTitle();
    return this.revision !== leaving.revision || (title !== null && title !== leaving.title);
  }

  // The note was saved: the file now has `hash`. If the core had to add the id line, apply just that difference.
  saved({ session, revision, id, hash, text = null }) {
    if (!this.current(session) || id !== this.id) return null;
    const { writing } = this, note = writing.note;
    note.hash = hash;
    const before = this.taken.get(revision);
    if (text !== null && before && text !== before.text) this.applyDifference(before, text);
    if (revision === this.revision) note.text = markdownText(writing.view.state);
    for (const number of [...this.taken.keys()]) if (number <= revision) this.taken.delete(number);
    return true;
  }

  // The open text now belongs to this note: a conflict copy, or a rename.
  adopt({ session, id, title, hash }) {
    if (!this.current(session)) return null;
    const { writing } = this, note = writing.note;
    // The same name under a new id: the `id:` line was edited, so nothing renamed the note.
    const unnamed = id !== this.id && title === note.committed;
    if (id !== this.id) {
      writing.notes.delete(this.id);
      this.id = id;
      note.id = id;
      writing.notes.set(id, note);
    }
    Object.assign(note, { title, hash, committed: title });
    // The field is replaced only when the app really changed the name (a conflict copy, a cleaned name). Letters
    // typed since the title was taken, or spacing alone, stay as they are and remain pending.
    const field = writing.titleField.value, shown = field.replace(/\s+/g, " ").trim();
    const newer = this.fieldTaken != null && field !== this.fieldTaken;
    const keep = unnamed || newer || shown === title || (title === limits.untitled && !shown);
    writing.rename(keep ? field : title === limits.untitled ? "" : title);
    writing.publish();
    return true;
  }

  close({ session, leaving = null }) {
    if (!this.current(session)) return null;
    if (this.behind(leaving)) return { behind: true };
    this.leave();
    this.session = null;
    this.id = null;
    this.writing.empty(true);
    return true;
  }

  // --- Checkbox lines ---

  revealTask({ session, line, text }) {
    if (!this.current(session)) return null;
    const found = findTask(this.writing.view.state, line, text);
    if (!found) return "ambiguous";
    this.writing.revealLine(found.from);
    return "shown";
  }
  // One undoable edit that neither moves the caret nor scrolls; saving is the ordinary save.
  setTaskLine(request) {
    // An answer naming a request that is no longer waiting changes nothing, whatever note or line it names. Nor does a
    // change with no name to the line a request is waiting on: it cannot be told from an answer to that request.
    const answer = request.request ?? null;
    const waited = this.asking?.line === request.line && this.asking.text === request.text;
    if (answer !== null ? answer !== this.asking?.request : waited) return "expired";
    if (!this.current(request.session)) return null;
    // Whatever becomes of it, this is the app's answer.
    if (answer !== null) this.answered();
    const { view } = this.writing, change = request.revision === this.revision ? lineChange(view.state, request) : null;
    if (!change) return "changed";
    view.dispatch({ changes: change, userEvent: "input.task", annotations: isolateHistory.of("full") });
    return { revision: this.revision };
  }
  // A chip was pressed: the app shows that field's choices and answers with setTaskLine. Nothing is edited here.
  chip(line, field, rect) {
    if (!this.session) return;
    const { view } = this.writing;
    if (!findTask(view.state, line.number - 1, line.text)) {
      return this.writing.host.notice("Another line reads the same, so its dates cannot be chosen here. Change one of them first.");
    }
    this.post({ type: "chip", session: this.session, revision: this.revision, line: line.number - 1, text: line.text, field, rect });
  }
  // The checkbox line that was right-clicked, for the app's date items, with or without `#task`. Nothing is edited.
  clickedTask(position) {
    if (!this.tasks || !this.session || this.writing.raw) return null;
    const { state } = this.writing.view, line = state.doc.lineAt(position);
    // A line that reads the same as another cannot be written, so it offers no dates.
    return findTask(state, line.number - 1, line.text) && { session: this.session, revision: this.revision, line: line.number - 1, text: line.text };
  }
  // Asks the app to complete a repeating task, which moves its dates on. Nothing is edited here, and only one
  // request waits at a time.
  completeTask(line) {
    if (!this.session || this.asking) return;
    // Never reused, also by a page started again, so a late answer cannot pass for a later one.
    this.asks = (this.asks ?? 0) + 1;
    const asked = { line: line.number - 1, text: line.text, request: `${Date.now().toString(36)}-${this.asks}` };
    this.asking = { ...asked, timer: setTimeout(() => {
      this.asking = null;
      this.writing.host.notice("Commonplace has not answered, so this task is not completed.");
    }, tasks.answerWait) };
    this.post({ type: "complete", session: this.session, revision: this.revision, ...asked });
  }
  answered() {
    clearTimeout(this.asking?.timer);
    this.asking = null;
  }
  // Which checkbox line the caret is on, told once each time it changes.
  reportTask() {
    if (!this.session) return;
    const { state } = this.writing.view, found = taskAt(state, state.selection.main.head);
    const next = JSON.stringify([this.session, this.revision, found]);
    if (next === this.task || (!found && this.task === undefined)) return;
    this.task = next;
    this.post({ type: "task", session: this.session, revision: this.revision, ...found });
  }

  // --- Page to app ---

  // Called by the editor for every change to the text. Changes made on the app's behalf are not reported.
  edited(update) {
    if (!this.session || !update.docChanged) return;
    for (const entry of this.taken.values()) entry.since = entry.since ? entry.since.compose(update.changes) : update.changes;
    if (update.transactions.every(tr => tr.annotation(trusted))) return;
    this.revision++;
    this.post({ type: "changed", session: this.session, revision: this.revision });
  }
  titled(text) {
    const { writing } = this, note = writing.note, clean = text.replace(/\s+/g, " ").trim();
    if (!this.session) return;
    if (!clean || clean === note.committed) { writing.rename(note.committed === limits.untitled ? "" : note.committed); return; }
    this.post({ type: "title", session: this.session, title: clean });
  }
  looksChanged() {
    if (this.session) this.post({ type: "looks", session: this.session });
  }

  // --- Attachments ---

  // The library path a link in the text points at, or null if it is not a file of this library's attachments folder.
  attachment(source) { return attachmentPath(source, limits.attachments); }
  // What the page needs to draw a link: where the app serves it from, and what kind of file it is.
  asset(source) {
    const path = this.attachment(source);
    if (!path) return null;
    const extension = path.slice(path.lastIndexOf(".") + 1).toLowerCase(), type = kinds[extension] ?? "";
    const image = type.startsWith("image/");
    return { url: image ? limits.scheme + "//library/" + path.split("/").map(encodeURIComponent).join("/") : null, size: null, image, type };
  }
  // Ask the app to keep a file. The answer is the link to write in the note, and the link is written only then.
  keep({ name, type, bytes }) {
    if (!this.session) return Promise.resolve(null);
    return new Promise(resolve => {
      const request = ++this.requests;
      this.waiting.set(request, resolve);
      const data = new Uint8Array(bytes);
      let text = "";
      for (let i = 0; i < data.length; i += 32768) text += String.fromCharCode(...data.subarray(i, i + 32768));
      this.post({ type: "attach", session: this.session, request, name, mime: type, data: btoa(text) });
    });
  }
  attached({ request, link = null, message = null }) {
    const done = this.waiting.get(request);
    if (!done) return null;
    this.waiting.delete(request);
    if (message) this.writing.host.notice(message);
    done(typeof link === "string" ? link : null);
    return true;
  }

  // --- Looks ---

  readFile(text) {
    if (typeof text === "string" || text === null) { this.looksText = text ?? ""; this.looks = readLooks(this.looksText); }
    this.writing.styles.importApp(this.looks.file.app ?? {});
    this.sent = null;
  }
  entry(id) { const found = this.looks.file.notes[id]; return plain(found) ? found : null; }
  applyLooks(note, text) {
    const { writing } = this, view = writing.view, found = this.entry(note.id);
    if (!found) return;
    const body = this.bodyStart(), headings = outline(view.state);
    const lineStart = pos => view.state.doc.lineAt(Math.min(pos, view.state.doc.length)).from;
    const same = found.textHash === textHash(view.state.doc.sliceString(body));
    const locals = placeLocals(found.locals, body, same, headings, lineStart);
    if (locals.length) setLocals(view, locals);
    const widths = plain(found.widths) ? Object.entries(found.widths).filter(([, width]) => Number.isFinite(width)) : [];
    if (widths.length) view.dispatch({ effects: widths.map(([source, width]) => resizeImage.of({ source, width })), annotations: [Transaction.addToHistory.of(false), trusted.of(true)] });
  }
  // The text of the looks file to write, or null if nothing about looks changed since it was last given out. A file
  // from a later version is never rewritten.
  pendingLooks(text) {
    if (this.looks.status === "newer") return null;
    const { writing } = this, view = writing.view, file = this.looks.file, id = this.id, body = this.bodyStart();
    file.app = { ...file.app, ...writing.styles.exportApp() };
    const previous = plain(file.notes[id]) ? file.notes[id] : {};
    const widths = Object.fromEntries(view.state.field(imageSizes));
    file.notes[id] = { ...previous, ...writing.styles.exportNote(writing.note), widths,
      locals: storeLocals(view.state.field(localStyles), body, outline(view.state)), textHash: textHash(view.state.doc.sliceString(body)) };
    const written = writeLooks(file);
    if (written === this.sent || (this.sent === null && written === this.looksText)) return null;
    this.sent = written;
    return written;
  }
  bodyStart() { return this.writing.view.state.field(visual, false)?.metadata?.body ?? this.metadataEnd(); }
  metadataEnd() {
    const { doc } = this.writing.view.state;
    if (!/^﻿?---$/.test(doc.line(1).text)) return 0;
    for (let n = 2; n <= doc.lines; n++) if (/^(---|\.\.\.)$/.test(doc.line(n).text)) return Math.min(doc.line(n).to + 1, doc.length);
    return 0;
  }
  forget() { this.sent = null; this.fieldTaken = null; }

  // --- Where the person was ---

  place() {
    const { view } = this.writing, head = view.state.selection.main.head;
    return { head, top: this.writing.anchor() };
  }
  restorePlace({ head, top }) {
    const { view } = this.writing, length = view.state.doc.length;
    view.dispatch({ selection: EditorSelection.cursor(Math.max(this.bodyStart(), Math.min(Number.isInteger(head) ? head : 0, length))), annotations: Transaction.addToHistory.of(false) });
    if (plain(top) && Number.isInteger(top.from) && Number.isFinite(top.offset)) this.writing.restore({ from: Math.min(top.from, length), offset: top.offset });
  }
  startOfBody() {
    const { view } = this.writing;
    view.dispatch({ selection: EditorSelection.cursor(this.bodyStart()), annotations: Transaction.addToHistory.of(false) });
  }

  // --- Internals ---

  current(session) { return this.session !== null && session === this.session; }
  // Leaving a note keeps its place and undo history for a while, and only a bounded number of notes.
  leave() {
    const { writing } = this;
    if (this.id && writing.notes.has(this.id)) {
      const note = writing.notes.get(this.id);
      note.state = writing.view.state;
      note.top = writing.anchor();
      note.leftText = markdownText(writing.view.state);
    }
    for (const [id] of [...writing.notes]) {
      if (writing.notes.size <= limits.rememberedNotes) break;
      if (id !== this.id) writing.notes.delete(id);
    }
  }
  // The saved text differs from the taken text only where the core added the id line. Make that difference around
  // anything typed since, outside the undo history, without moving the caret and without reporting a change.
  applyDifference({ text: before, since }, saved) {
    const { view } = this.writing, most = Math.min(before.length, saved.length);
    let start = 0, end = 0;
    while (start < most && before[start] === saved[start]) start++;
    // Never between the two halves of a line break.
    while (start > 0 && before[start - 1] === "\r" && before[start] === "\n") start--;
    while (end < most - start && before[before.length - 1 - end] === saved[saved.length - 1 - end]) end++;
    while (end > 0 && before[before.length - end] === "\n" && before[before.length - end - 1] === "\r") end--;
    const removed = before.slice(start, before.length - end), inserted = saved.slice(start, saved.length - end);
    // Positions as the editor counts them (a line break is one), then forward through what was typed since.
    const count = text => text.replace(/\r\n?/g, "\n").length;
    const from = count(before.slice(0, start)), to = from + count(removed);
    const place = pos => since ? since.mapPos(pos, -1) : pos;
    const at = place(from);
    // Only added text is placed; if anything typed since touched what was replaced, it is left as it is.
    if (removed && place(to) - at !== to - from) return;
    if (at + (to - from) > view.state.doc.length) return;
    const index = view.state.doc.lineAt(at).number - 1;
    view.dispatch({ changes: { from: at, to: at + (to - from), insert: inserted.replace(/\r\n?/g, "\n") },
      annotations: [trusted.of(true), Transaction.addToHistory.of(false)],
      effects: endingsAt.of({ index, list: separators(inserted) }) });
  }
}
