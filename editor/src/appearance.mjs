import { colorRoles } from "./palettes.mjs";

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

// size: multiple of the body size. spacing: space above, in lines of em.
export const properties = Object.freeze({
  family: { label: "Font" },
  size: { label: "Size", min: 0.7, max: 3.5, step: 0.05 },
  weight: { label: "Weight", min: 400, max: 700, step: 100 },
  lineHeight: { label: "Line Height", min: 1, max: 2.2, step: 0.05 },
  letterSpacing: { label: "Letter Spacing", min: -0.06, max: 0.12, step: 0.005 },
  spacing: { label: "Space Above", min: 0, max: 2.5, step: 0.1 },
});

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
]);
const familyCss = id => families.find(family => family.id === id)?.css ??
  // An installed font named by the host. Quote it; fall back if absent.
  `"${String(id).replace(/["\;{}<>\n]/g, "")}", system-ui, sans-serif`;

const heading = { weight: 600, letterSpacing: -0.01, lineHeight: 1.3 };
const base = {
  title: { family: "system", size: 2.2, weight: 700, lineHeight: 1.15, letterSpacing: -0.025, spacing: 0 },
  h1: { family: "system", size: 1.7, spacing: 1.1, ...heading }, h2: { size: 1.4, spacing: 1 }, h3: { size: 1.2, spacing: 0.9 },
  h4: { size: 1.08, spacing: 0.8 }, h5: { size: 1, spacing: 0.7 }, h6: { size: 0.92, spacing: 0.7 },
  body: { family: "system", size: 1, weight: 400, lineHeight: 1.6, letterSpacing: 0, spacing: 0 },
  inlineCode: { family: "systemMono", size: 0.9, weight: 400, lineHeight: 1.5, letterSpacing: 0, spacing: 0 },
  codeBlock: { size: 0.88 }, table: { size: 0.95, lineHeight: 1.45 }, caption: { size: 0.85, lineHeight: 1.4 },
};
const variant = changes => Object.fromEntries(Object.keys({ ...base, ...changes }).map(role => [role, { ...base[role], ...changes[role] }]));
export const presets = Object.freeze([
  { id: "everyday", label: "Everyday", roles: base },
  { id: "editorial", label: "Editorial", roles: variant({
    title: { family: "sourceSerif", weight: 600 }, h1: { family: "sourceSerif" }, body: { family: "sourceSerif", lineHeight: 1.65 },
    quote: { size: 1.08 }, inlineCode: { family: "plexMono", size: 0.86 }, table: { family: "sourceSans" }, caption: { family: "sourceSans" } }) },
  { id: "journal", label: "Journal", roles: variant({
    title: { family: "plexSerif", weight: 400, letterSpacing: -0.02 }, h1: { family: "plexSerif", weight: 400 },
    body: { family: "plexSans", lineHeight: 1.7 }, quote: { family: "plexSerif" }, inlineCode: { family: "plexMono", size: 0.88 } }) },
  { id: "technical", label: "Technical", roles: variant({
    title: { family: "plexSans", weight: 600 }, h1: { family: "plexSans" }, body: { family: "plexMono", size: 0.92, lineHeight: 1.6 },
    inlineCode: { family: "plexMono", size: 0.92 }, table: { family: "plexSans" } }) },
]);

// Percentages of the typography style's own spacing. A density is a named
// pair of them; a number set beside it wins.
export const densities = Object.freeze({
  compact: { label: "Compact", lineSpacing: 92, paragraphSpacing: 33 },
  comfortable: { label: "Comfortable", lineSpacing: 100, paragraphSpacing: 100 },
  spacious: { label: "Spacious", lineSpacing: 112, paragraphSpacing: 267 },
});
export const adjustments = Object.freeze({
  lineSpacing: { label: "Line Spacing", min: 80, max: 150, step: 1 },
  paragraphSpacing: { label: "Paragraph Spacing", min: 0, max: 400, step: 1 },
  // Share of the width between the page's margins.
  column: { label: "Column", min: 40, max: 100, step: 1 },
});
const paragraphEm = 0.15; // extra space between paragraphs at 100%
const leastLineHeight = 1.15; // tighter clips accents and descenders
const leastColumnEm = 20; // a narrow window keeps a readable column
export const measures = Object.freeze({ narrow: { label: "Narrow", em: 32 }, regular: { label: "Regular", em: 40 }, wide: { label: "Wide", em: 54 } });
export const treatments = Object.freeze({ accent: "Accent Only", tinted: "Tinted", expressive: "Expressive" });
export const bodySize = Object.freeze({ min: 13, max: 28, step: 1 });

// Application-wide defaults. Every narrower scope starts empty.
export const initial = () => ({ preset: "everyday", bodySize: 17, density: "comfortable", measure: "regular", palette: "auto", treatment: "accent", roles: {} });

// Scopes run from nearest to farthest. Each property is found on its own,
// so a section can change one value and still follow the document.
export class Cascade {
  constructor(scopes, customPresets = []) {
    this.scopes = scopes;
    this.presets = [...presets, ...customPresets];
  }
  setting(name) {
    for (const scope of this.scopes) if (scope[name] !== undefined) return { value: scope[name], from: scope };
    return { value: undefined, from: null };
  }
  spacing(name) {
    for (const scope of this.scopes) {
      if (scope[name] !== undefined) return { value: scope[name], from: scope };
      if (scope.density) return { value: (densities[scope.density] ?? densities.comfortable)[name], from: scope };
    }
    return { value: densities.comfortable[name], from: null };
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
// CSS variables for one cascade. With only, emit just what that scope
// changes: this is how a section or paragraph differs from its document.
export function typographyVariables(cascade, only = null) {
  const values = {}, line = cascade.spacing("lineSpacing").value / 100, paragraph = paragraphEm * cascade.spacing("paragraphSpacing").value / 100;
  for (const { id } of roles) for (const property of Object.keys(properties)) {
    const { value, from } = cascade.role(id, property);
    if (value === undefined || (only && from !== only)) continue;
    const adjusted = property === "lineHeight" ? Math.round(Math.max(value * line, Math.min(value, leastLineHeight)) * 1000) / 1000 : property === "spacing" && !/^(title|h\d|caption)$/.test(id) ? value + paragraph : value;
    values[`--${id}-${property}`] = roleVariables[property](adjusted);
    // Block roles scale from the body size; inline roles from their line.
    if (property === "size") values[`--${id}-scale`] = String(value);
  }
  if (!only || only.bodySize !== undefined) values["--body-size"] = cascade.setting("bodySize").value + "px";
  if (!only) values["--measure"] = measureValue(cascade.setting("measure").value, cascade.setting("bodySize").value);
  return values;
}
// A named column adapts in ems; a number is a share of the available width.
function measureValue(measure, size) {
  if (measures[measure]) return measures[measure].em * size + "px";
  // Against the writing area, not the box it lands in, so text and tables agree.
  const room = "(100cqi - 2 * var(--gutter))";
  return `clamp(min(calc${room}, ${leastColumnEm * size}px), calc(${room} * ${Number(measure) / 100}), calc${room})`;
}
// The named density these numbers make, if any.
export function densityName(cascade) {
  const line = cascade.spacing("lineSpacing").value, paragraph = cascade.spacing("paragraphSpacing").value;
  return Object.keys(densities).find(id => densities[id].lineSpacing === line && densities[id].paragraphSpacing === paragraph) ?? "custom";
}
export function colorVariables(palette, treatment, scheme) {
  const colors = colorRoles(palette, treatment, scheme, palette.manual);
  return Object.fromEntries(Object.entries(colors).map(([name, value]) => ["--" + name, value]));
}
