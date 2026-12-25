// OKLCH conversion (Björn Ottosson's published matrices) and WCAG 2 contrast.
const linear = v => v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4;
const gamma = v => v <= 0.0031308 ? v * 12.92 : 1.055 * v ** (1 / 2.4) - 0.055;
const rgb = hex => [1, 3, 5].map(i => parseInt(hex.slice(i, i + 2), 16) / 255);

export function toOklch(hex) {
  const [r, g, b] = rgb(hex).map(linear);
  const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  const a = 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s;
  const z = 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s;
  return { l: 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s, c: Math.hypot(a, z), h: Math.atan2(z, a) };
}
function channels({ l, c, h }) {
  const a = c * Math.cos(h), b = c * Math.sin(h);
  const x = (l + 0.3963377774 * a + 0.2158037573 * b) ** 3;
  const y = (l - 0.1055613458 * a - 0.0638541728 * b) ** 3;
  const z = (l - 0.0894841775 * a - 1.291485548 * b) ** 3;
  return [4.0767416621 * x - 3.3077115913 * y + 0.2309699292 * z, -1.2684380046 * x + 2.6097574011 * y - 0.3413193965 * z,
    -0.0041960863 * x - 0.7034186147 * y + 1.707614701 * z].map(gamma);
}
// Reduce chroma, never hue or lightness, until the colour exists in sRGB.
export function toHex(color) {
  let { l, c, h } = color, value = channels({ l, c, h });
  for (; value.some(v => !(v >= -0.0005 && v <= 1.0005)) && c > 0; value = channels({ l, c, h })) c = Math.max(0, c - 0.004);
  return "#" + value.map(v => Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16).padStart(2, "0")).join("");
}
const luminance = hex => { const [r, g, b] = rgb(hex).map(linear); return 0.2126 * r + 0.7152 * g + 0.0722 * b; };
export function contrast(a, b) {
  const [x, y] = [luminance(a), luminance(b)].sort((p, q) => q - p);
  return (x + 0.05) / (y + 0.05);
}
// `share` of the first colour in the second, mixed as CSS mixes in sRGB.
export const mix = (a, b, share) => "#" + rgb(a).map((v, i) => Math.round((v * share + rgb(b)[i] * (1 - share)) * 255).toString(16).padStart(2, "0")).join("");
// Keep hue and, where possible, chroma. Move lightness away from the
// background only as far as the required contrast needs.
export function legible(hex, background, ratio) {
  if (contrast(hex, background) >= ratio) return hex;
  const color = toOklch(hex), step = luminance(background) > 0.18 ? -0.01 : 0.01;
  for (let l = color.l; l >= 0 && l <= 1; l += step) {
    const next = toHex({ ...color, l });
    if (contrast(next, background) >= ratio) return next;
  }
  return step < 0 ? "#000000" : "#ffffff";
}
