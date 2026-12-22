import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import {
  MAX_ZOOM,
  WHOLE,
  cardFor,
  dotRadius,
  dots,
  hit,
  moved,
  shapes,
  spaced,
  toWorld,
  viewBox,
  zoomed,
} from "../../panel/map.mjs";
import { apply, emptyWorld } from "../../panel/world.mjs";

function example(name) {
  return JSON.parse(readFileSync(new URL(`../contracts/client/examples/${name}.json`, import.meta.url), "utf8"));
}

const RADIUS = 60; // so the whole map is 130 meters wide
const BOX = { left: 10, top: 200, width: 260, height: 260 };
const start = example("world_static");
const world = [start, example("snapshot_building")].reduce(apply, emptyWorld());

const near = (got, wanted) => {
  for (const [key, value] of Object.entries(wanted)) assert.ok(Math.abs(got[key] - value) < 1e-9, `${key}: ${got[key]}`);
};

test("the whole island shows at first, with some sea around it", () => {
  assert.equal(viewBox(WHOLE, RADIUS), "-65 -65 130 130");
  assert.equal(viewBox({ x: 10, z: -5, zoom: 2 }, RADIUS), "-22.5 -37.5 65 65");
});

test("a point on the page is a spot in the world", () => {
  near(toWorld({ x: 140, y: 330 }, BOX, WHOLE, RADIUS), { x: 0, z: 0 });
  near(toWorld({ x: 10, y: 460 }, BOX, WHOLE, RADIUS), { x: -65, z: 65 });
  near(toWorld({ x: 270, y: 330 }, BOX, { x: 10, z: -5, zoom: 2 }, RADIUS), { x: 42.5, z: -5 });
});

test("zooming keeps the spot between the fingers where it is", () => {
  const point = { x: 100, y: 350 };
  const at = toWorld(point, BOX, WHOLE, RADIUS);
  near(toWorld(point, BOX, zoomed(WHOLE, 2.5, at, RADIUS), RADIUS), at);
});

test("the map stops at its edges, and at the smallest and largest zoom", () => {
  assert.deepEqual(zoomed(WHOLE, 0.5, { x: 40, z: 0 }, RADIUS), WHOLE);
  assert.equal(zoomed(WHOLE, 100, WHOLE, RADIUS).zoom, MAX_ZOOM);
  near(moved(WHOLE, 30, 30, RADIUS), { x: 0, z: 0 });
  near(moved({ x: 0, z: 0, zoom: 2 }, 500, -10, RADIUS), { x: 32.5, z: -10 });
});

test("houses, buildings, spots and sites each have their own look", () => {
  const place = (id, more) => ({ id, label: "the thing", x: 0, z: 0, radius: 2, provides: [], ...more });
  const body = {
    ...start.body,
    places: [
      place("home", { provides: ["sleep"] }),
      place("store", { provides: ["eat"] }),
      place("shop", { building: "workshop", w: 5, d: 4 }),
      place("clay_pit"),
      place("well"),
    ],
  };
  const list = shapes([{ ...start, body }, example("snapshot_building")].reduce(apply, emptyWorld()));
  assert.deepEqual(list.map((shape) => shape.look), ["house", "building", "building", "spot", "other", "site"]);
  assert.equal(list[0].label, "The thing");
  assert.ok(Math.abs(list[0].w - 2 * Math.SQRT2) < 1e-9, "a house's corners touch its circle");
  assert.deepEqual([list[2].w, list[2].d, list[3].w], [5, 4, undefined]);
});

test("a villager's dot has their initial, their family and their spot", () => {
  const [mira] = dots(world, { ...WHOLE, zoom: MAX_ZOOM });
  assert.deepEqual([mira.id, mira.initial, mira.family], ["mira", "M", 0]);
  assert.deepEqual([mira.x, mira.z], [-12.5, 4]);
});

test("dots that would cover each other move apart, and the rest stay", () => {
  const spots = [
    { x: 0, z: 0 },
    { x: 0, z: 0 },
    { x: 1, z: 0 },
    { x: 40, z: 40 },
  ];
  const out = spaced(spots, 4);
  for (let i = 0; i < 3; i++) {
    for (let j = i + 1; j < 3; j++) assert.ok(Math.hypot(out[i].x - out[j].x, out[i].z - out[j].z) > 3.5);
  }
  assert.deepEqual(out[3], spots[3]);
  assert.deepEqual(spaced(spots, 4), out, "no jumping about between snapshots");
  assert.deepEqual(spots[1], { x: 0, z: 0 }, "the world itself doesn't change");
});

test("a tap finds a villager first, then a place, then nothing", () => {
  assert.deepEqual(hit(world, WHOLE, { x: -12, z: 3 }), { type: "villager", id: "mira" });
  assert.deepEqual(hit(world, WHOLE, { x: 2, z: 2 }), { type: "place", id: "well" });
  assert.deepEqual(hit(world, WHOLE, { x: -30, z: 20 }), { type: "site", id: "proj-3" });
  assert.equal(hit(world, WHOLE, { x: 40, z: -40 }), null);
  const close = { x: -18, z: 6, zoom: MAX_ZOOM };
  assert.ok(dotRadius(close, RADIUS) < 1, "zoomed in, a dot covers less of the island");
  assert.deepEqual(hit(world, close, { x: -18, z: 9 }), { type: "place", id: "holt_house" });
});

test("the card says what someone does, how a site is going and what a place has", () => {
  const card = (type, id, of = world) => cardFor(of, { type, id });
  assert.deepEqual(card("villager", "mira"), { title: "Mira Holt", lines: ["Walking to the food store", "Builder"] });
  assert.deepEqual(card("villager", "tom").lines, ["Sleeping"], "no job");
  assert.deepEqual(card("site", "proj-3"), { title: "Storehouse", lines: ["Going up: walls, 45%", "Needs 4 stone"] });
  assert.deepEqual(card("place", "holt_house"), { title: "Holt house", lines: ["Here: Tom Holt"] });
  const rich = { ...world, resources: { well: 12 }, stores: { well: { food: 81, wood: 4 }, holt_house: {} } };
  assert.deepEqual(card("place", "well", rich).lines, ["12 left to gather", "Has 81 food, 4 wood"]);
  assert.equal(card("place", "holt_house", rich).lines[0], "Has nothing yet");
  assert.equal(card("villager", "gone"), null);
  assert.equal(cardFor(world, null), null);
});

test("graves are on the map, with who lies there", () => {
  const withGraves = apply(world, example("graves"));
  const [grave] = shapes(withGraves).filter((shape) => shape.type === "grave");
  assert.deepEqual([grave.id, grave.x, grave.z, grave.look], ["grave-hanne", 41.5, -12, "grave"]);
  assert.deepEqual(hit(withGraves, WHOLE, { x: 41.5, z: -12 }), { type: "grave", id: "grave-hanne" });
  assert.deepEqual(cardFor(withGraves, { type: "grave", id: "grave-hanne" }), {
    title: "Hanne Fenn",
    lines: ["Died of old age at 74"],
  });
});
