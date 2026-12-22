import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { historyItems, newsItems } from "../../panel/chronicle.mjs";
import { apply, emptyWorld } from "../../panel/world.mjs";

function example(name) {
  return JSON.parse(readFileSync(new URL(`../contracts/client/examples/${name}.json`, import.meta.url), "utf8"));
}

const ICONS = readFileSync(new URL("../../panel/icons.svg", import.meta.url), "utf8");

const entry = (tick, text, kind = "birth") => ({ tick, date: "spring day 2, year 1", kind, text, villager_ids: [] });

test("both come newest first, with the date", () => {
  const world = [example("welcome"), example("history"), example("news")].reduce(apply, emptyWorld());
  const history = historyItems(world);
  assert.deepEqual(
    history.map((item) => item.text),
    ["Wren Ashby and Col Marsh were married", "The first storehouse was finished by the forest"],
  );
  assert.equal(history[0].date, "Spring day 3, year 1");
  assert.deepEqual(newsItems(world).map((item) => item.text), [example("news").body.entries[0].text]);
});

test("new entries are added, and a welcome starts over", () => {
  const more = (type, entries) => ({ type, tick: 1, body: { entries } });
  let world = [example("welcome"), more("history", [entry(1, "one")]), more("history", [entry(2, "two")])].reduce(
    apply,
    emptyWorld(),
  );
  assert.deepEqual(historyItems(world).map((item) => item.text), ["two", "one"]);
  world = apply(world, example("welcome"));
  assert.deepEqual([historyItems(world), newsItems(world)], [[], []], "the sim sends everything again");
});

test("every kind in the history has an icon that's drawn", () => {
  for (const kind of ["birth", "wedding", "death", "first", "made"]) {
    const world = apply(emptyWorld(), { type: "history", tick: 1, body: { entries: [entry(1, "x", kind)] } });
    const { icon } = historyItems(world)[0];
    assert.ok(ICONS.includes(`<symbol id="${icon}"`), `${kind}: ${icon}`);
  }
});
