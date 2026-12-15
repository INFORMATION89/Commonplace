import { Annotation, MapMode, StateEffect, StateField } from "@codemirror/state";
import { Decoration, EditorView } from "@codemirror/view";
import { invertedEffects } from "@codemirror/commands";
import { visual } from "./markdown.mjs";
import { Cascade, initial, typographyVariables, colorVariables, roles, properties, presets, families, densities, measures, treatments, bodySize } from "./appearance.mjs";
import { assign, automatic, catalog, customPalette, paletteFor } from "./palettes.mjs";

// --- Section and paragraph overrides. Held beside the text for this
// session, anchored to a line and undone with the edits around it. ---

const setLocal = StateEffect.define();
// A command that relocates text reports where its anchors went.
export const relocated = Annotation.define();
export const localStyles = StateField.define({
  create: () => [],
  update(list, tr) {
    for (const effect of tr.effects) if (effect.is(setLocal)) return effect.value;
    if (!tr.docChanged || !list.length) return list;
    const jumps = tr.annotation(relocated);
    return list.map(entry => {
      const from = jumps && entry.from >= jumps.from && entry.from <= jumps.to ? jumps.start + entry.from - jumps.from
        : tr.changes.mapPos(entry.from, 1, MapMode.TrackDel);
      return from === null ? null : { ...entry, from: tr.newDoc.lineAt(from).from };
    }).filter((entry, i, all) => entry && all.findIndex(other => other?.from === entry.from && other.kind === entry.kind) === i);
  },
  provide: field => invertedEffects.of(tr => tr.docChanged || tr.effects.some(effect => effect.is(setLocal))
    ? [setLocal.of(tr.startState.field(field))] : []),
});

export function sectionAt(state, pos) {
  const { headings } = state.field(visual);
  let found = null;
  for (const heading of headings) if (heading.from <= pos) found = heading; else break;
  return found;
}
export function sectionRange(state, heading) {
  const { headings } = state.field(visual);
  const next = headings.find(other => other.from > heading.from && other.level <= heading.level);
  return { from: heading.from, to: next ? next.from - 1 : state.doc.length };
}
function paragraphRange(state, pos) {
  const { doc } = state;
  let first = doc.lineAt(pos), last = first;
  if (!first.text.trim()) return null;
  while (first.number > 1 && doc.line(first.number - 1).text.trim()) first = doc.line(first.number - 1);
  while (last.number < doc.lines && doc.line(last.number + 1).text.trim()) last = doc.line(last.number + 1);
  return { from: first.from, to: last.to };
}
// Overrides covering a position, nearest first.
function localScopes(state, pos) {
  const { headings } = state.field(visual), found = [];
  for (const entry of state.field(localStyles)) {
    const heading = entry.kind === "section" && headings.find(h => h.from === entry.from);
    const range = entry.kind === "section" ? heading && sectionRange(state, heading) : paragraphRange(state, entry.from);
    if (range && range.from <= pos && pos <= range.to) found.push({ ...entry, range });
  }
  return found.sort((a, b) => (a.range.to - a.range.from) - (b.range.to - b.range.from));
}

const order = ["paragraph", "section", "document", "notebook", "application"];
export class Styles {
  constructor(root) {
    this.root = root;
    this.application = initial();
    this.notebook = {};
    this.presets = [];
    this.palettes = [];
    this.favorites = new Set();
    this.dark = matchMedia("(prefers-color-scheme: dark)");
  }
  // Colour identity is chosen once from the title and then kept.
  adopt(note) {
    note.style ??= { document: {}, seed: 0, automatic: assign(note.title, note.id) };
  }
  shared(note) { return [note.style.document, this.notebook, this.application]; }
  paletteId(note) {
    const { value } = new Cascade(this.shared(note), this.presets).setting("palette");
    return value === "auto" ? note.style.automatic : value;
  }
  palette(note) { return paletteFor(this.paletteId(note), this.palettes) ?? paletteFor(note.style.automatic); }

  // The decoration source reads current document styles through this class.
  decorations() {
    return EditorView.decorations.compute([localStyles, visual, "doc"], state => {
      // Source removes the visual field, and with it every section.
      const entries = state.field(localStyles);
      if (!entries.length || !state.field(visual, false)) return Decoration.none;
      const lines = new Map();
      for (const entry of entries) {
        const scopes = localScopes(state, entry.from), own = scopes.find(scope => scope.from === entry.from && scope.kind === entry.kind);
        if (!own) continue;
        const cascade = new Cascade([...scopes.slice(scopes.indexOf(own)).map(scope => scope.scope), ...this.shared(this.note)], this.presets);
        const variables = typographyVariables(cascade, own.scope);
        for (let line = state.doc.lineAt(own.range.from); line.from <= own.range.to; line = state.doc.line(line.number + 1)) {
          const size = own.range.to - own.range.from;
          if (!lines.has(line.from)) lines.set(line.from, []);
          lines.get(line.from).push({ size, variables });
          if (line.number === state.doc.lines) break;
        }
      }
      return Decoration.set([...lines].map(([from, layers]) => {
        const merged = Object.assign({}, ...layers.sort((a, b) => b.size - a.size).map(layer => layer.variables));
        return Decoration.line({ class: "restyled", attributes: { style: Object.entries(merged).map(([k, v]) => k + ":" + v).join(";") } }).range(from);
      }), true);
    });
  }

  apply(note) {
    this.note = note;
    const cascade = new Cascade(this.shared(note), this.presets), scheme = this.dark.matches ? "dark" : "light";
    const treatment = cascade.setting("treatment").value;
    const colors = colorVariables(this.palette(note), treatment, scheme);
    this.colors = { paper: colors["--paper"], accent: colors["--accent"] };
    const values = { ...typographyVariables(cascade), ...colors };
    for (const [name, value] of Object.entries(values)) this.root.style.setProperty(name, value);
    this.root.dataset.treatment = treatment;
  }

  // scope: one of order. role is null for settings such as density.
  set(note, view, { scope, role = null, property, value }) {
    const write = target => {
      const next = { ...target, roles: { ...target.roles } };
      if (role) {
        next.roles[role] = { ...next.roles[role] };
        if (value === null) delete next.roles[role][property]; else next.roles[role][property] = value;
        if (!Object.keys(next.roles[role]).length) delete next.roles[role];
      } else if (value === null && scope !== "application") delete next[property];
      else next[property] = value ?? initial()[property];
      return next;
    };
    if (role && (!roles.some(entry => entry.id === role) || !Object.hasOwn(properties, property))) return false;
    if (scope === "application") this.application = write(this.application);
    else if (scope === "notebook") this.notebook = write(this.notebook);
    else if (scope === "document") note.style.document = write(note.style.document);
    else return this.setLocal(view, scope, write);
    return true;
  }
  setLocal(view, kind, write) {
    const { state } = view, pos = state.selection.main.head;
    const from = kind === "section" ? sectionAt(state, pos)?.from : paragraphRange(state, pos)?.from;
    if (from === undefined) return false;
    const list = state.field(localStyles), entry = list.find(item => item.kind === kind && item.from === from);
    const scope = write(entry?.scope ?? {});
    const keep = Object.entries(scope).some(([name, value]) => name === "roles" ? Object.keys(value).length : value !== undefined);
    view.dispatch({ effects: setLocal.of([...list.filter(item => item !== entry), ...(keep ? [{ kind, from, scope }] : [])]) });
    return true;
  }
  reset(note, view, scope) {
    if (scope === "application") this.application = initial();
    else if (scope === "notebook") this.notebook = {};
    else if (scope === "document") note.style.document = {};
    else return this.setLocal(view, scope, () => ({}));
    return true;
  }
  regenerate(note) {
    const before = note.style.automatic;
    do note.style.automatic = assign(note.title, note.id, ++note.style.seed); while (note.style.automatic === before);
    delete note.style.document.palette;
  }
  savePreset(note, label) {
    const cascade = new Cascade(this.shared(note), this.presets);
    const saved = Object.fromEntries(roles.map(({ id }) => [id, Object.fromEntries(Object.keys(properties)
      .map(name => [name, cascade.role(id, name).value]).filter(([, value]) => value !== undefined))]));
    const preset = { id: "custom-" + (this.presets.length + 1), label: label.trim() || "My Preset", roles: saved, custom: true };
    this.presets.push(preset);
    note.style.document = { ...note.style.document, preset: preset.id, roles: {} };
  }
  savePalette({ id, name, colors, dark }) {
    const palette = customPalette(id ?? "custom-" + (this.palettes.length + 1), name?.trim() || "My Palette", colors, dark ? { dark } : {});
    if (!palette) return null;
    this.palettes = [...this.palettes.filter(entry => entry.id !== palette.id), palette];
    return palette.id;
  }

  // Everything a native panel shows, resolved for the caret's position.
  describe(note, state) {
    const pos = state.selection.main.head, visible = !!state.field(visual, false);
    const local = visible ? localScopes(state, pos) : [];
    const scopes = [...local.map(entry => entry.scope), ...this.shared(note)];
    const names = new Map([...local.map(entry => [entry.scope, entry.kind]), [note.style.document, "document"], [this.notebook, "notebook"], [this.application, "application"]]);
    const cascade = new Cascade(scopes, this.presets);
    const setting = name => { const { value, from } = cascade.setting(name); return { value, from: names.get(from) }; };
    return {
      settings: Object.fromEntries(["preset", "bodySize", "density", "measure", "palette", "treatment"].map(name => [name, setting(name)])),
      roles: Object.fromEntries(roles.map(({ id }) => [id, Object.fromEntries(Object.keys(properties).map(name => {
        const { value, from, preset } = cascade.role(id, name);
        return [name, { value: value ?? null, from: names.get(from) ?? null, own: !preset && value !== undefined }];
      }))])),
      palette: this.paletteId(note), automatic: this.paletteId(note) === note.style.automatic,
      section: visible ? (heading => heading && state.doc.lineAt(heading.from).text.replace(/^#+\s*/, ""))(sectionAt(state, pos)) ?? null : null,
      presets: [...presets, ...this.presets].map(({ id, label, custom }) => ({ id, label, custom: !!custom })),
      palettes: this.palettes.map(({ id, name, colors }) => ({ id, name, colors })), favorites: [...this.favorites],
    };
  }
  // Fixed lists, sent once.
  static catalogue() {
    return { scopes: order, roles, properties, families: families.map(({ id, label }) => ({ id, label })),
      densities: Object.entries(densities).map(([id, { label }]) => ({ id, label })), measures: Object.entries(measures).map(([id, { label }]) => ({ id, label })),
      treatments: Object.entries(treatments).map(([id, label]) => ({ id, label })), bodySize, palettes: catalog, automatic };
  }
}
