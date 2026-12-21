import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { apply, cards, emptyWorld, withoutRecap } from "../../panel/world.mjs";

function example(name) {
  return JSON.parse(readFileSync(new URL(`../contracts/client/examples/${name}.json`, import.meta.url), "utf8"));
}

function after(...messages) {
  return messages.reduce(apply, emptyWorld());
}

const villager = (id, more) => ({ id, x: 0, z: 0, place: null, activity: "idle", needs: {}, ...more });
const snapshot = (tick, villagers) => ({
  type: "snapshot",
  tick,
  body: { time_text: "t", speed: { mode: "normal", until_tick: null }, villagers },
});

test("the first messages fill in the time, the speed and the cards", () => {
  const start = after(example("welcome"));
  assert.equal(start.timeText, "spring day 2, year 1, 06:01");
  assert.equal(start.speed.mode, "normal");
  assert.equal(cards(start), null, "nobody yet, which isn't the same as an empty village");
  const world = after(example("welcome"), example("world_static"), example("snapshot"));
  assert.equal(world.tick, example("snapshot").tick);
  const names = cards(world).map((card) => card.name);
  assert.ok(names.includes("Mira Holt"), names.join());
});

test("a card has the job, or none for a child or an elder", () => {
  const world = after(
    example("world_static"),
    snapshot(1, [villager("mira", { job: "builder", activity: "sleeping" }), villager("tom")]),
  );
  assert.deepEqual(cards(world), [
    { id: "mira", name: "Mira Holt", family: 0, activity: "sleeping", job: "builder", health: null },
    { id: "tom", name: "Tom Holt", family: 0, activity: "idle", job: null, health: null },
  ]);
});

test("a new snapshot replaces the old one, so whoever left is gone", () => {
  const world = after(example("world_static"), snapshot(1, [villager("mira"), villager("tom")]), snapshot(2, [villager("tom")]));
  assert.deepEqual(cards(world).map((card) => card.id), ["tom"]);
});

test("a restart keeps the same world's villagers, but not another world's", () => {
  const known = after(example("welcome"), example("world_static"), snapshot(1, [villager("tom")]));
  assert.equal(cards(apply(known, example("welcome"))).length, 1);
  const other = example("welcome");
  other.body.world_id = "another";
  assert.equal(cards(apply(known, other)), null);
});

test("messages for other screens change nothing", () => {
  const world = after(example("welcome"));
  assert.equal(apply(world, example("villager_detail")), world);
});

test("a card says when someone isn't well, and an empty village says so", () => {
  const world = after(
    example("world_static"),
    snapshot(1, [villager("mira", { health: "ill" }), villager("tom")]),
  );
  assert.deepEqual(cards(world).map((card) => card.health), ["ill", null]);
  assert.equal(world.villageEmpty, false);
  assert.equal(after(example("snapshot_empty")).villageEmpty, true);
});

test("a recap stays until it's closed, also when the link comes back", () => {
  const { text } = example("recap").body;
  assert.equal(emptyWorld().recap, null);
  const world = after(example("welcome"), example("recap"), example("snapshot"), example("welcome"));
  assert.equal(world.recap, text);
  assert.equal(withoutRecap(world).recap, null);
  const other = example("welcome");
  other.body.world_id = "another";
  assert.equal(apply(world, other).recap, null, "it was about another world");
});
