import { commands, byId } from "./commands.mjs";

// Bindings use CodeMirror's names: Mod is Command on Apple platforms and
// Control elsewhere. One canonical order makes comparison reliable.
const order = ["Mod", "Ctrl", "Cmd", "Alt", "Shift"];
export function canonical(key, apple) {
  const parts = key.split(/-(?!$)/);
  const base = parts.pop();
  const held = new Set(parts.map(part => part === "Meta" ? "Cmd" : part)
    .map(part => part === (apple ? "Cmd" : "Ctrl") ? "Mod" : part));
  return [...order.filter(part => held.has(part)), base.length === 1 ? base.toLowerCase() : base].join("-");
}

// Reserved by the system or by standard text editing. Commonplace never
// offers to take these, so clipboard, window and accessibility keys stay put.
const reserved = {
  apple: ["Mod-q", "Mod-w", "Mod-h", "Mod-m", "Mod-Alt-h", "Mod-n", "Mod-o", "Mod-s", "Mod-p", "Mod-,", "Mod-`", "Mod-Tab", "Mod- ",
    "Mod-Alt-Escape", "Mod-Shift-3", "Mod-Shift-4", "Mod-Shift-5", "Mod-Ctrl-f", "Mod-Ctrl-q", "Mod-Alt-d", "Mod-;", "Mod-Shift-;"],
  other: ["Alt-F4", "Alt-Tab", "Alt- ", "Mod-w", "Mod-n", "Mod-o", "Mod-s", "Mod-p", "Mod-Escape", "Mod-Alt-Delete"],
  both: ["Mod-a", "Mod-c", "Mod-x", "Mod-v", "Enter", "Tab", "Shift-Tab", "Escape", "Backspace", "Delete"],
};
const navigation = /(^|-)(Arrow(Left|Right|Up|Down)|Home|End|PageUp|PageDown)$/;

export class Bindings {
  constructor(apple) {
    this.apple = apple;
    this.custom = new Map(); // id -> canonical key, or null when cleared
  }
  default(id) {
    const key = byId.get(id)?.keys[this.apple ? 0 : 1];
    return key ? canonical(key, this.apple) : null;
  }
  get(id) { return this.custom.has(id) ? this.custom.get(id) : this.default(id); }
  owner(key, except) {
    return commands.find(command => command.id !== except && this.get(command.id) === key)?.id ?? null;
  }
  // Report a problem without changing anything.
  check(id, key) {
    const value = canonical(key, this.apple);
    const plain = !/^(Mod|Ctrl|Cmd|Alt)-/.test(value) && !/^(Shift-)?F\d+$/.test(value);
    if (plain) return { key: value, problem: "plain" };
    // Option alone types characters on Apple keyboards.
    if (this.apple && /^Alt-(Shift-)?.$/u.test(value)) return { key: value, problem: "typing" };
    const standard = navigation.test(value) && value !== this.default(id);
    if (standard || reserved.both.includes(value) || reserved[this.apple ? "apple" : "other"].includes(value))
      return { key: value, problem: "reserved" };
    const other = this.owner(value, id);
    return other ? { key: value, problem: "conflict", other } : { key: value, problem: null };
  }
  // Replacing a conflict clears the other command in the same step.
  assign(id, key, replace = false) {
    if (!byId.has(id)) return { problem: "unknown" };
    const result = this.check(id, key);
    if (result.problem && !(result.problem === "conflict" && replace)) return result;
    if (result.other) this.set(result.other, null);
    this.set(id, result.key);
    return { ...result, problem: null };
  }
  set(id, key) {
    if (key === this.default(id)) this.custom.delete(id);
    else this.custom.set(id, key);
  }
  clear(id) { this.set(id, null); }
  // A default may meanwhile belong to another command; report that instead
  // of silently creating two owners.
  reset(id, replace = false) {
    const key = this.default(id);
    if (!key) { this.custom.delete(id); return { problem: null }; }
    return this.assign(id, key, replace);
  }
  resetAll() { this.custom.clear(); }
  label(id) { return display(this.get(id), this.apple); }
}

const glyphs = { Mod: "⌘", Ctrl: "⌃", Cmd: "⌘", Alt: "⌥", Shift: "⇧" };
const names = { ArrowUp: "↑", ArrowDown: "↓", ArrowLeft: "←", ArrowRight: "→", Enter: "↩", Backspace: "⌫", Escape: "⎋" };
export function display(key, apple) {
  if (!key) return "";
  const parts = key.split(/-(?!$)/), base = parts.pop();
  const name = names[base] ?? base.toUpperCase();
  if (!apple) return [...parts.map(part => part === "Mod" ? "Ctrl" : part), name].join("+");
  return ["Ctrl", "Alt", "Shift", "Mod", "Cmd"].filter(part => parts.includes(part)).map(part => glyphs[part]).join("") + name;
}
