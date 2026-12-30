import { motion, placement as spacing } from "./config.mjs";
import { matchingCommands } from "./commands.mjs";

// CSS pixels, measured relative to the layout viewport. The host supplies
// the intersection of the editor and the unobscured visual viewport.
// Only animate the rendered cursor after CodeMirror has positioned it.
// The caller cancels previous motion and passes the current painted rect.
export function caretMotion(previous, current, lineHeight, {
  reduced, composing, selecting, viewportChanged,
}) {
  if (!previous || !current || reduced || composing || selecting || viewportChanged) return null;
  const x = previous.left - current.left;
  const y = previous.top - current.top;
  const distance = Math.hypot(x, y);
  // Sideways is always near: a word or line deleted, or a long step along one
  // line, still glides. Only a jump to another line farther than nearbyLines is immediate.
  if (!distance || Math.abs(y) > lineHeight * motion.nearbyLines) return null;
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
  if (!emptyParagraph || code || composing || source || !/^\/[\p{L}\p{N} ]*$/u.test(line)) return [];
  return matchingCommands(line.slice(1), commands);
}
