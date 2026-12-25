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

// The bundled symbols: path data on a 24 by 24 grid, unmodified from Simple Icons 16.41.0 (see
// assets/licenses/Simple-Icons-CC0.txt). Only brands whose published rules allow linking with their logo are here;
// a site listed above without a symbol keeps the globe. Drawn in plain black or white only.
//
// Left out, checked 2026-12-21 against each owner's published rules (uncertain means left out):
//   gitlab        use of the logo in product interfaces is refused (handbook.gitlab.com trademark guidelines)
//   apple         needs Apple's written licence
//   discord       needs permission; no recolouring
//   google        full-colour G; other use is limited
//   spotify       minimum size 21px, larger than a link glyph
//   youtube       official artwork and a minimum size larger than a link glyph
//   wikipedia     Wikimedia permits its marks in few places; linking from an app is not clearly one
//   instagram     Meta's terms do not clearly cover this use
//   reddit        brand page offers licensing on request only
//   stackoverflow naming our own links is allowed, but Simple Icons 16.41.0 has the retired logo and the rules ask
//                 for the current one (stackoverflow.design/brand/logo), whose file has not been approved for download
//   x, medium, notion  official rules could not be read (access refused or page missing)
//
// Also checked the same day, for addresses not listed above; none is added:
//   mastodon      mark alone only where the brand is already established, with 36px clear space (joinmastodon.org/branding)
//   telegram      free use of its own logo files (telegram.org/tour/screenshots); a one-colour redrawing is not clearly one
//   dropbox       linking with its logo is allowed, but only its own artwork, never recoloured (dropbox.com/branding)
//   twitch        no colour change, and logos on third-party websites are generally not approved (legal.twitch.com)
//   pinterest     badge is for linking your own account, with a call to action
//   npm           other uses need permission (docs.npmjs.com/policies/logos-and-usage)
//   python        unaltered two-colour logo only; a modified one needs approval for commercial use (python.org/psf/trademarks)
//   substack      no colour change; no licence beyond fair use (substack.com/brand)
//   bluesky, vimeo  no published rules found at the addresses tried
export const symbols = Object.freeze({
  github: "M12 .297c-6.63 0-12 5.373-12 12 0 5.303 3.438 9.8 8.205 11.385.6.113.82-.258.82-.577 0-.285-.01-1.04-.015-2.04-3.338.724-4.042-1.61-4.042-1.61C4.422 18.07 3.633 17.7 3.633 17.7c-1.087-.744.084-.729.084-.729 1.205.084 1.838 1.236 1.838 1.236 1.07 1.835 2.809 1.305 3.495.998.108-.776.417-1.305.76-1.605-2.665-.3-5.466-1.332-5.466-5.93 0-1.31.465-2.38 1.235-3.22-.135-.303-.54-1.523.105-3.176 0 0 1.005-.322 3.3 1.23.96-.267 1.98-.399 3-.405 1.02.006 2.04.138 3 .405 2.28-1.552 3.285-1.23 3.285-1.23.645 1.653.24 2.873.12 3.176.765.84 1.23 1.91 1.23 3.22 0 4.61-2.805 5.625-5.475 5.92.42.36.81 1.096.81 2.22 0 1.606-.015 2.896-.015 3.286 0 .315.21.69.825.57C20.565 22.092 24 17.592 24 12.297c0-6.627-5.373-12-12-12",
  figma: "M15.852 8.981h-4.588V0h4.588c2.476 0 4.49 2.014 4.49 4.49s-2.014 4.491-4.49 4.491zM12.735 7.51h3.117c1.665 0 3.019-1.355 3.019-3.019s-1.355-3.019-3.019-3.019h-3.117V7.51zm0 1.471H8.148c-2.476 0-4.49-2.014-4.49-4.49S5.672 0 8.148 0h4.588v8.981zm-4.587-7.51c-1.665 0-3.019 1.355-3.019 3.019s1.354 3.02 3.019 3.02h3.117V1.471H8.148zm4.587 15.019H8.148c-2.476 0-4.49-2.014-4.49-4.49s2.014-4.49 4.49-4.49h4.588v8.98zM8.148 8.981c-1.665 0-3.019 1.355-3.019 3.019s1.355 3.019 3.019 3.019h3.117V8.981H8.148zM8.172 24c-2.489 0-4.515-2.014-4.515-4.49s2.014-4.49 4.49-4.49h4.588v4.441c0 2.503-2.047 4.539-4.563 4.539zm-.024-7.51a3.023 3.023 0 0 0-3.019 3.019c0 1.665 1.365 3.019 3.044 3.019 1.705 0 3.093-1.376 3.093-3.068v-2.97H8.148zm7.704 0h-.098c-2.476 0-4.49-2.014-4.49-4.49s2.014-4.49 4.49-4.49h.098c2.476 0 4.49 2.014 4.49 4.49s-2.014 4.49-4.49 4.49zm-.097-7.509c-1.665 0-3.019 1.355-3.019 3.019s1.355 3.019 3.019 3.019h.098c1.665 0 3.019-1.355 3.019-3.019s-1.355-3.019-3.019-3.019h-.098z",
});
export function symbolOf(address) {
  const path = symbols[siteOf(address)];
  return path ? `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="${path}"/></svg>` : null;
}
