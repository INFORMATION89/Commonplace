import { slashMatches } from "./interaction.mjs";

// Typed slash search, independent of how the list is drawn. The caret stays
// in the note and the typed text is only replaced when a command is chosen.
export class Slash {
  constructor({ available, run, changed }) {
    Object.assign(this, { available, run, changed, request: null, items: [], index: 0 });
  }
  update(request) {
    if (request) this.held = null; // a real request replaces one held while scrolling
    this.request = request;
    this.items = request ? slashMatches(request.query, this.available(), { emptyParagraph: true }) : [];
    this.index = 0;
    this.changed(this);
  }
  // Scrolling puts the list away like the floating toolbar; the same list comes
  // back, at the same row, when scrolling stops.
  hold() {
    if (!this.open || this.held) return;
    this.held = { request: this.request, index: this.index };
    this.update(null);
  }
  resume() {
    const held = this.held;
    if (!held) return;
    this.update(held.request);
    this.index = Math.min(held.index, Math.max(0, this.items.length - 1));
    this.changed(this);
  }
  get open() { return this.items.length > 0; }
  // The text moved: the same list and current row, at the new place.
  move() { if (this.request) this.changed(this); }
  choose(index = this.index) {
    const command = this.items[index], range = this.request?.range;
    if (!command) return false;
    this.update(null);
    this.run(command.id, { slash: range });
    return true;
  }
  // The pointer moved over a row: it becomes the current one, as in a native menu.
  hover(index) {
    if (!this.open || index === this.index || !this.items[index]) return false;
    this.index = index;
    this.changed(this);
    return true;
  }
  // Returns true when the key belongs to the open list.
  key(event) {
    // A list scrolled out of view takes no keys.
    if (!this.open || this.hidden || event.isComposing) return false;
    const step = { ArrowUp: -1, ArrowDown: 1 }[event.key];
    if (step) { this.index = (this.index + step + this.items.length) % this.items.length; this.changed(this); }
    else if (event.key === "Enter" || event.key === "Tab") this.choose();
    else if (event.key === "Escape") this.update(null);
    else return false;
    event.preventDefault();
    event.stopPropagation();
    return true;
  }
}
