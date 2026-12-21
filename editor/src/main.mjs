import { Writing } from "./editor.mjs";
import { WebHost } from "./controls.mjs";
import { NativeHost } from "./host.mjs";
import { notes, sampleFiles } from "./samples.mjs";

// CodeMirror can import dropped files with FileReader. Only the editor's own
// drop handler accepts files, and only as temporary copies.
for (const name of ["dragover", "drop"]) window.addEventListener(name, event => {
  if (event.dataTransfer?.types.includes("Files") && !event.target.closest?.(".cm-content")) event.preventDefault();
});

const android = typeof __COMMONPLACE_ANDROID__ !== "undefined" && __COMMONPLACE_ANDROID__;
const channel = android ? window.commonplaceAndroid : window.webkit?.messageHandlers?.commonplace;
if (android && !channel) throw Error("Android editor transport unavailable");
const native = !!channel;
const host = native ? new NativeHost(android ? message => channel.postMessage(JSON.stringify(message)) : undefined, { android }) : new WebHost();
const assets = new Map(sampleFiles.map(({ source, type, bytes, image }) =>
  [source, { url: image ? URL.createObjectURL(new Blob([bytes], { type })) : null, size: bytes.byteLength, image, type }]));
// The first drawing happens before the host is attached. It repaints after.
const early = new Proxy(host, { get: (target, name) => {
  const value = target[name];
  return typeof value !== "function" ? value : target.writing ? value.bind(target) : () => {};
} });
// A window whose notes come from the app starts with none; the browser and Android previews keep invented ones.
const library = native && (android || !!window.commonplaceLibrary);
const shown = library ? [] : notes;
// Invented offline site icon for the evaluation notes. A production cache and
// any acquisition of icons remain outside the editor.
const favicons = new Map();
if (!library) {
  const canvas = document.createElement("canvas");
  canvas.width = canvas.height = 16;
  const context = canvas.getContext("2d");
  context.fillStyle = "black"; context.font = "bold 15px sans-serif"; context.fillText("E", 2, 13);
  const encoded = canvas.toDataURL("image/png").split(",")[1];
  const bytes = Uint8Array.from(atob(encoded), char => char.charCodeAt(0));
  favicons.set("https://example.com", URL.createObjectURL(new Blob([bytes], { type: "image/png" })));
}
const writing = new Writing({ parent: document.getElementById("editor"), titleField: document.getElementById("title"), notes: shown, host: early, assets, favicons, library });
if (android) window.commonplace = { call: (name, value) => host.call(name, value) ?? null };
host.attach(writing, shown.map(({ id, title }) => ({ id, title })));
if (native && !library) for (const file of sampleFiles) host.stored(file);
if (native && !android) window.commonplace = { call: (name, value) => host.call(name, value) ?? null };
else if (!native) window.commonplace = { back: () => host.back() };
if (!android && !matchMedia("(any-pointer: coarse)").matches) writing.view.focus();
writing.publish();
