// Letters from villagers (#333), as the panel keeps and shows them.

export function noLetters() {
  return { letters: new Map(), openLetter: null };
}

/** After a `letters` message: all of them after connecting, then each that's new or has changed. */
export function withLetters(world, entries) {
  return { ...world, letters: new Map([...world.letters, ...entries.map((letter) => [letter.id, letter])]) };
}

export function withOpenLetter(world, id) {
  return { ...world, openLetter: id };
}

export function unreadCount(world) {
  return [...world.letters.values()].filter((letter) => !letter.is_read).length;
}

/** Unread ones first, and then the newest first. */
export function letterCards(world) {
  const number = (letter) => Number(letter.id.split("-")[1]);
  const alive = new Set((world.villagers ?? []).map((villager) => villager.id));
  return [...world.letters.values()]
    .sort((a, b) => a.is_read - b.is_read || number(b) - number(a))
    .map((letter) => ({
      id: letter.id,
      villagerId: letter.villager_id,
      name: letter.name,
      text: letter.text,
      isRead: letter.is_read,
      isOpen: world.openLetter === letter.id,
      answer: letter.answer ?? null,
      canAnswer: letter.answer === undefined && alive.has(letter.villager_id),
      canTalk: alive.has(letter.villager_id),
      when: daysAgo(world.tick - letter.tick),
    }));
}

/** In the village's days, since that's how they count. */
export function daysAgo(ticks) {
  const days = Math.max(0, Math.floor(ticks / 1440));
  if (days === 0) return "today";
  return days === 1 ? "a day ago" : `${days} days ago`;
}

/** What to send for a line back, or null without one. */
export function answerBody(id, text) {
  const line = text.trim().slice(0, 240);
  return line === "" ? null : { id, do: "answer", text: line };
}
