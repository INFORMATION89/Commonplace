import { Facet, StateEffect, StateField } from "@codemirror/state";
import { WidgetType } from "@codemirror/view";
import { invertedEffects } from "@codemirror/commands";
import { assets as limits } from "./config.mjs";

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
  toDOM() { return element("span", { class: "marker" }, this.text); }
}

export class Checkbox extends WidgetType {
  constructor(done) { super(); this.done = done; }
  eq(other) { return other.done === this.done; }
  toDOM(view) {
    const box = element("span", { class: "marker checkbox", role: "checkbox", "aria-checked": String(this.done),
      "aria-label": "Done", ...press(() => view.state.facet(environment).toggleTask?.(view, view.posAtDOM(box))) });
    return box;
  }
  ignoreEvent() { return true; }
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

// Display width as a percentage of the column, kept outside Markdown. It is
// undoable with the text and lasts as long as this editing session.
export const resizeImage = StateEffect.define();
export const imageSizes = StateField.define({
  create: () => new Map(),
  update(sizes, tr) {
    for (const effect of tr.effects) if (effect.is(resizeImage)) {
      sizes = new Map(sizes);
      const { source, width } = effect.value;
      if (width) sizes.set(source, width); else sizes.delete(source);
    }
    return sizes;
  },
  provide: field => invertedEffects.of(tr => tr.effects.filter(effect => effect.is(resizeImage))
    .map(({ value: { source } }) => resizeImage.of({ source, width: tr.startState.field(field).get(source) ?? null }))),
});

export class Picture extends WidgetType {
  constructor({ source, alt, caption, asset, width, solo }) {
    super();
    Object.assign(this, { source, alt, caption, asset, width, solo });
  }
  eq(other) {
    return ["source", "alt", "caption", "asset", "width", "solo"].every(key => other[key] === this[key]);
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
    // Reserve space once the natural size is known.
    image.onload = () => view.requestMeasure();
    if (solo) {
      const grip = element("span", { class: "grip", role: "slider", tabindex: "0", "aria-label": "Image width",
        "aria-valuemin": limits.minWidth, "aria-valuemax": 100 });
      const commit = width => view.dispatch({ effects: resizeImage.of({ source, width: width >= 100 ? null : width }), userEvent: "input.resize" });
      // Out of sight until the picture is pointed at, focused or being dragged.
      const badge = element("button", { type: "button", class: "sizebadge" });
      badge.onmousedown = event => event.preventDefault();
      badge.onclick = () => view.state.facet(environment).sizes?.(view, view.posAtDOM(figure));
      const clamp = value => Math.max(limits.minWidth, Math.min(100, Math.round(value)));
      grip.onpointerdown = event => {
        event.preventDefault();
        event.stopPropagation();
        grip.setPointerCapture(event.pointerId);
        const left = figure.getBoundingClientRect().left, full = figure.parentNode.getBoundingClientRect();
        const column = full.right - parseFloat(getComputedStyle(figure.parentNode).paddingRight) - left;
        let width = figure.size;
        grip.onpointermove = move => {
          width = clamp((move.clientX - left) / column * 100);
          this.resize(figure, width);
          figure.classList.add("resizing");
        };
        grip.onpointerup = grip.onpointercancel = () => {
          grip.onpointermove = grip.onpointerup = grip.onpointercancel = null;
          figure.classList.remove("resizing");
          if (width !== figure.size) commit(width);
        };
      };
      grip.onkeydown = event => {
        const step = { ArrowLeft: -1, ArrowRight: 1 }[event.key];
        if (!step) return;
        event.preventDefault();
        event.stopPropagation();
        commit(clamp(figure.size + step * (event.shiftKey ? 1 : limits.widthStep)));
      };
      figure.append(grip, badge);
      if (caption) figure.append(element("span", { class: "caption" }, caption));
      figure.size = this.width ?? 100;
      this.resize(figure, figure.size);
    }
    return figure;
  }
  resize(figure, width) {
    figure.style.width = width < 100 ? width + "%" : "";
    figure.querySelector(".grip").setAttribute("aria-valuenow", width);
    const badge = figure.querySelector(".sizebadge");
    badge.textContent = width + "%";
    badge.setAttribute("aria-label", "Image size " + width + "%, choose a size");
  }
  // A new size keeps the same picture, so its handle keeps the keyboard.
  updateDOM(figure, view, from) {
    if (!this.solo || !this.asset || !from || ["source", "alt", "caption", "asset", "solo"].some(key => from[key] !== this[key])) return false;
    figure.size = this.width ?? 100;
    this.resize(figure, figure.size);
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
