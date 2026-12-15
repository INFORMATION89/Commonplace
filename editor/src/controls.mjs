import { motion, toolbarPlacement, slashMatches, matchingCommands } from "./interaction.mjs";

const byId = id => document.getElementById(id);
const reduced = matchMedia("(prefers-reduced-motion: reduce)");
const coarse = matchMedia("(pointer: coarse)");

function show(element, visible) {
  if (visible === !element.hidden) return;
  element.hidden = !visible;
  if (visible && !reduced.matches) {
    element.animate([{ opacity: 0 }, { opacity: 1 }], {
      duration: motion.controlsMs, easing: motion.easing,
    });
  }
}

// Keep keyboard focus in the editor for selection and typed slash actions.
// Explicit command search instead uses the native input and restores focus.
export function controls({ commands, run, focus, toggleSource, refresh, cancelSlash = () => {}, available = () => commands }) {
  const sheet = byId("sheet"), tools = byId("tools"), palette = byId("palette");
  const results = byId("results"), filter = byId("filter"), placement = byId("placement");
  const options = byId("options"), format = byId("format");
  let manual = false, touch = coarse.matches, selected = 0;
  let typed = null, matches = [], dismissed = false;
  let pointer = null, extending = false;

  document.body.style.setProperty("--duration", motion.controlsMs + "ms");
  function dismiss() {
    show(sheet, false);
    options.setAttribute("aria-expanded", "false");
    show(palette, false);
    cancelSlash();
    typed = null;
    manual = false;
    show(tools, false);
  }
  function invoke(command) {
    const range = typed;
    dismiss();
    focus();
    run(command, range);
  }
  function button(command, label) {
    const element = document.createElement("button");
    element.textContent = label;
    element.title = command.label;
    element.setAttribute("aria-label", command.label);
    element.onmousedown = event => event.preventDefault();
    element.onclick = () => invoke(command);
    return element;
  }
  const buttons = commands.map(command => {
    const item = button(command, command.short);
    if (command.node) item.dataset.style = command.node;
    if (command.key) item.title += " (" + command.key.replace("Mod", /Mac/.test(navigator.platform) ? "⌘" : "Ctrl") + ")";
    return item;
  });
  tools.append(...buttons);
  function highlight() {
    Array.from(results.children).forEach((child, index) => {
      child.classList.toggle("current", index === selected);
      child.setAttribute("aria-current", String(index === selected));
      if (index === selected) child.scrollIntoView({ block: "nearest" });
    });
  }
  function search(items) {
    selected = 0;
    matches = items;
    results.replaceChildren(...items.map(command => button(command, command.label)));
    if (!items.length) results.textContent = "No matching commands";
    highlight();
  }
  function key(event) {
    if (event.isComposing) return false;
    if (event.key === "Escape" && (!sheet.hidden || !palette.hidden || !tools.hidden)) {
      dismissed = true;
      dismiss();
      focus();
      return true;
    }
    if (palette.hidden || !matches.length) return false;
    if (event.key === "Enter") invoke(matches[selected]);
    else if (["ArrowUp", "ArrowDown"].includes(event.key)) {
      selected = (selected + (event.key === "ArrowUp" ? -1 : 1) + matches.length) % matches.length;
      highlight();
    } else return false;
    return true;
  }
  document.addEventListener("keydown", event => {
    if (event.shiftKey && event.target.closest(".cm-content") &&
        /^(Arrow(Left|Right|Up|Down)|Home|End|PageUp|PageDown)$/.test(event.key)) {
      extending = true;
      show(tools, false);
    }
    if ((event.target.tagName !== "BUTTON" || event.key === "Escape") && key(event)) {
      event.preventDefault();
      event.stopPropagation();
    }
  }, true);
  document.addEventListener("pointerdown", event => {
    if (event.pointerType) touch = event.pointerType !== "mouse";
    if (!event.target.closest(".popup,header")) dismiss();
    if (event.button === 0 && event.target.closest("#editor") && !touch) {
      pointer = event.pointerId;
      show(tools, false);
    }
  }, true);
  function finish(event) {
    if (event.type === "blur") {
      pointer = null;
      extending = false;
    } else if (event.type === "keyup") {
      if (!extending || event.key !== "Shift" && event.shiftKey) return;
      extending = false;
    } else {
      if (event.pointerId !== pointer) return;
      pointer = null;
    }
    refresh();
  }
  for (const event of ["pointerup", "pointercancel", "keyup", "blur"])
    window.addEventListener(event, finish, event !== "blur");
  options.onclick = event => {
    const open = sheet.hidden;
    dismiss();
    sheet.style.top = options.getBoundingClientRect().bottom + "px";
    show(sheet, open);
    if (!open) focus();
    else if (event.detail === 0) byId("source").focus();
    options.setAttribute("aria-expanded", String(open));
  };
  byId("source").onclick = () => {
    dismiss();
    const source = toggleSource();
    byId("source").textContent = source ? "Return to writing" : "Edit Markdown source";
    byId("status").textContent = source ? "Source" : "";
    format.disabled = byId("commands").disabled = source;
    focus();
  };
  byId("width").onchange = event => {
    document.body.style.setProperty("--measure", event.target.value);
    refresh();
  };
  placement.onchange = refresh;
  format.onmousedown = event => event.preventDefault();
  format.onclick = event => {
    const open = tools.hidden;
    dismiss();
    manual = open;
    dismissed = !open;
    focus();
    refresh();
    if (open && event.detail === 0) {
      requestAnimationFrame(() => buttons.find(button => !button.disabled)?.focus());
    }
  };
  filter.oninput = () => search(matchingCommands(filter.value, available()));
  byId("commands").onclick = () => {
    dismiss();
    filter.hidden = false;
    filter.value = "";
    show(palette, true);
    search(available());
    filter.focus();
    refresh();
  };

  function slash(line, context, range) {
    const items = slashMatches(line, commands, context);
    if (!items.length) {
      if (!typed) return;
      // Keep tracking the paragraph while a typo is being corrected.
      typed = null;
      show(palette, false);
      return;
    }
    typed = range;
    filter.hidden = true;
    show(palette, true);
    search(items);
  }

  function position({ selection, empty, active, enabled, focused, source }) {
    const viewport = window.visualViewport;
    const area = byId("editor").getBoundingClientRect();
    const left = viewport?.offsetLeft ?? 0, top = viewport?.offsetTop ?? 0;
    const bounds = {
      left: Math.max(left, area.left), top: Math.max(top, area.top),
      right: Math.min(area.right, left + (viewport?.width ?? innerWidth)),
      bottom: Math.min(area.bottom, top + (viewport?.height ?? innerHeight)),
    };
    const docked = touch && placement.value === "dock";
    const keyboardFocus = tools.contains(document.activeElement);
    const visible = pointer === null && !extending && !source && sheet.hidden && palette.hidden && !dismissed &&
      (manual || keyboardFocus || focused && (!empty || docked));
    show(tools, visible);
    if (!visible && palette.hidden) return;
    buttons.forEach((b, i) => {
      b.disabled = !enabled(commands[i]);
      b.setAttribute("aria-pressed", String(active(commands[i]) || false));
    });
    const bar = visible ? tools : palette;
    bar.style.maxWidth = "";
    const place = selection && toolbarPlacement(bounds, selection, bar.getBoundingClientRect(), {
      touch, docked: visible && docked,
    });
    if (!place && !manual && (visible || typed)) {
      show(bar, false);
      return;
    }
    bar.style.top = (place?.top ?? bounds.top) + "px";
    bar.style.left = (place?.left ?? bounds.left) + "px";
    bar.style.maxWidth = (place?.maxWidth ?? bounds.right - bounds.left) + "px";
  }
  window.visualViewport?.addEventListener("resize", refresh);
  window.visualViewport?.addEventListener("scroll", refresh);
  window.addEventListener("resize", refresh);
  tools.addEventListener("focusout", refresh);
  return { slash, position, dismiss, selectionChanged() { dismissed = false; } };
}
