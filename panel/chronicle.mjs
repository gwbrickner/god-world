// The news and the history, as the News screen shows them: newest first.

import { capitalize } from "./format.mjs";

const HISTORY_ICONS = { birth: "sprout", wedding: "heart", death: "candle", first: "hammer", made: "star" };

/** The days' news, newest first, as { key, date, text }. */
export function newsItems(world) {
  return [...world.news].reverse().map((entry) => ({ key: `${entry.tick}`, date: capitalize(entry.date), text: entry.text }));
}

/** What the village keeps for good, newest first, as { key, date, text, icon }. */
export function historyItems(world) {
  return world.history
    .map((entry, index) => ({
      key: `${index}`,
      date: capitalize(entry.date),
      text: entry.text,
      icon: HISTORY_ICONS[entry.kind] ?? "star",
    }))
    .reverse();
}
