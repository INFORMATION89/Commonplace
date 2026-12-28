import { covered } from "./covered.mjs";
import { motion, placement } from "./config.mjs";
import { addressParts, mentionId } from "./links.mjs";

// The small pane that says where a link goes (E8a). It shows after a short rest
// of the pointer, or when the keyboard moves the caret into a link, and never
// takes a click, the focus or the selection.
export class LinkHover {
  constructor({ busy, column }) {
    Object.assign(this, { busy, column, link: null, timer: 0 });
    this.node = document.createElement("div");
    this.node.className = "linkhover";
    this.node.setAttribute("role", "tooltip");
    this.node.hidden = true;
    document.body.append(this.node);
    const linkOf = event => event.target.closest?.(".link[data-url]");
    document.addEventListener("pointerover", event => {
      const link = linkOf(event);
      if (!link || link === this.link || event.pointerType === "touch" || event.buttons) return;
      this.hide();
      this.link = link;
      this.timer = setTimeout(() => this.show(link), motion.hoverMs);
    });
    document.addEventListener("pointerout", event => { if (this.link && linkOf(event) === this.link && !this.link.contains(event.relatedTarget)) this.hide(); });
    const hide = () => this.hide();
    for (const name of ["pointerdown", "keydown", "contextmenu"]) window.addEventListener(name, hide, true);
    window.addEventListener("scroll", hide, { capture: true, passive: true });
    for (const name of ["resize", "blur"]) window.addEventListener(name, hide);
  }
  show(link) {
    // A mention's address is a note's id, which means nothing to read: it gets no card.
    if (!link.isConnected || this.busy() || mentionId(link.dataset.url)) return;
    const [first] = link.getClientRects();
    if (!first || first.bottom <= covered.top || first.top >= innerHeight) return;
    this.link = link;
    const [host, rest] = addressParts(link.dataset.url);
    this.node.replaceChildren(Object.assign(document.createElement("strong"), { textContent: host }),
      ...rest ? [Object.assign(document.createElement("span"), { textContent: rest })] : []);
    this.node.hidden = false;
    const column = this.column(), { edge } = placement;
    const area = { left: Math.max(column.left, covered.left), right: Math.min(column.right, innerWidth - covered.right) };
    this.node.style.maxWidth = Math.max(0, area.right - area.left) + "px";
    const { width, height } = this.node.getBoundingClientRect(), below = first.bottom + edge;
    this.node.style.top = (below + height <= innerHeight - edge ? below : first.top - edge - height) + "px";
    this.node.style.left = Math.max(area.left, Math.min(first.left, area.right - width)) + "px";
  }
  hide() {
    clearTimeout(this.timer);
    this.link = null;
    this.node.hidden = true;
  }
}
