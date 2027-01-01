import { covered } from "./covered.mjs";
import { dragging, motion, pictureRing, reading } from "./config.mjs";
import { setDrag, dragField, landingTop, makeCard, moveCard, slide, still, holdReading } from "./dropslot.mjs";

// The handle in the left margin: hover to show it, click to select what it
// carries, drag to move it. The handle and the card that follows the pointer
// are page overlays, so they never take part in layout. The text moves through
// Writing.moveBlockTo, one undo step; dropping on the block's own place, or
// cancelling, changes nothing. How the drag looks in the note is dropslot.mjs.
export class BlockDrag {
  constructor(writing) {
    this.writing = writing;
    const handle = this.handle = Object.assign(document.createElement("button"), { className: "blockhandle", type: "button", tabIndex: -1, textContent: "⠿" });
    handle.setAttribute("aria-label", "Click to select, drag to move");
    handle.title = "Click to select, drag to move";
    document.body.append(handle);
    document.documentElement.style.setProperty("--handle-fade", motion.handleMs + "ms");
    document.documentElement.style.setProperty("--handle-ease", motion.easing);
    // Things that appear on hover or selection: table controls and the picture ring.
    document.documentElement.style.setProperty("--appear", motion.appearMs + "ms");
    document.documentElement.style.setProperty("--check-time", motion.checkMs + "ms");
    document.documentElement.style.setProperty("--check-ease", motion.checkEasing);
    document.documentElement.style.setProperty("--focus-fade", motion.focusFadeMs + "ms");
    // The writing column's glide between width stops.
    document.documentElement.style.setProperty("--column-time", motion.columnMs + "ms");
    document.documentElement.style.setProperty("--column-ease", motion.easing);
    document.documentElement.style.setProperty("--ring-width", pictureRing.width + "px");
    document.documentElement.style.setProperty("--ring-gap", pictureRing.gap + "px");
    document.documentElement.style.setProperty("--card-max", dragging.cardMax + "px");
    document.documentElement.style.setProperty("--card-fade", dragging.cardFade + "px");
    document.documentElement.style.setProperty("--card-opacity", String(dragging.cardOpacity));
    this.pos = null; // a position inside the block the handle belongs to
    this.block = null; // where that block starts
    this.active = null;
    const { view } = writing, touch = matchMedia("(any-pointer: coarse)");
    this.touch = touch;
    view.dom.addEventListener("pointermove", event => this.hover(event));
    document.addEventListener("pointermove", event => this.near(event), { passive: true });
    // The pointer leaving the page, the page losing focus or becoming hidden, typing and scrolling all put the handle away or cancel a drag.
    document.documentElement.addEventListener("pointerleave", () => this.hide());
    window.addEventListener("blur", () => this.active ? this.cancel() : this.hide());
    document.addEventListener("visibilitychange", () => { if (document.hidden) this.cancel(); });
    // A modifier alone is not typing: Shift is held to extend a selection by clicking the handle.
    view.dom.addEventListener("keydown", event => { if (!/^(Shift|Control|Alt|Meta)$/.test(event.key)) this.hide(); }, true);
    view.dom.addEventListener("pointerdown", event => { this.hide(); this.pick(event); }, true);
    handle.addEventListener("pointerdown", event => this.begin(event));
    handle.addEventListener("pointermove", event => this.move(event));
    handle.addEventListener("pointerup", event => this.finish(event, true));
    handle.addEventListener("pointercancel", event => this.finish(event, false));
    handle.addEventListener("lostpointercapture", event => this.finish(event, false));
    window.addEventListener("keydown", event => {
      if (event.key === "Escape" && this.active) { event.preventDefault(); event.stopPropagation(); this.finish(event, false); }
    }, true);
    window.addEventListener("scroll", () => this.active ? this.retarget() : this.hide(), { passive: true });
  }
  get shown() { return this.handle.hasAttribute("data-shown"); }
  // The handle follows the block under a mouse pointer, or the caret's block on touch screens.
  hover(event) {
    if (this.active || event.pointerType === "touch") return;
    const { view } = this.writing, box = view.contentDOM.getBoundingClientRect();
    this.place(view.posAtCoords({ x: Math.min(Math.max(event.clientX, box.left + 1), box.right - 1), y: event.clientY }, false), event.clientX);
  }
  // On a touch screen the handle belongs to the block holding the caret.
  follow() {
    const { view } = this.writing;
    if (this.active || !this.touch.matches) return;
    if (view.hasFocus && view.state.selection.main.empty) this.place(view.state.selection.main.head); else this.hide();
  }
  near(event) {
    if (this.active || !this.shown || event.target === this.handle || this.writing.view.dom.contains(event.target)) return;
    this.hide();
  }
  // pointer: where a mouse is, so the handle shows only when it comes near the block's left margin.
  place(pos, pointer) {
    const { writing } = this, { view } = writing, box = view.contentDOM.getBoundingClientRect();
    if (writing.raw || view.composing) return this.hide();
    const found = pos === null ? null : writing.dropPoints(pos, reading.parseMs);
    if (!found) return this.hide();
    // A block drawn as a widget (a table, a code block's header) has no text position: its own box stands in.
    const block = view.lineBlockAt(found.own.from), top = view.documentTop + block.top;
    const first = view.coordsAtPos(found.own.from, 1) ?? { top, bottom: top + Math.min(block.height, view.defaultLineHeight) };
    // Left of everything the first line draws, markers and checkboxes included.
    const at = view.domAtPos(found.own.from), node = at.node === view.contentDOM ? at.node.childNodes[at.offset] : at.node;
    const row = (node?.nodeType === 1 ? node : node?.parentElement)?.closest(".cm-line, .tablewrap, .codeheader, .picture");
    let left = box.left;
    if (row) { const range = document.createRange(); range.selectNodeContents(row); left = [...range.getClientRects()].reduce((least, rect) => Math.min(least, rect.left), Infinity); }
    if (!isFinite(left)) left = box.left;
    if (pointer !== undefined && (pointer > left || pointer < left - dragging.hoverZone)) return this.hide();
    // Never wider than the margin: it must not cover the first letters of the line.
    const room = left - dragging.gap - dragging.margin;
    if (room < dragging.narrowest) return this.hide();
    const { handle } = this;
    handle.style.width = handle.style.minWidth = "";
    const width = Math.min(handle.offsetWidth || dragging.width, room), start = found.own.from;
    // Another block: it fades in where it now is; it never slides across the text.
    const changed = this.shown && this.block !== start;
    this.pos = pos;
    this.block = start;
    handle.style.minWidth = "0";
    handle.style.width = width + "px";
    handle.style.left = left - dragging.gap - width + scrollX + "px";
    handle.style.top = first.top + scrollY + "px";
    handle.style.height = first.bottom - first.top + "px";
    handle.setAttribute("data-shown", "");
    if (changed && !still()) handle.animate([{ opacity: 0 }, { opacity: 1 }], { duration: motion.handleMs, easing: motion.easing });
  }
  hide() { if (!this.active) this.handle.removeAttribute("data-shown"); }
  // End any drag without changing the note: the card goes back where the block is.
  // A note switch, close or outside change uses an instant cancel: nothing of the old drag outlives the change.
  cancel(instant = false) { if (this.active) this.finish(null, false, instant); }

  // A picture is picked up by itself: press it and drag to move it as a block; a press that goes nowhere selects it.
  pick(event) {
    const image = event.target?.closest?.(".picture.solo img");
    if (!image || event.button !== 0 || event.pointerType === "touch" || this.active || this.writing.raw) return;
    const { view } = this.writing, pos = view.posAtDOM(image.closest(".picture")), found = this.writing.dropPoints(pos);
    if (!found) return;
    event.preventDefault();
    event.stopPropagation();
    this.pos = pos;
    this.pickedLine = view.state.doc.lineAt(pos);
    // The picture's own element is replaced while it is lifted, so the pointer is followed on the document.
    const forward = name => e => name === "move" ? this.move(e) : this.finish(e, name === "up");
    const listeners = { pointermove: forward("move"), pointerup: forward("up"), pointercancel: forward("cancel") };
    for (const [type, listener] of Object.entries(listeners)) document.addEventListener(type, listener, true);
    this.unpick = () => { for (const [type, listener] of Object.entries(listeners)) document.removeEventListener(type, listener, true); this.unpick = null; };
    this.active = { found, pos, startX: event.clientX, startY: event.clientY, x: event.clientX, y: event.clientY, started: false, target: null, frame: 0 };
  }
  begin(event) {
    this.pickedLine = null;
    if (event.button !== 0 || this.pos === null || !this.shown) return;
    event.preventDefault();
    this.writing.cells.active?.close();
    const found = this.writing.dropPoints(this.pos);
    if (!found) return;
    this.handle.setPointerCapture(event.pointerId);
    this.active = { found, pos: this.pos, startX: event.clientX, startY: event.clientY, x: event.clientX, y: event.clientY, started: false, target: null, frame: 0 };
  }
  move(event) {
    const drag = this.active;
    if (!drag) return;
    drag.x = event.clientX; drag.y = event.clientY;
    if (!drag.started) {
      if (Math.hypot(event.clientX - drag.startX, event.clientY - drag.startY) < dragging.threshold) return;
      this.lift(drag);
    }
    this.retarget();
  }
  // The block is lifted from exactly where it is, keeping the point it was grabbed by.
  lift(drag) {
    const { view } = this.writing, { own, nodes, index, last } = drag.found, next = nodes[last + 1], prev = nodes[index - 1];
    const top = view.documentTop + view.lineBlockAt(own.from).top, run = view.lineBlockAt(own.to).bottom - view.lineBlockAt(own.from).top;
    // The separator that travels with the block (the blank line after it, or before it for the last one) goes with it, so the
    // preview has the layout the move will have: the same space is taken out at the source and opened at the landing place.
    const region = next ? { from: own.from, to: next.from - 1 } : prev ? { from: prev.to + 1, to: own.to } : own;
    const total = view.lineBlockAt(region.to).bottom - view.lineBlockAt(region.from).top;
    const made = makeCard(view, own);
    const textLeft = view.coordsAtPos(own.from, 1)?.left ?? view.contentDOM.getBoundingClientRect().left;
    Object.assign(drag, { started: true, card: made.card, grab: { x: drag.startX - made.left, y: drag.startY - top }, left: made.left,
      run: total, height: total, sep: total - run, count: nodes.length, points: drag.found.points, at: own.from, depth: drag.found.depth ?? 0, textLeft,
      indent: parseFloat(getComputedStyle(view.contentDOM).getPropertyValue("--indent")) || 0 });
    moveCard(made.card, made.left, top);
    document.documentElement.classList.add("dragging");
    this.handle.removeAttribute("data-shown");
    view.dispatch({ effects: setDrag.of({ from: region.from, to: region.to, at: own.from, end: false, own: true, run: total, height: total, depth: 0 }) });
    this.scrolling();
  }
  retarget() {
    const drag = this.active;
    if (!drag?.started) return;
    const { view } = this.writing, current = view.state.field(dragField);
    if (!current) return this.finish(null, false);
    const cardTop = drag.y - drag.grab.y;
    moveCard(drag.card, drag.left, cardTop);
    // Moving right of the carry's own text widens the levels a drop may use;
    // at its text or in the margin only its own level and above are open. The
    // landing place whose fixed top is nearest the card's top edge wins, the
    // deeper one on a tie.
    const indent = drag.indent, depth = drag.depth ?? 0;
    const reach = Math.max(1, depth + (indent ? Math.max(0, Math.floor((drag.x - drag.textLeft) / indent)) : 0));
    let best = null;
    for (const point of drag.points) {
      if ((point.depth ?? 0) > reach) continue;
      const y = landingTop(view, { ...point, count: drag.count }, current), distance = Math.abs(y - cardTop);
      if (!best || distance < best.distance || (distance === best.distance && (point.depth ?? 0) > (best.depth ?? 0))) best = { ...point, distance };
    }
    drag.target = best;
    const end = !!best && (best.slot === drag.count || !!best.after);
    if (!best || (best.own ? current.own : !current.own && current.at === best.pos && current.end === end && (current.depth ?? 0) === (best.depth ?? 0))) return;
    slide(view, () => view.dispatch({ effects: setDrag.of({ ...current, at: best.pos, end, own: !!best.own, depth: best.depth ?? 0 }) }));
  }
  // Near the top or bottom of the window the page scrolls under the pointer.
  scrolling() {
    const drag = this.active;
    if (!drag?.started) return;
    const { edge, scrollStep } = dragging;
    const into = drag.y < covered.top + edge ? drag.y - (covered.top + edge) : drag.y > innerHeight - edge ? drag.y - (innerHeight - edge) : 0;
    if (into) scrollBy(0, Math.sign(into) * Math.ceil(scrollStep * Math.min(1, Math.abs(into) / edge)));
    drag.frame = requestAnimationFrame(() => this.scrolling());
  }
  // A press that never became a drag selects what the handle carries.
  select(extend) {
    const { writing } = this;
    // A picture is selected as its whole line, so no caret is left beside it.
    if (this.pickedLine) { const { from, to } = this.pickedLine; this.pickedLine = null; writing.view.dispatch({ selection: { anchor: from, head: to }, userEvent: "select.pointer" }); return; }
    if (this.pos !== null) writing.selectBlock(this.pos, extend);
  }
  finish(event, drop, instant = false) {
    const drag = this.active;
    if (!drag) return;
    this.active = null;
    cancelAnimationFrame(drag.frame);
    // Letting go at or above the top edge drops the block first in the note. Letting go beside or below the window cancels.
    let target = drag.target;
    if (drop && event && drag.started) {
      const beside = event.clientX < covered.left || event.clientX > innerWidth - covered.right;
      if (event.clientY <= covered.top && !beside) target = drag.points.reduce((first, point) => point.slot < first.slot ? point : first);
      else if (beside || event.clientY > innerHeight) drop = false;
    }
    const { view } = this.writing;
    if (event && this.handle.hasPointerCapture?.(event.pointerId)) this.handle.releasePointerCapture(event.pointerId);
    this.unpick?.();
    if (!drag.started) {
      if (drop && event) this.select(event.shiftKey);
      this.writing.view.focus();
      return;
    }
    document.documentElement.classList.remove("dragging");
    const { card } = drag, current = view.state.field(dragField), room = Math.max(0, innerHeight - card.offsetHeight * dragging.cardScale);
    // One measured landing. The destination is arithmetic on the layout (it does not depend on slides still running), and the
    // neighbours glide from where they are drawn now over the same time as the card, so nothing snaps first.
    if (drop && target && !target.own && current && !instant) {
      const top = landingTop(view, { ...target, count: drag.count }, current) + (target.slot === drag.count ? drag.sep : 0);
      slide(view, () => { if (!this.writing.moveBlockTo(drag.pos, target, [setDrag.of(null)], false)) view.dispatch({ effects: setDrag.of(null) }); }, dragging.dropMs);
      this.glide(card, { left: drag.left, top: Math.min(Math.max(top, covered.top), room) });
    } else if (instant) {
      // The view is changing or the note changed from outside: end the drag at once, keeping the reading place.
      holdReading(view, () => view.dispatch({ effects: setDrag.of(null) }));
      card.remove();
    } else {
      // Nothing changes. The card always goes back to the block's place, kept inside the window, and is never faded away.
      slide(view, () => holdReading(view, () => view.dispatch({ effects: setDrag.of(null) })), dragging.dropMs);
      const home = view.coordsAtPos(Math.min(drag.found.own.from, view.state.doc.length), 1);
      this.glide(card, { left: drag.left, top: Math.min(Math.max(home?.top ?? drag.y, 0), room) });
    }
    if (event) this.writing.view.focus();
    this.hide();
  }
  // The card settles into place, becoming full size and opaque as it lands.
  glide(card, rect) {
    const done = () => card.remove();
    if (still()) return done();
    const now = getComputedStyle(card).transform, options = { duration: dragging.dropMs, easing: motion.easing, fill: "forwards" };
    const animation = card.animate([{ transform: now, opacity: dragging.cardOpacity }, { transform: `translate(${rect.left}px, ${rect.top}px)`, opacity: 1 }], options);
    animation.onfinish = animation.oncancel = done;
  }
}
