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

test("today comes first, until its news is written", () => {
  const news = (entries, today) => ({ type: "news", tick: 1, body: { entries, today } });
  let world = [example("welcome"), news([entry(1, "yesterday")], [{ tick: 2, text: "one" }])].reduce(apply, emptyWorld());
  world = apply(world, news([], [{ tick: 2, text: "one" }, { tick: 3, text: "two" }]));
  assert.deepEqual(newsItems(world).map((item) => [item.date, item.text]), [
    ["Today", "two\none"],
    ["Spring day 2, year 1", "yesterday"],
  ]);
  world = apply(world, news([entry(4, "the day's news")], []));
  assert.deepEqual(newsItems(world).map((item) => item.text), ["the day's news", "yesterday"]);
  assert.deepEqual(newsItems(apply(world, { type: "news", tick: 5, body: { entries: [] } })).length, 2, "an older sim");
});

test("every kind in the history has an icon that's drawn", () => {
  for (const kind of ["birth", "wedding", "death", "first", "made"]) {
    const world = apply(emptyWorld(), { type: "history", tick: 1, body: { entries: [entry(1, "x", kind)] } });
    const { icon } = historyItems(world)[0];
    assert.ok(ICONS.includes(`<symbol id="${icon}"`), `${kind}: ${icon}`);
  }
});
