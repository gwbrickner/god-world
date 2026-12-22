// What the village knows and is learning, for the Knowledge screen.

/** "The Medieval age", or "" while an older world doesn't say. */
export function eraTitle(world) {
  return world.era === null ? "" : `The ${world.era.label} age`;
}

/** For the sign at the top: the age, or that they're celebrating a new one. */
export function eraSign(world) {
  if (world.era === null) return "";
  return world.festivalUntil === null ? eraTitle(world) : `They celebrate a new age: the ${world.era.label}`;
}

/** How far it is to the next age, for example "3 of 8 key skills known". "" when nothing more is asked of them. */
export function eraLine(world) {
  const key = world.techs.key;
  if (key === undefined || key.all === 0) return "";
  if (key.known >= key.all) return "They know all it takes. A new age is about to begin.";
  return `${key.known} of ${key.all} key skills known. With all of them, a new age begins.`;
}

/** What they're learning, closest to done first, as { id, title, isKey, share, percent, line, unlocks }. */
export function learning(world) {
  return world.techs.learnable
    .map((tech) => {
      const share = Math.min(Math.max(tech.progress / tech.cost, 0), 1);
      return { ...about(tech), share, percent: `${Math.floor(share * 100)}%` };
    })
    .sort((a, b) => b.share - a.share || a.title.localeCompare(b.title));
}

/** What they know, the newest first. */
export function known(world) {
  return world.techs.known.map(about).reverse();
}

function about(tech) {
  return {
    id: tech.id,
    title: tech.label.charAt(0).toUpperCase() + tech.label.slice(1),
    isKey: tech.key === true,
    line: tech.line ?? "",
    unlocks: tech.unlocks ?? [],
  };
}
