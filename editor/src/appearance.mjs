import { colorRoles, quietRoles, stickyRoles, notebookRoles } from "./palettes.mjs";

// Semantic typography. A role inherits anything it does not set from its
// parent role, so "Body" reaches lists, quotes and tables.
export const roles = Object.freeze([
  ["title", "Title", null], ["h1", "Heading 1", null], ["h2", "Heading 2", "h1"], ["h3", "Heading 3", "h2"],
  ["h4", "Heading 4", "h3"], ["h5", "Heading 5", "h4"], ["h6", "Heading 6", "h5"],
  ["body", "Body", null], ["quote", "Block Quote", "body"], ["list", "Lists", "body"],
  ["inlineCode", "Inline Code", null], ["codeBlock", "Code Block", "inlineCode"],
  ["table", "Tables", "body"], ["caption", "Captions", "body"],
].map(([id, label, parent]) => Object.freeze({ id, label, parent })));
const parentOf = new Map(roles.map(role => [role.id, role.parent]));

// size: multiple of the body size, shown as a percentage. The look of a role
// is these values plus the relative choices below.
export const properties = Object.freeze({
  family: { label: "Font" },
  size: { label: "Size", min: 0.7, max: 3.5, step: 0.05 },
  weight: { label: "Weight" },
  lineHeight: { label: "Line Height" },
  letterSpacing: { label: "Letter Spacing" },
  spacing: { label: "Space Above" },
  // Relative to the style's own value; nothing is stored until one is chosen.
  letterShift: { label: "Letter Spacing" },
  spacingScale: { label: "Space Above" },
});
// What the panels offer for a role, in order.
export const typography = Object.freeze(["family", "size", "weight", "letterShift", "spacingScale"]);
// The choices that apply to a whole note, in the order the panels draw them.
export const layout = Object.freeze(["column", "lineSpacing", "paragraphSpacing"]);
// What a style resolves to (and a saved preset keeps), and every setting a note carries.
export const resolved = Object.freeze(["family", "size", "weight", "lineHeight", "letterSpacing", "spacing"]);
export const settingNames = Object.freeze(["preset", "bodySize", ...layout, "palette", "treatment"]);

// Every named choice the panels offer. A choice is stored by id (settings) or
// by value (role properties); the panels only ever draw this table.
const option = (id, label, value, more = {}) => Object.freeze({ id, label, value, ...more });
export const choices = Object.freeze({
  // Share of the width between the margins. ceiling: most em of the body size.
  column: { label: "Column", options: [option("narrow", "Narrow", 50, { ceiling: 34 }), option("regular", "Regular", 70, { ceiling: 44 }), option("wide", "Wide", 90)] },
  // Percent of the typography style's own line height and paragraph space.
  lineSpacing: { label: "Line Spacing", options: [option("tight", "Tight", 90), option("regular", "Regular", 100), option("loose", "Loose", 115)] },
  paragraphSpacing: { label: "Paragraph Spacing", options: [option("small", "Small", 50), option("regular", "Regular", 100), option("large", "Large", 250)] },
  weight: { label: "Weight", options: [option("regular", "Regular", 400), option("semibold", "Semibold", 600), option("bold", "Bold", 700)] },
  // em added to the style's own letter spacing.
  letterShift: { label: "Letter Spacing", options: [option("tight", "Tight", -0.02), option("regular", "Regular", 0), option("wide", "Wide", 0.03)] },
  // Times the style's own space above; for headings only.
  spacingScale: { label: "Space Above", roles: ["h1", "h2", "h3", "h4", "h5", "h6"], options: [option("small", "Small", 0.5), option("regular", "Regular", 1), option("large", "Large", 1.5)] },
});
export const optionFor = (name, id) => choices[name].options.find(entry => entry.id === id) ?? choices[name].options.find(entry => entry.id === "regular");
// The option nearest a stored value.
export const choiceOf = (name, value) => choices[name].options.reduce((a, b) => Math.abs(b.value - (value ?? 0)) < Math.abs(a.value - (value ?? 0)) ? b : a).id;

// The Everyday page (D-109 addendum). Android keeps the earlier Everyday until its own pass, and ships no Archivo.
export const everydayPage = typeof __COMMONPLACE_ANDROID__ === "undefined" || !__COMMONPLACE_ANDROID__;

// Bundled families are listed with their true weights. System families use
// whatever the platform provides and double as the fallback.
export const families = Object.freeze([
  { id: "system", label: "System", css: "system-ui, sans-serif" },
  { id: "systemSerif", label: "System Serif", css: "ui-serif, Georgia, serif" },
  { id: "systemMono", label: "System Mono", css: "ui-monospace, Menlo, monospace" },
  { id: "sourceSans", label: "Source Sans 3", css: "'Source Sans 3', system-ui, sans-serif" },
  { id: "sourceSerif", label: "Source Serif 4", css: "'Source Serif 4', ui-serif, Georgia, serif" },
  { id: "plexSans", label: "IBM Plex Sans", css: "'IBM Plex Sans', system-ui, sans-serif" },
  { id: "plexSerif", label: "IBM Plex Serif", css: "'IBM Plex Serif', ui-serif, Georgia, serif" },
  { id: "plexMono", label: "IBM Plex Mono", css: "'IBM Plex Mono', ui-monospace, Menlo, monospace" },
  ...(everydayPage ? [{ id: "archivo", label: "Archivo", css: "'Archivo', system-ui, sans-serif" }] : []),
]);
export const familyCss = id => families.find(family => family.id === id)?.css ??
  // An installed font named by the host. Quote it; fall back if absent.
  `"${String(id).replace(/["\;{}<>\n]/g, "")}", system-ui, sans-serif`;

const heading = { weight: 600, letterSpacing: -0.01, lineHeight: 1.3 };
const base = {
  title: { family: "system", size: 1.9, weight: 700, lineHeight: 1.15, letterSpacing: -0.02, spacing: 0 },
  h1: { family: "system", size: 1.7, spacing: 1.1, ...heading }, h2: { size: 1.4, spacing: 1 }, h3: { size: 1.2, spacing: 0.9 },
  h4: { size: 1.08, spacing: 0.8 }, h5: { size: 1, spacing: 0.7 }, h6: { size: 0.92, spacing: 0.7 },
  body: { family: "system", size: 1, weight: 400, lineHeight: 1.6, letterSpacing: 0, spacing: 0 },
  inlineCode: { family: "systemMono", size: 0.9, weight: 400, lineHeight: 1.5, letterSpacing: 0, spacing: 0 },
  codeBlock: { size: 0.88 }, table: { size: 0.95, lineHeight: 1.45 }, caption: { size: 0.85, lineHeight: 1.4 },
};
const variant = changes => Object.fromEntries(Object.keys({ ...base, ...changes }).map(role => [role, { ...base[role], ...changes[role] }]));
// A style's layout defaults (D-109). An explicit setting at a scope wins, then that scope's style.
// Sizes are over the 17 pt body: title 34, headings 24, 20 and 18. Space Above is in the heading's own size.
const everyday = everydayPage ? variant({
  title: { family: "archivo", weight: 800, size: 2, lineHeight: 1.1 }, body: { family: "archivo" },
  h1: { family: "archivo", size: 24 / 17, weight: 700, spacing: 1 }, h2: { size: 20 / 17, spacing: 1 }, h3: { size: 18 / 17, spacing: 1 },
  h4: { size: 1, spacing: 0.9 }, h5: { size: 0.95, spacing: 0.9 }, h6: { size: 0.92, spacing: 0.9 },
}) : base;
const presetLayout = {
  everyday: { column: "regular", lineSpacing: "regular", paragraphSpacing: "regular" },
  editorial: { column: "regular", lineSpacing: "loose", paragraphSpacing: "regular" },
  journal: { column: "narrow", lineSpacing: "regular", paragraphSpacing: "large" },
  technical: { column: "regular", lineSpacing: "tight", paragraphSpacing: "small" },
};
export const presets = Object.freeze([
  { id: "everyday", label: "Everyday", roles: everyday, layout: presetLayout.everyday },
  { id: "editorial", label: "Editorial", layout: presetLayout.editorial, roles: variant({
    title: { family: "sourceSerif", weight: 600 }, h1: { family: "sourceSerif" }, body: { family: "sourceSerif", lineHeight: 1.65 },
    quote: { size: 1.08 }, inlineCode: { family: "plexMono", size: 0.86 }, table: { family: "sourceSans" }, caption: { family: "sourceSans" } }) },
  { id: "journal", label: "Journal", layout: presetLayout.journal, roles: variant({
    title: { family: "plexSerif", weight: 400, letterSpacing: -0.02 }, h1: { family: "plexSerif", weight: 400 },
    body: { family: "plexSans", lineHeight: 1.7 }, quote: { family: "plexSerif" }, inlineCode: { family: "plexMono", size: 0.88 } }) },
  { id: "technical", label: "Technical", layout: presetLayout.technical, roles: variant({
    title: { family: "plexSans", weight: 600 }, h1: { family: "plexSans" }, body: { family: "plexMono", size: 0.92, lineHeight: 1.6 },
    inlineCode: { family: "plexMono", size: 0.92 }, table: { family: "plexSans" } }) },
]);

const paragraphEm = 0.15; // extra space between paragraphs at 100%
const leastLineHeight = 1.15; // tighter clips accents and descenders
const leastColumnEm = 20; // a narrow window keeps a readable column
export const treatments = Object.freeze({ accent: "Accent Only", tinted: "Tinted", expressive: "Expressive" });
// Text Size is a percentage of the default size.
export const bodySize = Object.freeze({ min: 80, max: 160, step: 5, base: 17 });

// Application-wide defaults. Width and spacing follow the style unless set.
export const initial = () => ({ preset: "everyday", bodySize: 100, palette: "auto", treatment: "accent", roles: {} });

// Scopes run from nearest to farthest. Each property is found on its own,
// so a section can change one value and still follow the document.
export class Cascade {
  constructor(scopes, customPresets = []) {
    this.scopes = scopes;
    this.presets = [...presets, ...customPresets];
  }
  setting(name) {
    for (const scope of this.scopes) {
      if (scope[name] !== undefined) return { value: scope[name], from: scope };
      // A style supplies its layout where this scope has no explicit choice.
      const preset = scope.preset && this.presets.find(entry => entry.id === scope.preset);
      const value = preset?.layout?.[name];
      if (value !== undefined) return { value, from: scope, preset: true };
    }
    return { value: undefined, from: null };
  }
  role(role, property) {
    for (const scope of this.scopes) {
      const own = scope.roles?.[role]?.[property];
      if (own !== undefined) return { value: own, from: scope };
      const preset = scope.preset && this.presets.find(entry => entry.id === scope.preset);
      const value = preset?.roles[role]?.[property];
      if (value !== undefined) return { value, from: scope, preset: true };
    }
    const parent = parentOf.get(role);
    return parent ? this.role(parent, property) : { value: undefined, from: null };
  }
}

const roleVariables = {
  family: value => familyCss(value), size: value => value + "em", weight: String, lineHeight: String,
  letterSpacing: value => value + "em", spacing: value => value + "em",
};
// A role's value with the relative choices applied.
export function resolve(cascade, id, property) {
  const { value, from } = cascade.role(id, property);
  const shift = property === "letterSpacing" ? cascade.role(id, "letterShift") : property === "spacing" ? cascade.role(id, "spacingScale") : null;
  const froms = [from, shift?.from];
  if (value === undefined) return { value, froms };
  const own = shift?.value;
  const exact = property === "letterSpacing" ? value + (own ?? 0) : property === "spacing" ? value * (own ?? 1) : value;
  return { value: typeof exact === "number" ? Math.round(exact * 1e6) / 1e6 : exact, froms };
}
// CSS variables for one cascade. With only, emit just what that scope
// changes: this is how a section or paragraph differs from its document.
export function typographyVariables(cascade, only = null) {
  const values = {}, line = optionFor("lineSpacing", cascade.setting("lineSpacing").value).value / 100;
  const paragraph = paragraphEm * optionFor("paragraphSpacing", cascade.setting("paragraphSpacing").value).value / 100;
  for (const { id } of roles) for (const property of resolved) {
    const { value, froms } = resolve(cascade, id, property);
    if (value === undefined || (only && !froms.includes(only))) continue;
    const adjusted = property === "lineHeight" ? Math.round(Math.max(value * line, Math.min(value, leastLineHeight)) * 1000) / 1000 : property === "spacing" && !/^(title|h\d|caption)$/.test(id) ? value + paragraph : value;
    values[`--${id}-${property}`] = roleVariables[property](adjusted);
    // Block roles scale from the body size; inline roles from their line.
    if (property === "size") values[`--${id}-scale`] = String(value);
  }
  const size = bodySize.base * cascade.setting("bodySize").value / 100;
  if (!only || only.bodySize !== undefined) values["--body-size"] = size + "px";
  if (!only) values["--measure"] = measureValue(optionFor("column", cascade.setting("column").value), size);
  return values;
}
// A share of the available width, kept readable at both ends.
function measureValue({ value, ceiling }, size) {
  // Against the writing area, not the box it lands in, so text and tables agree.
  // --held-room is focus mode's cap (focus.mjs).
  const room = "(min(100cqi - 2 * var(--gutter), var(--held-room, 100cqi)))", share = `calc(${room} * ${value / 100})`;
  return `clamp(min(calc${room}, ${leastColumnEm * size}px), ${ceiling ? `min(${share}, ${ceiling * size}px)` : share}, calc${room})`;
}
// quiet: the Everyday page's own paper. chosen: a person picked the palette, so its accent stays.
export function colorVariables(palette, treatment, scheme, sticky = null, plain = false, quiet = false, chosen = false) {
  const colors = sticky ? stickyRoles(palette, treatment, scheme, palette.manual, sticky, plain)
    : quiet ? quietRoles(palette, scheme, chosen) : colorRoles(palette, treatment, scheme, palette.manual);
  return Object.fromEntries(Object.entries(colors).map(([name, value]) => ["--" + name, value]));
}
// The notebook's colors for that page, under their own names: writing.css puts them in place on screen only.
// Anything the person chose for the note comes first: a sticky's paper, a palette or a tinted page.
export function notebookVariables(colors, notebook, scheme, plain = false) {
  const roles = Object.fromEntries(["paper", "ink", "quiet"].map(name => [name, colors["--" + name]]));
  return Object.fromEntries(Object.entries(notebookRoles(roles, scheme, notebook, plain)).map(([name, value]) => ["--notebook-" + name, value]));
}
