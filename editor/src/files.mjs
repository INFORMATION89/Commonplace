import { assets as limits } from "./config.mjs";

// Why a file is not accepted, in words a person can act on, or null.
export function refusal(name, size) {
  const extension = /\.([^.]+)$/.exec(name.replace(/[. ]+$/, ""))?.[1].toLowerCase();
  if (!extension || !limits.extensions.includes(extension))
    return `“${name}” was not added: only pictures, documents, audio, video and archives can be attached.`;
  if (size > limits.maxBytes) return `“${name}” was not added: it is larger than ${limits.maxBytes / 1024 / 1024} MB.`;
  return null;
}

// The name of the stored copy: safe on every desktop system. The label in the
// note keeps the person's own name.
export function managedName(name) {
  let clean = name.normalize("NFC").replace(/[\u0000-\u001f\u007f-\u009f\u061c\u200e\u200f\u202a-\u202e\u2066-\u2069]/g, "")
    .replace(/[/\\:*?"<>|]/g, "-").replace(/^\.+/, "").replace(/[. ]+$/, "");
  if (/^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\.|$)/i.test(clean)) clean = "_" + clean;
  if (clean.length > limits.maxName) {
    const extension = /\.[^.]{1,10}$/.exec(clean)?.[0] ?? "";
    clean = [...clean.slice(0, limits.maxName - extension.length)].join("").replace(/[\ud800-\udbff]$/, "") + extension;
  }
  return clean || "file";
}

// Whether the browser can draw this picture at all.
export async function decodes(file) {
  const url = URL.createObjectURL(file), image = new Image();
  image.src = url;
  try { await image.decode(); return true; } catch { return false; } finally { URL.revokeObjectURL(url); }
}

// The library path a link points at: percent-decoded, without the "../" that climbs out of a note's folder, and only
// if it is inside `folder` (such as "attachments/"). Web addresses, absolute paths and anything with "." or ".." inside are not.
export function attachmentPath(source, folder) {
  let path;
  try { path = decodeURIComponent(source); } catch { return null; }
  if (/^[a-z][a-z0-9+.-]*:/i.test(path) || path.startsWith("/") || path.includes("\\") || path.includes("\0")) return null;
  const parts = path.split("/");
  while (parts[0] === ".." || parts[0] === ".") parts.shift();
  if (parts.length < 2 || parts.some(part => part === "" || part === "." || part === "..")) return null;
  const joined = parts.join("/");
  return joined.slice(0, folder.length).toLowerCase() === folder.toLowerCase() ? joined : null;
}
