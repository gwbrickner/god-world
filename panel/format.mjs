// The sim's words, made ready to show.

const SEASON_ICONS = { spring: "sprout", summer: "sun", autumn: "leaf", winter: "snowflake" };
const JOB_ICONS = {
  builder: "hammer",
  farmer: "wheat",
  fisher: "fish",
  gatherer: "basket",
  healer: "heart",
  scholar: "book",
  "stone cutter": "pick",
  toolmaker: "anvil",
  woodcutter: "axe",
};
const SPEEDS = { idle: "Idle", normal: "Normal speed", fast: "Fast-forward" };

export function capitalize(text) {
  return text.charAt(0).toUpperCase() + text.slice(1);
}

/** "spring day 2, year 1, 06:01" as { clock, date }. The panel knows no calendar, so
 * a text that looks different is shown whole, as the date. */
export function splitTime(text) {
  const [, date, clock] = /^(.+), (\d{1,2}:\d{2})$/.exec(text) ?? [null, text, ""];
  return { clock, date: capitalize(date) };
}

/** The icon for the season in a time text, or null. */
export function seasonIcon(text) {
  return SEASON_ICONS[text.split(" ")[0]] ?? null;
}

export function jobIcon(job) {
  return JOB_ICONS[job] ?? "person";
}

/** For example "Fast-forward until spring day 3, year 1, 06:00", as on the PC client.
 * `requested` is the mode that was asked for and isn't there yet, or null. */
export function speedText(speed, tick, requested = null) {
  if (speed === null) return "";
  if (requested !== null) return `${speedText(speed, tick)} (${SPEEDS[requested].toLowerCase()} requested…)`;
  const line = SPEEDS[speed.mode] ?? capitalize(speed.mode);
  if (speed.until_tick === null) return line;
  const until = speed.until_text ?? `${Math.max(speed.until_tick - tick, 0)} game minutes from now`;
  return `${line} until ${until}`;
}

const HEALTH = { ill: "Very ill", starving: "Sick from hunger" };
const CAUSES = { old_age: "old age", hunger: "hunger", sickness: "sickness", struck: "lightning" };

/** What shows on a card for someone who isn't well, or "" for someone who is. */
export function healthText(health) {
  return health === null ? "" : (HEALTH[health] ?? capitalize(health));
}

/** For example "Died of old age at 74". */
export function deathText(cause, age) {
  return `Died of ${CAUSES[cause] ?? cause} at ${Math.floor(age)}`;
}

export function villagerCount(count) {
  return count === 1 ? "1 villager" : `${count} villagers`;
}
