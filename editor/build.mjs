import { build } from "esbuild";
import { createHash } from "node:crypto";
import { readFileSync, writeFileSync, mkdirSync, readdirSync } from "node:fs";

const read = path => readFileSync(path, "utf8");
const packages = JSON.parse(read("package-lock.json")).packages;
const notices = [];
for (const [path, info] of Object.entries(packages)) {
  if (!path) continue;
  if (info.license !== "MIT" || !info.integrity?.startsWith("sha512-") ||
      !info.resolved.startsWith("https://registry.npmjs.org/")) throw Error("Review " + path);
  if (path.startsWith("node_modules/@esbuild/")) continue; // platform binaries, build only
  const file = readdirSync(path).find(name => /^license(\.md)?$/i.test(name));
  notices.push(path.slice("node_modules/".length) + " " + info.version + "\n" + read(path + "/" + file));
}
// Keep a reviewable copy in Git and reject drift after a lockfile update.
const noticeFile = "THIRD_PARTY_NOTICES.txt";
const noticeText = notices.join("\n").replace(/[ \t]+$/gm, "").trimEnd() + "\n";
if (process.argv.includes("--write-notices")) writeFileSync(noticeFile, noticeText);
if (read(noticeFile).replaceAll("\r\n", "\n") !== noticeText) {
  throw Error("Review package licenses and refresh " + noticeFile);
}
const android = process.argv.includes("--android");
const result = await build({ entryPoints: ["src/main.mjs"], bundle: true,
  define: { __COMMONPLACE_ANDROID__: JSON.stringify(android) },
  write: false, minify: true, target: "es2022", legalComments: "inline" });
const script = result.outputFiles[0].text;
const hash = createHash("sha256").update(script).digest("base64");
const assetNotices = readdirSync("assets/licenses").sort().map(file => file.replace(".txt", "") + "\n" + read("assets/licenses/" + file)).join("\n");
const licenses = (noticeText + "\n" + assetNotices).replaceAll("&", "&amp;").replaceAll("<", "&lt;");
// Unmodified official font files, checked against the committed digests.
const fontSums = new Map(read("assets/fonts/SHA256SUMS").trim().split("\n").map(line => line.split(/\s+/).reverse()));
const face = (family, file, weight, style = "normal") => {
  const bytes = readFileSync("assets/fonts/" + file);
  if (createHash("sha256").update(bytes).digest("hex") !== fontSums.get(file)) throw Error("Unexpected font file " + file);
  return `@font-face{font-family:"${family}";font-weight:${weight};font-style:${style};font-display:block;src:url(data:font/woff2;base64,${bytes.toString("base64")}) format("woff2")}`;
};
const plex = name => [["Regular", 400], ["Italic", 400, "italic"], ["SemiBold", "600 700"], ["SemiBoldItalic", "600 700", "italic"]]
  .map(([cut, weight, style]) => face("IBM Plex " + name, `IBMPlex${name}-${cut}.woff2`, weight, style));
const fonts = [
  face("Source Sans 3", "SourceSans3VF-Upright.otf.woff2", "200 900"), face("Source Sans 3", "SourceSans3VF-Italic.otf.woff2", "200 900", "italic"),
  face("Source Serif 4", "SourceSerif4Variable-Roman.otf.woff2", "200 900"), face("Source Serif 4", "SourceSerif4Variable-Italic.otf.woff2", "200 900", "italic"),
  ...["Sans", "Serif", "Mono"].flatMap(plex),
  // The Everyday family, at its normal width. Android's Everyday does not use it yet.
  ...(android ? [] : [["Regular", "400 500"], ["Bold", "600 700"], ["ExtraBold", "800 900"]].flatMap(([cut, weight]) => [
    face("Archivo", `Archivo-${cut}.woff2`, weight), face("Archivo", `Archivo-${cut === "Regular" ? "" : cut}Italic.woff2`, weight, "italic")])),
].join("");
const html = read("src/index.html").replace("HASH", hash)
  .replace("/*CSS*/", () => fonts + read("src/writing.css"))
  .replace("/*JS*/", () => script)
  .replace("</body>", () => "<template id=third-party-notices>" + licenses + "</template></body>");
const out = android ? process.argv[process.argv.indexOf("--android") + 1] : "dist";
if (!out) throw Error("Missing Android asset directory");
mkdirSync(out, { recursive: true });
writeFileSync(out + "/index.html", html);
