// The map's maths: what's where, what part of the island shows, and what a tap hits.
// Everything is in the world's meters: x to the right, z down.

import { capitalize, deathText } from "./format.mjs";
import { giftText } from "./powers.mjs";
import { whoIs } from "./world.mjs";

export const MAX_ZOOM = 6;

/** Sea around the island, in meters. */
const SHORE = 5;

/** As parts of the map's width: a villager's dot, and how far off a tap may be. */
const DOT = 0.031;
const REACH = 0.07;

/** The whole island. `x` and `z` are the middle of what shows. */
export const WHOLE = { x: 0, z: 0, zoom: 1 };

/** How many meters fit in the map's width, which is also its height. */
export function span(view, radius) {
  return (2 * (radius + SHORE)) / view.zoom;
}

export function dotRadius(view, radius) {
  return span(view, radius) * DOT;
}

export function viewBox(view, radius) {
  const size = span(view, radius);
  return [view.x - size / 2, view.z - size / 2, size, size].join(" ");
}

/** The spot in the world under a point on the map. `box` is the map's place on the page. */
export function toWorld(point, box, view, radius) {
  const size = span(view, radius);
  return {
    x: view.x + ((point.x - box.left) / box.width - 0.5) * size,
    z: view.z + ((point.y - box.top) / box.height - 0.5) * size,
  };
}

/** Zoomed by `factor`, with the spot `at` staying where it is on the map. */
export function zoomed(view, factor, at, radius) {
  const zoom = clamp(view.zoom * factor, 1, MAX_ZOOM);
  const kept = view.zoom / zoom;
  return inside({ x: at.x + (view.x - at.x) * kept, z: at.z + (view.z - at.z) * kept, zoom }, radius);
}

export function moved(view, dx, dz, radius) {
  return inside({ ...view, x: view.x + dx, z: view.z + dz }, radius);
}

/** Never shows more sea than the whole map does. */
function inside(view, radius) {
  const room = (span(WHOLE, radius) - span(view, radius)) / 2;
  return { ...view, x: clamp(view.x, -room, room), z: clamp(view.z, -room, room) };
}

function clamp(value, low, high) {
  return Math.min(Math.max(value, low), high);
}

/** A grave on the map, in meters. */
const GRAVE_RADIUS = 0.8;

/** Something from the god that still lies there. */
const GIFT_RADIUS = 1;

/** Places, building sites, graves and gifts. `w` and `d` are the footprint of what's drawn as a box. */
export function shapes(world) {
  const places = world.places.map((place) => ({
    type: "place",
    look: lookOf(place, world),
    ...place,
    ...footprint(place),
    label: capitalize(place.label),
  }));
  const sites = world.projects.map((site) => ({
    ...site,
    type: "site",
    look: "site",
    label: capitalize(site.label),
    radius: Math.hypot(site.w, site.d) / 2,
  }));
  const graves = world.graves.map((grave) => ({
    ...grave,
    type: "grave",
    look: "grave",
    label: grave.name,
    radius: GRAVE_RADIUS,
  }));
  const gifts = world.gifts.map((gift) => ({ ...gift, type: "gift", look: "gift", label: giftText(gift), radius: GIFT_RADIUS }));
  return [...places, ...sites, ...graves, ...gifts];
}

function lookOf(place, world) {
  if (place.provides.includes("sleep")) return "house";
  if (place.building !== undefined || place.provides.length > 0) return "building";
  return place.id in world.resources ? "spot" : "other";
}

/** Houses have no footprint of their own, so they're as big as on the PC client. */
function footprint(place) {
  if (place.w !== undefined) return { w: place.w, d: place.d };
  const side = place.radius * Math.SQRT2;
  return place.provides.includes("sleep") ? { w: side, d: side } : {};
}

/** The villagers' dots, moved apart where they'd cover each other. */
export function dots(world, view) {
  const list = (world.villagers ?? []).map((villager) => {
    const { name, family } = whoIs(world, villager.id);
    return { type: "villager", id: villager.id, x: villager.x, z: villager.z, name, family, initial: [...name][0] };
  });
  return spaced(list, 2 * dotRadius(view, world.radius));
}

/** Pushes spots that are closer than `gap` apart. The same spots always end up the same. */
export function spaced(spots, gap) {
  const out = spots.map((spot) => ({ ...spot }));
  for (let round = 0; round < 20; round++) {
    let isDone = true;
    for (let i = 0; i < out.length; i++) {
      for (let j = i + 1; j < out.length; j++) {
        const [a, b] = [out[i], out[j]];
        const distance = Math.hypot(b.x - a.x, b.z - a.z);
        if (distance >= gap * 0.98) continue;
        isDone = false;
        const angle = distance > 0 ? Math.atan2(b.z - a.z, b.x - a.x) : i + j;
        const push = (gap - distance) / 2;
        a.x -= Math.cos(angle) * push;
        a.z -= Math.sin(angle) * push;
        b.x += Math.cos(angle) * push;
        b.z += Math.sin(angle) * push;
      }
    }
    if (isDone) break;
  }
  return out;
}

/** What a tap at `at` means, as { type, id }: the nearest villager in reach, or else the
 * nearest place or site. null for open ground. `isWanted` leaves out what a tap can't mean now. */
export function hit(world, view, at, isWanted = () => true) {
  const reach = span(view, world.radius) * REACH;
  const nearest = (list, distanceTo) => {
    const near = list.filter(isWanted).map((item) => ({ item, distance: distanceTo(item) })).filter((it) => it.distance <= reach);
    near.sort((a, b) => a.distance - b.distance);
    return near[0]?.item;
  };
  const away = (item) => Math.hypot(item.x - at.x, item.z - at.z);
  const found =
    nearest(dots(world, view), away) ?? nearest(shapes(world), (shape) => Math.max(away(shape) - shape.radius, 0));
  return found === undefined ? null : { type: found.type, id: found.id };
}

/** The villager, place or site that a tap means for a power that needs one, or null. */
export function targetAt(world, view, at, needs) {
  const isWanted = needs === "villager" ? (it) => it.type === "villager" : (it) => ["place", "site"].includes(it.type);
  const found = hit(world, view, at, isWanted);
  return found?.id ?? null;
}

/** A label card's { title, lines } for what was tapped, or null once it's gone. */
export function cardFor(world, chosen) {
  if (chosen === null) return null;
  if (chosen.type === "villager") {
    const villager = world.villagers?.find((who) => who.id === chosen.id);
    if (villager === undefined) return null;
    const lines = [capitalize(villager.activity), capitalize(villager.job ?? "")];
    return { title: whoIs(world, villager.id).name, lines: lines.filter((line) => line !== "") };
  }
  const shape = shapes(world).find((one) => one.type === chosen.type && one.id === chosen.id);
  if (shape === undefined) return null;
  if (chosen.type === "gift") return { title: shape.label, lines: ["A gift from you. Somebody will fetch it."] };
  if (chosen.type === "grave") return { title: shape.label, lines: [deathText(shape.cause, shape.age)] };
  return { title: shape.label, lines: chosen.type === "site" ? siteLines(shape) : placeLines(shape, world) };
}

function siteLines(site) {
  // In words and without a number (#726). The map shows how far it is.
  if ((site.builders ?? []).length > 0) return ["Being built"];
  const missing = amounts(site.missing ?? {});
  return [missing === "" ? "Nobody is working on it" : `Waiting for ${missing}`];
}

function placeLines(place, world) {
  const lines = [];
  if (place.id in world.resources) lines.push(`${world.resources[place.id]} left to gather`);
  if (place.id in world.stores) lines.push(`Has ${amounts(world.stores[place.id]) || "nothing yet"}`);
  const here = (world.villagers ?? []).filter((who) => who.place === place.id).map((who) => whoIs(world, who.id).name);
  if (here.length > 0) lines.push(`Here: ${here.join(", ")}`);
  return lines;
}

/** For example "10 stone, 30 wood". */
function amounts(items) {
  return Object.entries(items)
    .map(([item, count]) => `${count} ${item}`)
    .join(", ");
}
