import source from "../assets/palettes/wada.json" with { type: "json" };
import { toOklch, toHex, contrast, legible, mix } from "./color.mjs";

// Every combination from the catalogue, exactly as transcribed there. The
// file lists colours with their combination numbers; nothing is added here.
const groups = new Map();
for (const { name, hex, in: numbers } of source.colors) for (const n of numbers) {
  if (!groups.has(n)) groups.set(n, []);
  groups.get(n).push({ name, hex });
}
export const catalog = Object.freeze([...groups.keys()].sort((a, b) => a - b)
  .map(n => Object.freeze({ id: "wada-" + n, name: "Combination " + n, colors: groups.get(n) })));
const byId = new Map(catalog.map(palette => [palette.id, palette]));

const neutral = Object.freeze({
  light: { paper: "#fcfcfa", ink: "#262827", quiet: "#5f625f" },
  dark: { paper: "#1f2221", ink: "#ebe9e4", quiet: "#b4b3ad" },
});
// Quiet paper, the Everyday page (D-109 addendum): its colours, and the grain's colour and strongest speck.
export const quietPaper = Object.freeze({
  light: Object.freeze({ paper: "#fbf8f1", ink: "#1f1d1a", quiet: "#6c6862", accent: "#064f6e", grain: "#544224", speck: 0.11 }),
  dark: Object.freeze({ paper: "#1b1a18", ink: "#ebe5d8", quiet: "#a19d96", accent: "#86bfd6", grain: "#fff4de", speck: 0.08 }),
});
const ratios = Object.freeze({ ink: 7, quiet: 4.5, accent: 4.5, second: 4.5 });
const paperTone = Object.freeze({
  tinted: { light: { l: 0.968, c: 0.018 }, dark: { l: 0.235, c: 0.018 } },
  expressive: { light: { l: 0.925, c: 0.05 }, dark: { l: 0.275, c: 0.045 } },
});

// Strongest colour first. It carries headings, links and markers.
const ranked = colors => [...colors].map(({ hex }) => ({ hex, ...toOklch(hex) })).sort((a, b) => b.c - a.c);

// Derive every role for one appearance. Text roles always meet their
// contrast ratio, whichever colours the palette holds.
export function colorRoles(palette, treatment, scheme, manual = {}, sheet = null) {
  const base = neutral[scheme], colors = ranked(palette.colors);
  const tone = paperTone[treatment]?.[scheme];
  // The background takes the hue of the lightest colour with any colour in it.
  const ground = [...colors].filter(color => color.c > 0.02).sort((a, b) => b.l - a.l)[0];
  const paper = sheet ?? (tone && ground ? toHex({ l: tone.l, c: Math.min(tone.c, ground.c), h: ground.h }) : base.paper);
  const accent = legible(manual[scheme] ?? colors[0].hex, paper, ratios.accent);
  const second = legible((colors[1] ?? colors[0]).hex, paper, ratios.second);
  return { paper, ink: legible(base.ink, paper, ratios.ink), quiet: legible(base.quiet, paper, ratios.quiet), accent,
    second: treatment === "accent" ? accent : second };
}

// The Quiet paper page. Its own blue unless a person chose a palette, whose accent then carries links and rules.
export function quietRoles(palette, scheme, chosen) {
  const { paper, ink, quiet, accent } = quietPaper[scheme];
  const own = chosen ? colorRoles(palette, "accent", scheme, palette.manual, paper).accent : accent;
  return { paper, ink, quiet, accent: own, second: own };
}

// A sticky's page (LIBRARY_UI): its paper's hue at a light lightness and chroma, Quick Sticky a little stronger.
// `share` scales the paper's own chroma, so a pale paper still differs between the two.
export const stickyTone = Object.freeze({
  open: { light: { l: 0.958, c: 0.04, share: 0.8 }, dark: { l: 0.265, c: 0.03, share: 0.7 } },
  quick: { light: { l: 0.938, c: 0.062, share: 1.2 }, dark: { l: 0.29, c: 0.045, share: 1.05 } },
});
// The share of a note's text background the accent takes behind code (writing.css --wash).
const wash = 0.08;

// The roles on a tinted page. The tint is weakened, then dropped, rather than let any text role miss its ratio,
// on the paper or on the code background over it. `mark` is the folded-paper symbol's stronger ink.
export function stickyRoles(palette, treatment, scheme, manual, { paper: hex, strong = false }, plain = false) {
  const tone = stickyTone[strong ? "quick" : "open"][scheme], hue = toOklch(hex), base = neutral[scheme];
  let roles = null;
  for (const share of plain ? [] : [1, 0.5]) {
    const sheet = toHex({ l: base === neutral.light ? 1 - (1 - tone.l) * share : tone.l, c: Math.min(tone.c, hue.c * tone.share) * share, h: hue.h });
    const next = colorRoles(palette, treatment, scheme, manual, sheet);
    if (readable(next, scheme)) { roles = next; break; }
  }
  roles ??= colorRoles(palette, treatment, scheme, manual);
  const mark = legible(toHex({ l: 0.62, c: hue.c, h: hue.h }), roles.paper, 3);
  return { ...roles, "sticky-mark": mark };
}
// A notebook's page (LIST_AND_CANVAS, notebook color on the page), from its two cover colours: in light a pale
// tint of the lighter one under the darker one's ink, in dark the reverse. `chroma` holds vivid colours back, so a
// yellow sticky still stands out. The tint is weakened, then dropped, rather than let any text role miss its ratio.
export const notebookTone = Object.freeze({
  light: Object.freeze({ base: "#ffffff", share: 0.21, chroma: 0.018 }),
  dark: Object.freeze({ base: "#171717", share: 0.13 }),
  strengths: Object.freeze([1, 0.5]),
});
// `roles` are the page's own, kept wherever the notebook gives nothing. `plain` (Increase Contrast) drops the tint.
export function notebookRoles(roles, scheme, { cover, band }, plain = false) {
  const [darker, lighter] = [cover, band].sort((a, b) => toOklch(a).l - toOklch(b).l);
  const [tint, ink] = scheme === "light" ? [lighter, darker] : [darker, lighter];
  const tone = notebookTone[scheme];
  const on = paper => {
    const accent = legible(ink, paper, ratios.accent);
    return { paper, ink: legible(roles.ink, paper, ratios.ink), quiet: legible(roles.quiet, paper, ratios.quiet), accent, second: accent };
  };
  for (const strength of plain ? [] : notebookTone.strengths) {
    let sheet = mix(tint, tone.base, tone.share * strength);
    const color = toOklch(sheet);
    if (tone.chroma && color.c > tone.chroma * strength) sheet = toHex({ ...color, c: tone.chroma * strength });
    const next = on(sheet);
    if (readable(next, scheme)) return next;
  }
  return on(roles.paper);
}
// Brand link symbols are never tinted (writing.css): black, or white in dark.
export const symbolInk = Object.freeze({ light: "#000000", dark: "#ffffff" });
export function readable(roles, scheme) {
  const under = mix(roles.accent, roles.paper, wash);
  return Object.entries(ratios).every(([role, ratio]) => contrast(roles[role], roles.paper) >= ratio)
    && contrast(symbolInk[scheme], roles.paper) >= ratios.ink
    && contrast(roles.ink, under) >= ratios.ink && contrast(roles.accent, under) >= 3;
}

// Automatic choices are limited to combinations whose main colour stays
// recognizable after the contrast adjustment in light and dark.
const eligibility = Object.freeze({ chroma: 0.07, shift: 0.2, colors: 2 });
export const automatic = Object.freeze(catalog.filter(({ colors }) => {
  const [main] = ranked(colors);
  return colors.length >= eligibility.colors && main.c >= eligibility.chroma && ["light", "dark"].every(scheme =>
    Math.abs(toOklch(legible(main.hex, neutral[scheme].paper, ratios.accent)).l - main.l) <= eligibility.shift);
}).map(palette => palette.id));

// FNV-1a over the normalized title. Local, stable across platforms, and
// independent of the note's contents.
function hash(text) {
  let value = 0x811c9dc5;
  for (const byte of new TextEncoder().encode(text)) value = Math.imul(value ^ byte, 0x01000193) >>> 0;
  return value;
}
// Choose once when a note first needs a palette. The caller keeps the result
// through renames; a new seed is an explicit request for another choice.
export function assign(title, identity, seed = 0) {
  const key = title.normalize("NFC").trim().toLowerCase() || "untitled:" + identity;
  return automatic[(hash(key) + seed * 7919) % automatic.length];
}

export const paletteFor = (id, custom = []) => byId.get(id) ?? custom.find(palette => palette.id === id) ?? null;
export function customPalette(id, name, colors, manual = {}) {
  const hexes = colors.filter(hex => /^#[\da-f]{6}$/i.test(hex)).slice(0, 4);
  return hexes.length ? { id, name, colors: hexes.map(hex => ({ name: hex, hex: hex.toLowerCase() })), manual, custom: true } : null;
}
