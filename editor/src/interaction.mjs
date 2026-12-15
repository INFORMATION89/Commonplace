// CSS pixels, measured relative to the layout viewport. The host supplies
// the intersection of the editor and the unobscured visual viewport.
export const motion = Object.freeze({
  nearbyLines: 1.5,
  caretMs: 75,
  controlsMs: 120,
  easing: "cubic-bezier(.2,0,.2,1)",
});

const spacing = Object.freeze({ edge: 8, touchClearance: 32 });

// Only animate the rendered cursor after CodeMirror has positioned it.
// The caller cancels previous motion and passes the current painted rect.
export function caretMotion(previous, current, lineHeight, {
  reduced, composing, selecting, viewportChanged,
}) {
  if (!previous || !current || reduced || composing || selecting || viewportChanged) return null;
  const x = previous.left - current.left;
  const y = previous.top - current.top;
  const distance = Math.hypot(x, y);
  if (!distance || distance > lineHeight * motion.nearbyLines) return null;
  return [
    [{ transform: `translate(${x}px, ${y}px)` }, { transform: "none" }],
    { duration: motion.caretMs, easing: motion.easing },
  ];
}

// Return null when even a docked toolbar would obscure the selection.
// In that case keep the native manual action available. The controls inside
// the bar must scroll horizontally when constrained to maxWidth.
export function toolbarPlacement(viewport, selection, bar, { touch, docked }) {
  const { edge, touchClearance } = spacing;
  const gap = touch ? touchClearance : edge;
  const maxWidth = viewport.right - viewport.left - 2 * edge;
  const top = viewport.top + edge;
  const bottom = viewport.bottom - edge - bar.height;
  if (maxWidth <= 0 || bottom < top) return null;

  const width = Math.min(maxWidth, bar.width);
  const center = (selection.left + selection.right - width) / 2;
  const left = Math.max(viewport.left + edge, Math.min(center, viewport.right - edge - width));
  const above = selection.top - gap - bar.height;
  const below = selection.bottom + gap;
  if (touch && docked && bottom >= below) {
    return { left: viewport.left + edge, top: bottom, maxWidth, docked: true };
  }
  for (const y of [above, below]) {
    if (y >= top && y <= bottom) return { left, top: y, maxWidth, docked: false };
  }
  return null;
}

// Only call for an insertion that began on an empty paragraph. Filter the
// existing command list without consuming keystrokes or mutating the document.
export function slashMatches(line, commands, { emptyParagraph, code, composing, source }) {
  if (!emptyParagraph || code || composing || source || !/^\/[\p{L} ]*$/u.test(line)) return [];
  return matchingCommands(line.slice(1), commands);
}

// Eight actions. Keep short fragments precise. For longer queries accept one
// missing, extra, substituted or transposed character in a word or prefix.
function nearPrefix(query, term) {
  if (query.length > term.length + 1) return false;
  let i = 0;
  while (i < query.length && query[i] === term[i]) i++;
  const rest = query.slice(i + 1);
  return term.startsWith(rest, i) || term.startsWith(rest, i + 1) ||
    term.startsWith(query.slice(i), i + 1) ||
    (query[i] === term[i + 1] && query[i + 1] === term[i] &&
      term.startsWith(query.slice(i + 2), i + 2));
}

export function matchingCommands(input, commands) {
  const query = input.trim().toLowerCase();
  if (!query) return commands;
  function score(term) {
    if (term === query) return 0;
    if (term.startsWith(query)) return 1;
    if (term.includes(query)) return 2;
    if (query.length >= 3 && nearPrefix(query, term)) return 3;
    return Infinity;
  }
  // Stable ties follow toolbar order. An exact alias outranks a label prefix.
  return commands.map(command => {
    const label = command.label.toLowerCase();
    const terms = [label, ...label.split(" "), ...(command.aliases ?? [])];
    return { command, rank: Math.min(...terms.map(score)) };
  }).filter(hit => Number.isFinite(hit.rank))
    .sort((a,b) => a.rank - b.rank).map(hit => hit.command);
}
