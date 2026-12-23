import assert from "node:assert/strict";
import { test } from "node:test";
import { answerBody, daysAgo, letterCards, unreadCount, withOpenLetter } from "../../panel/letters.mjs";
import { apply, emptyWorld } from "../../panel/world.mjs";

const letter = (number, more = {}) => ({
  id: `letter-${number}`,
  villager_id: "mira",
  name: "Mira Holt",
  tick: 100 * number,
  why: "thanks",
  text: `Letter ${number}`,
  is_read: false,
  ...more,
});

const arrive = (world, ...entries) => apply(world, { type: "letters", tick: 0, body: { entries } });
const village = () => ({ ...emptyWorld(), tick: 3000, villagers: [{ id: "mira" }] });

test("unread letters come first, and then the newest", () => {
  const world = arrive(village(), letter(1), letter(2, { is_read: true }), letter(3, { is_read: true }), letter(10));
  assert.deepEqual(letterCards(world).map((card) => card.id), ["letter-10", "letter-1", "letter-3", "letter-2"]);
  assert.equal(unreadCount(world), 2);
});

test("a letter that has changed replaces the old one", () => {
  let world = arrive(village(), letter(1), letter(2));
  world = arrive(world, letter(1, { is_read: true, answer: "You're welcome." }));
  assert.equal(world.letters.size, 2);
  const card = letterCards(world).find((one) => one.id === "letter-1");
  assert.equal(card.answer, "You're welcome.");
  assert.equal(card.canAnswer, false, "one line for each letter");
});

test("nobody can answer or talk with somebody who has died, but the letter stays", () => {
  const [card] = letterCards(arrive(village(), letter(1, { villager_id: "hanne", name: "Hanne Fenn" })));
  assert.deepEqual([card.name, card.canAnswer, card.canTalk], ["Hanne Fenn", false, false]);
});

test("one is open at a time, and he can write one line back", () => {
  const world = withOpenLetter(arrive(village(), letter(1), letter(2)), "letter-2");
  assert.deepEqual(letterCards(world).map((card) => card.isOpen), [true, false]);
  assert.deepEqual(answerBody("letter-2", " Thank you. "), { id: "letter-2", do: "answer", text: "Thank you." });
  assert.equal(answerBody("letter-2", "  "), null);
});

test("they count in the village's days", () => {
  assert.deepEqual([0, 1439, 1440, 5000].map(daysAgo), ["today", "today", "a day ago", "3 days ago"]);
});

test("after connecting again the sim sends them all once more", () => {
  const world = apply(arrive(village(), letter(1)), {
    type: "welcome",
    tick: 0,
    body: { world_id: null, time_text: "", speed: null },
  });
  assert.equal(world.letters.size, 0);
});
