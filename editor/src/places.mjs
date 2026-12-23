import { MapMode } from "@codemirror/state";

// The app answers with positions it was handed earlier (a link form, a right-click or size menu), and the text may
// have changed since: a note's first save adds its header above everything. Each place is followed until it is used.
export class Places {
  held = new Map();
  // `at` is the number the app was given; `from` and `to` are the text it stands for.
  // `draft` is what the app was told about the place, so its answer is read as it was asked.
  hold(kind, at, from, to, doc, draft) {
    this.held.delete(kind);
    this.held.set(kind, { at, from, to, words: doc.sliceString(from, to), draft });
  }
  changed(changes) {
    for (const place of this.held.values()) {
      if (place.from === null) continue;
      const from = changes.mapPos(place.from, 1, MapMode.TrackDel);
      const to = place.from === place.to ? from : changes.mapPos(place.to, -1, MapMode.TrackDel);
      place.from = from === null || to === null || from > to ? null : from;
      place.to = to;
    }
  }
  // Another document is shown: every place is in the one left behind.
  leave() { for (const place of this.held.values()) place.from = null; }
  // Undefined when `at` was never handed out, null when its text is gone or reads differently.
  find(kinds, at, doc) {
    const place = [...this.held].reverse().find(([kind, place]) => kinds.includes(kind) && place.at === at)?.[1];
    if (!place) return undefined;
    return place.from !== null && doc.sliceString(place.from, place.to) === place.words ? { from: place.from, to: place.to, draft: place.draft } : null;
  }
}
