import { Writing } from "./editor.mjs";
import { WebHost } from "./controls.mjs";
import { NativeHost } from "./host.mjs";
import { notes, sampleFiles } from "./samples.mjs";

// CodeMirror can import dropped files with FileReader. Only the editor's own
// drop handler accepts files, and only as temporary copies.
for (const name of ["dragover", "drop"]) window.addEventListener(name, event => {
  if (event.dataTransfer?.types.includes("Files") && !event.target.closest?.(".cm-content")) event.preventDefault();
});

const native = !!window.webkit?.messageHandlers?.commonplace;
const host = native ? new NativeHost() : new WebHost();
const assets = new Map(sampleFiles.map(({ source, type, bytes, image }) =>
  [source, { url: image ? URL.createObjectURL(new Blob([bytes], { type })) : null, size: bytes.byteLength, image, type }]));
// The first drawing happens before the host is attached. It repaints after.
const early = new Proxy(host, { get: (target, name) => {
  const value = target[name];
  return typeof value !== "function" ? value : target.writing ? value.bind(target) : () => {};
} });
// A window whose notes come from the app starts with none; the browser and Android previews keep invented ones.
const library = native && !!window.commonplaceLibrary;
const shown = library ? [] : notes;
const writing = new Writing({ parent: document.getElementById("editor"), titleField: document.getElementById("title"), notes: shown, host: early, assets, library });
host.attach(writing, shown.map(({ id, title }) => ({ id, title })));
if (native && !library) for (const file of sampleFiles) host.stored(file);
if (native) window.commonplace = { call: (name, value) => host.call(name, value) ?? null };
else window.commonplace = { back: () => host.back() };
if (!matchMedia("(any-pointer: coarse)").matches) writing.view.focus();
writing.publish();
