// Paper grain (D-109 addendum): fine, still specks drawn here, one tile repeating every 128 pt.
const tile = 128;

// How strong each speck is, 0 to 1: most are barely there. The same tile every time.
export function specks(size = tile) {
  let seed = 0x2545f491;
  return Float32Array.from({ length: size * size }, () => {
    seed ^= seed << 13; seed ^= seed >>> 17; seed ^= seed << 5;
    return ((seed >>> 0) / 0x100000000) ** 3;
  });
}

const drawn = new Map();
function draw({ grain, speck }, scale) {
  const key = grain + speck + "@" + scale;
  if (!drawn.has(key)) drawn.set(key, new Promise(done => {
    const canvas = document.createElement("canvas");
    canvas.width = canvas.height = tile * scale;
    const context = canvas.getContext("2d");
    if (!context) return done(null);
    context.fillStyle = grain;
    specks().forEach((strength, i) => {
      context.globalAlpha = strength * speck;
      context.fillRect((i % tile) * scale, Math.floor(i / tile) * scale, scale, scale);
    });
    canvas.toBlob(blob => done(blob && `url("${URL.createObjectURL(blob)}")`));
  }));
  return drawn.get(key);
}

// Puts the grain on the page, or takes it off with null. The newest request wins.
const wanted = new WeakMap();
export function paintGrain(root, tone) {
  wanted.set(root, tone);
  if (!tone) return root.removeAttribute("data-grain");
  if (typeof document === "undefined") return;
  draw(tone, Math.max(1, Math.round(globalThis.devicePixelRatio || 1))).then(image => {
    if (!image || wanted.get(root) !== tone) return;
    root.style.setProperty("--grain", image);
    root.style.setProperty("--grain-size", tile + "px");
    root.setAttribute("data-grain", "");
  });
}
