import { covered } from "./covered.mjs";
import { Facet, StateEffect, StateField } from "@codemirror/state";
import { WidgetType } from "@codemirror/view";
import { invertedEffects } from "@codemirror/commands";
import { assets as limits, tasks, taskChips } from "./config.mjs";
import { readRepeat } from "./tasks.mjs";

// What the surrounding editor supplies to widgets. Widgets never reach a
// platform host directly.
export const environment = Facet.define({ combine: values => values[0] ?? {} });

export function element(tag, attributes = {}, ...children) {
  const node = document.createElement(tag);
  for (const [name, value] of Object.entries(attributes)) {
    if (name.startsWith("on")) node[name] = value;
    else if (value !== null && value !== undefined && value !== false) node.setAttribute(name, value === true ? "" : value);
  }
  node.append(...children.filter(child => child !== null && child !== undefined));
  return node;
}

// Presses on widget controls must not move the caret or take focus.
const press = run => ({
  onmousedown: event => event.preventDefault(),
  onclick: event => { event.preventDefault(); event.stopPropagation(); run(event); },
});

export class Marker extends WidgetType {
  constructor(text) { super(); this.text = text; }
  eq(other) { return other.text === this.text; }
  // The glyph is drawn by CSS from data-mark, so the widget's box (not just the glyph) is what CodeMirror measures for the caret.
  toDOM() { return element("span", { class: "marker", "data-mark": this.text }); }
}

export class Checkbox extends WidgetType {
  constructor(done) { super(); this.done = done; }
  eq(other) { return other.done === this.done; }
  // Kept and changed in place, so its mark can fade; a fresh element just appears.
  updateDOM(dom) {
    dom.setAttribute("aria-checked", String(this.done));
    return true;
  }
  toDOM(view) {
    const box = element("span", { class: "marker checkbox", role: "checkbox", "aria-checked": String(this.done),
      "aria-label": "Done", ...press(() => view.state.facet(environment).toggleTask?.(view, view.posAtDOM(box))) });
    return box;
  }
  ignoreEvent() { return true; }
}

const sayDate = ({ date, timed }) => date.toLocaleString(undefined, { weekday: "short", month: "short", day: "numeric",
  year: date.getFullYear() === new Date().getFullYear() ? undefined : "numeric", ...(timed && { hour: "numeric", minute: "2-digit" }) });

const sameDay = (a, b) => a.toDateString() === b.toDateString();
const dayWords = date => {
  const now = new Date(), day = offset => new Date(now.getFullYear(), now.getMonth(), now.getDate() + offset);
  const near = [[0, taskChips.today], [1, taskChips.tomorrow], [-1, taskChips.yesterday]].find(([offset]) => sameDay(date, day(offset)));
  return near?.[1] ?? date.toLocaleDateString(undefined, { month: "long", day: "numeric",
    year: date.getFullYear() === now.getFullYear() ? undefined : "numeric" });
};
const timeWords = date => date.toLocaleTimeString(undefined, { hour: "numeric", minute: "2-digit" });
// A rule in the words the app's list uses, with its last day said on hover. The day an occurrence was moved from
// is not said. Chips are drawn only for a rule `readRepeat` can read.
const repeatWords = stored => {
  const read = readRepeat(stored), words = read ? taskChips.repeatNames[read.frequency] : stored;
  const [year, month, day] = read?.until?.split("-").map(Number) ?? [];
  const end = read?.until ? `, ${taskChips.until} ${dayWords(new Date(year, month - 1, day))}` : "";
  return { words, label: `${taskChips.repeats} ${words.toLowerCase()}` + end };
};
// What each chip shows, and what it says to VoiceOver and on hover.
const chipList = ({ due, reminder, repeats, completed }) => {
  const list = [], dated = ({ date, timed }) => dayWords(date) + (timed ? `, ${timeWords(date)}` : "");
  const said = (verb, { date, timed }) => `${verb} ${dayWords(date)}${timed ? ` ${taskChips.at} ${timeWords(date)}` : ""}`;
  if (due) list.push({ icon: "due", words: dated(due), label: said(taskChips.due, due) });
  if (reminder) list.push({ icon: "reminder", label: said(taskChips.reminds, reminder),
    words: due && reminder.timed && sameDay(due.date, reminder.date) ? timeWords(reminder.date) : dated(reminder) });
  if (repeats) list.push({ icon: "repeats", ...repeatWords(repeats) });
  if (completed) list.push({ icon: "completed", words: dated(completed), label: said(taskChips.completed, completed) });
  return list;
};
const glyph = path => {
  const drawing = name => document.createElementNS("http://www.w3.org/2000/svg", name);
  const picture = drawing("svg"), line = drawing("path");
  picture.setAttribute("viewBox", tasks.symbolBox);
  picture.setAttribute("aria-hidden", "true");
  line.setAttribute("d", path);
  picture.append(line);
  return picture;
};

const noteGlyph = "M3 1h6.5L13 4.5V15H3zm1.2 1.2v11.6h7.6V5.4H8.6V2.2zm1.6 5.6h4.4V9H5.8zm0 2.8h4.4v1.2H5.8z";

// A note mention: a note symbol and the note's current title, or its saved words when no note has the id.
export class Mention extends WidgetType {
  constructor(words, missing) { super(); Object.assign(this, { words, missing }); }
  eq(other) { return other.words === this.words && other.missing === this.missing; }
  toDOM() {
    return element("span", { class: "link mention" + (this.missing ? " missing-note" : ""), role: "link",
      "aria-label": (this.missing ? "Note not found: " : "Note: ") + this.words }, glyph(noteGlyph), this.words);
  }
  ignoreEvent() { return false; }
}

// The deadline first, then the reminder, whatever order the line stores them in.
export class TaskDates extends WidgetType {
  constructor(fields, chips = false, selected = false) {
    super();
    const { due, reminder, repeats, completed } = fields;
    this.list = chips ? chipList(fields) : [];
    this.words = [due && `Due ${sayDate(due)}`, reminder && `Reminder ${sayDate(reminder)}`, repeats && `Repeats ${repeats}`,
      completed && `Completed ${sayDate(completed)}`].filter(Boolean);
    this.text = chips ? this.list.map(chip => chip.label).join(", ") : this.words.join(" · ");
    this.shown = JSON.stringify(this.list);
    Object.assign(this, { chips, selected });
  }
  eq(other) { return other.text === this.text && other.shown === this.shown && other.chips === this.chips && other.selected === this.selected; }
  // Selecting keeps the chips themselves, so the click that selects them still lands on one.
  updateDOM(dom) {
    if (!this.chips || dom.dataset.shown !== this.shown) return false;
    dom.toggleAttribute("data-selected", this.selected);
    return true;
  }
  toDOM() {
    if (!this.chips) return element("span", { class: "task-dates" }, this.text);
    // One piece to the caret. Each chip that has choices is a button, which is VoiceOver's way to them.
    const node = element("span", { class: "task-dates task-chips", role: "group", "aria-label": this.text, "data-shown": this.shown });
    if (this.selected) node.dataset.selected = "";
    node.append(...this.list.map(({ icon, words, label }) =>
      element("span", { class: "task-chip", title: label, "aria-label": label,
        ...(icon === "completed" ? { role: "img" } : { role: "button", "aria-haspopup": "menu", "data-field": taskChips.fields[icon] }) },
      glyph(taskChips.icons[icon]), words)));
    return node;
  }
  // A click puts the caret there, which shows the line as written.
  ignoreEvent() { return false; }
}

// Stands where a line's `#task` is written: the line shows in Tasks. Drawn by the style sheet.
export class TaskSymbol extends WidgetType {
  eq() { return true; }
  toDOM() {
    const mark = element("span", { class: "task-symbol", role: "img", "aria-label": tasks.symbolLabel, title: tasks.symbolLabel });
    mark.append(glyph(tasks.symbolPath));
    return mark;
  }
  ignoreEvent() { return false; }
}

export class Rule extends WidgetType {
  eq() { return true; }
  toDOM() { return element("span", { class: "divider", role: "separator" }); }
}

export class CodeHeader extends WidgetType {
  constructor(language) { super(); this.language = language; }
  eq(other) { return other.language === this.language; }
  get estimatedHeight() { return 32; }
  toDOM(view) {
    const act = name => event => {
      const bar = event.currentTarget;
      view.state.facet(environment)[name]?.(view, view.posAtDOM(bar.parentNode), bar.getBoundingClientRect());
    };
    return element("div", { class: "codeheader" },
      element("button", { type: "button", "aria-haspopup": "menu", title: "Choose language", ...press(act("chooseLanguage")) },
        this.language || "Plain text"),
      element("button", { type: "button", title: "Copy code", ...press(act("copyCode")) }, "Copy"));
  }
  ignoreEvent() { return true; }
}

// --- Images and files ---

// Display width as a percentage of the column, kept outside Markdown. A
// picture without one is Automatic. It is undoable with the text and lasts as
// long as this editing session.
export const resizeImage = StateEffect.define();
export const imageSizes = StateField.define({
  create: () => new Map(),
  update(sizes, tr) {
    for (const effect of tr.effects) if (effect.is(resizeImage)) {
      sizes = new Map(sizes);
      const { source, width } = effect.value;
      if (width != null) sizes.set(source, width); else sizes.delete(source);
    }
    return sizes;
  },
  provide: field => invertedEffects.of(tr => tr.effects.filter(effect => effect.is(resizeImage))
    .map(({ value: { source } }) => resizeImage.of({ source, width: tr.startState.field(field).get(source) ?? null }))),
});

// What a picture's proportions are, by address. A picture drawn again (the text beside it changed) takes its size from
// here at once, so it never starts at some other size and jumps when its file has been read again (C11).
const shapes = new Map(), probing = new Set();
// The writing column's width in pixels, and who to tell when a picture's proportions have just been learned.
let columnWidth = 0, learned = () => {};
export const onShapeLearned = tell => { learned = tell; };
export const setColumnWidth = width => { if (width > 0) columnWidth = width; };

// A picture's size is read before it is drawn, also for one far off screen, so that the page's height is right the first
// time and nothing moves as it scrolls into view (C10).
function probe(asset) {
  if (shapes.has(asset.url) || probing.has(asset.url)) return;
  probing.add(asset.url);
  const image = new Image();
  image.onload = () => { remember(asset, image); learned(); };
  image.src = asset.url;
}
const remember = (asset, image) => shapes.set(asset.url,
  { ratio: image.naturalWidth / (image.naturalHeight || 1), natural: image.naturalWidth, vector: /svg/i.test(asset.type ?? "") });

export class Picture extends WidgetType {
  constructor({ source, alt, caption, asset, width, solo }) {
    super();
    Object.assign(this, { source, alt, caption, asset, width, solo });
    if (asset) probe(asset);
    this.shape = asset && shapes.get(asset.url)?.ratio;
  }
  // The drawn height, from the proportions, the column and the height limit; unknown (-1) until both are.
  get estimatedHeight() {
    const shape = this.asset && shapes.get(this.asset.url);
    if (!shape || !this.solo || !columnWidth) return -1;
    const automatic = () => Math.min(columnWidth, !shape.vector && shape.natural > 0 ? shape.natural : columnWidth, (innerHeight - covered.top) * limits.maxHeight / 100 * shape.ratio);
    return (this.width == null ? automatic() : columnWidth * this.width / 100) / shape.ratio;
  }
  eq(other) {
    return ["source", "alt", "caption", "width", "solo", "shape"].every(key => other[key] === this[key]) && other.asset?.url === this.asset?.url;
  }
  toDOM(view) {
    const { source, alt, caption, asset, solo } = this;
    if (!asset) {
      const remote = /^[a-z][a-z\d+.-]*:|^\/\//i.test(source);
      return element("span", { class: "missing", role: "img", "aria-label": (alt || source) + ", not available" },
        element("strong", {}, alt || source), remote ? "Remote images are not loaded" : "Missing image: " + source);
    }
    const image = element("img", { src: asset.url, alt, draggable: "false" });
    const figure = element("span", { class: solo ? "picture solo" : "picture", tabindex: "-1" }, image);
    // The handlers below outlive this widget when its figure is reused for a changed one (updateDOM): they ask the figure.
    figure.picture = this;
    // The page does not move when a picture above the reading place gets its size.
    // Only the picture's own height counts: a caption was already there.
    let before = 0;
    const vector = /svg/i.test(asset.type ?? "");
    const known = shapes.get(asset.url);
    if (known) {
      figure.style.setProperty("--ratio", known.ratio);
      figure.classList.toggle("natural", known.natural > 0 && !vector);
      figure.style.setProperty("--natural", known.natural + "px");
    }
    image.onload = () => {
      remember(asset, image);
      // Every size is definite, from the picture's proportions: nothing depends on how the browser sizes a picture
      // that has only a ratio. A raster picture is never enlarged; a vector one has no natural size and fills the column.
      figure.style.setProperty("--ratio", image.naturalWidth / (image.naturalHeight || 1));
      figure.classList.toggle("natural", !vector && image.naturalWidth > 0);
      figure.style.setProperty("--natural", image.naturalWidth + "px");
      const { top } = image.getBoundingClientRect(), grown = image.getBoundingClientRect().height - before;
      before += grown;
      // A figure drawn from known proportions already had its height: moving the page for it would make it jump (C10).
      if (!known && grown && top + before < covered.top) window.scrollBy(0, grown);
      figure.picture.report(figure);
      view.requestMeasure();
    };
    if (solo) {
      // Centred, so both edges can be pulled; only the right one is for assistive technology.
      const grip = element("span", { class: "grip", role: "slider", tabindex: "0", "aria-label": "Image width",
        "aria-valuemin": limits.minWidth, "aria-valuemax": 100 });
      const other = element("span", { class: "grip left", "aria-hidden": "true" });
      const commit = width => view.dispatch({ effects: resizeImage.of({ source, width }), userEvent: "input.resize" });
      // Out of sight until the picture is pointed at, focused or being dragged.
      const badge = element("button", { type: "button", class: "sizebadge", tabindex: "-1" });
      badge.onmousedown = event => event.preventDefault();
      badge.onclick = () => view.state.facet(environment).sizes?.(view, view.posAtDOM(figure));
      const column = () => { const line = figure.parentNode, style = getComputedStyle(line); return line.clientWidth - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight); };
      const snap = value => Math.max(limits.minWidth, Math.min(100, Math.round(value / limits.widthStep) * limits.widthStep));
      // The width as drawn now, on its step: where a drag or an arrow key starts.
      const drawn = () => snap(image.getBoundingClientRect().width / column() * 100);
      figure.column = column;
      for (const side of [grip, other]) side.onpointerdown = event => {
        event.preventDefault();
        event.stopPropagation();
        // The edge pressed twice in a row opens the list of sizes (the width itself shows only while it is changed).
        if (side.lastPress && performance.now() - side.lastPress < limits.doublePressMs) {
          side.lastPress = 0;
          view.state.facet(environment).sizes?.(view, view.posAtDOM(figure));
          return;
        }
        side.lastPress = 0;
        side.setPointerCapture(event.pointerId);
        const line = figure.parentNode.getBoundingClientRect(), style = getComputedStyle(figure.parentNode), size = column();
        const centre = line.left + parseFloat(style.paddingLeft) + size / 2;
        const start = drawn();
        let width = start, moved = false;
        side.onpointermove = move => {
          width = snap(2 * Math.abs(move.clientX - centre) / size * 100);
          if (width === start && !moved) return;
          moved = true;
          figure.picture.resize(figure, width);
          figure.classList.add("resizing");
        };
        const done = commitIt => {
          side.onpointermove = side.onpointerup = side.onpointercancel = null;
          figure.classList.remove("resizing");
          // A click that went nowhere may be the first of two presses that open the list of sizes.
          side.lastPress = commitIt && !moved ? performance.now() : 0;
          // Only a real change is a new size; a click, or a cancelled pointer, leaves things as they were.
          if (commitIt && moved && width !== start) commit(width); else figure.picture.resize(figure, figure.picture.width);
        };
        side.onpointerup = () => done(true);
        side.onpointercancel = () => done(false);
      };
      // The sizes list, as the badge used to open it: the figure's edge, pressed twice.
      grip.onkeydown = event => {
        const step = { ArrowLeft: -1, ArrowDown: -1, ArrowRight: 1, ArrowUp: 1 }[event.key];
        if (!step) return;
        event.preventDefault();
        event.stopPropagation();
        commit(snap(drawn() + step * limits.widthStep));
      };
      grip.onfocus = figure.onpointerenter = () => figure.picture.report(figure);
      figure.append(other, grip, badge);
      if (caption) figure.append(element("span", { class: "caption" }, caption));
      figure.picture.resize(figure, figure.picture.width);
    }
    return figure;
  }
  // width is a percent, or null for Automatic.
  resize(figure, width) {
    const image = figure.querySelector("img"), auto = width == null;
    figure.style.width = auto ? "" : width + "%";
    // Only Automatic is held to a height; a width that was chosen is kept.
    figure.style.setProperty("--height-share", limits.maxHeight + "vh");
    figure.classList.toggle("automatic", auto);
    this.report(figure);
  }
  // What the slider and the badge say: the share of the column the picture covers now.
  report(figure) {
    const image = figure.querySelector("img"), size = figure.parentNode ? figure.column?.() : 0;
    if (!size) return;
    setColumnWidth(size);
    const shown = figure.classList.contains("resizing") ? Math.round(figure.getBoundingClientRect().width / size * 100) : this.width ?? Math.round(image.getBoundingClientRect().width / size * 100);
    const grip = figure.querySelector(".grip:not(.left)"), badge = figure.querySelector(".sizebadge");
    grip.setAttribute("aria-valuenow", shown);
    grip.setAttribute("aria-valuetext", (this.width == null && !figure.classList.contains("resizing") ? "Automatic, " : "") + shown + "%");
    badge.textContent = shown + "%";
    badge.setAttribute("aria-label", "Image size " + (this.width == null && !figure.classList.contains("resizing") ? "automatic, " : "") + shown + "%, choose a size");
  }
  // A new size keeps the same picture, so its handle keeps the keyboard.
  updateDOM(figure, view, from) {
    if (!this.solo || !this.asset || !from || ["source", "alt", "caption", "solo"].some(key => from[key] !== this[key]) || from.asset?.url !== this.asset.url) return false;
    figure.picture = this;
    this.resize(figure, this.width);
    return true;
  }
  ignoreEvent(event) { return !!event.target?.closest?.(".grip, .sizebadge"); }
}

const units = ["bytes", "KB", "MB"];
function fileSize(bytes) {
  let value = bytes, unit = 0;
  while (value >= 1000 && unit < units.length - 1) { value /= 1000; unit++; }
  return (unit && value < 10 ? value.toFixed(1) : Math.round(value)) + " " + units[unit];
}
export class FileCard extends WidgetType {
  constructor(label, source, asset) { super(); Object.assign(this, { label, source, asset }); }
  eq(other) { return other.label === this.label && other.source === this.source && other.asset === this.asset; }
  toDOM(view) {
    const { label, source, asset } = this;
    const kind = (/\.([a-z\d]{1,5})$/i.exec(source)?.[1] ?? "file").toUpperCase();
    return element("span", { class: "filecard", role: "button", "aria-label": label + (asset ? ", preview file" : ", missing file"),
      ...press(() => asset && view.state.facet(environment).preview?.(source)) },
      element("span", { class: "filekind", "aria-hidden": "true" }, kind),
      element("span", {}, element("strong", {}, label),
        element("small", {}, asset ? kind + " · " + fileSize(asset.size) : "Missing file")));
  }
  ignoreEvent() { return true; }
}
