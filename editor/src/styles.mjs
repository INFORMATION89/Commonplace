import { Annotation, MapMode, StateEffect, StateField, Transaction } from "@codemirror/state";
import { Decoration, EditorView } from "@codemirror/view";
import { invertedEffects } from "@codemirror/commands";
import { visual, trusted } from "./markdown.mjs";
import { Cascade, initial, typographyVariables, colorVariables, notebookVariables, resolve, choices, choiceOf, typography, layout, resolved, settingNames, roles, properties, presets, families, treatments, bodySize, everydayPage } from "./appearance.mjs";
import { paintGrain } from "./grain.mjs";
import { assign, automatic, catalog, customPalette, paletteFor, quietPaper } from "./palettes.mjs";

// --- Section and paragraph overrides. Held beside the text for this
// session, anchored to a line and undone with the edits around it. ---

export const setLocal = StateEffect.define();
// Section and paragraph looks, read and put back whole (for the looks file), outside undo.
export const setLocals = (view, list) => view.dispatch({ effects: setLocal.of(list), annotations: [Transaction.addToHistory.of(false), trusted.of(true)] });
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

function sectionAt(state, pos) {
  const { headings } = state.field(visual);
  let found = null;
  for (const heading of headings) if (heading.from <= pos) found = heading; else break;
  return found;
}
function sectionRange(state, heading) {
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

// Numbers are kept on their step, so equal looks are equal values.
function tidy(value, role, property) {
  if (typeof value !== "number") return value;
  const step = role ? properties[property]?.step : property === "bodySize" ? bodySize.step : null;
  return step ? Number((Math.round(value / step) * step).toFixed(6)) : value;
}
const writer = ({ scope, role, property }) => (target, value) => {
  const next = { ...target, roles: { ...target.roles } };
  if (role) {
    next.roles[role] = { ...next.roles[role] };
    if (value === null) delete next.roles[role][property]; else next.roles[role][property] = value;
    if (!Object.keys(next.roles[role]).length) delete next.roles[role];
  } else if (value === null && scope !== "application") delete next[property];
  else next[property] = value ?? initial()[property];
  return next;
};
export class Styles {
  constructor(root) {
    this.root = root;
    this.application = initial();
    this.notebook = {};
    this.presets = [];
    this.palettes = [];
    this.favorites = new Set();
    this.dark = matchMedia("(prefers-color-scheme: dark)");
    this.contrasted = matchMedia("(prefers-contrast: more)");
    this.sticky = null; // the open sticky's paper, from the app; never stored in the looks
    this.book = null; // the open note's notebook colors, from the app; never stored either (this.notebook is its looks)
  }
  // Colour identity is chosen once from the title and then kept.
  adopt(note, stored = null) {
    const plain = value => value !== null && typeof value === "object" && !Array.isArray(value);
    note.style ??= {
      document: plain(stored?.document) ? stored.document : {}, seed: Number.isInteger(stored?.seed) ? stored.seed : 0,
      automatic: typeof stored?.automatic === "string" ? stored.automatic : assign(note.title, note.id, Number.isInteger(stored?.seed) ? stored.seed : 0),
    };
  }
  // Looks as they are stored in the looks file, and back. What is not the right shape is left out.
  exportApp() {
    return { application: this.application, notebook: this.notebook, presets: this.presets, favorites: [...this.favorites],
      palettes: this.palettes.map(({ id, name, colors, manual }) => ({ id, name, colors: colors.map(({ hex }) => hex), manual })) };
  }
  importApp(stored) {
    const plain = value => value !== null && typeof value === "object" && !Array.isArray(value);
    this.application = plain(stored.application) ? { ...initial(), ...stored.application } : initial();
    this.notebook = plain(stored.notebook) ? stored.notebook : {};
    this.presets = Array.isArray(stored.presets) ? stored.presets.filter(entry => plain(entry) && typeof entry.id === "string") : [];
    this.favorites = new Set(Array.isArray(stored.favorites) ? stored.favorites.filter(id => typeof id === "string") : []);
    this.palettes = (Array.isArray(stored.palettes) ? stored.palettes : []).map(entry => plain(entry) && Array.isArray(entry.colors) && customPalette(String(entry.id), String(entry.name ?? ""), entry.colors, plain(entry.manual) ? entry.manual : {})).filter(Boolean);
  }
  exportNote(note) { return { document: note.style.document, automatic: note.style.automatic, seed: note.style.seed }; }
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
    // The Everyday page's measures, and Quiet paper unless the person chose a tinted one. A sticky keeps its own.
    const page = everydayPage && !this.sticky && cascade.setting("preset").value === "everyday";
    const quiet = page && treatment === "accent";
    const colors = colorVariables(this.palette(note), treatment, scheme, this.sticky, this.contrasted.matches, quiet, cascade.setting("palette").value !== "auto");
    this.root.toggleAttribute("data-everyday", page);
    paintGrain(this.root, quiet && !this.contrasted.matches ? quietPaper[scheme] : null);
    this.root.toggleAttribute("data-sticky", !!this.sticky);
    // Automatic colors are nobody's choice, so the notebook's come before them.
    const chosen = this.sticky || treatment !== "accent" || cascade.setting("palette").value !== "auto";
    const book = this.book && !chosen ? notebookVariables(colors, this.book, scheme, this.contrasted.matches) : null;
    this.root.toggleAttribute("data-notebook", !!book);
    for (const name of ["paper", "ink", "quiet", "accent", "second"]) this.root.style.removeProperty("--notebook-" + name);
    this.colors = { paper: book?.["--notebook-paper"] ?? colors["--paper"], accent: book?.["--notebook-accent"] ?? colors["--accent"] };
    const values = { ...typographyVariables(cascade), ...colors, ...book };
    // A sticky's title is Bold where the style would set the page's ExtraBold (D-109).
    const title = cascade.role("title", "weight");
    if (this.sticky && title.preset && title.value > 700) values["--title-weight"] = "700";
    for (const [name, value] of Object.entries(values)) this.root.style.setProperty(name, value);
    this.root.dataset.treatment = treatment;
  }

  // Everything a scope can change, as it would look. A choice that changes
  // nothing is not stored, so it keeps following the wider scopes.
  resolved(scopes) {
    const cascade = new Cascade(scopes, this.presets);
    return JSON.stringify([typographyVariables(cascade), cascade.setting("palette").value, cascade.setting("treatment").value]);
  }
  // scope: one of order. role is null for settings such as the column.
  set(note, view, { scope, role = null, property, value }) {
    if (role && (!roles.some(entry => entry.id === role) || !Object.hasOwn(properties, property))) return false;
    // Panels send a choice by its id; a role stores the value it stands for.
    if (value !== null && choices[property]) {
      const chosen = choices[property].options.find(entry => entry.id === value);
      if (!chosen || (role && choices[property].roles && !choices[property].roles.includes(role))) return false;
      if (role) value = chosen.value;
    } else if (!role && value !== null && layout.includes(property)) return false;
    const write = writer({ scope, role, property }), next = tidy(value, role, property);
    const change = (target, parents) => {
      const chosen = write(target, next);
      if (next === null || (!role && ["column", "lineSpacing"].includes(property))) return chosen;
      const without = write(target, null);
      if (this.resolved([chosen, ...parents]) !== this.resolved([without, ...parents])) return chosen;
      return without;
    };
    if (scope === "application") this.application = change(this.application, []);
    else if (scope === "notebook") this.notebook = change(this.notebook, [this.application]);
    else if (scope === "document") note.style.document = change(note.style.document, [this.notebook, this.application]);
    else return this.setLocal(view, scope, change, note);
    return true;
  }
  setLocal(view, kind, write, note = this.note) {
    const { state } = view, pos = state.selection.main.head;
    const from = kind === "section" ? sectionAt(state, pos)?.from : paragraphRange(state, pos)?.from;
    if (from === undefined) return false;
    const list = state.field(localStyles), entry = list.find(item => item.kind === kind && item.from === from);
    // The wider scopes this one inherits from: the sections around it.
    const outer = localScopes(state, from).filter(other => other.kind === "section" && (kind === "paragraph" || other.from < from)).map(other => other.scope);
    const scope = write(entry?.scope ?? {}, [...outer, ...this.shared(note)]);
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
  // Only the note's automatic palette changes; a chosen palette at any scope stays as it is.
  regenerate(note) {
    const before = note.style.automatic;
    do note.style.automatic = assign(note.title, note.id, ++note.style.seed); while (note.style.automatic === before);
  }
  savePreset(note, label) {
    const cascade = new Cascade(this.shared(note), this.presets);
    const saved = Object.fromEntries(roles.map(({ id }) => [id, Object.fromEntries(resolved
      .map(name => [name, resolve(cascade, id, name).value]).filter(([, value]) => value !== undefined))]));
    // The layout is part of the look, so the style carries it too; otherwise applying it later would quietly
    // change width, line spacing or paragraph spacing.
    const savedLayout = Object.fromEntries(layout.map(name => [name, cascade.setting(name).value]).filter(([, value]) => value !== undefined));
    const preset = { id: "custom-" + (this.presets.length + 1), label: label.trim() || "My Preset", roles: saved, layout: savedLayout, custom: true };
    this.presets.push(preset);
    // Width and line spacing stay the note's own explicit choices (D-109); they are kept through the switch.
    note.style.document = { ...note.style.document, preset: preset.id, roles: {} };
  }
  savePalette({ id, name, colors, dark }) {
    const palette = customPalette(id ?? "custom-" + (this.palettes.length + 1), name?.trim() || "My Palette", colors, dark ? { dark } : {});
    if (!palette) return null;
    this.palettes = [...this.palettes.filter(entry => entry.id !== palette.id), palette];
    return palette.id;
  }

  // Resolve the caret or a specific whole-note scope for native panels.
  describe(note, state, scope = null) {
    const pos = state.selection.main.head, visible = !!state.field(visual, false);
    const local = scope === null && visible ? localScopes(state, pos) : [];
    const scopes = scope === "application" ? [this.application] : scope === "notebook" ? [this.notebook, this.application] : [...local.map(entry => entry.scope), ...this.shared(note)];
    const names = new Map([...local.map(entry => [entry.scope, entry.kind]), [note.style.document, "document"], [this.notebook, "notebook"], [this.application, "application"]]);
    const cascade = new Cascade(scopes, this.presets);
    // A value the style supplies is shown but not owned by the scope: no reset arrow.
    // What the scope would get with no choice of its own travels too, so a control
    // whose action returns to it can clear the override instead of storing it again.
    const allPresets = [...presets, ...this.presets];
    const setting = name => {
      const { value, from, preset } = cascade.setting(name);
      const owner = scope === null && from ? from : scopes[0];
      const inherited = new Cascade(scopes.map(entry => entry === owner ? { ...entry, [name]: undefined } : entry), this.presets).setting(name).value;
      return { value, from: preset ? null : names.get(from), preset: inherited ?? null };
    };
    return {
      settings: Object.fromEntries(settingNames.map(name => [name, setting(name)])),
      roles: Object.fromEntries(roles.map(({ id }) => [id, Object.fromEntries(typography.map(name => {
        const { value, from, preset } = cascade.role(id, name), own = !preset && value !== undefined;
        // A relative choice is shown by name; a size as a percentage.
        const shown = choices[name] ? (name === "weight" ? choiceOf(name, resolve(cascade, id, "weight").value) : choiceOf(name, value)) : value ?? null;
        return [name, { value: shown, from: names.get(from) ?? null, own }];
      }))])),
      palette: cascade.setting("palette").value === "auto" ? note.style.automatic : cascade.setting("palette").value, automatic: cascade.setting("palette").value === "auto",
      section: visible ? (heading => heading && state.doc.lineAt(heading.from).text.replace(/^#+\s*/, ""))(sectionAt(state, pos)) ?? null : null,
      // The family travels with each style, so a native panel can draw its name in it.
      presets: allPresets.map(entry => ({ id: entry.id, label: entry.label, custom: !!entry.custom, family: entry.roles?.body?.family ?? "system" })),
      palettes: this.palettes.map(({ id, name, colors }) => ({ id, name, colors })), favorites: [...this.favorites],
    };
  }
  // Fixed lists, sent once.
  static catalogue() {
    const named = Object.fromEntries(Object.entries(choices).map(([name, { label, roles, options }]) => [name, { label, roles: roles ?? null, options: options.map(({ id, label }) => ({ id, label })) }]));
    return { scopes: order, roles, properties, typography, layout, choices: named, families: families.map(({ id, label }) => ({ id, label })),
      treatments: Object.entries(treatments).map(([id, label]) => ({ id, label })), bodySize, palettes: catalog, automatic };
  }
}
