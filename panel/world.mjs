// What the panel knows about the world. All of it comes from the sim.

import { noControls, requestAfter, withStatus } from "./controls.mjs";

export function emptyWorld() {
  return { id: null, tick: 0, timeText: "", speed: null, names: new Map(), villagers: null, ...noControls() };
}

/** The world after a message. Types this panel doesn't show change nothing. */
export function apply(world, { type, tick, body }) {
  switch (type) {
    case "welcome": {
      const known = body.world_id === world.id ? world : emptyWorld();
      // The sim sends the open commands again.
      return { ...known, ...noControls(), id: body.world_id, tick, timeText: body.time_text, speed: body.speed };
    }
    case "world_static":
      return { ...world, names: new Map(body.villagers.map((v) => [v.id, { name: v.name, family: v.family }])) };
    case "snapshot":
      return {
        ...world,
        tick,
        timeText: body.time_text,
        speed: body.speed,
        villagers: body.villagers,
        requestedSpeed: requestAfter(world.requestedSpeed, body.speed),
      };
    case "command_status":
      return withStatus(world, body);
    default:
      return world;
  }
}

/** One card per villager, in the order the sim lists them. null before the first snapshot. */
export function cards(world) {
  if (world.villagers === null) return null;
  const families = [...new Set([...world.names.values()].map((who) => who.family))].sort();
  return world.villagers.map((villager) => {
    const who = world.names.get(villager.id);
    return {
      id: villager.id,
      name: who?.name ?? villager.id,
      family: who === undefined ? 0 : families.indexOf(who.family),
      activity: villager.activity,
      job: villager.job ?? null,
    };
  });
}
