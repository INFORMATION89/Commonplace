import { Annotation, ChangeSet, countColumn, EditorSelection, EditorState, Facet, MapMode, Prec, StateEffect, StateField, findClusterBreak, Text, Transaction } from "@codemirror/state";
import { Decoration, Direction, EditorView, keymap } from "@codemirror/view";
import { invertedEffects, isolateHistory } from "@codemirror/commands";
import { syntaxTree } from "@codemirror/language";
import { mentionId, mentionWords, wikiLinks } from "./links.mjs";
import { wholeTree } from "./blocks.mjs";
import { prefix, separators, mapSeparators, removePrefix } from "./structure.mjs";
import { Marker, Checkbox, Rule, CodeHeader, Picture, FileCard, Mention, TaskDates, TaskSymbol, environment, imageSizes } from "./widgets.mjs";
import { TableWidget, parseTable } from "./table.mjs";
import { dateFields, dateRange, readRepeat, tailStart, taskLineEnd, undatedTags } from "./tasks.mjs";

// History maps effects from the edited document. The separators describe the
// document after undo, so carry the inverse that translates the mapping.
const restore = StateEffect.define({
  map(snapshot, changes) {
    if (changes.length !== snapshot.inverse.length) {
      // In a joined undo, the oldest snapshot can precede subsequent edits.
      // A save's prefix change still maps in that older document as long as
      // it precedes all of the snapshot's own edits.
      let firstEdit = snapshot.inverse.length;
      snapshot.inverse.iterChangedRanges(from => { firstEdit = Math.min(firstEdit, from); });
      const prefix = [];
      let beyond = false;
      changes.iterChangedRanges((from, to, start, end) => {
        if (to > firstEdit) beyond = true;
        else prefix.push({ from, to, insert: " ".repeat(end - start) });
      });
      if (beyond) return undefined;
      changes = ChangeSet.of(prefix, snapshot.inverse.length).desc;
    }
    const afterUndo = changes.mapDesc(snapshot.inverse, true);
    return {
      inverse: snapshot.inverse.mapDesc(changes),
      breaks: snapshot.breaks.flatMap(([at, separator]) => {
        const mapped = afterUndo.mapPos(at, 1, MapMode.TrackAfter);
        return mapped === null ? [] : [[mapped, separator]];
      }),
    };
  },
});
// Text added on the app's behalf brings its own line breaks: { index, list }, the breaks from line `index` on.
export const endingsAt = StateEffect.define();
const endings = StateField.define({
  create: () => [],
  update(value, tr) {
    if (!tr.docChanged) return value;
    const next = mapSeparators(value, tr);
    // The last snapshot in a joined undo is the one from before the first edit.
    const saved = tr.effects.findLast(effect => effect.is(restore));
    if (saved) for (const [at, separator] of saved.value.breaks) {
      if (at < tr.newDoc.length) {
        const line = tr.newDoc.lineAt(at);
        if (line.to === at) next[line.number - 1] = separator;
      }
    }
    for (const effect of tr.effects) if (effect.is(endingsAt)) next.splice(effect.value.index, effect.value.list.length, ...effect.value.list);
    return next;
  },
});
export function preserveEndings(text) {
  return [endings.init(() => separators(text)), invertedEffects.of(tr => {
    if (!tr.docChanged) return [];
    const { doc } = tr.startState, breaks = tr.startState.field(endings);
    // No separator is lost by a change that leaves all line breaks in place.
    let removesSeparator = false;
    tr.changes.iterChangedRanges((from, to) => {
      if (doc.lineAt(from).number !== doc.lineAt(to).number) removesSeparator = true;
    });
    if (!removesSeparator) return [];
    return [restore.of({
      inverse: tr.changes.invertedDesc,
      breaks: breaks.map((separator, index) => [doc.line(index + 1).to, separator]),
    })];
  })];
}
// The line endings of the open note, one per line break in the document text,
// for code that moves whole lines and needs to carry or keep them.
export function lineEndings(state) {
  return state.field(endings, false) ?? null;
}

export function markdownText(state) {
  const breaks = state.field(endings);
  let index = 0;
  return state.doc.toString().replace(/\n/g, () => breaks[index++]);
}

// A table cell shows inline styles only. Block syntax there is plain text.
export const inlineOnly = Facet.define({ combine: values => values.some(Boolean) });

const roles = { StrongEmphasis: "strong", Emphasis: "emphasis", InlineCode: "code", Strikethrough: "strike" };
const opaque = /^(CodeBlock|HTMLBlock|CommentBlock|HTMLTag|Comment|ProcessingInstruction(Block)?|LinkReference)$/;

export function metadataEnd(doc) {
  if (!/^\uFEFF?---$/.test(doc.line(1).text)) return 0;
  for (let n = 2; n <= doc.lines; n++) {
    const line = doc.line(n);
    if (line.text === "---" || line.text === "...") return line.to;
  }
  return 0;
}

const sizesOf = state => state.field(imageSizes, false);
const unescape = text => text.replace(/\\([!-/:-@[-`{-~])/g, "$1");

function render(state) {
  const { doc } = state, inline = state.facet(inlineOnly), env = state.facet(environment);
  const decorations = [], hidden = [], spans = [], blocks = new Map(), protectedRanges = [];
  const barriers = [], links = [], images = [], headings = [], escapes = [], tables = [], codes = [];
  const taskDates = [], mentions = [];
  const marks = new Set(), items = new Map();
  const end = inline ? 0 : metadataEnd(doc);
  const lineClass = (line, name, attributes) =>
    decorations.push(Decoration.line({ class: name, attributes }).range(line.from));
  const hide = (from, to, widget) => { if (from < to) hidden.push(Decoration.replace({ widget }).range(from, to)); };
  const protect = (from, to, extra) => protectedRanges.push({ from, to, ...extra });
  // A pseudo-element on the existing link mark has no independent accessible
  // node. The host can supply an already-local, decoded blob URL only.
  const siteIcon = url => {
    if (!/^https?:\/\//i.test(url)) return {};
    const icon = env.favicon?.(url);
    const style = typeof icon === "string" && /^blob:[a-z0-9:/.-]+$/i.test(icon) ? `--site-icon:url("${icon}")` : "";
    const described = { "data-url": url, "aria-description": url };
    return { class: "link link-icon-start", attributes: style ? { style, ...described } : described };
  };
  // The block at the top that holds the note's id is the note's own bookkeeping: it is not drawn and
  // nothing in the visual editor can reach it. Markdown Source shows it as the text it is.
  if (end) {
    protect(0, end);
    hidden.push(Decoration.replace({ block: true }).range(0, end));
  }
  // A construct alone on its line can use the width of the column.
  const solo = (from, to) => {
    const line = doc.lineAt(from);
    return !inline && line.from === from && line.to === to;
  };

  function span(node, className) {
    const { from, to, name } = node;
    const first = node.node.firstChild, last = node.node.lastChild;
    if (!first || !last || first.to >= last.from) return;
    let start = first.to, stop = last.from;
    // CommonMark removes one padding space on both sides of nonblank code.
    if (name === "InlineCode") {
      const literal = doc.sliceString(start, stop);
      if (literal.startsWith(" ") && literal.endsWith(" ") && literal.trim()) {
        start++;
        stop--;
      }
      protect(from, to - 1, { inline: true });
    }
    spans.push({ name, open: { from, to: start }, close: { from: stop, to } });
    hide(from, start);
    hide(stop, to);
    decorations.push(Decoration.mark({ class: className }).range(start, stop));
  }

  function link(node) {
    const { from, to } = node, address = node.node.getChild("URL");
    const [open, close] = node.node.getChildren("LinkMark");
    // Reference links keep their source visible: their target is elsewhere.
    if (!address || !close || open.to >= close.from) { protect(from, to); return false; }
    const title = node.node.getChild("LinkTitle");
    const source = unescape(doc.sliceString(address.from, address.to).replace(/^<(.*)>$/, "$1"));
    const label = doc.sliceString(open.to, close.from);
    const info = { from, to, labelFrom: open.to, labelTo: close.from, url: source, title: title ? doc.sliceString(title.from + 1, title.to - 1) : "" };
    if (env.attachment?.(source) && solo(from, to)) {
      hide(from, to, new FileCard(unescape(label), source, env.asset?.(source)));
      images.push({ ...info, file: true, solo: true });
      return false;
    }
    links.push(info);
    const note = mentionId(source);
    if (note) {
      // One thing on screen: the note's current title, with its words kept in the file.
      const current = env.mention?.(note);
      if (current !== undefined || env.mentions?.()) {
        mentions.push({ from, to });
        hide(from, to, new Mention(current ?? mentionWords(label), current === null));
        return false;
      }
    }
    spans.push({ name: "Link", open: { from, to: open.to }, close: { from: close.from, to } });
    hide(from, open.to);
    hide(close.from, to);
    decorations.push(Decoration.mark(/^https?:\/\//i.test(source) ? siteIcon(source) : { class: "link", attributes: { "data-url": source, "aria-description": source } }).range(open.to, close.from));
  }

  function image(node) {
    const { from, to } = node, address = node.node.getChild("URL");
    const close = node.node.getChildren("LinkMark")[1];
    if (!address || !close) { protect(from, to); return; }
    const title = node.node.getChild("LinkTitle");
    const source = unescape(doc.sliceString(address.from, address.to).replace(/^<(.*)>$/, "$1"));
    const info = { from, to, source, alt: unescape(doc.sliceString(from + 2, close.from)),
      caption: title ? unescape(doc.sliceString(title.from + 1, title.to - 1)) : "" };
    info.solo = solo(from, to);
    images.push(info);
    hide(from, to, new Picture({ ...info, asset: env.asset?.(source) ?? null, width: sizesOf(state)?.get(source) }));
  }

  function code(node) {
    const { from, to } = node, info = node.node.getChild("CodeInfo");
    protect(from, to);
    const first = doc.lineAt(from), last = doc.lineAt(to);
    const fences = node.node.getChildren("CodeMark");
    const language = info ? doc.sliceString(info.from, info.to) : "";
    for (let n = first.number; n <= last.number; n++) lineClass(doc.line(n), "codeblock");
    // Keep an unfinished or nested block's source visible.
    if (fences.length < 2 || first.from !== from || last.number - first.number < 2) return;
    codes.push({ from, to, language, textFrom: first.to + 1, textTo: last.from - 1, info: { from: fences[0].to, to: first.to } });
    for (const [line, widget] of [[first, new CodeHeader(language)], [last]]) {
      hidden.push(Decoration.replace({ widget, block: true }).range(line.from, line.to));
      barriers.push({ from: line.from, to: line.to, kind: "code" });
    }
    lineClass(doc.line(first.number + 1), "codefirst");
    lineClass(doc.line(last.number - 1), "codelast");
    if (env.codeLines?.()) for (let n = first.number + 1; n < last.number; n++) {
      lineClass(doc.line(n), "numbered", { "data-line": String(n - first.number) });
    }
  }

  syntaxTree(state).iterate({ enter(node) {
    const { from, to, name } = node;
    if (name === "Document") return;
    if (end && to <= end) return false;
    if (end && from < end) return;
    if (Object.hasOwn(roles, name)) { span(node, roles[name]); return; }
    if (name === "Link") return link(node);
    if (name === "Image") { image(node); return false; }
    if (name === "URL" || name === "Autolink") {
      if (node.node.parent?.name === "Link") return false;
      const wrapped = name === "Autolink", a = from + wrapped, b = to - wrapped;
      const url = doc.sliceString(a, b);
      links.push({ from, to, labelFrom: a, labelTo: b, url: /^[a-z][a-z\d+.-]*:/i.test(url) ? url : (url.includes("@") ? "mailto:" : "https://") + url, auto: true });
      hide(from, a);
      hide(b, to);
      const site = /^[a-z][a-z\d+.-]*:/i.test(url) ? url : (url.includes("@") ? "mailto:" : "https://") + url;
      decorations.push(Decoration.mark(/^https?:\/\//i.test(site) ? siteIcon(site) : { class: "link" }).range(a, b));
      return false;
    }
    if (name === "Escape") { escapes.push(from); hide(from, from + 1); return; }
    if (opaque.test(name)) { protect(from, to); return false; }
    if (inline) return;
    if (name === "FencedCode") { code(node); return false; }
    if (name === "Table") {
      const lines = doc.sliceString(from, to);
      if (doc.lineAt(from).from !== from || node.node.parent.name !== "Document" || !parseTable(lines)) { protect(from, to); return false; }
      const widths = sizesOf(state);
      hidden.push(Decoration.replace({ widget: new TableWidget(lines, widths), block: true }).range(from, to));
      barriers.push({ from, to, kind: "table" });
      tables.push({ from, to });
      protect(from, to);
      return false;
    }
    if (name === "HorizontalRule") {
      if (!solo(from, to)) return;
      hide(from, to, new Rule());
      barriers.push({ from, to, kind: "rule" });
      protect(from, to);
      return;
    }
    const heading = /^(ATX|Setext)Heading(\d)$/.exec(name);
    if (heading) {
      const line = doc.lineAt(from);
      headings.push({ from: line.from, level: Number(heading[2]), to });
      if (heading[1] === "Setext") lineClass(line, "heading h" + heading[2]);
      return;
    }
    if (name === "ListItem") {
      const first = doc.lineAt(from).number, last = doc.lineAt(to).number;
      for (let n = first; n <= last; n++) {
        const key = doc.line(n).from;
        items.set(key, { depth: (items.get(key)?.depth ?? 0) + 1, width: n === first ? 0 : null, item: from });
      }
    }
    if (["HeaderMark", "ListMark", "QuoteMark"].includes(name)) marks.add(from);
  } });

  const codeAt = pos => protectedRanges.some(range => !range.inline && range.from <= pos && pos <= range.to);
  for (const from of new Set([...[...marks].map(pos => doc.lineAt(pos).from), ...items.keys()])) {
    const line = doc.lineAt(from), block = prefix(line.text), item = items.get(from);
    const depth = item?.depth ?? 0;
    const at = block && from + block.indent.length;
    // The first structural character must be one the parser recognized.
    const valid = block && (marks.has(at) || (block.kind === "quote" && marks.has(from + block.lead.length)));
    if (valid) {
      blocks.set(from, { ...block, depth });
      const text = from + block.raw.length;
      const inner = from + block.lead.length + block.quote.length;
      hide(from, inner);
      if (block.kind === "list") {
        hide(inner, text, block.task !== null ? new Checkbox(block.task) : new Marker(block.number ? block.number + block.dot : "•"));
      } else if (block.kind === "heading") hide(inner, text);
      const names = [block.kind === "heading" ? "heading h" + block.level : block.kind];
      if (block.quote && block.kind !== "quote") names.push("quote");
      if (block.task) names.push("done");
      lineClass(line, names.join(" "), block.kind === "list" ? { style: "--depth:" + depth } : undefined);
      if (block.task !== null) {
        let fields = dateFields(line.text);
        // Chips never show the Markdown, so a repeat the app cannot follow keeps the line as written.
        if (fields?.repeats && env.tasks?.() && !readRepeat(fields.repeats)) fields = null;
        const range = fields ?? dateRange(line.text);
        // The caret is in the title up to `edge`, one space short of what words or the symbol stand for.
        // `home` is where the title ends.
        const at = rel => from + Math.max(rel, block.raw.length), entry = { lineFrom: from, lineTo: line.to, text: at(0) };
        if (range) taskDates.push({ ...entry, from: from + range.from, to: from + range.to, fields,
          ...(fields && { edge: at(range.from - 1), home: at(tailStart(line.text) ?? range.from) }) });
        if (env.tasks?.()) {
          const closing = taskLineEnd(line.text);
          for (const tag of undatedTags(line.text)) taskDates.push({ ...entry, from: from + tag.from, to: from + tag.to, symbol: true,
            ...(closing && tag.from >= closing.from && { edge: at(line.text.slice(0, tag.from).trimEnd().length < tag.from ? tag.from - 1 : tag.from), home: at(closing.from) }) });
        }
      }
    } else if (item && line.text.trim() && !codeAt(from)) {
      // Later lines of an item align with its text.
      hide(from, from + /^[ \t]*/.exec(line.text)[0].length);
      // A marker typed but not yet followed by its space is drawn where the finished marker will stand.
      const bare = /^[ \t]*(?:[-+*]|\d{1,9}[.)])$/.test(line.text);
      lineClass(line, bare ? "list bare" : "list", { style: "--depth:" + depth });
    }
  }
  // Where the text a person can edit begins, and whether a line break has to be added before text that follows.
  const metadata = end ? { body: Math.min(end + 1, doc.length), needsBreak: end === doc.length } : null;
  // An old `[[Name]]` link stays as written; only its look says that a click can open the note.
  if (env.mentions?.() && !inline) for (const found of wikiLinks(doc.toString())) {
    if (!codeAt(found.from)) decorations.push(Decoration.mark({ class: "wikilink" }).range(found.from, found.to));
  }
  return { decorations: Decoration.set([...decorations, ...hidden], true), atomic: Decoration.set(hidden, true), metadata,
    spans, blocks, protectedRanges, barriers, links, images, headings, escapes, tables, codes, taskDates, mentions };
}

// The task line whose words or symbol cover a position, or null.
const covering = (state, pos) => state.field(visual).taskDates.find(entry => entry.edge !== undefined && pos >= entry.edge && pos <= entry.lineTo);
const openDates = StateEffect.define();
// An app with a Tasks view draws a task's readable dates as chips that stay: the Markdown never shows, and the chips
// are one piece to the caret and to deletion. Elsewhere the person goes into the words and finds the text.
const chips = state => !!state.facet(environment).tasks?.();
const chipRanges = state => Decoration.set(!chips(state) ? [] : state.field(visual).taskDates.filter(entry => entry.fields)
  .map(entry => Decoration.mark({}).range(entry.edge, entry.lineTo)), true);
// The line whose dates or tag the person has gone into, as its start, or null. Only an arrow, a click on the words,
// a held-back deletion or an edit that leaves the caret there opens one; it closes when the caret moves back.
const opened = StateField.define({
  create: state => inside(state),
  update(value, tr) {
    const { head } = tr.state.selection.main, entry = covering(tr.state, head);
    if (tr.effects.some(effect => effect.is(openDates))) return entry?.lineFrom ?? null;
    // Deleting in an opened line keeps it open, so the next press removes what is now shown.
    if (tr.docChanged) return value !== null && tr.isUserEvent("delete") && entry?.lineFrom === tr.changes.mapPos(value) ?
      entry.lineFrom : inside(tr.state);
    if (!tr.selection) return value;
    return value !== null && entry?.lineFrom === value && head > entry.edge ? value : null;
  },
});
function inside(state) {
  const range = state.selection.main, entry = range.empty ? covering(state, range.head) : null;
  return entry && range.head > entry.edge ? entry.lineFrom : null;
}
// A caret that was not sent into the words goes to the end of the title instead: End, Up, Down, a click past the line.
function outOfDates(tr, head) {
  const entry = covering(tr.startState, head);
  return entry && head > entry.edge && tr.startState.field(opened) !== entry.lineFrom &&
    !tr.effects.some(effect => effect.is(openDates)) ? entry.home : head;
}
// A deletion never takes part of what is not shown: it shows it and removes nothing. Selecting it, or removing the
// whole line, is ordinary deletion. One that starts in the title, such as to the end of the line, stops at the title's
// end. Swapping characters across that end does nothing, and dropped text lands clear of the words.
function keepHidden(tr) {
  const state = tr.startState;
  if (!tr.docChanged) return tr;
  if (tr.isUserEvent("input.paste") || tr.isUserEvent("input.drop") || tr.isUserEvent("move.drop")) return placeInTask(tr);
  const shut = state.field(visual).taskDates.filter(entry => entry.edge !== undefined &&
    (chips(state) && entry.fields || state.field(opened) !== entry.lineFrom));
  if (!shut.length) return tr;
  const changes = [];
  tr.changes.iterChanges((from, to, _a, _b, inserted) => changes.push({ from, to, inserted }));
  if (tr.isUserEvent("move.character")) return changes.some(({ from, to }) => shut.some(entry => to > entry.home && from <= entry.lineTo)) ? [] : tr;
  // A deletion the browser makes by itself arrives as typing that inserts nothing.
  const native = tr.isUserEvent("input.type") && !tr.isUserEvent("input.type.compose") && changes.every(change => !change.inserted.length);
  if (!(tr.isUserEvent("delete") || native) || !state.selection.main.empty) return tr;
  let hit = null, reach = null;
  for (const { from, to } of changes) {
    // Joining a line that has text onto the words would write it onto what they stand for.
    hit = shut.find(entry => to > entry.edge && (from < entry.lineTo || from === entry.lineTo && state.doc.lineAt(to).length > 0) &&
      !(from < entry.text && to >= entry.lineTo));
    if (hit) { reach = from; break; }
  }
  const { head } = state.selection.main;
  if (!hit) {
    // Removing an empty line below the chips leaves the caret before them, where typing belongs.
    const below = chips(state) && changes.length === 1 && shut.find(entry => entry.fields && changes[0].from === entry.lineTo);
    return below ? [tr, { selection: { anchor: below.home }, sequential: true }] : tr;
  }
  if (changes.length === 1 && reach === head && head < hit.home) return toTitleEnd(state, head, hit.home);
  // The first press selects the chips; the next removes them as any selection.
  if (chips(state) && hit.fields) return { selection: { anchor: hit.edge, head: hit.lineTo }, scrollIntoView: true };
  return { selection: { anchor: Math.min(Math.max(head, hit.edge), hit.lineTo) }, effects: openDates.of(null), scrollIntoView: true };
}
// Deletes the rest of a title, keeping the closing marks of formatting that began before the caret.
function toTitleEnd(state, head, end) {
  const around = state.field(visual).spans.filter(({ open, close }) => open.to <= head && head <= close.from && close.to <= end);
  let from = head;
  for (const { open } of around) if (open.to === head) from = Math.min(from, open.from);
  const kept = around.filter(({ open }) => open.from < from).sort((a, b) => a.close.from - b.close.from);
  // A space left against a closing mark would make it literal.
  for (const { name, open } of kept) if (name !== "InlineCode" && name !== "Link")
    from = open.to + state.sliceDoc(open.to, from).trimEnd().length;
  const changes = [];
  let at = from === head ? head : from;
  for (const { close } of kept) {
    if (close.from > at) changes.push({ from: at, to: close.from });
    at = Math.max(at, close.to);
  }
  if (end > at) changes.push({ from: at, to: end });
  // Not one of the names the marker repair answers to: the marks are already balanced.
  return { changes, selection: { anchor: from }, userEvent: "delete.title", scrollIntoView: true };
}
// Where text dropped or pasted into a task goes; this is the only place that decides it. The words take none: one
// line lands at the title's end, and several go after the task and all that belongs to it. Several lines put into a
// title leave their first one there and follow the same way. The caret ends after what was placed, never beside a
// break next to the dates. A move's removal is applied first, so the text leaves its old place once.
function placeInTask(tr) {
  const state = tr.startState, inserts = [], removals = [];
  tr.changes.iterChanges((from, to, _a, _b, text) => (text.length ? inserts : removals).push({ from, to, insert: text }));
  if (inserts.length !== 1) return tr;
  const [{ from, to, insert }] = inserts, line = state.doc.lineAt(from), value = state.field(visual);
  const block = value.blocks.get(line.from);
  if (block?.task == null) return tr;
  const removal = state.changes(removals), doc = removal.apply(state.doc);
  const a = removal.mapPos(from), b = removal.mapPos(to), now = doc.lineAt(a), tail = tailStart(now.text);
  if (tail === null || !now.text.startsWith(block.raw)) {
    // The move took the task's own opening: on its words, the lines still go below.
    const words = tailStart(line.text);
    if (from !== to || words === null || from <= line.from + words || !value.taskDates.some(entry => entry.lineFrom === line.from)) return tr;
    return placed(tr, removal, doc, [{ from: now.to, insert: "\n" + insert.sliceString(insert.line(1).length ? 0 : insert.line(2).from) }],
      now.to + insert.length + (insert.line(1).length ? 1 : 0));
  }
  const start = now.from + block.raw.length, end = now.from + Math.max(tail, block.raw.length);
  const several = insert.lines > 1, inTitle = a >= start && b <= end;
  const onWords = a === b && a > end && a <= now.to && state.field(opened) !== line.from &&
    value.taskDates.some(entry => entry.lineFrom === line.from);
  if (!(onWords || inTitle && several && state.facet(environment).tasks?.())) return tr;
  let changes, caret;
  if (several) {
    let next = inTitle ? 2 : 1;
    if (onWords && !insert.line(1).length) next = 2;
    const first = inTitle ? insert.line(1).text : "", rest = insert.sliceString(insert.line(next).from);
    let after = doc.lineAt(removal.mapPos(itemEnd(state, line), -1));
    while (after.number > now.number && !after.text.trim()) after = doc.line(after.number - 1);
    changes = [{ from: a, to: b, insert: first }, { from: after.to, insert: "\n" + rest }];
    caret = after.to - (b - a) + first.length + 1 + rest.length;
  } else {
    changes = [{ from: end, insert }];
    caret = end + insert.length;
  }
  return placed(tr, removal, doc, changes, caret);
}
const placed = (tr, removal, doc, changes, caret) => ({ changes: removal.compose(ChangeSet.of(changes, doc.length)), selection: { anchor: caret },
  userEvent: tr.annotation(Transaction.userEvent), annotations: isolateHistory.of("full"), scrollIntoView: true });
// Where the list item on a line ends, after its subtasks. The parsed item knows,
// in a quote and under tabs too; until the note is read that far, indentation does.
function itemEnd(state, line) {
  const tree = wholeTree(state);
  if (tree) {
    let item = tree.resolveInner(line.to, -1);
    while (item && !(item.name === "ListItem" && item.from >= line.from)) item = item.parent;
    return item?.to ?? line.to;
  }
  const depth = text => {
    const quote = /^(?:[ \t]*>)* ?/.exec(text)[0];
    return countColumn(/^[ \t]*/.exec(text.slice(quote.length))[0], state.tabSize);
  };
  const own = depth(line.text);
  let end = line.to;
  for (let n = line.number + 1; n <= state.doc.lines; n++) {
    const next = state.doc.line(n);
    if (!next.text.trim()) continue;
    if (depth(next.text) <= own) break;
    end = next.to;
  }
  return end;
}

// Left and Right, by character or word, go into the words.
const step = (right, move) => view => {
  const range = view.state.selection.main;
  if (!range.empty) return false;
  const next = view[move](range, right === (view.textDirection === Direction.LTR)), entry = covering(view.state, next.head);
  if (!entry || next.head <= entry.edge) return false;
  if (chips(view.state) && entry.fields) {
    // One press passes the chips: the caret never rests after them, where typing would unmake them.
    const forward = right === (view.textDirection === Direction.LTR);
    if (!forward) view.dispatch({ selection: { anchor: entry.home }, scrollIntoView: true, userEvent: "select" });
    else if (entry.lineTo < view.state.doc.length) view.dispatch({ selection: { anchor: entry.lineTo + 1 }, scrollIntoView: true, userEvent: "select" });
    return true;
  }
  view.dispatch({ selection: next, effects: openDates.of(null), scrollIntoView: true, userEvent: "select" });
  return true;
};
// Asks the app for a chip's choices. The selection is left as it is, so closing them leaves the person where they were.
const openChip = (view, chip) => {
  const pos = view.state.doc.lineAt(view.posAtDOM(chip)).from;
  view.state.facet(environment).openChip?.(view, pos, chip.dataset.field, chip.getBoundingClientRect());
};
// Return or Space on selected chips opens the first one's choices instead of typing over them.
const chipKey = view => {
  const { from, to, empty } = view.state.selection.main, entry = !empty && chips(view.state) && covering(view.state, to);
  if (!entry || !entry.fields || entry.edge !== from || entry.lineTo !== to) return false;
  const chip = view.contentDOM.querySelector(".task-chips[data-selected] .task-chip[data-field]");
  if (chip) openChip(view, chip);
  return true;
};
const dateKeys = Prec.high(keymap.of([
  { key: "Enter", run: chipKey }, { key: "Space", run: chipKey },
  { key: "ArrowLeft", run: step(false, "moveByChar") }, { key: "ArrowRight", run: step(true, "moveByChar") },
  { key: "Mod-ArrowLeft", mac: "Alt-ArrowLeft", run: step(false, "moveByGroup") },
  { key: "Mod-ArrowRight", mac: "Alt-ArrowRight", run: step(true, "moveByGroup") },
]));
// A click on the words or the symbol goes in at the end of the line. A click on the chips puts the caret at the end of
// the title, so typing never replaces a date that was only clicked; one on a chip with choices also opens them. Only a
// click on a chip with none, Completed, selects them.
const dateClicks = EditorView.domEventHandlers({
  click(event, view) {
    const chip = event.button === 0 && !event.shiftKey && event.target.closest?.(".task-chip[data-field]");
    const entry = chip && covering(view.state, view.state.doc.lineAt(view.posAtDOM(chip)).to);
    if (!entry) return false;
    event.preventDefault();
    // VoiceOver presses without a mouse button going down, so place the caret here too.
    view.dispatch({ selection: { anchor: entry.home }, userEvent: "select.pointer" });
    openChip(view, chip);
    return true;
  },
  mousedown(event, view) {
    const words = event.button === 0 && !event.shiftKey && event.target.closest?.("span.task-symbol, span.task-dates");
    const entry = words && covering(view.state, view.state.doc.lineAt(view.posAtDOM(words)).to);
    // Written text is shown with the same class; only the drawn form stands outside editing.
    if (!entry || words.isContentEditable) return false;
    event.preventDefault();
    view.focus();
    // Either way the caret is on the task's line, which is what the app's date commands act on.
    const whole = chips(view.state) && entry.fields, chip = whole && event.target.closest(".task-chip");
    view.dispatch(!whole ? { selection: { anchor: entry.lineTo }, effects: openDates.of(null), userEvent: "select.pointer" } :
      { selection: chip && !chip.dataset.field ? { anchor: entry.edge, head: entry.lineTo } : { anchor: entry.home }, userEvent: "select.pointer" });
    return true;
  },
});

// A find's matches outside tables. search.mjs marks them; a task's chips and symbol open so none is hidden under them.
export const setHits = StateEffect.define();
const matched = StateField.define({
  create: () => [],
  update(value, tr) {
    for (const effect of tr.effects) if (effect.is(setHits)) return effect.value.hits.filter(hit => !hit.cell).flatMap(hit => hit.ranges);
    return tr.docChanged && value.length ? value.map(({ from, to }) => ({ from: tr.changes.mapPos(from, 1), to: tr.changes.mapPos(to, -1) })) : value;
  },
});

// Where the caret belongs when the selection starts or ends inside text that chips hide, as a find can leave it:
// the end of that task's title. Null otherwise, and for whole chips selected as one piece.
export function titleEndForHidden(state) {
  if (!chips(state)) return null;
  const { from, to } = state.selection.main;
  return state.field(visual).taskDates.find(entry => entry.fields && [from, to].some(pos => pos > entry.edge && pos < entry.lineTo))?.home ?? null;
}

// A task's dates move as one piece: beside the task where they fit, below it where they do not. In words, and the
// Markdown exactly as written while the person is in it or has it selected. Presentation only.
export function taskDateDecorations(state) {
  const open = state.field(opened), found = state.field(matched);
  return Decoration.set(state.field(visual).taskDates.map(({ lineFrom, lineTo, from, to, edge, fields, symbol }) => {
    const touched = open === lineFrom || state.selection.ranges.some(range => edge === undefined ?
      range.from <= to && range.to >= from : !range.empty && range.from < lineTo && range.to > edge);
    const hit = found.some(range => range.from < to && range.to > from);
    if (symbol) return (touched || hit ? Decoration.mark({ class: "task-tag" }) : Decoration.replace({ widget: new TaskSymbol() })).range(from, to);
    const stays = !!fields && chips(state), raw = !fields || hit || touched && !stays;
    const selected = stays && state.selection.ranges.some(range => !range.empty && range.from < lineTo && range.to > edge);
    return (raw ? Decoration.mark({ class: "task-dates" }) : Decoration.replace({ widget: new TaskDates(fields, stays, selected) })).range(from, to);
  }), true);
}

// WebKit draws the line through selected words in their unselected colour and
// ignores ::selection for it, so the selected part draws its own line.
const struckMark = Decoration.mark({ class: "struck-selected" });
export const struckSelection = Prec.highest(EditorView.decorations.compute(["selection", "doc"], state => {
  const marks = [];
  for (const range of state.selection.ranges) if (!range.empty) syntaxTree(state).iterate({ from: range.from, to: range.to, enter(node) {
    if (node.name !== "Strikethrough") return;
    const from = Math.max(node.from, range.from), to = Math.min(node.to, range.to);
    if (from < to) marks.push(struckMark.range(from, to));
  } });
  return Decoration.set(marks, true);
}));

// Rebuild after an environment change such as a newly added asset.
export const rerender = StateEffect.define();

export const visual = StateField.define({
  create: render,
  update(value, tr) {
    return tr.docChanged || syntaxTree(tr.startState) !== syntaxTree(tr.state) || tr.effects.some(effect => effect.is(rerender)) ||
      sizesOf(tr.startState) !== sizesOf(tr.state) ? render(tr.state) : value;
  },
  provide: field => [
    EditorView.decorations.from(field, value => value.decorations),
    opened,
    matched,
    EditorView.decorations.compute([field, opened, matched, "selection"], taskDateDecorations),
    dateKeys,
    dateClicks,
    EditorView.atomicRanges.of(view => chipRanges(view.state)),
    EditorState.transactionFilter.of(tr => separateFromTables(tr, field)),
    // Native cut/paste and platform word/line deletion can cross one side
    // of a pair. Only repair a single replacement, never composition or undo.
    EditorState.transactionFilter.of(tr => {
      const state = tr.startState, range = state.selection.main;
      const deletion = tr.isUserEvent("delete.backward") || tr.isUserEvent("delete.forward") ||
        tr.isUserEvent("delete.selection");
      if (!tr.docChanged || tr.isUserEvent("input.type.compose") ||
          !(deletion || tr.isUserEvent("input.type") || tr.isUserEvent("input.paste") ||
            tr.isUserEvent("delete.cut"))) return tr;
      let repairs = [];
      tr.changes.iterChanges((from, to, _a, _b, inserted) => {
        if (deletion || (!range.empty && from === range.from && to === range.to)) {
          repairs = markerRepairs(state, from, to, !inserted.length);
        }
      });
      return repairs.length ? [tr, { changes: repairs }] : tr;
    }),
    EditorState.transactionFilter.of(keepHidden),
    EditorState.transactionFilter.of(tr => avoidBarriers(tr, field)),
    EditorState.transactionFilter.of(tr => keepMetadata(tr, field)),
    EditorView.atomicRanges.of(view => view.state.field(field).atomic),
  ],
});

// Source that a table, code fence or divider replaces has no caret position
// of its own. Continue in the direction of travel.
function avoidBarriers(tr, field) {
  if (!tr.selection || tr.isUserEvent("undo") || tr.isUserEvent("redo")) return tr;
  const range = tr.newSelection.main;
  if (!range.empty) return tr;
  if (!tr.docChanged) {
    const settled = outOfDates(tr, settle(tr.startState, range.head, field));
    if (settled !== range.head) return [tr, { selection: EditorSelection.cursor(settled), sequential: true }];
  }
  // Map existing ranges rather than building the next state twice per key.
  let { barriers } = tr.startState.field(field);
  if (tr.docChanged) barriers = barriers.map(b => ({ ...b, from: tr.changes.mapPos(b.from, 1), to: tr.changes.mapPos(b.to, -1) }))
    .filter(b => b.from < b.to);
  const { newDoc } = tr, before = tr.changes.mapPos(tr.startState.selection.main.head);
  let head = range.head;
  for (let hit; (hit = barriers.find(b => b.from <= head && head <= b.to));) {
    const forward = head === range.head ? range.head >= before : head > range.head;
    const next = forward ? hit.to + 1 : hit.from - 1;
    if (next < 0 || next > newDoc.length) {
      // Nothing beyond this edge. Use the other side when there is one.
      const other = forward ? hit.from - 1 : hit.to + 1;
      if (other < 0 || other > newDoc.length || barriers.some(b => b.from <= other && other <= b.to)) return tr;
      head = other;
      break;
    }
    head = next;
  }
  return head === range.head ? tr : [tr, { selection: EditorSelection.cursor(head), sequential: true }];
}

// The caret never rests in front of a list, quote or heading marker, where
// typing would break the structure. A jump to the end of a line lands after a
// link rather than inside its label.
function settle(state, head, field) {
  const { blocks, spans } = state.field(field), line = state.doc.lineAt(head), block = blocks.get(line.from);
  const old = state.selection.main.head, text = block ? line.from + block.raw.length : 0;
  if (block && head < text) return text;
  const link = Math.abs(head - old) > 1 && spans.find(s => s.name === "Link" && s.close.from === head && s.close.to === line.to);
  return link ? link.close.to : head;
}

// Enter inside styled text ends the style on one line and resumes it on the
// next. At either edge the break goes outside the markers.
export function splitSpans(state, pos) {
  const { spans } = state.field(visual);
  let head = pos;
  for (let moved = true; moved;) {
    moved = false;
    for (const { open, close } of spans) {
      if (head === close.from) { head = close.to; moved = true; } else if (head === open.to) { head = open.from; moved = true; }
    }
  }
  const around = spans.filter(s => s.open.to < head && head < s.close.from);
  if (!around.length) return head === pos ? null : { selection: { anchor: head } };
  const line = state.doc.lineAt(head), text = line.text, at = head - line.from;
  const before = /[ \t]*$/.exec(text.slice(0, at))[0], after = /^[ \t]*/.exec(text.slice(at))[0];
  const close = around.toReversed().map(s => state.sliceDoc(s.close.from, s.close.to)).join(""), open = around.map(s => state.sliceDoc(s.open.from, s.open.to)).join("");
  // Both markers go in now; the line break then lands between them.
  return { changes: { from: head - before.length, to: head + after.length, insert: close + before + after + open },
    selection: { anchor: head + close.length } };
}

// Text typed on the blank line beside a table would otherwise become part
// of the table. Keep one blank line between them.
function separateFromTables(tr, field) {
  if (tr.docChanged && (tr.isUserEvent("delete") || tr.isUserEvent("input.paste"))) return keepTableEdges(tr, field);
  if (!tr.docChanged || !tr.isUserEvent("input") || tr.isUserEvent("input.type.compose")) return tr;
  const { doc } = tr.startState, { tables } = tr.startState.field(field);
  if (!tables.length) return tr;
  const extra = [];
  tr.changes.iterChanges((from, to, _a, _b, inserted) => {
    const line = doc.lineAt(from);
    if (from !== to || line.length || !inserted.length || !inserted.line(1).length && inserted.lines === 1) return;
    if (inserted.line(1).length && tables.some(table => table.to === line.from - 1)) extra.push({ from, insert: "\n", before: true });
    if (inserted.line(inserted.lines).length && tables.some(table => table.from === line.to + 1)) extra.push({ from, insert: "\n" });
  });
  if (!extra.length) return tr;
  // Compose in order: the blank line first, then the typed text after it.
  const lead = extra.some(change => change.before) ? 1 : 0, trail = extra.length - lead;
  const changes = [];
  tr.changes.iterChanges((from, to, _a, _b, inserted) =>
    changes.push({ from, to, insert: (lead ? "\n" : "") + inserted.toString() + (trail ? "\n" : "") }));
  const head = tr.newSelection.main.head + lead;
  return { changes, selection: { anchor: head }, scrollIntoView: true, userEvent: "input.type" };
}

// Removing the blank line beside a table would turn the neighbouring text
// into a row. Put back as many line breaks as the edit took away.
function keepTableEdges(tr, field) {
  const { doc } = tr.startState, { newDoc } = tr, changes = [];
  const blank = (text, n) => n < 1 || n > text.lines || !text.line(n).text.trim();
  for (const table of tr.startState.field(field).tables) {
    const from = tr.changes.mapPos(table.from, 1), to = tr.changes.mapPos(table.to, -1);
    if (newDoc.sliceString(from, to) !== doc.sliceString(table.from, table.to)) continue;
    const first = newDoc.lineAt(from), last = newDoc.lineAt(to);
    if (blank(doc, doc.lineAt(table.from).number - 1)) {
      if (first.from < from) changes.push({ from, insert: first.text.slice(0, from - first.from).trim() ? "\n\n" : "" });
      else if (!blank(newDoc, first.number - 1)) changes.push({ from, insert: "\n" });
    }
    if (blank(doc, doc.lineAt(table.to).number + 1)) {
      if (last.to > to) changes.push({ from: to, insert: last.text.slice(to - last.from).trim() ? "\n\n" : "" });
      else if (!blank(newDoc, last.number + 1)) changes.push({ from: to, insert: "\n" });
    }
  }
  return changes.length ? [tr, { changes, sequential: true }] : tr;
}

// Changes the app makes on its own account, such as the id line the core adds, are not held back.
export const trusted = Annotation.define();

// Nothing a person does in the visual editor changes or selects the metadata block: Select All, deleting,
// pasting and moving blocks all stop at its edge.
function keepMetadata(tr, field) {
  const found = tr.startState.field(field, false)?.metadata;
  if (!found || tr.annotation(trusted)) return tr;
  const { body, needsBreak } = found;
  if (tr.docChanged) {
    const changes = [];
    let touched = false, last = body;
    tr.changes.iterChanges((from, to, _a, _b, inserted) => {
      if (from >= body) { changes.push({ from, to, insert: inserted }); last = to; return; }
      touched = true;
      if (to <= body && !(from === to && from === body)) return;
      changes.push({ from: body, to: Math.max(to, body), insert: inserted });
      last = Math.max(to, body);
    });
    const breakNeeded = needsBreak && changes.some(change => change.from === body && change.insert.length);
    if (breakNeeded) { const first = changes.find(change => change.from === body && change.insert.length); first.insert = "\n" + first.insert.toString(); touched = true; }
    if (!touched) return tr;
    const set = ChangeSet.of(changes, tr.startState.doc.length);
    const caret = Math.min(set.mapPos(last, 1), set.newLength);
    return { changes: set, selection: EditorSelection.cursor(caret), effects: tr.effects, annotations: tr.annotations, scrollIntoView: tr.scrollIntoView };
  }
  if (tr.selection && tr.selection.ranges.some(range => range.from < body)) {
    const clamp = pos => Math.max(pos, body);
    return [tr, { selection: EditorSelection.create(tr.selection.ranges.map(range => EditorSelection.range(clamp(range.anchor), clamp(range.head))), tr.selection.mainIndex) }];
  }
  return tr;
}

export function protectedAt(state, pos) {
  return state.field(visual).protectedRanges.some(r => r.from <= pos && pos <= r.to);
}

// Both ends of a selection can cross different pairs, including nested
// emphasis. Collect all stranded partners in original document coordinates.
export function markerRepairs(state, from, to, removing) {
  const { spans } = state.field(visual);
  const extra = [];
  for (const { name, open, close } of spans) {
    // Removing the first or last word may leave a space against a marker,
    // making it literal. Keep that space outside emphasis. Code and link
    // labels are unaffected.
    if (removing && name !== "InlineCode" && name !== "Link" && from >= open.to && to <= close.from) {
      if (to === close.from && from > open.to) {
        const left = state.sliceDoc(open.to, from);
        if (left.trimEnd() !== left) {
          extra.push({ from: open.to + left.trimEnd().length, insert: state.sliceDoc(close.from, close.to) }, close);
        }
      } else if (from === open.to && to < close.from) {
        const right = state.sliceDoc(to, close.from);
        if (right.trimStart() !== right) {
          extra.push(open, { from: close.from - right.trimStart().length, insert: state.sliceDoc(open.from, open.to) });
        }
      }
    }
    const coversOpen = from <= open.from && to >= open.to;
    const coversClose = from <= close.from && to >= close.to;
    const empties = removing && from <= open.to && to >= close.from;
    if (!coversOpen && (coversClose || empties) && from >= open.to) extra.push(open);
    if (!coversClose && (coversOpen || empties) && to <= close.from) extra.push(close);
  }
  return extra;
}

// Cross an invisible delimiter before deleting a grapheme. Remove both
// delimiters together when their entire content disappears. Returns false
// when the key should do nothing, null to continue with the default.
export function boundaryDelete(state, backward) {
  const { spans, blocks, escapes, barriers, mentions } = state.field(visual);
  const range = state.selection.main;
  let { from, to } = range;
  const line = state.doc.lineAt(from);
  if (range.empty) {
    const whole = mentions.find(entry => (backward ? entry.to : entry.from) === from);
    if (whole) return { from: whole.from, to: whole.to };
    const block = blocks.get(line.from);
    if (backward && block && from === line.from + block.raw.length) return removePrefix(line, block);
    if (!backward && block && from === line.from + block.indent.length) {
      from = to = line.from + block.raw.length;
    }
    const edge = backward ? line.from === from && from - 1 : line.to === to && to + 1;
    const barrier = edge !== false && barriers.find(b => b.from <= edge && edge <= b.to);
    if (barrier) {
      if (barrier.kind === "rule") return backward ? { from: barrier.from, to: from } : { from: to, to: barrier.to };
      return false;
    }
    for (const s of spans) {
      if (backward && from === s.close.to) from = to = s.close.from;
      if (!backward && from === s.open.from) from = to = s.open.to;
      if ((backward && from === s.open.to) || (!backward && from === s.close.from)) {
        from = to = backward ? s.open.from : s.close.to;
      }
    }
    const next = line.from + findClusterBreak(line.text, from - line.from, !backward);
    if (next === from) return from === range.from ? null : false;
    if (backward) from = next;
    else to = next;
    // A backslash and the character it makes literal are one visible unit.
    for (const start of escapes) {
      if (backward ? from === start + 1 : from === start) { from = start; to = start + 2; }
    }
  }
  const extra = markerRepairs(state, from, to, true);
  if (extra.length) return [...extra, { from, to }].sort((a, b) => a.from - b.from);
  return from === range.from && to === range.to ? null : { from, to };
}
