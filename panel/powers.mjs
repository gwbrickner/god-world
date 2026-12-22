// What the god can do himself: which powers there are, and the one that's being used right now
// (decision 0049). The sim lists the powers and says what came of one, so nothing here knows
// any of them by name.

import { capitalize } from "./format.mjs";
import { whoIs } from "./world.mjs";

/** As in the use_power schema. */
export const MOST = 1000;

/** As in sim/powers.gd: a line with it is never cut. */
export const LONGEST_TEXT = 120;

/** Steps of the punishment ladder. The last one is only for somebody who had all the others. */
const LAST_STEP = 5;

const NOTHING_THERE = { field: "There are no fields yet.", site: "Nothing is being built right now." };

/** `aim` is the power that was picked, and what's known so far of how to use it. Its `step` is
 * "aim", then "sure" for a dangerous one, "sent", and "over" with what the sim said. */
export function noPowers() {
  return { powers: [], gifts: [], fields: [], aim: null };
}

/** The artist's picture, the same as in the PC app. A new power may not have one yet: then there's a star. */
export function pictureOf(power) {
  return `powers/${power.id}.svg`;
}

export function aimed(world) {
  return world.powers.find((power) => power.id === world.aim?.id) ?? null;
}

export function withPower(world, id) {
  const power = world.powers.find((one) => one.id === id);
  if (power === undefined) return world;
  const count = power.count === undefined ? "" : String(power.count);
  return { ...world, aim: { id, count, text: "", hour: "", at: null, target: null, step: "aim", re: null, result: "" } };
}

export function withoutPower(world) {
  return { ...world, aim: null };
}

/** After a change to `count`, `text`, `hour`, `at` or `target`. What was sent stays as it was. */
export function withAim(world, change) {
  if (world.aim === null || !["aim", "sure"].includes(world.aim.step)) return world;
  return { ...world, aim: { ...world.aim, ...change, step: "aim" } };
}

/** The use_power body, or null while something is missing or wrong. */
export function powerBody(world) {
  const [power, aim] = [aimed(world), world.aim];
  if (power === null) return null;
  const body = { power: power.id };
  if (power.needs === "spot") {
    if (aim.at === null) return null;
    body.at = aim.at;
  } else if (power.needs !== "nothing") {
    if (aim.target === null || !isThere(world, aim.target)) return null;
    body.target = aim.target;
  }
  if (power.count !== undefined) {
    const count = Number(aim.count);
    if (!Number.isInteger(count) || count < 1 || count > MOST) return null;
    body.count = count;
  }
  const asks = power.asks ?? [];
  if (asks.includes("text")) {
    const text = aim.text.trim().slice(0, LONGEST_TEXT);
    if (text === "") return null;
    body.text = text;
  }
  if (asks.includes("hour") && aim.hour !== "") body.hour = Number(aim.hour);
  return body;
}

function isThere(world, id) {
  return targets(world).some((group) => group.list.some((one) => one.id === id));
}

/** After a tap on the button. Returns the world, and the body to send or null: a dangerous power
 * asks once more, and a second quick tap finds nothing left to do. */
export function pressed(world) {
  const body = powerBody(world);
  if (body === null || !["aim", "sure"].includes(world.aim.step)) return { world, body: null };
  if (aimed(world).dangerous && world.aim.step === "aim") {
    return { world: { ...world, aim: { ...world.aim, step: "sure" } }, body: null };
  }
  return { world: { ...world, aim: { ...world.aim, step: "sent" } }, body };
}

/** `re` is the id of the message it went out with. */
export function withSentPower(world, re) {
  return { ...world, aim: { ...world.aim, re } };
}

/** After a power_result. One for something else changes nothing. */
export function withPowerResult(world, body) {
  if (world.aim?.step !== "sent" || world.aim.re !== body.re) return world;
  return { ...world, aim: { ...world.aim, step: "over", result: body.text } };
}

/** The link was lost and is back: nobody knows whether the last one got there. */
export function withLostPower(world) {
  if (world.aim?.step !== "sent") return world;
  const result = "The link was lost, so it's not sure whether that worked. Look at the news before you try it again.";
  return { ...world, aim: { ...world.aim, step: "over", result } };
}

/** What a power can be used on, as groups of { id, label }: the people, or the places. A power says
 * with `on` if it's only for fields or building sites. */
export function targets(world) {
  const needs = aimed(world)?.needs;
  if (needs === "villager") {
    const isLast = aimed(world).step === LAST_STEP;
    const all = (world.villagers ?? []).filter((who) => !isLast || who.punished === LAST_STEP - 1);
    const people = all.map((who) => ({ id: who.id, label: whoIs(world, who.id).name }));
    return groups([["Villagers", people]]);
  }
  if (needs !== "place") return [];
  const { on } = aimed(world);
  const fields = new Set(world.fields.map((field) => field.place));
  const named = world.places.map((place) => ({ id: place.id, label: capitalize(place.label) }));
  const sites = world.projects.map((site) => ({ id: site.id, label: `${capitalize(site.label)}, going up` }));
  return groups([
    ["Building sites", on === "field" ? [] : sites],
    ["Fields", on === "site" ? [] : named.filter((place) => fields.has(place.id))],
    ["Other places", on === undefined ? named.filter((place) => !fields.has(place.id)) : []],
  ]);
}

/** Without the empty ones. The same name twice gets a number, or nobody could tell them apart. */
function groups(all) {
  return all.filter(([, list]) => list.length > 0).map(([label, list]) => ({ label, list: numbered(list) }));
}

function numbered(list) {
  const seen = new Map();
  return list.map((one) => {
    const isTwice = list.filter((other) => other.label === one.label).length > 1;
    if (!isTwice) return one;
    seen.set(one.label, (seen.get(one.label) ?? 0) + 1);
    return { ...one, label: `${one.label} ${seen.get(one.label)}` };
  });
}

/** What to do next, in one line. */
export function aimHint(world) {
  const [power, aim] = [aimed(world), world.aim];
  if (power === null) return "";
  if (aim.step === "over") return aim.result;
  if (aim.step === "sent") return "…";
  if (aim.step === "sure") return `${power.label}${nameOf(world, aim.target)}? This can't be taken back.`;
  if (power.needs === "spot") return aim.at === null ? "Tap the spot on the map." : "Tap somewhere else to move it.";
  const isOpen = power.needs !== "nothing" && aim.target === null;
  if (isOpen && power.step === LAST_STEP && targets(world).length === 0) return "The other steps come first, and nobody had all of them.";
  if (isOpen && targets(world).length === 0) return NOTHING_THERE[power.on] ?? "There's nothing to use it on right now.";
  if (isOpen) return power.needs === "villager" ? "Who is it for? Pick them here or on the map." : "Pick the place here or on the map.";
  return power.line;
}

/** ": Tom Holt", so that a slip gets noticed, or "" for a power without a target. */
function nameOf(world, id) {
  const found = targets(world).flatMap((group) => group.list).find((one) => one.id === id);
  return found === undefined ? "" : `: ${found.label}`;
}

/** For the map: a gift that nobody has fetched yet. */
export function giftText(gift) {
  return `${gift.count} ${gift.item}`;
}
