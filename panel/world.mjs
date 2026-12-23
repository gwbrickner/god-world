// What the panel knows about the world. All of it comes from the sim.

import { noControls, requestAfter, withStatus } from "./controls.mjs";
import { noPowers, withLostPower, withPowerResult } from "./powers.mjs";
import { noLetters, withLetters } from "./letters.mjs";
import { boardAfter, noRequests } from "./requests.mjs";
import { noTalk, withChat } from "./talk.mjs";

/** What only the map shows. `radius` is the island's, null until it's known. `resources` is
 * how much is left at a place, and `stores` what's in one, both by place id. */
function noMap() {
  return { radius: null, places: [], projects: [], resources: {}, stores: {} };
}

export function emptyWorld() {
  return { id: null, tick: 0, timeText: "", speed: null, names: new Map(), villagers: null, villageEmpty: false, villageSays: [], graves: [], people: [], familyNumbers: {}, history: [], news: [], today: [], recap: null, era: null, festivalUntil: null, techs: { known: [], learnable: [] }, ...noMap(), ...noControls(), ...noRequests(), ...noPowers(), ...noLetters(), ...noTalk() };
}

/** The world after a message. Types this panel doesn't show change nothing. */
export function apply(world, { type, tick, body }) {
  switch (type) {
    case "welcome": {
      const known = body.world_id === world.id ? withLostPower(world) : emptyWorld();
      // The sim sends the open commands again.
      return {
        ...known,
        ...noControls(),
        asking: null,
        sent: new Map(), // an answer may have been lost with the link
        id: body.world_id,
        tick,
        timeText: body.time_text,
        speed: body.speed,
        history: [], // the sim sends them again, whole
        news: [],
        today: [], // what happened since midnight
        letters: new Map(),
        chat: null, // the same for a talk that goes on
      };
    }
    case "world_static":
      return {
        ...world,
        names: new Map(body.villagers.map((v) => [v.id, { name: v.name, family: v.family }])),
        radius: body.island_radius,
        places: body.places,
        powers: body.powers ?? [],
        era: body.era ?? world.era,
      };
    case "snapshot":
      return {
        ...world,
        tick,
        timeText: body.time_text,
        speed: body.speed,
        villagers: body.villagers,
        villageEmpty: body.village_empty === true,
        villageSays: body.village_says ?? [], // how it sees its god right now
        projects: body.projects ?? [],
        resources: body.resources ?? {},
        stores: body.stores ?? {},
        gifts: body.gifts ?? [],
        fields: body.fields ?? [],
        era: body.era ?? world.era,
        festivalUntil: body.festival?.until_tick ?? null,
        requestedSpeed: requestAfter(world.requestedSpeed, body.speed),
        ...boardAfter(world, body.requests ?? []),
      };
    case "techs":
      return { ...world, techs: body };
    case "families":
      return { ...world, people: body.people, familyNumbers: body.numbers ?? {} };
    case "graves":
      return { ...world, graves: body.graves };
    case "history":
      return { ...world, history: body.older ? [...body.entries, ...world.history] : [...world.history, ...body.entries] };
    case "news":
      return { ...world, news: [...world.news, ...body.entries], today: body.today ?? [] };
    case "recap":
      return { ...world, recap: body.text };
    case "letters":
      return withLetters(world, body.entries);
    case "chat_state":
      return withChat(world, body);
    case "power_result":
      return withPowerResult(world, body);
    case "command_status":
      return withStatus(world, body);
    default:
      return world;
  }
}

/** Once the recap has been read. */
export function withoutRecap(world) {
  return { ...world, recap: null };
}

/** One card per villager, in the order the sim lists them. null before the first snapshot. */
export function cards(world) {
  if (world.villagers === null) return null;
  return world.villagers.map((villager) => ({
    id: villager.id,
    ...whoIs(world, villager.id),
    activity: villager.activity,
    job: villager.job ?? null,
    health: villager.health ?? null,
  }));
}

/** The number that gives a family its color. The sim has one for each family for good, also when it
 * has died out. An older sim doesn't, and then it's the place among the families in `known`. */
export function familyNumber(world, family, known) {
  const number = world.familyNumbers?.[family];
  if (number !== undefined) return number;
  return [...new Set(known.map((one) => one.family))].sort().indexOf(family);
}

/** A villager's name, and the number of their family, for its color. */
export function whoIs(world, id) {
  const who = world.names.get(id);
  if (who === undefined) return { name: id, family: 0 };
  return { name: who.name, family: familyNumber(world, who.family, [...world.names.values()]) };
}
