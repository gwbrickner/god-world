// The news and the history, as the News screen shows them: newest first.

import { capitalize } from "./format.mjs";

const HISTORY_ICONS = { birth: "sprout", wedding: "heart", death: "candle", first: "hammer", made: "star" };

/** What happened today, and then the days' news, newest first, as { key, date, text }. */
export function newsItems(world) {
  const days = [...world.news].reverse().map((entry) => ({ key: `${entry.tick}`, date: capitalize(entry.date), text: entry.text }));
  if (world.today.length === 0) return days;
  const lines = [...world.today].reverse().map((one) => one.text);
  return [{ key: "today", date: "Today", text: lines.join("\n") }, ...days];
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
