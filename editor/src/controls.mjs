import { adjustments } from "./appearance.mjs";
import { assets as assetLimits } from "./config.mjs";
import { toolbarPlacement } from "./interaction.mjs";
import { motion } from "./config.mjs";
import { commands, byId, matchingCommands } from "./commands.mjs";
import { codeLanguages } from "./editor.mjs";
import { Slash } from "./slash.mjs";
import { element } from "./widgets.mjs";

// Controls for the browser harness and the isolated Android preview. The
// Mac window draws its own with AppKit and SwiftUI. Both read the same
// command catalogue and editor state.
const $ = id => document.getElementById(id);
const reduced = matchMedia("(prefers-reduced-motion: reduce)");
const coarse = matchMedia("(pointer: coarse)");
const toolbar = { bold: "B", italic: "I", strikethrough: "S", code: "<>", link: "Link", heading1: "H1", heading2: "H2", heading3: "H3", paragraph: "¶",
  bullet: "•", number: "1.", task: "☑", quote: "❝", indent: "⇥", outdent: "⇤", toggleTask: "✓" };
const tableTools = ["table.rowBelow", "table.columnAfter", "table.alignLeft", "table.alignCenter", "table.alignRight", "table.rowUp", "table.rowDown",
  "table.columnLeft", "table.columnRight", "table.deleteRow", "table.deleteColumn", "table.delete"];

function show(node, visible) {
  if (visible === !node.hidden) return;
  node.hidden = !visible;
  if (visible && !reduced.matches) node.animate([{ opacity: 0 }, { opacity: 1 }], { duration: motion.controlsMs, easing: motion.easing });
}

export class WebHost {
  attach(writing) {
    this.writing = writing;
    Object.assign(this, { manual: false, touch: coarse.matches, pointer: null, extending: false, dismissed: false, matches: [], index: 0, searchOpen: false, shown: {} });
    document.documentElement.style.setProperty("--duration", motion.controlsMs + "ms");
    const button = (id, label) => element("button", { type: "button", "data-command": id, title: this.title(id), "aria-label": byId.get(id).label.replace("…", ""),
      onmousedown: event => event.preventDefault(), onclick: () => this.invoke(id) }, label);
    this.buttons = Object.entries(toolbar).map(([id, label]) => button(id, label));
    this.tableButtons = tableTools.map(id => button(id, byId.get(id).label));
    $("tools").append(...this.buttons, ...this.tableButtons);
    this.slashList = new Slash({ available: () => this.insertable(), run: (id, args) => writing.run(id, args), changed: list => {
      $("filter").hidden = list.open || $("filter").hidden;
      if (list.open) this.list(list.items, list.index, index => list.choose(index));
      show($("palette"), list.open);
      writing.publish();
    } });
    document.addEventListener("keydown", event => this.keydown(event), true);
    document.addEventListener("pointerdown", event => this.pointerdown(event), true);
    for (const name of ["pointerup", "pointercancel", "keyup", "blur"]) window.addEventListener(name, event => this.released(event), name !== "blur");
    $("options").onclick = event => this.openSheet(event);
    for (const id of ["source", "undo", "redo", "codeLines", "focus.paragraph", "focus.typewriter"]) document.querySelector(`[data-run="${id}"]`).onclick = () => this.invoke(id);
    $("note").append(...[...writing.notes.values()].map(note => element("option", { value: note.id }, note.title || "Untitled")));
    $("note").onchange = event => { this.dismiss(); writing.show(event.target.value); };
    $("width").onchange = event => writing.restyle((styles, note, view) => styles.set(note, view, { scope: "document", property: "measure", value: event.target.value }));
    for (const [id, { min, max, step }] of Object.entries(adjustments)) {
      const input = $(id);
      Object.assign(input, { min, max, step });
      input.oninput = () => {
        input.previousElementSibling.value = input.value + "%";
        writing.restyle((styles, note, view) => styles.set(note, view, { scope: "document", property: id === "column" ? "measure" : id, value: Number(input.value) }));
      };
    }
    $("preset").onchange = event => writing.restyle((styles, note, view) => styles.set(note, view, { scope: "document", property: "preset", value: event.target.value }));
    $("treatment").onchange = event => writing.restyle((styles, note, view) => styles.set(note, view, { scope: "document", property: "treatment", value: event.target.value }));
    $("placement").onchange = () => writing.publish();
    $("format").onmousedown = event => event.preventDefault();
    $("format").onclick = event => {
      const open = $("tools").hidden;
      this.dismiss();
      this.manual = open;
      this.dismissed = !open;
      writing.target.focus();
      writing.publish();
      if (open && event.detail === 0) requestAnimationFrame(() => this.buttons.find(node => !node.disabled)?.focus());
    };
    $("commands").onclick = () => this.present("commands");
    $("filter").oninput = () => this.filter();
    $("findopen").onclick = () => this.present("find");
    $("query").oninput = event => writing.search({ text: event.target.value });
    $("exact").onchange = event => writing.search({ fuzzy: !event.target.checked });
    $("findclose").onclick = () => this.closeSearch();
    $("replaceall").onclick = () => writing.replaceHits($("replacement").value);
    $("linkform").onsubmit = event => {
      event.preventDefault();
      if (writing.applyLink({ ...this.draft, text: $("linktext").value, url: $("linkurl").value })) this.dismiss();
      else $("linkurl").setCustomValidity("Enter a web or email address"), $("linkurl").reportValidity();
    };
    $("linkurl").oninput = event => event.target.setCustomValidity("");
    $("files").onchange = event => { writing.addFiles([...event.target.files]); event.target.value = ""; };
    const refresh = () => writing.publish();
    visualViewport?.addEventListener("resize", refresh);
    visualViewport?.addEventListener("scroll", refresh);
    $("tools").addEventListener("focusout", refresh);
  }
  title(id) { const key = this.writing.bindings.label(id); return byId.get(id).label.replace("…", "") + (key ? " (" + key + ")" : ""); }
  insertable() { return commands.filter(command => /^(Format|Paragraph|Insert)$/.test(command.category) && !/^(link|toggleTask|indent|outdent)$/.test(command.id) && this.writing.status(command.id).enabled); }
  invoke(id) {
    const { writing } = this;
    this.dismiss();
    writing.target.focus();
    writing.run(id);
  }
  dismiss() {
    for (const id of ["sheet", "palette", "tools", "linkform"]) show($(id), false);
    $("options").setAttribute("aria-expanded", "false");
    if (this.slashList.open) this.slashList.update(null);
    this.matches = [];
    this.manual = false;
  }
  list(items, index, choose) {
    const nodes = items.map((command, i) => element("button", { type: "button", role: "option", class: i === index ? "current" : null, "aria-selected": String(i === index),
      onmousedown: event => event.preventDefault(), onclick: () => choose(i) }, command.label, element("kbd", {}, this.writing.bindings.label(command.id))));
    $("results").replaceChildren(...nodes.length ? nodes : ["No matching commands"]);
    nodes[index]?.scrollIntoView({ block: "nearest" });
  }
  filter(index = 0) {
    this.matches = matchingCommands($("filter").value, commands.filter(command => this.writing.status(command.id).enabled && command.id !== "commands"));
    this.index = index;
    this.list(this.matches, index, i => this.choose(i));
  }
  choose(index) {
    const command = this.matches[index];
    if (command) this.invoke(command.id);
  }
  keydown(event) {
    if (event.isComposing) return;
    if (this.slashList.key(event)) return;
    const popup = ["sheet", "palette", "tools", "linkform"].some(id => !$(id).hidden);
    if (event.key === "Escape" && popup) { this.dismissed = true; this.dismiss(); this.writing.target.focus(); }
    else if (event.key === "Escape" && !$("find").hidden) this.closeSearch();
    else if (event.key.toLowerCase() === "f" && (event.metaKey || event.ctrlKey) && !event.shiftKey && !event.altKey && $("find").contains(event.target)) this.closeSearch();
    else if (!$("palette").hidden && event.target === $("filter") && ["ArrowUp", "ArrowDown"].includes(event.key) && this.matches.length)
      { this.index = (this.index + (event.key === "ArrowUp" ? -1 : 1) + this.matches.length) % this.matches.length; this.list(this.matches, this.index, i => this.choose(i)); }
    else if (!$("palette").hidden && event.target === $("filter") && event.key === "Enter") this.choose(this.index);
    else if (event.target === $("query") && event.key === "Enter") this.writing.run(event.shiftKey ? "findPrevious" : "findNext");
    else {
      if (event.shiftKey && event.target.closest(".cm-content") && /^(Arrow|Home|End|Page)/.test(event.key)) { this.extending = true; show($("tools"), false); }
      return;
    }
    event.preventDefault();
    event.stopPropagation();
  }
  pointerdown(event) {
    if (event.pointerType) this.touch = event.pointerType !== "mouse";
    if (!event.target.closest(".popup,header")) this.dismiss();
    if (event.button === 0 && event.target.closest("#editor") && !this.touch) { this.pointer = event.pointerId; show($("tools"), false); }
  }
  released(event) {
    if (event.type === "blur") { this.pointer = null; this.extending = false; }
    else if (event.type === "keyup") { if (!this.extending || event.shiftKey) return; this.extending = false; }
    else if (event.pointerId === this.pointer) this.pointer = null;
    else return;
    this.writing.publish();
  }
  openSheet(event) {
    const open = $("sheet").hidden;
    this.dismiss();
    $("sheet").style.top = $("options").getBoundingClientRect().bottom + "px";
    const { settings } = this.writing.styles.describe(this.writing.note, this.writing.view.state);
    for (const id of Object.keys(adjustments)) {
      $(id).value = settings[id].value;
      $(id).previousElementSibling.value = $(id).value + "%";
    }
    show($("sheet"), open);
    $("options").setAttribute("aria-expanded", String(open));
    if (!open) this.writing.target.focus();
    else if (event.detail === 0) document.querySelector('[data-run="source"]').focus();
  }

  // --- Requests from the editor ---

  update(snapshot) {
    this.snapshot = snapshot;
    const { commands: states, flags, search, outline, statistics } = snapshot;
    document.querySelector('[data-run="source"]').textContent = flags.source ? "Return to writing" : "Edit Markdown source";
    $("status").textContent = flags.source ? "Source" : statistics.words + (statistics.words === 1 ? " word" : " words");
    $("format").disabled = flags.source;
    for (const node of [...this.buttons, ...this.tableButtons]) {
      const { enabled, active } = states[node.dataset.command];
      node.disabled = !enabled;
      node.hidden = node.dataset.command.startsWith("table.") !== snapshot.table && (node.dataset.command.startsWith("table.") || !byId.get(node.dataset.command).marker);
      node.setAttribute("aria-pressed", String(active || false));
    }
    // Lists are rebuilt only when what they show changed.
    if (!$("find").hidden && (this.shown.search !== search.groups || this.shown.hit !== search.hit)) {
      this.shown.search = search.groups; this.shown.hit = search.hit;
      $("count").textContent = search.query.text ? `${search.hits.length}${search.truncated ? "+" : ""} found` : "";
      $("hits").replaceChildren(...search.groups.flatMap(group => [element("h2", {}, group.heading || "Beginning"), ...group.hits.map(hit => {
        const parts = [];
        let at = 0;
        for (const [from, to] of hit.excerpt.marks) { parts.push(hit.excerpt.text.slice(at, from), element("mark", {}, hit.excerpt.text.slice(from, to))); at = to; }
        return element("button", { type: "button", class: hit.index === search.hit ? "current" : null, onclick: () => this.writing.chooseHit(hit.index) }, ...parts, hit.excerpt.text.slice(at));
      })]));
    }
    if (this.shown.outline !== outline) {
      this.shown.outline = outline;
      $("headings").replaceChildren(...outline.map(({ level, text }, index) => element("button", { type: "button", style: "padding-left:" + level * 0.75 + "rem", onclick: () => { this.dismiss(); this.writing.goTo(this.writing.headingStart(index)); } }, text)));
    }
  }
  place({ selection, empty, focused, source }) {
    const tools = $("tools"), palette = $("palette");
    const viewport = window.visualViewport, area = $("editor").getBoundingClientRect(), head = document.querySelector("header").getBoundingClientRect().bottom;
    const left = viewport?.offsetLeft ?? 0, top = viewport?.offsetTop ?? 0;
    const bounds = { left: Math.max(left, area.left), top: Math.max(top, head), right: Math.min(area.right, left + (viewport?.width ?? innerWidth)), bottom: top + (viewport?.height ?? innerHeight) };
    const docked = this.touch && $("placement").value === "dock", inside = tools.contains(document.activeElement);
    const others = ["sheet", "palette", "linkform"].every(id => $(id).hidden);
    const visible = this.pointer === null && !this.extending && !source && others && !this.dismissed && (this.manual || inside || focused && (!empty || docked));
    show(tools, visible);
    const bar = visible ? tools : palette.hidden ? null : palette;
    if (!bar) return;
    bar.style.maxWidth = "";
    const place = selection && toolbarPlacement(bounds, selection, bar.getBoundingClientRect(), { touch: this.touch, docked: visible && docked });
    if (!place && !this.manual && (visible || this.slashList.open)) { show(bar, false); return; }
    bar.style.top = (place?.top ?? bounds.top) + "px";
    bar.style.left = (place?.left ?? bounds.left) + "px";
    bar.style.maxWidth = (place?.maxWidth ?? bounds.right - bounds.left) + "px";
  }
  selectionChanged() { this.dismissed = false; }
  slash(request) { this.slashList.update(request); }
  link(draft) {
    this.dismiss();
    this.draft = draft;
    $("linktext").value = draft.text;
    $("linkurl").value = draft.url;
    show($("linkform"), true);
    const box = $("linkform").getBoundingClientRect(), top = draft.rect?.bottom ?? 0;
    $("linkform").style.top = Math.min(innerHeight - box.height, top) + "px";
    $("linkform").style.left = Math.max(0, Math.min(innerWidth - box.width, draft.rect?.left ?? 0)) + "px";
    $("linkurl").focus();
  }
  languages({ position, language }) {
    this.dismiss();
    $("filter").hidden = true;
    const choose = i => { this.dismiss(); this.writing.setLanguage({ position, language: codeLanguages[i].id }); };
    const nodes = codeLanguages.map(({ id, label }, i) => element("button", { type: "button", class: id === language ? "current" : null, onclick: () => choose(i) }, label));
    $("results").replaceChildren(...nodes);
    show($("palette"), true);
    this.writing.publish();
  }
  sizes({ position, width, choices, min }) {
    this.dismiss();
    $("filter").hidden = true;
    const choose = value => { this.dismiss(); this.writing.setImageWidth({ position, width: value }); };
    const field = element("input", { type: "number", class: "sizefield", min, max: 100, step: 1, value: width, "aria-label": "Image width in percent" });
    field.onkeydown = event => { if (event.key === "Enter") { event.preventDefault(); choose(Number(field.value)); } };
    $("results").replaceChildren(...choices.map(value => element("button", { type: "button", class: value === width ? "current" : null, onclick: () => choose(value) }, value + "%")), field);
    show($("palette"), true);
    this.writing.publish();
  }
  copy(text) {
    const area = element("textarea", { readonly: true, class: "offscreen" });
    area.value = text;
    document.body.append(area);
    area.select();
    document.execCommand("copy");
    area.remove();
    this.writing.target.focus();
  }
  readClipboard() { this.notice("Use the keyboard or the system menu to paste here."); }
  preview() { this.notice("File previews open in the Mac app."); }
  chooseAsset() { $("files").accept = assetLimits.extensions.map(extension => "." + extension).join(); $("files").click(); }
  // This harness never leaves the practice note.
  open(url) { this.notice(url); }
  notice(text) { $("status").textContent = text; }
  closeSearch() { show($("find"), false); this.writing.clearSearch(); this.writing.target.focus(); }
  // The system Back gesture closes the topmost panel. False means none was open.
  back() {
    if (["sheet", "palette", "linkform"].some(id => !$(id).hidden)) { this.dismiss(); this.writing.target.focus(); return true; }
    if ($("find").hidden) return false;
    this.closeSearch();
    return true;
  }
  present(id) {
    if (id === "commands") {
      this.dismiss();
      $("filter").hidden = false;
      $("filter").value = "";
      show($("palette"), true);
      this.filter();
      $("filter").focus();
      this.writing.publish();
    } else if (id === "find" && !$("find").hidden && $("find").contains(document.activeElement)) {
      this.closeSearch(); // the shortcut that opened search also closes it
    } else if (id === "find" || id === "replace") {
      this.dismiss();
      show($("find"), true);
      $("query").focus();
      $("query").select();
      if ($("query").value) this.writing.search({ text: $("query").value });
    } else $("options").click();
  }
}
