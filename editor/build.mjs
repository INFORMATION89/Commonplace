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
const result = await build({ entryPoints: ["src/main.mjs"], bundle: true,
  write: false, minify: true, target: "es2022", legalComments: "inline" });
const script = result.outputFiles[0].text;
const hash = createHash("sha256").update(script).digest("base64");
const licenses = notices.join("\n").replaceAll("&", "&amp;").replaceAll("<", "&lt;");
const html = read("src/index.html").replace("HASH", hash)
  .replace("/*CSS*/", () => read("src/writing.css"))
  .replace("/*JS*/", () => script)
  .replace("</body>", () => "<template id=third-party-notices>" + licenses + "</template></body>");
mkdirSync("dist", { recursive: true });
writeFileSync("dist/index.html", html);
