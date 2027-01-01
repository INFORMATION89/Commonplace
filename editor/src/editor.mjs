import { Mentions } from "./mentions.mjs";
import { EditorState, EditorSelection, Compartment, Transaction } from "@codemirror/state";
import { covered, setCovered, clearOfCovered, pageKeys } from "./covered.mjs";
import { Direction, EditorView, drawSelection, keymap } from "@codemirror/view";
import { history, historyKeymap, standardKeymap, deleteGroupBackward, insertNewline, isolateHistory, undo, redo, undoDepth, redoDepth } from "@codemirror/commands";
import { markdown, markdownLanguage, insertNewlineContinueMarkupCommand } from "@codemirror/lang-markdown";
import { javascriptLanguage, jsxLanguage, typescriptLanguage, tsxLanguage } from "@codemirror/lang-javascript";
import { cssLanguage } from "@codemirror/lang-css";
import { htmlLanguage } from "@codemirror/lang-html";
import { codeFolding, foldable, foldedRanges, foldEffect, forceParsing, unfoldEffect, syntaxHighlighting, syntaxTree, syntaxTreeAvailable } from "@codemirror/language";
import { classHighlighter } from "@lezer/highlight";
import { commands, byId } from "./commands.mjs";
import { Bindings } from "./keys.mjs";
import { formatting, toggleInline } from "./format.mjs";
import { blockChange, checklistPrefix, leaveBlock, prefix, removePrefix } from "./structure.mjs";
import { setHits, titleEndForHidden, visual, boundaryDelete, splitSpans, protectedAt, preserveEndings, markdownText, endingsAt, rerender, trusted, struckSelection } from "./markdown.mjs";
import { environment, imageSizes, resizeImage, onShapeLearned, setColumnWidth } from "./widgets.mjs";
import { refusal, managedName, decodes } from "./files.mjs";
import { newTable, parseTabular, cellLooks, cellLooksRedraw } from "./table.mjs";
import { Cells } from "./cells.mjs";
import { Clipboard, pastedList } from "./clipboard.mjs";
import { indentItems, moveBlock, moveBlockTo, dropPoints, carried, renumber } from "./blocks.mjs";
import { dragField, slide, still } from "./dropslot.mjs";
import { LinkHover } from "./hover.mjs";
import { BlockDrag } from "./dragging.mjs";
import { Places } from "./places.mjs";
import { linkFrom, linkAt, linkChange, linkDraft, pastedUrl, safeUrl, unlink, destination, mentionId, quoted, label, readableLabel, pastedTitle, openDestination } from "./links.mjs";
import { symbolOf } from "./site-icons.mjs";
import { pasteChooser } from "./paste.mjs";
import { find, replacement, outline, highlights, highlightCells, defaults as searchDefaults } from "./search.mjs";
import { statistics, visibleLines, literal } from "./text.mjs";
import { Library } from "./library.mjs";
import { holdPlace, tagAt, tagChange, tailStart, taskLineEnd, dateFields } from "./tasks.mjs";
import { flashLine, flashField } from "./flash.mjs";
import { Styles, localStyles, relocated, setLocal } from "./styles.mjs";
import { columnHold, focusModes, glideToCaret } from "./focus.mjs";
import { caretMotion } from "./interaction.mjs";
import { assets as assetLimits, reading, library as libraryLimits, motion, dragging } from "./config.mjs";
import { dialect } from "./inline.mjs";

// What may stand between the caret and the end of a title: closing marks of bold, code, a link and the like.
const closingMarks = /^(\*|_|~|=|`|\]\([^)]*\)|\]\[[^\]]*\]|\]|<\/\w+>)*$/;
export const apple = /Mac|iPhone|iPad/.test(navigator.platform);
const reduced = matchMedia("(prefers-reduced-motion: reduce)");
const touch = matchMedia("(any-pointer: coarse)");
const enterList = insertNewlineContinueMarkupCommand({ nonTightLists: false });

// Languages the approved Markdown package already brings with it.
const grammars = { javascript: javascriptLanguage, js: javascriptLanguage, json: javascriptLanguage, jsx: jsxLanguage, typescript: typescriptLanguage,
  ts: typescriptLanguage, tsx: tsxLanguage, css: cssLanguage, html: htmlLanguage };
export const codeLanguages = Object.freeze([["", "Plain Text"], ["css", "CSS"], ["html", "HTML"], ["javascript", "JavaScript"], ["json", "JSON"],
  ["typescript", "TypeScript"], ["bash", "Shell"], ["c", "C"], ["csharp", "C#"], ["java", "Java"], ["kotlin", "Kotlin"], ["markdown", "Markdown"],
  ["python", "Python"], ["rust", "Rust"], ["sql", "SQL"], ["swift", "Swift"], ["xml", "XML"], ["yaml", "YAML"]]
  .map(([id, label]) => Object.freeze({ id, label, highlighted: Object.hasOwn(grammars, id) })));
const language = () => markdown({ base: markdownLanguage, extensions: dialect, addKeymap: false, completeHTMLTags: false, pasteURLAsLink: false,
  codeLanguages: info => grammars[info.toLowerCase().split(/[\s{]/)[0]] ?? null });

const full = isolateHistory.of("full");

// One writing surface over a set of notes. The host receives state and
// requests; it never sees CodeMirror. Notes are { id, title, text }.
export class Writing {
  // notes: the notes to start with. None is a window whose notes come from the app (Library): the editor then waits,
  // empty, until it is given one.
  constructor({ parent, titleField, notes, host, assets = new Map(), library = false }) {
    Object.assign(this, { host, titleField, assets });
    const localIcons = new Map();
    this.app = library ? new Library(this, message => host.send(message)) : null;
    this.notes = new Map((notes.length ? notes : [{ id: "", title: "", text: "" }]).map(note => [note.id, { ...note }]));
    this.bindings = new Bindings(apple);
    this.styles = new Styles(document.documentElement);
    this.clipboard = new Clipboard();
    this.presentation = new Compartment();
    this.cursor = new Compartment();
    this.keys = new Compartment();
    this.focusing = focusModes();
    this.flags = { source: false, codeLines: false, chrome: false, emphasis: "off", typewriter: false };
    this.query = { ...searchDefaults };
    this.results = { hits: [], groups: [], truncated: false };
    this.hit = -1;
    this.searching = false;
    this.pending = null;
    this.slashStart = null;
    this.mentions = new Mentions(this);
    this.cells = new Cells({ main: () => this.view, language, keys: () => [keymap.of(this.bound(true))], touch: () => touch.matches,
      input: (view, from, to, text) => this.styledInput(view, from, to, text), changed: update => this.cellChanged(update),
      undo: view => undo(view), redo: view => redo(view) });
    this.environment = {
      // The app has a Tasks view (D-123).
      tasks: () => !!this.app?.tasks,
      mentions: () => !!this.app?.mentions,
      mention: id => this.mentions?.title(id),
      // The bundled symbol for a known site, made once each. Nothing is fetched.
      favicon: source => {
        const svg = symbolOf(source);
        if (svg && !localIcons.has(svg)) localIcons.set(svg, URL.createObjectURL(new Blob([svg], { type: "image/svg+xml" })));
        return localIcons.get(svg);
      },
      asset: source => this.assetFor(source),
      attachment: source => this.app ? this.app.attachment(source) : source.startsWith(assetLimits.folder) ? source : null,
      codeLines: () => this.flags.codeLines,
      openCell: (...args) => this.cells.open(...args),
      addToTable: (...args) => this.cells.append(...args),
      tableLine: (...args) => this.cells.line(...args),
      palette: () => this.styles.palette(this.note)?.colors.map(({ name, hex }) => ({ name, hex })) ?? [],
      // The person clicked what they are looking at: the page stays, wherever the caret is.
      toggleTask: (view, pos) => this.toggleTasks(view, [view.state.doc.lineAt(pos)], false),
      chooseLanguage: (view, pos, rect) => { const code = this.codeAt(pos); if (!code) return; this.hold("code", code.from, view.state.doc.lineAt(code.from).to); this.host.languages({ position: code.from, language: code.language, rect: box(rect) }); },
      copyCode: (view, pos) => { const code = this.codeAt(pos); if (code) this.host.copy(view.state.sliceDoc(code.textFrom, code.textTo)); },
      preview: source => this.host.preview(this.app?.attachment(source) ?? source),
      sizes: (view, pos) => this.run("imageSize", { position: pos }),
      openChip: (view, pos, field, rect) => this.app?.chip(view.state.doc.lineAt(pos), field, box(rect)),
    };
    for (const note of this.notes.values()) this.styles.adopt(note);
    this.note = this.notes.values().next().value;
    this.styles.note = this.note;
    this.view = new EditorView({ parent, state: this.createState(this.note) });
    // A picture's proportions learned after the note was drawn: measure the column and draw again, so heights are right.
    let redraw = 0;
    onShapeLearned(() => { cancelAnimationFrame(redraw); redraw = requestAnimationFrame(() => {
      const line = this.view.contentDOM.querySelector(".cm-line"), style = line && getComputedStyle(line);
      if (line) setColumnWidth(line.clientWidth - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight));
      this.view.dispatch({ effects: rerender.of(null) });
    }); });
    this.listen();
    this.drag = new BlockDrag(this);
    this.hover = new LinkHover({
      // Nothing else open for the text: no paste choice, selection bar or command list.
      busy: () => !!this.chooser || !this.target.state.selection.main.empty || this.slashStart !== null,
      column: () => this.view.contentDOM.getBoundingClientRect(),
    });
    this.show(this.note.id);
    this.empty(!notes.length);
  }

  // No note open: the page shows nothing to edit.
  empty(on) {
    if (on) this.drag?.cancel(true);
    document.documentElement.classList.toggle("empty", on);
    this.view.contentDOM.contentEditable = on ? "false" : "true";
  }

  // --- Setup ---

  extensions(text) {
    return [
      history(),
      // A word or line deletion must undo independently of the preceding typing.
      EditorState.transactionExtender.of(tr => {
        if (!tr.isUserEvent("delete") || tr.startState.doc.length - tr.newDoc.length <= 1) return null;
        return { annotations: full };
      }),
      language(), syntaxHighlighting(classHighlighter), codeFolding({ placeholderText: "…" }),
      preserveEndings(text), environment.of(this.environment), imageSizes, cellLooks, cellLooksRedraw, dragField, localStylesExtension(this.styles), highlights, flashField, holdPlace, clearOfCovered, struckSelection,
      this.presentation.of(this.flags.source ? [] : visual), this.cursor.of(this.cursorExtension()), this.focusing.extension, EditorView.lineWrapping,
      EditorView.contentAttributes.of({ "aria-label": "Note text", spellcheck: "true" }),
      EditorView.updateListener.of(update => this.updated(update)),
      EditorView.inputHandler.of((view, from, to, text) => this.styledInput(view, from, to, text)),
      EditorView.domEventHandlers({
        paste: event => this.pasted(event), copy: (event, view) => !this.flags.source && !!this.clipboard.copy(event, view.state),
        cut: (event, view) => {
          const range = !this.flags.source && this.clipboard.copy(event, view.state);
          if (range) view.dispatch({ changes: range, userEvent: "delete.cut", scrollIntoView: true });
          return !!range;
        },
        drop: event => this.dropped(event), click: event => this.clicked(event), mousedown: event => { this.pressed = { x: event.clientX, y: event.clientY }; },
        mouseup: event => this.released(event),
      }),
      this.keys.of(keymap.of(this.bound())),
      EditorState.transactionFilter.of(tr => this.keepTask(tr)),
      keymap.of([
        ...["Enter", "Backspace", "Delete", "Tab"].map(key => ({ key, run: () => this.edit(key) })),
        { key: "Shift-Tab", run: () => this.edit("Shift-Tab") },
        // As in Apple Notes: Escape, once whatever is open has been closed, collapses a selected range to where it ends. It
        // never moves the keyboard. CodeMirror does not do this by itself.
        { key: "Escape", run: view => {
          const { main } = view.state.selection;
          // Nothing left to close: tell the app, so it can leave the note for the list.
          if (main.empty) { this.host?.leave?.(); return false; }
          view.dispatch({ selection: { anchor: main.head }, scrollIntoView: true, userEvent: "select" });
          return true;
        } },
        ...["ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight"].map(key => ({ key, run: () => this.enterBlock(key) })),
        ...["ArrowLeft", "ArrowRight"].flatMap(key => [{ key, run: () => this.crossMarker(key === "ArrowRight", false) },
          { key: "Shift-" + key, run: () => this.crossMarker(key === "ArrowRight", true) }]),
        { mac: "Ctrl-b", run: () => this.crossMarker(false, false) }, { mac: "Ctrl-f", run: () => this.crossMarker(true, false) },
        { key: "Mod-ArrowLeft", mac: "Alt-ArrowLeft", run: () => this.leaveLine(false), shift: () => this.leaveLine(true) },
        { key: "Mod-Backspace", mac: "Alt-Backspace", run: () => this.deleteStyledWord() },
        // The keys Move Up and Move Down had before Command-Shift stay working beside it.
        ...["Up", "Down"].map(direction => ({ key: "Alt-Arrow" + direction, run: () => { this.run("move" + direction); return true; } })),
        ...["Up", "Down"].map(direction => ({ mac: "Ctrl-Mod-Arrow" + direction, run: () => { this.run("move" + direction); return true; } })),
        ...historyKeymap, ...pageKeys, ...standardKeymap,
      ]),
    ];
  }
  createState(note) {
    return EditorState.create({ doc: note.text, extensions: this.extensions(note.text) });
  }
  cursorExtension() { return reduced.matches || touch.matches ? [] : drawSelection(); }
  bound(cell = false) {
    return commands.filter(command => this.bindings.get(command.id) && !(cell && /^(undo|redo)$/.test(command.id)))
      .map(command => ({ key: this.bindings.get(command.id), preventDefault: true, run: () => { this.run(command.id); return true; } }));
  }
  rebind() {
    this.view.dispatch({ effects: this.keys.reconfigure(keymap.of(this.bound())) });
    this.publish();
  }
  listen() {
    for (const query of [touch, reduced]) query.addEventListener("change", () =>
      this.view.dispatch({ effects: this.cursor.reconfigure(this.cursorExtension()) }));
    for (const query of [this.styles.dark, this.styles.contrasted]) query.addEventListener("change", () => this.restyle());
    for (const type of ["focus", "blur"]) this.titleField.addEventListener(type, () => this.dimTitle());
    this.titleField.addEventListener("input", () => {
      this.rename(this.titleField.value);
    });
    // Leaving the field, or Return, is the person finishing the title.
    this.titleField.addEventListener("change", () => this.app?.titled(this.titleField.value));
    this.titleField.addEventListener("keydown", event => {
      if (event.isComposing || !["Enter", "ArrowDown", "Escape"].includes(event.key)) return;
      event.preventDefault();
      this.view.focus();
      if (event.key !== "Escape") this.view.dispatch({ selection: { anchor: 0 } });
    });
    // Escape followed directly by Tab leaves the note, so the keyboard is never trapped in it.
    this.view.contentDOM.addEventListener("keydown", event => {
      if (event.key === "Escape") this.escaped = true;
      else if (!["Shift", "Control", "Alt", "Meta"].includes(event.key)) this.escaped = false;
    });
    // A click in the note is something between the two keys as well, for CodeMirror's own two-second window too.
    this.view.contentDOM.addEventListener("pointerdown", () => { this.escaped = false; this.view.setTabFocusMode(false); }, true);
    const scrolled = () => {
      this.moved = true;
      this.schedule();
    };
    window.addEventListener("scroll", scrolled, { passive: true });
    // The person moving on their own ends the place kept through a side ease.
    for (const type of ["wheel", "keydown", "pointerdown"])
      window.addEventListener(type, () => { this.sidePlace = null; }, { capture: true, passive: true });
    window.addEventListener("resize", scrolled);
    // A new width wraps the lines anew: put the row that was first in view back below the toolbar. It is the row
    // noted before the resizing began (`paint`), so a window dragged narrower and wider does not drift.
    let width = window.innerWidth;
    window.addEventListener("resize", () => {
      if (window.innerWidth === width) return;
      width = window.innerWidth;
      if (this.kept?.doc !== this.view.state.doc || window.scrollY <= 0) return;
      this.view.requestMeasure();
      this.restore(this.kept.place);
    });
  }
  // The title belongs to the note, never to its Markdown. Renaming keeps the
  // note's colours.
  rename(text) {
    this.note.title = text.replace(/\s+/g, " ").trim() || (this.app ? libraryLimits.untitled : "");
    if (this.titleField.value !== text) this.titleField.value = text;
    this.titleField.parentNode.dataset.value = text;
    this.publish();
  }

  // Keep each note's text, undo history and caret while another is open.
  show(id) {
    const next = this.notes.get(id);
    if (!next) return;
    this.drag?.cancel(true);
    this.cells.active?.close();
    this.unflash();
    if (this.note !== next) {
      this.note.state = this.view.state;
      this.note.top = this.anchor();
    }
    this.note = next;
    this.slashStart = this.pending = this.counts = this.formats = null;
    this.mentions.close();
    this.host.slash?.(null);
    this.chooser?.close();
    this.rename(this.app && next.title === libraryLimits.untitled ? "" : next.title);
    this.styles.apply(next);
    if (this.view.state !== next.state) {
      this.places.leave();
      this.view.setState(next.state ?? this.createState(next));
    }
    this.view.dispatch({ effects: [
      this.presentation.reconfigure(this.flags.source ? [] : visual), this.cursor.reconfigure(this.cursorExtension()),
      this.keys.reconfigure(keymap.of(this.bound())), ...this.focusing.effects(this.flags), rerender.of(null),
    ] });
    forceParsing(this.view, next.state ? this.view.viewport.to : this.view.state.doc.length, reading.parseMs);
    if (next.top) this.restore(next.top); else window.scrollTo(0, 0);
    this.clearSearch();
    this.publish();
  }
  // How much of the page the app's toolbar and panels now lie over. The reading place is kept below them.
  // New sides ease the column to its place (writing.css), except in the first message and with Reduce Motion.
  // Resolves when the page is at rest, so that the app can then change its width.
  cover(sizes) {
    const root = document.documentElement, main = document.querySelector("main");
    const { doc } = this.view.state;
    // While the sides ease, the lines are still rewrapping: keep the place from before the first ease.
    if (this.sideGlide == null || this.sidePlace?.doc !== doc)
      this.sidePlace = window.scrollY > 0 ? { doc, place: this.anchor() } : null;
    const before = getComputedStyle(main), from = [before.marginLeft, before.marginRight];
    const sides = [covered.left, covered.right].join();
    const changed = setCovered(sizes);
    // A hold is answered once the page has painted, so the app can uncover a wider web view without a bare strip.
    const painted = () => covered.right > 0 && covered.right < 1 && !document.hidden
      ? new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(() => resolve(true)))) : true;
    if (!changed) return this.sideGlide == null ? painted() : this.sliding;
    // Less than a pixel on the right only holds the layout width, ahead of a wider web view.
    const held = covered.right > 0 && covered.right < 1;
    const moved = [covered.left, covered.right].join() !== sides;
    const ease = moved && this.sided && !held && !still();
    this.sided = true;
    // New sides end a running ease here, so that its timer cannot act on them later.
    if (moved) {
      clearTimeout(this.sideGlide);
      this.sideGlide = null;
      root.classList.remove("sides-moving");
      this.settled?.(true);
      this.settled = null;
    }
    if (ease) {
      root.style.setProperty("--slide-time", motion.slideMs + "ms");
      root.style.setProperty("--slide-ease", motion.slideEasing);
      // Start from where the margins are now, then let go.
      root.style.setProperty("--from-left", from[0]);
      root.style.setProperty("--from-right", from[1]);
      void main.offsetWidth;
      root.classList.add("sides-moving");
      void main.offsetWidth;
    }
    root.style.removeProperty("--from-left");
    root.style.removeProperty("--from-right");
    if (moved) root.style.removeProperty("--held-right");
    // While something lies over the right, keep the layout width in page points: the web view can then narrow
    // or widen on that side without moving a thing.
    const hold = () => {
      if (covered.right > 0) root.style.setProperty("--held-right", `max(0px, calc(100% - ${window.innerWidth - covered.right}px))`);
    };
    const settle = () => {
      if (this.sidePlace?.doc === this.view.state.doc) this.restore(this.sidePlace.place);
      this.sidePlace = null;
      this.publish();
    };
    this.view.requestMeasure();
    if (!ease) {
      if (moved) hold();
      // A change of the top alone leaves a running ease to settle itself.
      if (this.sideGlide == null) settle();
      return painted();
    }
    clearTimeout(this.columnGlide);
    root.classList.remove("column-moving");
    this.columnGlide = null;
    this.sliding = new Promise(resolve => {
      this.settled = resolve;
      this.sideGlide = setTimeout(() => {
        this.sideGlide = null;
        root.classList.remove("sides-moving");
        hold();
        settle();
        this.settled = null;
        resolve(true);
      }, motion.slideMs);
    });
    this.follow();
    return this.sliding;
  }
  // The caret and selection are drawn from measured places, and CodeMirror looks again only some time after its
  // width stops changing. Measure on every frame of a slide, so that they stay on their text.
  follow() {
    cancelAnimationFrame(this.following);
    const frame = () => {
      this.view.requestMeasure();
      this.cells.view?.requestMeasure();
      if (this.sideGlide != null) this.following = requestAnimationFrame(frame);
    };
    this.following = requestAnimationFrame(frame);
  }
  // First row of text in view and its offset below the covered top, to survive any reflow. The
  // row, not its paragraph: a long paragraph may begin far above the window.
  anchor() {
    const { view } = this, { doc } = view.state, x = view.contentDOM.getBoundingClientRect().left;
    const { top } = covered;
    const block = view.lineBlockAtHeight(Math.max(0, top - view.documentTop));
    // Half a row at a time, so that none is passed over.
    const step = view.defaultLineHeight / 2, shown = pos => doc.lineAt(pos).text.trim() && view.coordsAtPos(pos, 1)?.bottom > top;
    let from = block.from;
    for (let y = top; y < window.innerHeight && !shown(from); y += step) from = Math.max(from, view.posAtCoords({ x, y }, false));
    // The top of the text itself, because that is what scrolling to it aligns.
    return { from, offset: (view.coordsAtPos(from, 1)?.top ?? view.documentTop + view.lineBlockAt(from).top) - top };
  }
  // Put the remembered line back where it was, even when it began above the
  // window (a negative offset). Lines out of sight have estimated heights, so
  // look where it really landed and correct again. Two passes usually do.
  restore({ from, offset }) {
    const { view } = this, at = Math.min(from, view.state.doc.length);
    for (let pass = 0; pass < reading.restorePasses; pass++) {
      view.dispatch({ effects: EditorView.scrollIntoView(at, { y: "start", yMargin: offset }) });
      const top = view.coordsAtPos(at, 1)?.top;
      if (top !== undefined && Math.abs(top - covered.top - offset) <= 1) break;
    }
  }

  // --- Where commands apply ---

  get raw() { return !this.view.state.field(visual, false); }
  // Inline formatting works inside the open table cell.
  get target() { return this.cells.view ?? this.view; }
  get text() { return markdownText(this.view.state); }
  // A span the app is about to be told of, by where it starts or by another position in it.
  places = new Places();
  hold(kind, from, to, at = from, draft) { this.places.hold(kind, at, from, to, this.view.state.doc, draft); }
  holdLine(kind, position) { this.hold(kind, position, this.view.state.doc.lineAt(position).to); }
  // Where a position the app sends back now is; -1, which holds nothing, when its text is gone.
  placed(kinds, position) {
    const found = this.places.find(kinds, position, this.view.state.doc);
    return found === undefined ? position : found?.from ?? -1;
  }
  // The picture, or picture shown as a file, on the line of a position.
  pictureAt(pos = this.view.state.selection.main.head) {
    if (pos < 0) return null;
    const line = this.view.state.doc.lineAt(Math.min(pos, this.view.state.doc.length));
    const found = this.view.state.field(visual, false)?.images.find(image => image.solo && image.from >= line.from && image.from <= line.to);
    if (!found) return null;
    const source = found.source ?? found.url;
    return this.assetFor(source)?.image ? { ...found, source } : null;
  }
  // Only the leading "!" differs between the two forms.
  togglePictureForm(position) {
    const picture = this.pictureAt(position);
    if (!picture) return false;
    this.dispatch(this.view, { changes: picture.file ? { from: picture.from, insert: "!" } : { from: picture.from, to: picture.from + 1 } });
    return true;
  }
  chooseImageSize(position) {
    const picture = this.pictureAt(position);
    if (!picture || picture.file) return false;
    const rect = this.view.coordsAtPos(picture.from);
    this.holdLine("picture", picture.from);
    this.host.sizes({ position: picture.from, width: this.view.state.field(imageSizes).get(picture.source) ?? null,
      choices: [{ label: "Automatic", width: null }, ...assetLimits.sizes], rect: rect && box(rect) });
    return true;
  }
  setImageWidth({ position, width }) {
    position = this.placed(["picture"], position);
    const picture = this.pictureAt(position);
    if (!picture || (width !== null && !Number.isFinite(width))) return false;
    const { widthStep: step, minWidth: least } = assetLimits;
    const next = width === null ? null : Math.max(least, Math.min(100, Math.round(width / step) * step));
    this.view.dispatch({ effects: resizeImage.of({ source: picture.source, width: next }), userEvent: "input.resize" });
    this.publish();
    return true;
  }
  codeAt(pos) { return this.view.state.field(visual, false)?.codes.find(code => code.from <= pos && pos <= code.to) ?? null; }

  dispatch(view, spec, event = "input", follow = true) {
    view.dispatch({ ...spec, annotations: [...[spec.annotations ?? []].flat(), full], userEvent: event, scrollIntoView: follow });
  }

  // Redo would put the caret after everything the edit added, inside the tag. A selection step after the edit
  // makes history keep the caret where the edit left it.
  keepCaret() { this.view.dispatch({ selection: this.view.state.selection }); }

  status(id, at) {
    const command = byId.get(id), { state } = this.view, cell = !!this.cells.active;
    if (!command) return { enabled: false, active: false };
    const on = (enabled, active = false) => ({ enabled, active });
    if (command.category === "Table") return on(cell && !this.raw);
    if (this.raw && /^(Format|Paragraph|Insert)$/.test(command.category)) return on(false);
    if (command.marker || command.block !== undefined) {
      const { enabled, active } = (this.formats ??= formatting(this.target.state)).status(command);
      return on(enabled, this.pending === command ? !active || active === "mixed" : active);
    }
    const line = state.doc.lineAt(state.selection.main.head);
    const block = !this.raw && !cell && state.field(visual).blocks.get(line.from);
    switch (id) {
      case "mention": return on(!!this.app?.mentions && !this.raw && !cell);
      case "newTask": return on(!!this.app?.tasks && !cell && this.canStartTask());
      case "tasksTag": {
        const found = this.app?.tasks && !this.raw && !cell ? this.tagFor(at) : null;
        return on(!!found, !!found?.remove);
      }
      case "link": return on(!cell && !!linkDraft(state), !!linkAt(state, state.selection.main.head));
      case "toggleTask": return on(block?.task != null, !!block?.task);
      case "indent": case "outdent": return on(block?.kind === "list");
      case "undo": return on(undoDepth(state) > 0);
      case "redo": return on(redoDepth(state) > 0);
      case "source": return on(true, this.flags.source);
      case "codeLines": return on(!this.raw, this.flags.codeLines);
      case "pictureForm": return on(!!this.pictureAt(at));
      case "imageSize": return on(!!this.pictureAt(at) && !this.pictureAt(at).file);
      case "fold": case "foldAll": case "unfoldAll": case "outline": return on(!this.raw);
      case "focus.chrome": return on(true, this.flags.chrome);
      case "focus.paragraph": return on(true, this.flags.emphasis === "paragraph");
      case "focus.sentence": return on(true, this.flags.emphasis === "sentence");
      case "focus.typewriter": return on(true, this.flags.typewriter);
      case "focus.off": return on(this.flags.chrome || this.flags.typewriter || this.flags.emphasis !== "off");
      case "copyMarkdown": case "upperCase": case "lowerCase": case "capitalize": case "findSelection": return on(!this.target.state.selection.main.empty);
      case "findNext": case "findPrevious": return on(this.results.hits.length > 0);
      case "moveUp": case "moveDown": return on(!cell);
      case "selectBlock": // Unread to the end: offered, and the command itself reads on.
        return on(!cell && !this.raw && (!syntaxTreeAvailable(this.view.state) || !!carried(this.view.state, this.view.state.selection.main.head)));
      default: return on(command.category !== "Insert" || !cell);
    }
  }

  // Every route to a command ends here: menus, keys, toolbars and slash.
  run(id, args = {}) {
    const command = byId.get(id);
    if (!command || this.target.composing) return false;
    this.formats = null;
    if (!args.slash && !this.status(id, args.position).enabled) return false;
    const done = this.perform(command, args);
    this.formats = null;
    this.publish();
    return done !== false;
  }
  perform(command, { slash = null, ...args }) {
    const { view } = this, { id } = command;
    if (command.marker) return this.inline(command, slash);
    if (command.block !== undefined) return this.block(command, slash);
    if (id === "newTask") return this.startTask(slash);
    if (slash) this.dispatch(view, { changes: slash, selection: { anchor: slash.from } });
    if (id === "table.rowMenu" || id === "table.columnMenu") return this.cells.menu(id === "table.rowMenu" ? "row" : "column");
    if (command.category === "Table") return this.cells.edit(id.slice(6)) || (id === "table.delete" && this.deleteTable());
    switch (id) {
      case "mention": return this.mentions.begin();
      case "undo": return undo(view);
      case "redo": return redo(view);
      case "link": { const draft = linkDraft(view.state); if (draft) { this.hold("link", draft.from, draft.to, draft.from, draft); this.host.link({ ...draft, rect: this.rect(draft.from, draft.to) }); } return !!draft; }
      case "tasksTag": {
        const here = args.position === undefined, found = this.tagFor(args.position), range = view.state.selection.main;
        // An empty box keeps the caret where its title goes.
        const stays = found?.caret !== undefined && range.empty && view.state.doc.lineAt(range.head).from === view.state.doc.lineAt(found.changes[0].from).from;
        if (found) {
          this.dispatch(view, { changes: found.changes, ...(stays ? { selection: { anchor: found.caret } } : {}) }, "input", here);
          this.keepCaret();
        }
        return !!found;
      }
      case "toggleTask": return this.toggleTasks(view, formatting(view.state).lines.map(entry => entry.line));
      case "indent": case "outdent": return this.indent(id === "indent");
      case "moveUp": case "moveDown": return this.move(id === "moveUp");
      case "selectBlock": return this.selectBlock(view.state.selection.main.head);
      case "table": return this.insertTable(args.values);
      case "codeBlock": return this.insertCode(args.language ?? "");
      case "divider": return this.insertBlock("---", null);
      case "attachment": return args.source ? this.insertAsset(args) : (this.host.chooseAsset(id), true);
      case "pastePlain": case "pasteMarkdown":
        if (args.text === undefined) { this.host.readClipboard(id); return true; }
        return this.insertText(id === "pastePlain" && !this.raw ? this.literalHere(args.text) : args.text);
      case "copyMarkdown": { const { from, to } = this.target.state.selection.main; this.host.copy(this.target.state.sliceDoc(from, to)); return true; }
      case "upperCase": return this.transform(text => text.toLocaleUpperCase());
      case "lowerCase": return this.transform(text => text.toLocaleLowerCase());
      case "capitalize": return this.transform(text => text.toLocaleLowerCase().replace(/(^|[^\p{L}\p{N}\p{M}'’])(\p{L})/gu, (_, before, letter) => before + letter.toLocaleUpperCase()));
      case "source": return this.toggleSource();
      case "fold": return this.fold();
      case "foldAll": case "unfoldAll": return this.foldEvery(id === "foldAll");
      case "pictureForm": return this.togglePictureForm(args.position);
      case "imageSize": return this.chooseImageSize(args.position);
      case "codeLines": this.flags.codeLines = !this.flags.codeLines; view.dispatch({ effects: rerender.of(null) }); return true;
      case "findSelection": { const { from, to } = this.target.state.selection.main; this.search({ text: this.target.state.sliceDoc(from, to) }); return true; }
      case "findNext": case "findPrevious": return this.stepHit(id === "findNext" ? 1 : -1);
      case "focus.paragraph": case "focus.sentence": { const mode = id.slice(6); return this.focusOn({ emphasis: this.flags.emphasis === mode ? "off" : mode }); }
      case "focus.typewriter": return this.focusOn({ typewriter: !this.flags.typewriter });
      case "focus.chrome": return this.focusOn({ chrome: !this.flags.chrome });
      case "focus.off": return this.focusOn({ chrome: false, typewriter: false, emphasis: "off" });
      // Panels, search and settings belong to the platform.
      default: this.host.present(id); return true;
    }
  }

  // --- Text formatting ---

  inline(command, slash) {
    const view = this.target, { state } = view, range = state.selection.main, context = formatting(state);
    const { enabled, active, span } = context.status(command);
    if (!enabled && !slash) return false;
    if (slash || (range.empty && !span)) {
      this.pending = this.pending === command ? null : command;
      if (slash) this.dispatch(view, { changes: slash, selection: { anchor: slash.from } });
      return true;
    }
    this.pending = null;
    const spec = toggleInline(state, command, context);
    if (!spec) return false;
    const tr = state.update(spec, { annotations: full, userEvent: "input", scrollIntoView: true });
    // Refuse delimiter collisions that Markdown cannot parse as requested.
    if (tr.docChanged && formatting(tr.state).status(command).active !== (active !== true)) return false;
    view.dispatch(tr);
    return true;
  }
  block(command, slash) {
    const { view } = this, range = view.state.selection.main, context = formatting(view.state);
    this.pending = null;
    if (slash) {
      this.dispatch(view, { changes: { ...slash, insert: command.block }, selection: { anchor: slash.from + command.block.length } });
      return true;
    }
    const remove = context.status(command).active === true && command.block !== "";
    const lines = context.lines.filter(({ line }) => context.lines.length === 1 || line.text.trim());
    const plain = command.block === "" || remove;
    const changes = lines.map(({ line, block }, i) => {
      const change = blockChange(line, command, block ?? null, remove);
      return plain && !i ? leaveBlock(view.state.doc, line, block, change) : change;
    });
    const set = view.state.changes(changes), { changes: all, map } = this.numbered(set, command.id === "number");
    this.dispatch(view, { changes: all, selection: range.empty ? { anchor: map(set.mapPos(range.head, 1)) } : undefined });
    return true;
  }
  // The tag change for the caret's line, or for the line a right-click reported. That one is made only while the line
  // reads as it did and the change is still the one its menu named.
  tagFor(at) {
    const { state } = this.view;
    if (at === undefined) return tagAt(state, state.selection.main.head);
    const held = this.places.find(["tag"], at, state.doc), found = held ? tagAt(state, held.from) : null;
    return found && found.remove === held.draft ? found : null;
  }
  holdTag(position) {
    const line = this.view.state.doc.lineAt(position);
    this.hold("tag", line.from, line.to, position, tagAt(this.view.state, position)?.remove);
  }
  // Two edits that would part an empty Task from its box are changed: deleting the space kept for its title does
  // nothing, and lines pasted into a Task's title go after the line, which keeps its tag and dates.
  keepTask(tr) {
    // A deletion the browser makes by itself arrives as typing that inserts nothing.
    const typed = tr.isUserEvent("input.type") && !tr.isUserEvent("input.type.compose");
    if (!this.app?.tasks || !tr.docChanged || !(typed || tr.isUserEvent("delete")) || !tr.startState.field(visual, false)) return tr;
    const changes = [];
    tr.changes.iterChanges((from, to, at, end, text) => changes.push({ from, to, at, text }));
    if (changes.length !== 1 || typed && changes[0].text.length) return tr;
    const [{ from, to, at }] = changes, line = tr.startState.doc.lineAt(from);
    const block = tr.startState.field(visual).blocks.get(line.from);
    if (block?.task == null) return tr;
    const tail = tailStart(line.text), empty = to <= line.to && tail !== null && tail <= block.raw.length;
    if (!empty || !tr.startState.selection.main.empty) return tr;
    // A deletion that starts in the blank before the tag or date must leave two spaces there.
    const start = line.from + block.raw.length, blank = start + /^\s*/.exec(line.text.slice(block.raw.length))[0].length;
    return from >= start && from < blank && /\]\s\s/.test(line.text) && !/\]\s\s+(?:#task|📅|⏰|\()/u.test(tr.newDoc.lineAt(at).text) ? [] : tr;
  }
  // Where Checklist can be, and the line can carry the tag: no block id to stay last, and not already in Tasks.
  canStartTask() {
    const { state } = this.view, line = state.doc.lineAt(state.selection.main.head);
    if (!(this.formats ??= formatting(state)).status(byId.get("task")).enabled || /\s\^[\w-]+\s*$/.test(line.text)) return false;
    return state.field(visual).blocks.get(line.from)?.task == null || tagChange(line.text)?.remove === false;
  }
  // The selected lines become checklist lines that carry `#task`, in one step. An empty one takes the caret where the
  // title goes; a line that had text keeps the caret where it was.
  startTask(slash) {
    const { view } = this;
    // Typed after "/": the typed text goes in the same step.
    const taken = view.state.changes(slash ?? []);
    const from = slash ? view.state.update({ changes: taken, selection: { anchor: slash.from } }).state : view.state;
    const context = formatting(from), range = from.selection.main;
    // A line with a block id is left as it is: the id stays last, and no checkbox is made without its tag.
    const lines = context.lines.filter(({ line }) => (context.lines.length === 1 || line.text.trim()) && !/\s\^[\w-]+\s*$/.test(line.text));
    this.pending = null;
    const set = from.changes(lines.filter(({ block }) => block?.task == null).map(({ line, block }) =>
      blockChange(line, byId.get("task"), block ?? null, false)));
    const made = from.update({ changes: set }).state;
    const adds = [];
    let title = null;
    for (const { line } of lines) {
      const next = made.doc.lineAt(set.mapPos(line.from, 1)), found = tagChange(next.text);
      if (!found || found.remove) continue;
      if (found.caret !== undefined) title = next.from + found.caret;
      adds.push({ from: next.from + found.changes[0].from, insert: found.changes[0].insert });
    }
    const tags = made.changes(adds), own = set.compose(tags), all = taken.compose(own);
    if (all.empty) return false;
    const head = lines.length === 1 && title !== null ? title : tags.mapPos(set.mapPos(range.head, 1), -1);
    this.dispatch(view, { changes: all, selection: range.empty ? { anchor: head } : { anchor: own.mapPos(range.anchor), head: own.mapPos(range.head) } });
    this.keepCaret();
    return true;
  }
  // Return on a Task line with no date (D-123): at the end of its title it starts the next Task, and on an empty one
  // it leaves the list, or its level of it, and takes the tag with it.
  enterTask(line, block) {
    const { view } = this, { state } = view, range = state.selection.main;
    if (this.raw || !range.empty || block?.task == null) return false;
    // At the end of a dated task's title, the tag and dates stay where they are: they may be shown in words.
    const fields = dateFields(line.text);
    if (fields) {
      const tail = line.from + Math.max(tailStart(line.text) ?? fields.from, block.raw.length);
      if (range.head < line.from + block.raw.length || range.head >= line.from + fields.from
        || range.head < tail && !closingMarks.test(state.sliceDoc(range.head, tail))) return false;
      let made = null;
      if (!enterList({ state: state.update({ selection: { anchor: line.to }, filter: false }).state, dispatch: tr => { made = tr; } })) return false;
      view.dispatch({ changes: made.changes, selection: made.newSelection, annotations: full, userEvent: "input.type", scrollIntoView: true });
      return true;
    }
    if (!this.app?.tasks) return false;
    const end = taskLineEnd(line.text), start = line.from + block.raw.length;
    if (!end || range.head < start) return false;
    // The end of a title in bold, code or a link is before its closing marks.
    const tagFrom = line.from + end.from;
    if (end.title && range.head < tagFrom && !closingMarks.test(state.sliceDoc(range.head, tagFrom))) return false;
    let next = null;
    const take = tr => { next = tr; };
    if (end.title) {
      if (!enterList({ state: state.update({ selection: { anchor: line.to }, filter: false }).state, dispatch: take })) return false;
      let made = next.state.selection.main.head;
      // A numbered list continues without its box, so the Task brings one.
      const box = "[ ] ", boxed = /\[ \]\s*$/.test(next.state.doc.lineAt(made).text);
      const tags = next.state.changes({ from: made, insert: boxed ? " #task" : box + " #task" });
      if (!boxed) made += box.length;
      view.dispatch({ changes: next.changes.compose(tags), selection: { anchor: made },
        annotations: full, userEvent: "input.type", scrollIntoView: true });
      this.keepCaret();
      return true;
    }
    if (block.depth < 2) {
      const change = leaveBlock(state.doc, line, block, { from: line.from, to: line.to, insert: "" });
      this.dispatch(view, { changes: change, selection: { anchor: change.from + change.insert.length } }, "input.type");
      return true;
    }
    // The box goes too while the level changes: a numbered item still holding one is not empty to Markdown.
    const marked = line.from + /^(?:\s*>)*\s*(?:[-*+]|\d+[.)])\s+/.exec(line.text)[0].length;
    const clear = state.changes({ from: marked, to: line.to });
    if (!enterList({ state: state.update({ changes: clear, selection: { anchor: marked }, filter: false }).state, dispatch: take })) return false;
    const made = next.state.selection.main.head, box = "[ ] ";
    const boxed = next.state.changes(/\[ \]\s*$/.test(next.state.doc.lineAt(made).text) ? [] : { from: made, insert: box });
    view.dispatch({ changes: clear.compose(next.changes).compose(boxed), selection: { anchor: boxed.mapPos(made, 1) },
      annotations: full, userEvent: "input.type", scrollIntoView: true });
    this.keepCaret();
    return true;
  }
  toggleTasks(view, lines, follow = true) {
    const { blocks } = view.state.field(visual);
    const tasks = lines.map(line => ({ line, block: blocks.get(line.from) })).filter(({ block }) => block?.task != null);
    if (!tasks.length) return false;
    const check = tasks.some(({ block }) => !block.task);
    // Checking an open repeating task is the app's to do, where the app says it can.
    const repeats = check && this.app?.completes ? tasks.filter(({ line, block }) => !block.task && line.text.includes("🔁")) : [];
    const own = tasks.filter(task => !repeats.includes(task));
    if (own.length) this.dispatch(view, { changes: own.map(({ line, block }) => {
      const at = line.from + block.raw.lastIndexOf("[") + 1;
      return { from: at, to: at + 1, insert: check ? "x" : " " };
    }) }, "input", follow);
    if (repeats.length === 1) this.app.completeTask(view.state.doc.line(repeats[0].line.number));
    else if (repeats.length) this.host.notice("Check repeating tasks one at a time.");
    return true;
  }
  indent(deeper) {
    const specs = indentItems(this.view.state, deeper);
    if (!specs) return false;
    this.dispatch(this.view, { changes: this.numbered(specs).changes });
    return true;
  }
  move(up) {
    const { view } = this, result = moveBlock(view.state, up);
    if (!result) return false;
    const { changes, map } = this.numbered(result.changes, result.items);
    // The neighbour moves, so a caret at the edge of the user's block must be
    // told which side of the inserted text to stay on.
    this.dispatch(view, { changes, selection: view.state.selection.map(changes, up ? -1 : 1),
      effects: [...this.refolded(result.jump, map(result.jump.start)), ...(result.endings ? [endingsAt.of({ index: 0, list: result.endings })] : [])],
      annotations: relocated.of({ ...result.jump, start: map(result.jump.start) }) }, "move.line");
    return true;
  }
  // Folds inside moved text are deleted with it, so fold them again where the text lands.
  refolded({ from, to }, start) {
    const effects = [];
    foldedRanges(this.view.state).between(from, to, (a, b) => { if (a >= from && b <= to) effects.push(foldEffect.of({ from: a - from + start, to: b - from + start })); });
    return effects;
  }
  // Drag and drop: where a block may land, and the move itself.
  dropPoints(pos, ms) { return this.raw ? null : dropPoints(this.view.state, pos, ms); }
  // Select what the handle at pos carries; with extend, grow the selection to include it.
  selectBlock(pos, extend = false) {
    const { view } = this, run = this.raw ? null : carried(view.state, pos);
    if (!run) return false;
    this.cells.active?.close();
    const { from, to } = extend ? view.state.selection.main : run;
    view.dispatch({ selection: { anchor: Math.min(from, run.from), head: Math.max(to, run.to) }, userEvent: "select", scrollIntoView: false });
    return true;
  }
  // follow: the page goes to the caret. A drop with the pointer does not: the block lands where the slot was.
  moveBlockTo(pos, place, effects = [], follow = true) {
    const { view } = this, result = this.raw ? null : moveBlockTo(view.state, pos, place);
    if (!result) return false;
    const { changes, map } = this.numbered(result.changes, result.items);
    this.dispatch(view, { changes, selection: result.selection && { anchor: map(result.selection.anchor) },
      effects: [this.refolded(result.jump, map(result.jump.start)), ...(result.endings ? [endingsAt.of({ index: 0, list: result.endings })] : []), effects].flat(),
      annotations: relocated.of({ ...result.jump, start: map(result.jump.start) }) }, "move.line", follow);
    return true;
  }
  // A change plus the renumbering of the ordered lists it touched, as one
  // change, so one undo takes back both. map moves a position made after the
  // first part through the second.
  numbered(specs, renumberAll = true) {
    const { state } = this.view, first = state.changes(specs);
    let from = state.doc.length, to = 0;
    first.iterChangedRanges((a, b) => { from = Math.min(from, a); to = Math.max(to, b); });
    const next = state.update({ changes: first }).state;
    const second = next.changes(renumberAll ? renumber(next, first.mapPos(from, -1), first.mapPos(to, 1)) : []);
    return { changes: first.compose(second), map: pos => second.mapPos(pos) };
  }
  transform(change) {
    const view = this.target, { from, to } = view.state.selection.main, changes = [];
    // Change visible words only. Markers and addresses keep their spelling.
    const source = this.raw ? [{ pieces: [{ from, length: to - from }] }] : visibleLines(view.state);
    for (const line of source) for (const piece of line.pieces) {
      const a = Math.max(from, piece.from), b = Math.min(to, piece.from + piece.length);
      if (a >= b) continue;
      const text = view.state.sliceDoc(a, b), next = change(text);
      if (next !== text) changes.push({ from: a, to: b, insert: next });
    }
    if (!changes.length) return false;
    const set = view.state.changes(changes);
    this.dispatch(view, { changes: set, selection: { anchor: set.mapPos(from, -1), head: set.mapPos(to, 1) } });
    return true;
  }

  // --- Insertion ---

  // Put a block on its own lines, replacing an empty line.
  insertBlock(text, caret) {
    const { view } = this, { doc } = view.state, line = doc.lineAt(view.state.selection.main.to);
    const empty = !line.text.trim();
    const before = empty ? (line.number > 1 && doc.line(line.number - 1).text.trim() ? "\n" : "") : "\n\n";
    const from = empty ? line.from : line.to;
    const next = line.number < doc.lines ? doc.line(line.number + 1) : null;
    const after = !next ? "\n" : next.text.trim() ? "\n" : "";
    const start = from + before.length;
    this.dispatch(view, { changes: { from, to: line.to, insert: before + text + after },
      selection: { anchor: caret === null ? Math.min(start + text.length + 1, doc.length - (line.to - from) + before.length + text.length + after.length) : start + caret } });
    return start;
  }
  insertTable(values) {
    const text = values ? newTable(Math.max(1, values.length - 1), values[0].length, values) : newTable();
    const start = this.insertBlock(text, null);
    return this.cells.focus(start, 0, 0);
  }
  insertCode(name) {
    const { view } = this, { from, to } = view.state.selection.main;
    const selected = view.state.sliceDoc(from, to);
    if (selected.trim() && view.state.doc.lineAt(from).from === from && view.state.doc.lineAt(to).to === to) {
      const ticks = "`".repeat(Math.max(3, ...(selected.match(/`+/g) ?? []).map(run => run.length + 1)));
      this.dispatch(view, { changes: { from, to, insert: ticks + name + "\n" + selected + "\n" + ticks }, selection: { anchor: from + ticks.length + name.length + 1 } });
      return true;
    }
    this.insertBlock("```" + name + "\n\n```", 4 + name.length);
    return true;
  }
  setLanguage({ position, language: name }) {
    const code = this.codeAt(this.placed(["code"], position));
    if (!code || !/^[\w#+.-]*$/.test(name)) return false;
    this.dispatch(this.view, { changes: { from: code.info.from, to: code.info.to, insert: name } });
    return true;
  }
  insertAsset({ source, alt = "", caption = "" }) {
    const name = decodeURIComponent(source.slice(source.lastIndexOf("/") + 1)), asset = this.assetFor(source);
    // A file's name is text, never formatting.
    const words = literal((alt || name).replace(/[\r\n]+/g, " "));
    const title = caption ? ` "${quoted(caption)}"` : "";
    this.insertBlock((asset?.image ? "!" : "") + "[" + words + "](" + destination(source) + title + ")", null);
    return true;
  }
  assetFor(source) { return this.app ? this.app.asset(source) : this.assets.get(source) ?? null; }
  // The browser preview keeps temporary copies. A window with notes from the app keeps files in the library, through the app.
  addAsset({ name, type, bytes, broken = false }) {
    const refused = refusal(name, bytes.byteLength);
    if (refused) { this.host.notice(refused); return null; }
    const clean = managedName(name), dot = clean.lastIndexOf("."), stem = dot > 0 ? clean.slice(0, dot) : clean, extension = dot > 0 ? clean.slice(dot) : "";
    const taken = new Set([...this.assets.keys()].map(key => key.toLowerCase()));
    let source = assetLimits.folder + clean;
    for (let n = 2; taken.has(source.toLowerCase()); n++) source = assetLimits.folder + stem + "-" + n + extension;
    const image = !broken && assetLimits.imageTypes.includes(type);
    this.assets.set(source, { url: image ? URL.createObjectURL(new Blob([bytes], { type })) : null, size: bytes.byteLength, image, type });
    this.host.stored?.({ source, type, bytes });
    this.view.dispatch({ effects: rerender.of(null) });
    return source;
  }
  async addFiles(files) {
    const note = this.note;
    // Never into another note, or one loaded again, while a file is being read.
    const moved = () => this.note !== note && (this.host.notice("The note changed, so the files were not added."), true);
    for (const file of files) {
      // Size and kind are checked before a byte is read.
      const refused = refusal(file.name, file.size);
      if (refused) { this.host.notice(refused); continue; }
      let bytes;
      try { bytes = await file.arrayBuffer(); } catch {
        // A folder dressed as a document, or a file gone since it was chosen.
        this.host.notice(`“${file.name}” could not be read.`);
        continue;
      }
      const broken = assetLimits.imageTypes.includes(file.type) && !(await decodes(file));
      if (moved()) break;
      const source = this.app ? await this.app.keep({ name: file.name, type: file.type, bytes }) : this.addAsset({ name: file.name, type: file.type, bytes, broken });
      if (moved()) break;
      if (source) this.insertAsset({ source, alt: file.name.replace(/\.[^.]+$/, "") });
    }
    this.publish();
  }
  literalHere(text) {
    const { state } = this.target;
    return !this.cells.active && protectedAt(state, state.selection.main.head) ? text : literal(text);
  }
  insertText(text) {
    const view = this.target;
    this.dispatch(view, view.state.replaceSelection(text.replace(/\r\n?/g, "\n")), "input.paste");
    return true;
  }
  pasted(event) {
    const data = event.clipboardData;
    if (!data || this.raw) return false;
    if (data.files.length) { event.preventDefault(); this.addFiles([...data.files]); return true; }
    const text = data.getData("text/plain"), { state } = this.view, range = state.selection.main;
    if (protectedAt(state, range.head)) return false;
    const url = pastedUrl(text), draft = url && !range.empty && linkDraft(state);
    const rows = parseTabular(text), own = this.clipboard.markdownFor(text) ?? pastedList(data);
    // Android keeps its own paste behavior.
    if (url && !this.host.android) {
      if (draft && !draft.existing) { event.preventDefault(); this.offerLink(data, url, draft); return true; }
      if (range.empty && own === null && !linkAt(state, range.head) && !openDestination(state, range.head)) {
        event.preventDefault();
        const insert = "[" + label(readableLabel(url, pastedTitle(data, url), this.linkDisplay)) + "](" + destination(url) + ")";
        this.dispatch(this.view, { changes: { from: range.head, insert }, selection: { anchor: range.head + insert.length } }, "input.paste");
        return true;
      }
    }
    if (!draft && own === null && !rows) return false;
    event.preventDefault();
    if (draft) this.dispatch(this.view, linkChange(state, draft, draft.text, url), "input.paste");
    else if (own !== null) {
      // A copied list item pasted into an empty one replaces its marker.
      const line = state.doc.lineAt(range.head), block = state.field(visual).blocks.get(line.from);
      const whole = range.empty && block && line.length === block.raw.length && prefix(own.split("\n", 1)[0]);
      this.dispatch(this.view, whole ? { changes: { from: line.from, to: line.to, insert: own }, selection: { anchor: line.from + own.length } } : state.replaceSelection(own), "input.paste");
    }
    else this.insertTable(rows);
    return true;
  }
  // A link pasted over words: ask before anything changes, and act only where
  // those words still stand in the same note.
  offerLink(data, url, draft) {
    const { view } = this, note = this.note, short = readableLabel(url, pastedTitle(data, url), this.linkDisplay);
    this.chooser?.close();
    this.host.hideTools?.();
    this.hold("paste", draft.from, draft.to);
    const place = () => this.places.find(["paste"], draft.from, view.state.doc);
    this.chooser = pasteChooser({
      rect: () => { const { from, to } = place() ?? draft; return this.rect(from, to); },
      choices: [{ id: "keep", title: "Link Selected Text", preview: draft.text }, { id: "replace", title: "Replace with Link", preview: short }],
      url,
      done: (choice, refocus) => {
        this.chooser = null;
        if (refocus) view.focus();
        const found = choice && this.note === note && place();
        if (!found) return;
        const moved = { ...draft, from: found.from, to: found.to };
        const change = linkChange(view.state, moved, choice === "keep" ? draft.text : short, url);
        // The linked words stay selected.
        const insert = change.changes.insert;
        this.dispatch(view, { changes: change.changes, selection: { anchor: moved.from + 1, head: moved.from + insert.lastIndexOf("](") } }, "input.paste");
      },
    });
  }
  dropped(event) {
    const files = [...event.dataTransfer?.files ?? []];
    if (!files.length) return false;
    event.preventDefault();
    const pos = this.view.posAtCoords({ x: event.clientX, y: event.clientY });
    if (pos !== null) this.view.dispatch({ selection: { anchor: pos } });
    if (!this.raw) this.addFiles(files);
    return true;
  }
  deleteTable() {
    const at = this.cells.position(), { view } = this;
    if (!at) return false;
    const block = view.state.field(visual).tables.find(entry => entry.from === at.from);
    this.cells.active.close();
    view.focus();
    const to = Math.min(view.state.doc.length, block.to + 1);
    this.dispatch(view, { changes: { from: block.from, to }, selection: { anchor: block.from } }, "delete.block");
    return true;
  }

  // --- Links ---

  // After the page has drawn the move, so the link's place is the new one.
  showAddressAtCaret() {
    requestAnimationFrame(() => {
      const view = this.target, { main } = view.state.selection, link = main.empty && linkAt(view.state, main.head);
      if (!link || main.head <= link.labelFrom || main.head >= link.labelTo) return;
      const { node } = view.domAtPos(main.head), element = (node.nodeType === 3 ? node.parentElement : node)?.closest?.(".link[data-url]");
      if (element) this.hover.show(element);
    });
  }

  applyLink({ text, url, from: asked }) {
    // Only the place the form was opened for, wherever it has moved to.
    const { view } = this, place = this.places.find(["link"], asked, view.state.doc);
    if (!place) { this.host.notice("The text this link was for has changed. Nothing was added."); return false; }
    const draft = { ...place.draft, from: place.from, to: place.to };
    const change = linkChange(view.state, draft, text, url);
    if (!change) return false;
    this.dispatch(view, change);
    view.focus();
    return true;
  }
  linkAction({ action, position }) {
    const at = position === undefined ? undefined : this.placed(["link", "contextLink"], position);
    if (at < 0) this.host.notice(action === "remove" ? "The link has changed. Nothing was removed." : "The link has changed. Nothing was done.");
    return this.actOnLink(action, at);
  }
  actOnLink(action, position) {
    if (position < 0) return false;
    const { view } = this, link = (position === undefined ? null : linkFrom(view.state, position)) ?? linkAt(view.state, position ?? view.state.selection.main.head);
    if (!link) return false;
    const note = mentionId(link.url);
    if (note && action === "open" && this.mentions.on) { this.mentions.send({ type: "openNote", id: note }); return true; }
    if (action === "choose") return this.mentions.swap(link.from);
    if (action === "open") { const url = safeUrl(link.url); if (url) this.host.open(url); else this.host.notice("Only web and email links can be opened."); }
    if (action === "copy") this.host.copy(link.url);
    // Turn into Plain Text: the words stay, with the task symbols as symbols again.
    if (note && action === "remove") this.dispatch(view, { changes: { from: link.from, to: link.to,
      insert: view.state.sliceDoc(link.labelFrom, link.labelTo).replace(/&#(128197|9200|128257|9989);/g, (_, code) => String.fromCodePoint(+code)) } });
    else if (action === "remove") this.dispatch(view, { changes: unlink(view.state, link) });
    if (action === "edit") { view.dispatch({ selection: { anchor: link.labelFrom } }); this.run("link"); }
    return true;
  }
  clicked(event) {
    if (event.button !== 0) return false;
    // A plain click opens a link once; a drag, a second click or a modified click
    // never does. Touch and Android keep the modifier.
    const modified = apple ? event.metaKey : event.ctrlKey, at = this.pressed;
    // A phone has no modified click, so a tap on a mention or an old [[Name]] opens its note.
    const tapped = this.host.android && this.mentions.on && !!event.target.closest(".mention, .wikilink");
    if (!modified && !tapped && (this.host.android || touch.matches || this.raw || event.detail !== 1 || event.shiftKey || event.altKey || event.ctrlKey || event.metaKey
      || !this.view.state.selection.main.empty || !at || Math.hypot(event.clientX - at.x, event.clientY - at.y) > dragging.threshold)) return false;
    const pos = this.view.posAtCoords({ x: event.clientX, y: event.clientY });
    if (event.target.closest(".wikilink")) return pos !== null && this.mentions.clickedName(pos);
    const chip = event.target.closest(".mention");
    if (chip) {
      // A missing note has nothing to open: its two choices are offered instead.
      if (chip.classList.contains("missing-note")) this.host.context?.(event);
      else this.actOnLink("open", this.view.posAtDOM(chip));
      return true;
    }
    return pos !== null && !!event.target.closest(".link") && this.actOnLink("open", pos);
  }
  // A triple click selects a line and its break, so the caret lands at the next
  // line's start. A heading is one line: keep its selection and caret on it.
  released(event) {
    if (event.detail !== 3 || event.button !== 0) return false;
    const { view } = this, { main } = view.state.selection;
    if (main.empty || main.head <= main.anchor) return false;
    const line = view.state.doc.lineAt(main.anchor);
    if (main.anchor !== line.from || main.head <= line.to) return false;
    if (view.state.field(visual).blocks.get(line.from)?.kind !== "heading") return false;
    view.dispatch({ selection: { anchor: line.from, head: line.to }, userEvent: "select.pointer" });
    return true;
  }

  // --- Structural keys ---

  edit(key) {
    const { view } = this;
    if (this.raw || view.composing) return false;
    const { state } = view, range = state.selection.main, line = state.doc.lineAt(range.head);
    const value = state.field(visual), block = value.blocks.get(line.from);
    if (key === "Tab" || key === "Shift-Tab") {
      if (block?.kind === "list") { this.indent(key === "Tab"); return true; }
      if (this.codeAt(range.head) && key === "Tab") { view.dispatch(state.replaceSelection("  "), { userEvent: "input", scrollIntoView: true }); return true; }
      // The way out for keyboard users is CodeMirror's convention: Escape, then Tab, moves focus on.
      if (this.escaped) return false;
      // In a plain paragraph Tab indents the line and Shift-Tab takes the indent back.
      if (key === "Tab") {
        const changes = [];
        for (let n = state.doc.lineAt(range.from).number; n <= state.doc.lineAt(range.to).number; n++) changes.push({ from: state.doc.line(n).from, insert: "  " });
        view.dispatch({ changes, userEvent: "input", scrollIntoView: true });
      } else {
        const changes = [];
        for (let n = state.doc.lineAt(range.from).number; n <= state.doc.lineAt(range.to).number; n++) {
          const at = state.doc.line(n), lead = /^ */.exec(at.text)[0].length;
          if (lead) changes.push({ from: at.from, to: at.from + Math.min(lead, 2) });
        }
        if (changes.length) view.dispatch({ changes, userEvent: "delete" });
      }
      return true;
    }
    if (key === "Enter") {
      const fence = /^(`{3,}|~{3,})[\w#+.-]*$/.exec(line.text);
      const node = fence && range.empty && range.head === line.to && syntaxTree(state).resolveInner(line.from, 1);
      const code = node && (node.name === "FencedCode" ? node : node.parent);
      if (code?.name === "FencedCode" && code.from === line.from && code.getChildren("CodeMark").length < 2) {
        this.dispatch(view, { changes: { from: line.to, insert: "\n\n" + fence[1] }, selection: { anchor: line.to + 1 } }, "input.type");
        return true;
      }
      if (this.enterTask(line, block)) return true;
      if (protectedAt(state, range.head) && !splitSpans(state, range.head)) return false;
      if (block && block.kind !== "heading" && block.depth < 2 && range.empty && line.length === block.raw.length) {
        this.dispatch(view, { changes: leaveBlock(state.doc, line, block, { from: line.from, to: line.to, insert: "" }) }, "input.type");
        return true;
      }
      const split = range.empty && splitSpans(state, range.head);
      if (!split && !block) return false;
      // A numbered Task continues without its box, so what moves down would be a date or tag on a plain line.
      const carries = block?.task != null && range.empty && range.head < line.from + (tailStart(line.text) ?? 0);
      const start = split ? state.update(split) : null, at = start?.state ?? state;
      let next = null;
      const ran = (block ? enterList : () => false)({ state: at, dispatch: tr => { next = tr; } });
      if (!ran && !split) return false;
      if (!ran) insertNewline({ state: at, dispatch: tr => { next = tr; } });
      let changes = start ? start.changes.compose(next.changes) : next.changes, selection = next.newSelection;
      const made = next.state.doc.lineAt(selection.main.head), bare = carries && /^(?:\s*>)*\s*\d+[.)]\s+(?!\[[ xX]\])/.exec(made.text);
      if (bare) {
        const boxed = next.state.changes({ from: made.from + bare[0].length, insert: "[ ] " });
        changes = changes.compose(boxed);
        selection = selection.map(boxed, 1);
      }
      view.dispatch({ changes, selection, userEvent: "input.type", scrollIntoView: true });
      return true;
    }
    // An empty Task goes with its box: a `#task` is never left on a line of its own.
    if (key === "Backspace" && this.app?.tasks && range.empty && block?.task != null && block.depth < 2 && range.head === line.from + block.raw.length) {
      const end = taskLineEnd(line.text);
      if (end && !end.title) {
        this.dispatch(view, { changes: leaveBlock(state.doc, line, block, { ...removePrefix(line, block), to: line.to, insert: "" }) }, "delete");
        return true;
      }
    }
    if (key === "Backspace" && range.empty && block?.kind === "list" && block.depth > 1 && range.head === line.from + block.raw.length) return this.indent(false) || true;
    if (range.empty && line.length && this.acrossBlank(key === "Backspace")) return true;
    let changes = boundaryDelete(state, key === "Backspace");
    if (key === "Backspace" && changes && block && range.empty && range.head === line.from + block.raw.length) changes = leaveBlock(state.doc, line, block, { insert: "", ...changes });
    if (changes === null) return false;
    if (changes === false) { if (this.besideTable(key === "Backspace")) return true; this.stepOver(key === "Backspace"); return true; }
    view.dispatch({ changes, userEvent: "delete", scrollIntoView: true });
    return true;
  }
  barrierBeside(backward) {
    const { state } = this.view, line = state.doc.lineAt(state.selection.main.head);
    const edge = backward ? line.from - 1 : line.to + 1;
    return state.field(visual).barriers.find(b => b.from <= edge && edge <= b.to) ?? null;
  }
  // One blank line always stays between text and a table. Deleting towards
  // it moves into the table instead.
  acrossBlank(backward) {
    const { state } = this.view, { head } = state.selection.main, line = state.doc.lineAt(head), step = backward ? -1 : 1, n = line.number + step;
    if (head !== (backward ? line.from : line.to) || n + step < 1 || n + step > state.doc.lines || state.doc.line(n).length) return false;
    const { from } = state.doc.line(n + step);
    return this.besideTable(backward, state.field(visual).barriers.find(b => b.from <= from && from <= b.to));
  }
  besideTable(backward, barrier = this.barrierBeside(backward)) {
    if (barrier?.kind !== "table") return false;
    const rows = this.view.state.sliceDoc(barrier.from, barrier.to).split("\n").length - 1;
    const wrap = [...this.view.contentDOM.querySelectorAll(".tablewrap")].find(node => this.view.posAtDOM(node) === barrier.from);
    return this.cells.focus(barrier.from, backward ? rows - 1 : 0, backward ? wrap.firstChild.rows[0].cells.length - 1 : 0, backward);
  }
  stepOver(backward) {
    const barrier = this.barrierBeside(backward), { doc } = this.view.state;
    if (!barrier) return;
    const anchor = backward ? barrier.from - 1 : barrier.to + 1;
    if (anchor >= 0 && anchor <= doc.length) this.view.dispatch({ selection: { anchor }, scrollIntoView: true, userEvent: "select" });
  }
  // Arrow keys enter a table and can always leave a code block at the very
  // end of a note.
  enterBlock(key) {
    const { view } = this;
    if (this.raw || view.composing || !view.state.selection.main.empty) return false;
    const { state } = view, range = state.selection.main, line = state.doc.lineAt(range.head);
    const sideways = !/Up|Down/.test(key), ltr = view.textDirectionAt(range.head) === Direction.LTR;
    const backward = sideways ? (key === "ArrowLeft") === ltr : key === "ArrowUp";
    if (sideways && range.head !== (backward ? line.from : line.to)) return false;
    const barrier = this.barrierBeside(backward);
    if (!barrier) return false;
    if (/Up|Down/.test(key)) {
      // First use the remaining rows of a wrapped line.
      const { head } = view.moveVertically(range, !backward), row = pos => view.coordsAtPos(pos)?.top;
      if (head >= line.from && head <= line.to && row(head) !== row(range.head)) return false;
    }
    if (barrier.kind === "table") return this.besideTable(backward);
    if (!backward && barrier.to === state.doc.length) {
      this.dispatch(view, { changes: { from: barrier.to, insert: "\n" }, selection: { anchor: barrier.to + 1 } });
      return true;
    }
    this.stepOver(backward);
    return true;
  }
  // From the first visible character of a line, going back means the end of
  // the line above, never the marker in between.
  leaveLine(extend) {
    const { view } = this, range = view.state.selection.main, line = view.state.doc.lineAt(range.head);
    const block = !this.raw && view.state.field(visual).blocks.get(line.from);
    if (!block || range.head !== line.from + block.raw.length || (!extend && !range.empty)) return false;
    const head = Math.max(0, line.from - 1);
    view.dispatch({ selection: { anchor: extend ? range.anchor : head, head }, scrollIntoView: true, userEvent: "select" });
    return true;
  }
  // A replacement is an atomic stop for CodeMirror. When moving or extending
  // across hidden syntax alone, include the next visible grapheme, so every
  // key press has a visible result.
  crossMarker(right, extend) {
    const { view } = this, { state } = view, range = state.selection.main;
    if (this.raw || view.composing || (!extend && !range.empty)) return false;
    const forward = right === (view.textDirectionAt(range.head) === Direction.LTR), { atomic } = state.field(visual);
    if (!forward && this.leaveLine(extend)) return true;
    let current = range;
    while (true) {
      const next = view.moveByChar(current, forward);
      const low = Math.min(current.head, next.head), high = Math.max(current.head, next.head);
      if (next.head === current.head || next.head === range.head) return false;
      let hidden = false;
      atomic.between(low, high, (from, to, decoration) => {
        if (from === low && to === high && !decoration.spec.widget) hidden = true;
      });
      if (!hidden) {
        // A bare address has its site icon before its first letter and no hidden bracket: from either side the caret
        // belongs after the icon. A labelled link keeps its two stops, before the link and inside its label.
        const bare = forward && state.field(visual).links.some(item => item.from === next.head && item.labelFrom === item.from && /^https?:\/\//i.test(item.url));
        if (bare) {
          const selection = extend ? EditorSelection.range(range.anchor, next.head, undefined, undefined, 1) : EditorSelection.cursor(next.head, 1);
          view.dispatch({ selection: EditorSelection.create([selection]), scrollIntoView: true, userEvent: "select" });
          return true;
        }
        if (current === range) return false;
        view.dispatch({ selection: { anchor: !extend ? next.head : range.empty ? current.head : range.anchor, head: next.head }, scrollIntoView: true, userEvent: "select" });
        return true;
      }
      current = next;
    }
  }
  // Word deletion should reach the word, even just after a closing marker.
  deleteStyledWord() {
    const { view } = this, range = view.state.selection.main;
    if (!range.empty || this.raw || view.composing) return false;
    let head = range.head;
    for (const { close } of view.state.field(visual).spans) if (close.to === head) head = close.from;
    if (head === range.head) return false;
    view.dispatch({ selection: { anchor: head } });
    return deleteGroupBackward(view);
  }
  // Markdown emphasis cannot end in whitespace. While a toggle is on, keep
  // spaces outside the closing marker until the next word arrives.
  styledInput(view, from, to, text) {
    if (!view.state.field(visual, false) || view.composing || from !== to || !text) return false;
    const { state } = view, { spans } = state.field(visual);
    // "[] " at the start of a line is a checklist item, as the Checklist command makes it. In code it stays as typed.
    if (text === " " && !protectedAt(state, from)) {
      const line = state.doc.lineAt(from), lead = line.text.slice(0, from - line.from), made = checklistPrefix(lead);
      if (made) {
        view.dispatch({ changes: { from: line.from, to: from, insert: made }, selection: { anchor: line.from + made.length },
          userEvent: "input.type", annotations: isolateHistory.of("full"), scrollIntoView: true });
        return true;
      }
    }
    const trailing = spans.find(s => s.close.from === from && s.name !== "Link");
    if (trailing && !text.trim() && trailing.name !== "InlineCode") {
      this.pending = commands.find(command => command.node === trailing.name);
      const after = trailing.close.to;
      view.dispatch({ changes: { from: after, insert: text }, selection: { anchor: after + text.length }, userEvent: "input.type", scrollIntoView: true });
      return true;
    }
    if (!this.pending || !text.trim()) return false;
    const line = state.doc.lineAt(from);
    const spaces = line.text.slice(0, from - line.from).match(/[ \t]+$/)?.[0];
    const previous = spaces && spans.find(s => s.name === this.pending.node && s.close.to === from - spaces.length);
    const marker = previous ? state.sliceDoc(previous.close.from, previous.close.to) : this.pending.marker;
    const start = previous ? previous.close.from : from;
    const content = (previous ? spaces : marker) + text;
    this.pending = null;
    view.dispatch({ changes: { from: start, to, insert: content + marker }, selection: { anchor: start + content.length },
      annotations: Transaction.userEvent.of("input.type"), scrollIntoView: true });
    return true;
  }

  // --- View options ---

  toggleSource() {
    const { view } = this, anchor = this.anchor();
    this.drag?.cancel(true);
    this.drag?.hide();
    this.cells.active?.close();
    this.slashStart = this.pending = this.painted = this.counts = null;
    this.mentions.close();
    this.host.slash?.(null);
    this.chooser?.close();
    const source = !this.flags.source;
    view.dispatch({ effects: [this.presentation.reconfigure(source ? [] : visual)] });
    // Only after the state accepted the change.
    this.flags.source = source;
    view.dom.parentNode.classList.toggle("raw", source);
    this.restore(anchor);
    view.focus();
    if (this.searching) this.search({});
    return true;
  }
  // The title is a paragraph of its own in focus mode: dimmed unless the caret is in it, and then the text is.
  dimTitle() {
    const on = this.flags.emphasis !== "off" && !this.flags.source, inTitle = document.activeElement === this.titleField;
    this.titleField.parentNode.classList.toggle("dim", on && !inTitle);
    this.view.dom.toggleAttribute("data-title-caret", on && inTitle);
  }
  focusOn(change) {
    Object.assign(this.flags, change);
    if ("chrome" in change) (this.holdColumn ??= columnHold(this.titleField.closest("main")))(this.flags.chrome);
    this.view.dispatch({ effects: this.focusing.effects(this.flags) });
    this.dimTitle();
    if (change.typewriter) glideToCaret(this.view);
    return true;
  }
  fold(position = this.view.state.selection.main.head) {
    const { view } = this;
    // A section read only in part would fold in part.
    if (!forceParsing(view, view.state.doc.length, reading.wholeParseMs)) return false;
    const { state } = view;
    let heading = null;
    for (const entry of state.field(visual).headings) if (entry.from <= position) heading = entry; else break;
    if (!heading) return false;
    const range = foldable(state, heading.from, state.doc.lineAt(heading.from).to);
    if (!range) return false;
    let folded = null;
    foldedRanges(state).between(range.from, range.from + 1, (from, to) => { if (from === range.from) folded = { from, to }; });
    view.dispatch({ effects: folded ? unfoldEffect.of(folded) : foldEffect.of(range),
      // Never leave the caret inside text that is no longer shown.
      selection: !folded && state.selection.main.head > range.from && state.selection.main.head <= range.to ? { anchor: range.from } : undefined });
    return true;
  }
  foldEvery(close) {
    const { view } = this, effects = [];
    if (close && !forceParsing(view, view.state.doc.length, reading.wholeParseMs)) return false;
    const { state } = view;
    if (close) for (const { from } of state.field(visual).headings) { const range = foldable(state, from, state.doc.lineAt(from).to); if (range) effects.push(foldEffect.of(range)); }
    else foldedRanges(state).between(0, state.doc.length, (from, to) => { effects.push(unfoldEffect.of({ from, to })); });
    if (!effects.length) return false;
    view.dispatch({ effects, selection: close ? { anchor: state.doc.lineAt(state.selection.main.head).from } : undefined });
    return true;
  }
  goTo(position, focus = true) {
    const { view } = this, anchor = Math.min(position, view.state.doc.length), open = [];
    foldedRanges(view.state).between(anchor, anchor, (from, to) => { if (from < anchor) open.push(unfoldEffect.of({ from, to })); });
    const block = !this.raw && view.state.field(visual).blocks.get(anchor);
    view.dispatch({ effects: [...open, EditorView.scrollIntoView(anchor, { y: "start", yMargin: view.defaultLineHeight * 2 })],
      selection: { anchor: anchor + (block ? block.raw.length : 0) } });
    if (focus) view.focus();
  }
  // Heights change under the reader, so the first visible line is put back
  // where it was. At the very top the page stays at the top.
  // `property` is what a style call changes: spacing and the column glide to their new values, neither with
  // Reduce Motion, and a new change takes over from one still running.
  restyle(change = null, property = null) {
    clearTimeout(this.columnGlide);
    this.columnGlide = null;
    if (property === "lineSpacing" || property === "paragraphSpacing") return slide(this.view, () => this.restyled(change), motion.spacingMs);
    if (property === "column" && !still()) return this.glideColumn(change);
    if (property === "preset" && !still()) return this.glideStyle(change);
    this.restyled(change);
  }
  // A preset or a reset moves width and spacing together, as each does alone. Fonts cannot glide, so
  // text that changes family fades in from partway.
  glideStyle(change) {
    const nodes = [document.getElementById("heading"), this.view.contentDOM];
    const families = () => [this.titleField, this.view.contentDOM].map(node => getComputedStyle(node).fontFamily).join();
    const before = families();
    slide(this.view, () => this.glideColumn(change), motion.spacingMs);
    if (families() !== before) for (const node of nodes) node.animate([{ opacity: motion.fontFadeFrom, offset: 0 }], { duration: motion.appearMs, easing: motion.easing });
  }
  // The column's width is a CSS transition (writing.css), so the text rewraps
  // smoothly and a new change takes over from one still running.
  glideColumn(change) {
    const root = document.documentElement, { view } = this;
    if (!root.classList.contains("column-moving")) {
      root.classList.add("column-moving");
      // Start from the style in effect now, not one set in the same frame.
      void root.offsetWidth;
    }
    this.restyled(change);
    this.columnGlide = setTimeout(() => {
      root.classList.remove("column-moving");
      // The rewrap has finished: put the reading place back once more. The
      // reflow itself can shift the scroll, so only new text cancels this.
      if (this.held?.doc === view.state.doc) this.restore(this.held.place);
      this.columnGlide = null;
    }, motion.columnMs);
  }
  restyled(change) {
    // Scroll positions are rounded. While nothing was typed or scrolled, go back
    // to the same place each time, or a slider's many small steps add up.
    const held = this.held?.doc === this.view.state.doc && this.held.scroll === window.scrollY ? this.held.place : null;
    const place = window.scrollY > 0 ? held ?? this.anchor() : null;
    if (change) { change(this.styles, this.note, this.view); this.app?.looksChanged(); }
    this.styles.apply(this.note);
    this.view.dispatch({ effects: rerender.of(null) });
    if (place) this.restore(place);
    this.publish();
    if (place) this.view.coordsAtPos(place.from); // finishes the layout, and with it the scroll
    this.held = place && { doc: this.view.state.doc, place, scroll: window.scrollY };
  }

  // --- Search. Results never move the caret until one is chosen. ---

  search(change) {
    this.query = { ...this.query, ...change };
    this.searching = true;
    this.stale = false;
    this.results = find(this.view.state, this.query);
    const head = this.view.state.selection.main.from;
    const ordered = this.results.hits, next = ordered.find(hit => hit.exact && hit.ranges[0].from >= head) ?? ordered.find(hit => hit.exact) ?? ordered[0];
    this.hit = next ? next.index : -1;
    this.paintHits();
    if (next && change.text !== undefined) this.reveal(next);
    this.publish();
  }
  paintHits() {
    this.view.dispatch({ effects: setHits.of({ hits: this.results.hits, selected: this.hit }) });
    highlightCells(this.view, this.results.hits, this.hit);
  }
  // Brings a line into view and marks it for a moment. The caret stays where it is.
  revealLine(from) {
    const { view } = this, open = [];
    foldedRanges(view.state).between(from, from, (a, b) => { if (a < from) open.push(unfoldEffect.of({ from: a, to: b })); });
    view.dispatch({ effects: [...open, EditorView.scrollIntoView(from, { y: "center" }), flashLine.of(from)] });
    clearTimeout(this.flashing);
    this.flashing = setTimeout(() => this.unflash(), reading.flashMs);
  }
  unflash() {
    if (this.flashing === undefined) return;
    clearTimeout(this.flashing);
    this.flashing = undefined;
    this.view.dispatch({ effects: flashLine.of(null) });
  }
  reveal(hit) {
    const { view } = this, { from } = hit.ranges[0], open = [];
    foldedRanges(view.state).between(from, from, (a, b) => { if (a < from) open.push(unfoldEffect.of({ from: a, to: b })); });
    view.dispatch({ effects: [...open, EditorView.scrollIntoView(hit.cell ? hit.cell.table : from, { y: "center" })] });
  }
  stepHit(direction) {
    this.refreshSearch();
    const { hits } = this.results;
    if (!hits.length) return false;
    this.chooseHit((this.hit + direction + hits.length) % hits.length, false);
    return true;
  }
  chooseHit(index, select = true) {
    const hit = this.hitFor(index);
    if (!hit) return false;
    this.hit = index;
    this.paintHits();
    this.reveal(hit);
    if (select && !hit.cell) this.view.dispatch({ selection: { anchor: hit.ranges[0].from, head: hit.ranges.at(-1).to } });
    this.publish();
    return true;
  }
  // index: one reviewed match of any kind. Without it, all exact matches.
  replaceHits(text, index = null) {
    const chosen = index === null ? (this.refreshSearch(), null) : this.hitFor(index);
    const hits = index === null ? this.results.hits.filter(hit => hit.exact) : chosen ? [chosen] : [];
    const changes = replacement(this.view.state, hits, text);
    if (!changes.length) return 0;
    this.cells.active?.close();
    this.dispatch(this.view, { changes }, "input.replace");
    this.search({});
    return hits.filter(hit => hit.replaceable).length;
  }
  clearSearch() {
    this.searching = this.stale = false;
    this.results = { hits: [], groups: [], truncated: false };
    this.hit = -1;
    this.paintHits();
    const home = titleEndForHidden(this.view.state);
    if (home !== null) this.view.dispatch({ selection: { anchor: home } });
    this.publish();
  }

  // --- Updates ---

  // The caret is not drawn on a line that is only a picture: a picture is a block, and a caret beside it (C13) would suggest
  // text can be typed there. Typing still works; it goes where the caret is.
  beside(view) {
    const { main } = view.state.selection;
    let on = false;
    if (this.view.dom.querySelector(".picture.solo")) {
      const at = view.domAtPos(main.head), node = at.node === view.contentDOM ? at.node.childNodes[at.offset] : at.node;
      const line = (node?.nodeType === 1 ? node : node?.parentElement)?.closest(".cm-line");
      on = !!line?.querySelector(":scope > .picture.solo");
    }
    view.dom.classList.toggle("on-picture", on);
    // A picture whose line holds the caret or the selection shows a thin ring. When the selection is exactly that line, the
    // text-selection box behind it is not drawn.
    let picked = false;
    for (const figure of view.contentDOM.querySelectorAll(".picture.solo")) {
      const line = figure.closest(".cm-line"), at = line ? view.state.doc.lineAt(view.posAtDOM(line)) : null;
      const hit = !!at && main.from <= at.to && main.to >= at.from;
      if (hit && main.from === at.from && main.to === at.to && !main.empty) picked = true;
      figure.toggleAttribute("data-selected", hit);
    }
    view.dom.classList.toggle("picture-picked", picked);
  }
  updated(update) {
    // A document change from outside the drag ends it before anything else: never apply a stale drop.
    if (update.docChanged && this.drag?.active) this.drag.cancel(true);
    if (update.docChanged) this.places.changed(update.changes);
    // A long jump can pass the part that is already parsed. Style it before
    // the next frame instead of showing its Markdown for a moment.
    if (update.viewportChanged && !this.flags.source && !syntaxTreeAvailable(update.state, update.view.viewport.to)) {
      queueMicrotask(() => forceParsing(this.view, this.view.viewport.to, reading.parseMs));
    }
    const { state, startState } = update;
    this.formats = null;
    if (update.docChanged || update.selectionSet || update.viewportChanged) this.beside(update.view);
    if (update.transactions.some(tr => tr.isUserEvent("select.pointer")) || (update.geometryChanged && !update.docChanged && !update.selectionSet) || !state.selection.main.empty || update.view.composing) {
      this.animation?.cancel();
      this.painted = this.flight = null;
    }
    if (update.docChanged || update.selectionSet) {
      // The app's own changes (a first save's header) leave the question standing; anything the person does ends it.
      if (update.selectionSet || !update.transactions.every(tr => !tr.docChanged || tr.annotation(trusted))) this.chooser?.close();
      this.hover?.hide();
    }
    // The keyboard moving the caret into a link shows where it goes, as resting the pointer there does.
    if (update.selectionSet && !update.docChanged && update.transactions.some(tr => tr.isUserEvent("select") && !tr.isUserEvent("select.pointer"))) this.showAddressAtCaret();
    const raw = !state.field(visual, false), changed = update.docChanged || update.selectionSet;
    if (raw && changed) this.pending = null;
    // Followed through every edit, those made while composing too.
    if (update.docChanged && this.slashStart !== null) this.slashStart = update.changes.mapPos(this.slashStart, -1);
    if (!raw && !update.view.composing && changed) {
      this.mentions.update(update);
      const range = state.selection.main, line = state.doc.lineAt(range.head), previous = startState.doc.lineAt(startState.selection.main.head);
      if (update.docChanged && line.text === "/" && !previous.length && range.head === line.to && update.transactions.some(tr => tr.isUserEvent("input.type"))) this.slashStart = line.from;
      if (this.slashStart !== null) {
        // The slash line is remembered while it stays a slash line, so typing at its
        // end reopens a dismissed list. Only typing and deleting open it.
        const at = state.doc.lineAt(this.slashStart);
        if (at.from !== this.slashStart || !at.text.startsWith("/") || protectedAt(state, at.to)) { this.slashStart = null; this.host.slash(null); }
        else {
          const typed = update.docChanged && update.transactions.some(tr => tr.isUserEvent("input.type") || tr.isUserEvent("delete"));
          const open = typed && range.empty && range.head === at.to;
          this.host.slash(open ? { query: at.text, rect: () => this.rect(at.from, at.to), range: { from: at.from, to: at.to } } : null);
        }
      }
      if (update.transactions.some(tr => tr.isUserEvent("select") || tr.isUserEvent("undo"))) this.pending = null;
    }
    if (update.docChanged) {
      this.recount();
      if (this.searching) { this.edits = this.stale && this.edits ? this.edits.compose(update.changes) : update.changes; this.stale = true; }
    }
    if (update.selectionSet) this.host.selectionChanged?.();
    if (update.docChanged) this.app?.edited(update);
    if (update.transactions.some(tr => !tr.annotation(trusted) && tr.effects.some(effect => effect.is(setLocal) || effect.is(resizeImage)))) this.app?.looksChanged();
    this.moved ||= update.viewportChanged && !update.docChanged;
    this.schedule();
  }
  cellChanged(update) {
    this.formats = null;
    if (update?.docChanged) this.recount();
    this.schedule();
  }
  schedule() {
    if (this.frame) return;
    this.frame = requestAnimationFrame(() => { this.frame = 0; this.paint(); });
  }
  publish() { this.schedule(); }
  // Counting reads the whole note, so it waits for a pause in typing.
  recount() {
    clearTimeout(this.counting);
    this.counting = setTimeout(() => { this.counts = null; this.refreshSearch(); this.schedule(); }, reading.countAfterMs);
  }
  // Results follow the text after a pause in typing, not at every key. Anything
  // that acts on a result first brings them up to date.
  refreshSearch() {
    if (!this.stale) return;
    this.stale = false;
    if (this.searching) this.search({});
  }
  // The hit with this number, for an action chosen from the list as it was
  // shown. If the text changed since, the list is brought up to date and the
  // action goes ahead only when that number still means the same place.
  hitFor(index) {
    const old = this.results.hits[index]?.ranges[0], edits = this.edits;
    if (!this.stale) return this.results.hits[index] ?? null;
    this.refreshSearch();
    const hit = this.results.hits[index];
    return old && hit && hit.ranges[0].from === edits.mapPos(old.from, 1) && hit.ranges[0].to === edits.mapPos(old.to, -1) ? hit : null;
  }

  // Rectangle of a range in client coordinates, or null when off screen.
  rect(from, to) {
    const view = this.target, a = view.coordsAtPos(from, 1), b = view.coordsAtPos(to, from === to ? 1 : -1);
    if (!a || !b) return null;
    return { top: a.top, bottom: b.bottom, left: Math.min(a.left, b.left), right: Math.max(a.right, b.right) };
  }
  paint() {
    const { view } = this, target = this.target, { state } = target, range = state.selection.main;
    this.host.update(this.snapshot());
    const caret = view.dom.querySelector(".cm-cursor");
    if (caret && view.hasFocus && view.state.selection.main.empty) {
      // Where the caret is on screen now, even half way through a glide that
      // the next key interrupts: read before cancelling.
      const progress = this.animation?.effect?.getComputedTiming().progress ?? 1, flight = this.flight;
      const shown = flight && this.painted ? { left: this.painted.left + (flight.left - this.painted.left) * (1 - progress), top: this.painted.top + (flight.top - this.painted.top) * (1 - progress) } : this.painted;
      this.animation?.cancel();
      // Compared in page coordinates, so scrolling alone is never caret motion.
      const box = caret.getBoundingClientRect(), rect = { left: box.left + scrollX, top: box.top + scrollY };
      const args = caretMotion(shown, rect, view.defaultLineHeight, { reduced: reduced.matches, composing: view.composing, viewportChanged: this.moved });
      if (args) this.animation = caret.animate(...args);
      this.flight = args ? shown : null;
      this.painted = rect;
    } else this.painted = this.flight = null;
    // After scrolling or reflow, open surfaces follow their place in the text.
    if (this.moved) { this.host.slashMove?.(); this.mentions.move(); this.chooser?.move(); }
    this.host.place({ selection: this.rect(range.from, range.to), empty: range.empty, focused: target.hasFocus, source: this.raw });
    this.moved = false;
    clearTimeout(this.keeping);
    this.keeping = setTimeout(() => { this.kept = window.scrollY > 0 ? { doc: this.view.state.doc, place: this.anchor() } : null; }, reading.keepMs);
    this.drag?.follow();
  }
  snapshot() {
    const { state } = this.view;
    this.counts ??= statistics(visibleLines(state));
    const headings = outline(state), head = state.selection.main.head;
    let current = -1;
    headings.forEach((heading, i) => { if (heading.from <= head) current = i; });
    const folded = new Set();
    foldedRanges(state).between(0, state.doc.length, from => { folded.add(state.doc.lineAt(from).from); });
    // The same lists again while nothing in them changed. Headings are named
    // by number, never by position, so typing in the text changes neither.
    const folds = headings.map(heading => folded.has(heading.from)), key = folds.join();
    if (this.shownOutline?.headings !== headings || this.shownOutline.key !== key) {
      this.shownOutline = { headings, key, list: headings.map(({ level, text }, i) => ({ level, text, folded: folds[i] })) };
    }
    const shown = this.shownSearch;
    if (shown?.results !== this.results || shown.hit !== this.hit || shown.query !== this.query) {
      this.shownSearch = { results: this.results, hit: this.hit, query: this.query, value: { query: this.query, hit: this.hit, ...this.results } };
    }
    return {
      note: { id: this.note.id, title: this.note.title }, statistics: this.counts, flags: { ...this.flags },
      outline: this.shownOutline.list, section: current,
      commands: Object.fromEntries(commands.map(({ id }) => [id, this.status(id)])),
      table: !!this.cells.active, search: this.shownSearch.value,
      link: !this.raw && !this.cells.active ? linkAt(state, head)?.url ?? null : null,
    };
  }
  // Where heading number index begins.
  headingStart(index) { return outline(this.view.state)[index]?.from ?? null; }
}

const box = ({ left, top, right, bottom }) => ({ left, top, right, bottom });
const localStylesExtension = styles => [localStyles, styles.decorations()];
