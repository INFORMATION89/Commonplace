import { dragging } from "./config.mjs";

// Drag a block by the handle in the left margin. The handle, the line that
// shows where the block will land and the small preview are page overlays:
// they never take part in layout, so text does not move when they appear.
// The text itself moves through Writing.moveBlockTo, one undo step.
const make = (tag, className, attributes = {}) => {
  const node = Object.assign(document.createElement(tag), { className, hidden: true });
  for (const [name, value] of Object.entries(attributes)) node.setAttribute(name, value);
  document.body.append(node);
  return node;
};

export class BlockDrag {
  constructor(writing) {
    this.writing = writing;
    this.handle = make("button", "blockhandle", { type: "button", tabindex: "-1", "aria-label": "Drag to move this block", title: "Drag to move" });
    this.handle.textContent = "⠿";
    this.line = make("div", "dropline", { "aria-hidden": "true" });
    this.ghost = make("div", "dragghost", { "aria-hidden": "true" });
    this.pos = null; // a position inside the block the handle belongs to
    this.active = null;
    const { view } = writing, touch = matchMedia("(any-pointer: coarse)");
    this.touch = touch;
    view.dom.addEventListener("pointermove", event => this.hover(event));
    document.addEventListener("pointermove", event => this.near(event), { passive: true });
    view.dom.addEventListener("keydown", () => this.hide(), true);
    view.dom.addEventListener("pointerdown", () => this.hide(), true);
    this.handle.addEventListener("pointerdown", event => this.begin(event));
    this.handle.addEventListener("pointermove", event => this.move(event));
    this.handle.addEventListener("pointerup", event => this.finish(event, true));
    this.handle.addEventListener("pointercancel", event => this.finish(event, false));
    this.handle.addEventListener("lostpointercapture", event => this.finish(event, false));
    window.addEventListener("keydown", event => {
      if (event.key === "Escape" && this.active) { event.preventDefault(); event.stopPropagation(); this.finish(event, false); }
    }, true);
    window.addEventListener("scroll", () => this.active ? this.retarget() : this.hide(), { passive: true });
  }
  // The handle follows the block under a mouse pointer, or the caret's block on touch screens.
  hover(event) {
    if (this.active || event.pointerType === "touch") return;
    const { view } = this.writing, box = view.contentDOM.getBoundingClientRect();
    if (event.clientX < box.left - dragging.reach) return this.hide();
    this.place(view.posAtCoords({ x: Math.min(Math.max(event.clientX, box.left + 1), box.right - 1), y: event.clientY }, false));
  }
  // On a touch screen the handle belongs to the block holding the caret.
  follow() {
    const { view } = this.writing;
    if (this.active || !this.touch.matches) return;
    if (view.hasFocus && view.state.selection.main.empty) this.place(view.state.selection.main.head); else this.hide();
  }
  near(event) {
    if (this.active || this.handle.hidden || event.target === this.handle || this.writing.view.dom.contains(event.target)) return;
    this.hide();
  }
  place(pos) {
    const { writing } = this, { view } = writing, box = view.contentDOM.getBoundingClientRect();
    if (writing.raw || writing.cells.active || view.composing) return this.hide();
    const found = pos === null ? null : writing.dropPoints(pos);
    if (!found) return this.hide();
    const first = view.coordsAtPos(found.own.from, 1);
    if (!first) return this.hide();
    // Left of everything the first line draws, markers and checkboxes included.
    const line = view.domAtPos(found.own.from).node, row = (line.nodeType === 1 ? line : line.parentElement)?.closest(".cm-line");
    let left = box.left;
    if (row) { const range = document.createRange(); range.selectNodeContents(row); left = [...range.getClientRects()].reduce((least, rect) => Math.min(least, rect.left), Infinity); }
    if (!isFinite(left)) left = box.left;
    // Never wider than the margin: it must not cover the first letters of the line.
    this.handle.hidden = false;
    this.handle.style.width = this.handle.style.minWidth = "";
    const room = left - dragging.gap - dragging.margin;
    if (room < dragging.narrowest) return this.hide();
    const width = Math.min(this.handle.offsetWidth || dragging.width, room);
    this.pos = pos;
    this.handle.style.minWidth = "0";
    this.handle.style.width = width + "px";
    this.handle.style.left = left - dragging.gap - width + scrollX + "px";
    this.handle.style.top = first.top + scrollY + "px";
    this.handle.style.height = first.bottom - first.top + "px";
  }
  hide() { if (!this.active) { this.handle.hidden = true; this.pos = null; } }

  begin(event) {
    if (event.button !== 0 || this.pos === null) return;
    event.preventDefault();
    const found = this.writing.dropPoints(this.pos);
    if (!found) return;
    this.handle.setPointerCapture(event.pointerId);
    const text = this.writing.view.state.sliceDoc(found.own.from, found.own.to).replace(/^[#>\-*+\d.\s\[\]xX`]*/, "").split("\n")[0];
    this.active = { found, pos: this.pos, startX: event.clientX, startY: event.clientY, x: event.clientX, y: event.clientY,
      started: false, target: null, frame: 0, text: text.slice(0, dragging.previewChars) || "…" };
  }
  move(event) {
    const drag = this.active;
    if (!drag) return;
    drag.x = event.clientX; drag.y = event.clientY;
    if (!drag.started) {
      if (Math.hypot(event.clientX - drag.startX, event.clientY - drag.startY) < dragging.threshold) return;
      drag.started = true;
      this.ghost.textContent = drag.text;
      this.ghost.hidden = false;
      document.documentElement.classList.add("dragging");
      this.scrolling();
    }
    this.retarget();
  }
  retarget() {
    const drag = this.active;
    if (!drag?.started) return;
    const { view } = this.writing;
    this.ghost.style.left = drag.x + dragging.ghost.x + scrollX + "px";
    this.ghost.style.top = drag.y + dragging.ghost.y + scrollY + "px";
    // The closest place a block may land, by the vertical distance to it.
    let best = null;
    for (const point of drag.found.points) {
      const end = point.slot === drag.found.nodes.length;
      const coords = view.coordsAtPos(point.pos, end ? -1 : 1);
      if (!coords) continue;
      const y = end ? coords.bottom : coords.top, distance = Math.abs(y - drag.y);
      if (!best || distance < best.distance) best = { ...point, y, distance };
    }
    drag.target = best;
    if (!best) { this.line.hidden = true; return; }
    const box = view.contentDOM.getBoundingClientRect(), sample = view.contentDOM.querySelector(".cm-line");
    const pad = sample ? parseFloat(getComputedStyle(sample).paddingLeft) || 0 : 0;
    this.line.hidden = false;
    this.line.style.left = box.left + pad + scrollX + "px";
    this.line.style.width = Math.max(0, box.width - 2 * pad) + "px";
    this.line.style.top = best.y + scrollY - 1 + "px";
  }
  // Near the top or bottom of the window the page scrolls under the pointer.
  scrolling() {
    const drag = this.active;
    if (!drag?.started) return;
    const { edge, scrollStep } = dragging;
    const into = drag.y < edge ? drag.y - edge : drag.y > innerHeight - edge ? drag.y - (innerHeight - edge) : 0;
    if (into) scrollBy(0, Math.sign(into) * Math.ceil(scrollStep * Math.min(1, Math.abs(into) / edge)));
    drag.frame = requestAnimationFrame(() => this.scrolling());
  }
  finish(event, drop) {
    const drag = this.active;
    if (!drag) return;
    this.active = null;
    cancelAnimationFrame(drag.frame);
    for (const node of [this.line, this.ghost]) node.hidden = true;
    document.documentElement.classList.remove("dragging");
    if (this.handle.hasPointerCapture?.(event.pointerId)) this.handle.releasePointerCapture(event.pointerId);
    if (drop && drag.started && drag.target) this.writing.moveBlockTo(drag.pos, drag.target.slot);
    this.writing.view.focus();
    this.hide();
  }
}
