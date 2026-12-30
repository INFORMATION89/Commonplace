import { covered } from "./covered.mjs";
import { assets as assetLimits } from "./config.mjs";
import { refusal } from "./files.mjs";
import { commands, matchingCommands } from "./commands.mjs";
import { codeLanguages } from "./editor.mjs";
import { linkAt, mentionId } from "./links.mjs";
import { Slash } from "./slash.mjs";
import { Styles } from "./styles.mjs";
import { display } from "./keys.mjs";
import { families, familyCss, presets as builtInPresets } from "./appearance.mjs";
import { fontPreview } from "./config.mjs";

// Evaluation-only connection to the Mac practice window. Plain data in both
// directions, synthetic notes only. It is not the real-note bridge, which
// needs its own approved contract (see editor/README.md).
const macPost = message => window.webkit.messageHandlers.commonplace.postMessage(JSON.parse(JSON.stringify(message)));

export class NativeHost {
  constructor(post = macPost, { android = false } = {}) {
    this.post = post;
    this.android = android;
    this.sent = {};
    this.objects = {};
    this.dragging = false;
    this.extending = false;
    document.documentElement.classList.add("native");
  }
  attach(writing, notes) {
    this.writing = writing;
    this.slashList = new Slash({ available: () => this.insertable(), run: (id, args) => writing.run(id, args),
      changed: list => {
        const { items, index, request } = list, rect = request?.rect() ?? null;
        const inView = !!rect && rect.bottom > covered.top && rect.top < innerHeight;
        list.hidden = !!request && !inView;
        this.post({ type: "slash", items: items.map(item => item.id), index, rect: inView ? rect : null });
      } });
    window.addEventListener("keydown", event => this.keydown(event), true);
    window.addEventListener("pointerdown", event => { if (event.button === 0) this.pressed(); }, true);
    for (const name of ["pointerup", "pointercancel", "blur"]) window.addEventListener(name, () => { this.dragging = this.extending = false; writing.publish(); }, true);
    window.addEventListener("keyup", event => { if (this.extending && !event.shiftKey) { this.extending = false; writing.publish(); } }, true);
    // The native menu needs to know what was pressed before it opens.
    window.addEventListener("contextmenu", event => this.context(event), true);
    window.addEventListener("scroll", () => this.slashList?.hold(), { passive: true });
    window.addEventListener("scrollend", () => { this.slashList?.resume(); writing.publish(); });
    // A click elsewhere in the app takes the keyboard from the page: the command list goes with it.
    window.addEventListener("blur", () => { this.slashList?.update(null); this.writing.mentions?.close(); });
    // The note list does not stay behind once the person clicks or goes elsewhere. The list itself is the app's.
    window.addEventListener("pointerdown", () => this.writing.mentions?.leave(null), true);
    document.addEventListener("focusin", event => this.writing.mentions?.leave(event.target), true);
    this.post({ type: "ready", notes, commands: commands.map(({ id, label, category, aliases }) => ({ id, label, category, aliases })),
      languages: codeLanguages, appearance: Styles.catalogue() });
    this.sendBindings();
    if (!this.android) this.sendFontPreviews();
    else document.addEventListener("focusin", event => {
      this.titleOwnsEditing = event.target === writing.titleField;
    });
  }
  // Each bundled family drawn in itself, as black-on-clear pictures the
  // window tints to the current text colour. System families the window draws.
  async sendFontPreviews() {
    const { width, height, scale, nameSize, nameWeight, sampleSize, nameHeight, sample, rowSize, rowHeight, rowBaseline, presetWidth, presetHeight, presetSize } = fontPreview, images = {}, names = {}, presetImages = {};
    for (const family of families.filter(({ id }) => !id.startsWith("system"))) {
      await Promise.all([`${nameWeight} ${nameSize}px ${family.css}`, `400 ${sampleSize}px ${family.css}`, `400 ${rowSize}px ${family.css}`].map(font => document.fonts.load(font, family.label + sample)));
      const canvas = Object.assign(document.createElement("canvas"), { width: width * scale, height: height * scale }), context = canvas.getContext("2d");
      context.scale(scale, scale);
      context.fillStyle = "#000";
      context.textBaseline = "alphabetic";
      context.font = `${nameWeight} ${nameSize}px ${family.css}`;
      context.fillText(family.label, 0, nameSize + 2);
      context.font = `400 ${sampleSize}px ${family.css}`;
      context.fillText(sample, 0, height - 8);
      images[family.id] = canvas.toDataURL("image/png").split(",")[1];
      const own = document.createElement("canvas").getContext("2d");
      own.font = `400 ${rowSize}px ${family.css}`;
      const wide = Math.ceil(own.measureText(family.label).width) + 1, row = Object.assign(document.createElement("canvas"), { width: wide * scale, height: rowHeight * scale }), ink = row.getContext("2d");
      ink.scale(scale, scale);
      ink.font = own.font;
      ink.fillText(family.label, 0, rowBaseline);
      names[family.id] = { width: wide, image: row.toDataURL("image/png").split(",")[1] };
    }
    // "Aa" in each style's body font, so a style card previews its real typeface.
    for (const preset of [...builtInPresets, ...this.writing.styles.presets]) {
      const css = familyCss(preset.roles?.body?.family ?? "system");
      await document.fonts.load(`400 ${presetSize}px ${css}`, "Aa");
      const canvas = Object.assign(document.createElement("canvas"), { width: presetWidth * scale, height: presetHeight * scale }), ink = canvas.getContext("2d");
      ink.scale(scale, scale);
      ink.fillStyle = "#000";
      ink.textBaseline = "middle";
      ink.font = `400 ${presetSize}px ${css}`;
      ink.fillText("Aa", 2, presetHeight / 2);
      presetImages[preset.id] = canvas.toDataURL("image/png").split(",")[1];
    }
    this.post({ type: "fontPreviews", images, names, presetImages, presetWidth, presetHeight, rowHeight, width, height, nameSize, sampleSize, nameHeight, sample });
  }
  send(message) { this.post(message); }
  insertable() { return commands.filter(command => /^(Format|Paragraph|Insert)$/.test(command.category) && command.id !== "link" && this.writing.status(command.id).enabled && !/^(toggleTask|indent|outdent)$/.test(command.id)); }
  keydown(event) {
    this.menu = false;
    // The paste chooser has the keys while it is open.
    if (this.writing.chooser) return;
    if (this.writing.mentions?.key(event) || this.slashList.key(event)) return;
    if (event.shiftKey && /^(Arrow|Home|End|Page)/.test(event.key)) { this.extending = true; this.hideTools(); }
    if (event.key === "Escape" && this.tools) { this.dismissed = true; this.hideTools(); }  // The key goes on to the editor, which collapses the selection.
    else if (event.key === "Escape" && this.writing.flags.chrome) { this.writing.run("focus.chrome"); event.preventDefault(); }
  }
  pressed() { this.menu = false; this.dragging = true; this.hideTools(); }
  context(event) {
    // The right-click menu and the command list never stand together.
    this.slashList?.update(null);
    this.writing.mentions?.close();
    this.dismissed = true;
    // A Mac right-click also selects the word under the pointer, sometimes after this: until the person's next click
    // or key, that selection must not bring the bar back over the menu. An Android long press is how its bar comes.
    this.menu = !this.android;
    this.hideTools();
    const { view } = this.writing, inText = event.target.closest?.(".cm-editor");
    const pos = inText ? view.posAtCoords({ x: event.clientX, y: event.clientY }) : null;
    // Right-clicking a cell makes it the current one, so the table commands (the Table menu, the command list) apply to it.
    const cell = event.target.closest?.(".tablewrap td, .tablewrap th");
    const grip = event.target.closest?.(".tablegrip");
    if (grip) this.writing.cells.focus(view.posAtDOM(grip.closest(".tablewrap")), +grip.dataset.row, +grip.dataset.column);
    if (cell && !cell.editor) this.writing.cells.open(view, cell.closest(".tablewrap"), cell, { x: event.clientX, y: event.clientY });
    const found = pos !== null && !!event.target.closest(".link") && linkAt(view.state, pos);
    // A number is sent only for something found and held, never a bare position an older place could answer to.
    // The Tasks command of the clicked line, where there is one. Its line is held, as a picture's is.
    // Held before it is asked about, so an earlier click's place never answers for this one.
    if (pos !== null) this.writing.holdTag(pos);
    const tag = pos === null ? null : this.writing.status("tasksTag", pos);
    const clicked = pos === null ? null : this.writing.app?.clickedTask(pos);
    const note = found ? mentionId(found.url) : null;
    const missing = note && this.writing.mentions?.title(note) === null;
    const link = found ? pos : null, target = this.pictureTarget(event.target.closest?.(".picture, .filecard"));
    if (found) this.writing.hold("contextLink", found.from, found.to, link);
    if (target.picture !== undefined) this.writing.holdLine("picture", target.picture);
    this.post({ type: "context", editor: !!inText, link, ...(note ? { mention: missing ? "missing" : "found" } : {}),
      table: !!event.target.closest?.(".tablewrap"), tableLine: grip ? grip.dataset.kind : null, file: event.target.closest?.(".filecard") ? true : false,
      ...(tag?.enabled ? { task: pos, tagged: tag.active } : {}), ...clicked, ...target });
  }
  pictureTarget(node) {
    const picture = node && this.writing.pictureAt(this.writing.view.posAtDOM(node));
    return picture ? { picture: picture.from, asFile: !!picture.file } : {};
  }
  hideTools() { if (this.tools) { this.tools = false; this.post({ type: "tools", rect: null }); } }
  // Send only the parts that changed.
  update(snapshot) {
    const parts = {};
    const { styles, note, view } = this.writing;
    if (!this.android) this.writing.app?.reportTask();
    for (const [name, value] of Object.entries({ ...snapshot, colors: styles.colors, appearance: styles.describe(note, view.state), appearanceScopes: Object.fromEntries(["application", "notebook", "document"].map(scope => [scope, styles.describe(note, view.state, scope)])) })) {
      // The very same object as last time needs no comparing.
      if (value !== null && typeof value === "object" && this.objects[name] === value) continue;
      this.objects[name] = value;
      const text = JSON.stringify(value ?? null);
      if (this.sent[name] !== text) { this.sent[name] = text; parts[name] = value ?? null; }
    }
    if (Object.keys(parts).length) this.post({ type: "state", state: parts });
  }
  place({ selection, empty, focused, source }) {
    const inside = selection && selection.bottom > covered.top && selection.top < innerHeight;
    const visible = !empty && focused && !source && inside && !this.dragging && !this.extending && !this.dismissed && !this.slashList.open && !this.writing.mentions?.open;
    if (!visible) return this.hideTools();
    // The bar follows the part of the selection that is in view.
    this.tools = true;
    this.post({ type: "tools", rect: { left: selection.left, right: selection.right, top: Math.max(covered.top, selection.top), bottom: Math.min(innerHeight, selection.bottom) } });
  }
  selectionChanged() { if (!this.menu) this.dismissed = false; }
  // The unseen field that takes the typing while another note is chosen for a mention.
  mentionField(rect, typed) {
    const field = Object.assign(document.createElement("input"), { className: "mentionquery", autocomplete: "off", spellcheck: false });
    field.setAttribute("aria-label", "Find a note");
    // Where the words are, so an input method's choices appear beside them.
    if (rect) Object.assign(field.style, { left: rect.left + "px", top: rect.bottom + "px" });
    field.addEventListener("input", () => typed(field.value));
    document.body.append(field);
    return {
      target: field,
      focus: () => field.focus({ preventScroll: true }),
      remove: () => { const held = document.activeElement === field; field.remove(); if (held) this.writing.view.focus(); },
    };
  }
  slashMove() { this.slashList?.move(); }
  slash(request) {
    // Until native dismissal is part of the contract, keep typed slash ordinary text on Android.
    if (!this.android) this.slashList.update(request);
  }
  // The mention search's messages, and its list, which the app draws where it draws the command list.
  mention(message) { this.post(message); }
  mentionList(list, owner) {
    const rect = list?.rect() ?? null, inView = !!rect && rect.bottom > covered.top && rect.top < innerHeight;
    owner.outOfView = !!list && !inView;
    if (!list) return this.post({ type: "slash", items: [], index: 0, rect: null });
    const { notes, index, query } = list;
    this.post({ type: "slash", mention: true, items: notes, index, rect: inView ? rect : null, ...(query === undefined ? {} : { query }) });
  }
  link(draft) { this.post({ type: "link", draft }); }
  languages(request) { this.post({ type: "languages", ...request }); }
  sizes(request) { this.post({ type: "sizes", ...request }); }
  copy(text) { this.post({ type: "copy", text }); }
  readClipboard(command) { this.post({ type: "paste", command }); }
  preview(source) { this.post({ type: "preview", source }); }
  stored({ source, bytes }) {
    const data = new Uint8Array(bytes);
    let text = "";
    for (let i = 0; i < data.length; i += 32768) text += String.fromCharCode(...data.subarray(i, i + 32768));
    this.post({ type: "stored", source, data: btoa(text) });
  }
  chooseAsset() { this.post({ type: "asset", extensions: assetLimits.extensions, maxBytes: assetLimits.maxBytes }); }
  open(url) { this.post({ type: "open", url }); }
  notice(text) { this.post({ type: "notice", text }); }
  // Escape has closed everything the page could: the app may leave the note.
  leave() { this.post({ type: "leave" }); }
  present(id) { this.post({ type: "present", id }); }
  sendBindings() {
    const { bindings } = this.writing;
    this.post({ type: "bindings", keys: Object.fromEntries(commands.map(({ id }) => [id, { key: bindings.get(id), label: bindings.label(id), standard: bindings.default(id), custom: bindings.custom.has(id) }])) });
  }

  // Calls from the window. Unknown names are ignored.
  call(name, value = {}) {
    const { writing } = this;
    switch (name) {
      case "run":
        if (this.android && this.titleOwnsEditing && value.id !== "source") return false;
        {
        const args = value.args ?? {};
        // A Tasks position is followed by the command itself, which also checks what its menu named.
        return writing.run(value.id, args.position === undefined || value.id === "tasksTag" ? args : { ...args, position: writing.placed(["picture"], args.position) });
      }
      case "slashChoose": return writing.mentions?.open ? writing.mentions?.choose(value.index) : this.slashList.choose(value.index);
      case "slashHover": return writing.mentions?.open ? writing.mentions?.hover(value.index) : this.slashList.hover(value.index);
      case "found": return writing.mentions?.found(value);
      case "mentioned": return writing.mentions?.add(value);
      case "titles": return writing.mentions?.titled(value);
      case "filter": return matchingCommands(value.text, value.available ? commands.filter(command => writing.status(command.id).enabled) : commands).map(command => command.id);
      // The contract with the app that owns the notes (docs/specs/EDITOR_HOST.md).
      case "open":
        if (this.android) {
          this.sent = {};
          this.objects = {};
          this.titleOwnsEditing = false;
        }
        return writing.app?.open(value) ?? null;
      case "take": return writing.app?.take(value) ?? null;
      case "saved": return writing.app?.saved(value) ?? null;
      case "adopt": return writing.app?.adopt(value) ?? null;
      case "close": return writing.app?.close(value) ?? null;
      case "attached": return writing.app?.attached(value) ?? null;
      case "revealTask": return writing.app?.revealTask(value) ?? null;
      case "covered": return writing.cover(value);
      case "paper": return writing.app?.setPaper(value) ?? null;
      case "notebook": return writing.app?.setNotebook(value) ?? null;
      case "setTaskLine": return writing.app?.setTaskLine(value) ?? null;
      case "focusTitle": writing.titleField.focus(); return writing.titleField.select();
      case "note": return writing.app ? null : writing.show(value.id);
      case "title": return writing.app ? null : writing.rename(value.text);
      case "search": return writing.search(value);
      case "endSearch": writing.clearSearch(); return writing.view.focus();
      case "hit": return writing.chooseHit(value.index);
      case "replace": return writing.replaceHits(value.text, value.index ?? null);
      case "goTo": return writing.goTo(value.index === undefined ? value.position : writing.headingStart(value.index));
      case "foldAt": writing.fold(value.index === undefined ? value.position : writing.headingStart(value.index)); return writing.publish();
      case "link": return writing.applyLink(value);
      case "linkAction": return writing.linkAction(value);
      // The default shape of new link names (EDITOR_HOST.md). Apps that never send it keep "title".
      case "linkDisplay": return writing.linkDisplay = ["siteTitle", "address"].includes(value.display) ? value.display : "title";
      case "language": writing.setLanguage(value); return writing.view.focus();
      case "imageWidth": writing.setImageWidth(value); return writing.view.focus();
      case "attachTooLarge": return this.notice(refusal(value.name, value.size) ?? "That file could not be read.");
      case "attach": return writing.addFiles([new File([Uint8Array.from(atob(value.data), c => c.charCodeAt(0))], value.name, { type: value.type })]);
      case "style": return writing.restyle((styles, note, view) => styles.set(note, view, value), value.role ? null : value.property);
      // A reset can move everything a preset can, so it moves the same way.
      case "styleReset": return writing.restyle((styles, note, view) => styles.reset(note, view, value.scope), "preset");
      case "regenerate": return writing.restyle((styles, note) => styles.regenerate(note));
      case "savePreset": return writing.restyle((styles, note) => styles.savePreset(note, value.label));
      case "savePalette": return writing.restyle((styles, note, view) => { const id = styles.savePalette(value); if (id) styles.set(note, view, { scope: value.scope ?? "document", property: "palette", value: id }); });
      case "favorite": { const { favorites } = writing.styles; if (!favorites.delete(value.id)) favorites.add(value.id); return writing.publish(); }
      case "checkKey": { const result = writing.bindings.check(value.id, value.key); return { ...result, label: display(result.key, writing.bindings.apple) }; }
      case "assignKey": { const result = writing.bindings.assign(value.id, value.key, value.replace); writing.rebind(); this.sendBindings(); return result; }
      case "clearKey": writing.bindings.clear(value.id); writing.rebind(); return this.sendBindings();
      case "resetKey": { const result = writing.bindings.reset(value.id, value.replace); writing.rebind(); this.sendBindings(); return result; }
      case "resetKeys": writing.bindings.resetAll(); writing.rebind(); return this.sendBindings();
      case "focus": return writing.target.focus();
    }
    return null;
  }
}
