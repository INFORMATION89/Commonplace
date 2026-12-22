// Which bundled monochrome symbol a web address gets. Plain data, shared by every app.
// Hosts are listed one by one: there is no suffix matching, so look-alike and
// user-hosted addresses keep the globe. A leading "www." is ignored.
export const sites = Object.freeze({
  github: ["github.com", "gist.github.com"],
  gitlab: ["gitlab.com"],
  youtube: ["youtube.com", "m.youtube.com", "music.youtube.com", "youtu.be"],
  apple: ["apple.com", "apps.apple.com", "developer.apple.com", "music.apple.com", "support.apple.com"],
  google: ["google.com", "docs.google.com", "drive.google.com", "maps.google.com", "scholar.google.com"],
  wikipedia: ["wikipedia.org", "en.wikipedia.org", "en.m.wikipedia.org", "ar.wikipedia.org", "de.wikipedia.org", "es.wikipedia.org", "fr.wikipedia.org", "ja.wikipedia.org", "zh.wikipedia.org"],
  reddit: ["reddit.com", "old.reddit.com"],
  instagram: ["instagram.com"],
  x: ["x.com", "twitter.com"],
  discord: ["discord.com", "discord.gg"],
  figma: ["figma.com"],
  notion: ["notion.so", "notion.com"],
  spotify: ["spotify.com", "open.spotify.com"],
  medium: ["medium.com"],
  stackoverflow: ["stackoverflow.com"],
});
const hosts = new Map(Object.entries(sites).flatMap(([site, list]) => list.map(host => [host, site])));
// The site an address leads to, judged by its destination only, or null.
export function siteOf(address) {
  try {
    const url = new URL(address);
    if (!/^https?:$/.test(url.protocol) || url.username || url.password) return null;
    return hosts.get(url.hostname.replace(/\.$/, "").replace(/^www\./, "")) ?? null;
  } catch { return null; }
}
