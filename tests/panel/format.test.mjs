import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import { test } from "node:test";
import { deathText, healthText, jobIcon, seasonIcon, speedText, splitTime, villagerCount } from "../../panel/format.mjs";

const read = (path) => readFileSync(new URL(`../../${path}`, import.meta.url), "utf8");
const icons = read("panel/icons.svg");

test("the time is split into a clock and a date", () => {
  assert.deepEqual(splitTime("spring day 2, year 1, 06:01"), { clock: "06:01", date: "Spring day 2, year 1" });
  assert.deepEqual(splitTime("the long night"), { clock: "", date: "The long night" });
});

test("the speed reads as on the PC client", () => {
  assert.equal(speedText(null, 0), "");
  assert.equal(speedText({ mode: "normal", until_tick: null }, 0), "Normal speed");
  const until = { mode: "fast", until_tick: 90 };
  assert.equal(speedText({ ...until, until_text: "spring day 3" }, 60), "Fast-forward until spring day 3");
  assert.equal(speedText(until, 60), "Fast-forward until 30 game minutes from now");
  assert.equal(speedText({ mode: "normal", until_tick: null }, 0, "fast"), "Normal speed (fast-forward requested…)");
});

test("every season and job in content/ has its own icon", () => {
  const seasons = JSON.parse(read("content/config/world.json")).season_names;
  const jobs = readdirSync(new URL("../../content/jobs/", import.meta.url)).map(
    (file) => JSON.parse(read(`content/jobs/${file}`)).label,
  );
  const found = [...seasons.map((name) => seasonIcon(`${name} day 1`)), ...jobs.map(jobIcon)];
  for (const icon of found) assert.ok(icons.includes(`id="${icon}"`), icon);
  assert.equal(new Set(found).size, seasons.length + jobs.length);
});

test("a new job or season still shows", () => {
  assert.equal(jobIcon("scholar"), "person");
  assert.ok(icons.includes('id="person"'));
  assert.equal(seasonIcon("the long night"), null);
});

test("one villager isn't several", () => {
  assert.deepEqual([0, 1, 8].map(villagerCount), ["0 villagers", "1 villager", "8 villagers"]);
});

test("what shows for someone who isn't well, and for the dead", () => {
  assert.equal(healthText(null), "");
  assert.equal(healthText("ill"), "Very ill");
  assert.equal(healthText("starving"), "Sick from hunger");
  assert.equal(deathText({ cause: "hunger", age: 41.75 }), "Died of hunger at 41");
});
