import { covered } from "./covered.mjs";
import { placement } from "./config.mjs";

// The two ways to paste an address over selected words. Nothing is edited until
// one is chosen; Escape or a click elsewhere cancels.
export function pasteChooser({ rect, choices, url, done }) {
  const node = document.createElement("div");
  node.className = "pastechooser";
  node.setAttribute("role", "dialog");
  node.setAttribute("aria-label", "Paste link");
  const buttons = choices.map(({ id, title, preview }) => {
    const button = document.createElement("button");
    button.type = "button";
    button.title = url;
    button.append(Object.assign(document.createElement("strong"), { textContent: title }),
      Object.assign(document.createElement("span"), { textContent: preview }));
    button.addEventListener("click", () => finish(id, true));
    return button;
  });
  node.append(...buttons, Object.assign(document.createElement("small"), { textContent: url }));
  let index = 0, open = true;
  const finish = (choice, refocus) => {
    if (!open) return;
    open = false;
    window.removeEventListener("keydown", keydown, true);
    window.removeEventListener("pointerdown", pointerdown, true);
    node.remove();
    done(choice, refocus);
  };
  const keydown = event => {
    if (event.isComposing) return;
    const step = { ArrowUp: -1, ArrowDown: 1, Tab: event.shiftKey ? -1 : 1 }[event.key];
    if (step) { index = (index + step + buttons.length) % buttons.length; buttons[index].focus(); }
    else if (event.key === "Enter") finish(choices[index].id, true);
    else if (event.key === "Escape") finish(null, true);
    else return;
    event.preventDefault();
    event.stopPropagation();
  };
  const pointerdown = event => { if (!node.contains(event.target)) finish(null, false); };
  // Below the words, above them when there is no room; hidden while they are out of view.
  const move = () => {
    const at = rect(), inView = at && at.bottom > covered.top && at.top < innerHeight;
    node.style.visibility = inView ? "" : "hidden";
    if (!inView) return;
    const { width, height } = node.getBoundingClientRect(), { edge } = placement;
    const below = at.bottom + edge, top = below + height <= innerHeight - edge ? below : at.top - edge - height;
    node.style.top = Math.max(covered.top + edge, Math.min(top, innerHeight - edge - height)) + "px";
    node.style.left = Math.max(covered.left + edge, Math.min(at.left, innerWidth - covered.right - edge - width)) + "px";
  };
  document.body.append(node);
  window.addEventListener("keydown", keydown, true);
  window.addEventListener("pointerdown", pointerdown, true);
  move();
  buttons[0].focus();
  return { move, close: () => finish(null, false) };
}
