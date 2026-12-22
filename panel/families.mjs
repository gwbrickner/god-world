// Families: who is whose partner, parent and child, for the cards and the family tree.

import { capitalize, deathText } from "./format.mjs";

const STAGES = { courting: "Courting", engaged: "Engaged to", married: "Married to" };

/** Someone from the families message, or undefined. */
export function personOf(world, id) {
  return world.people.find((person) => person.id === id);
}

function nameOf(world, id) {
  return personOf(world, id)?.name ?? id;
}

/** Everyone who names them as a parent, the oldest first. */
export function childrenOf(world, id) {
  return world.people.filter((person) => person.parents.includes(id)).sort((a, b) => b.age - a.age);
}

/** "Married to Tom Holt", or "" without a partner. */
export function partnerText(world, person) {
  if (person.partner === null) return "";
  const words = STAGES[person.partner.stage] ?? capitalize(person.partner.stage);
  return `${words} ${nameOf(world, person.partner.villager_id)}`;
}

/** What a villager's card says about them and their family, for example
 * "27 · Married to Tom Holt · 2 children". "" before the families are known. */
export function familyLine(world, id) {
  const person = personOf(world, id);
  if (person === undefined) return "";
  const count = childrenOf(world, id).length;
  const children = count === 0 ? "" : count === 1 ? "1 child" : `${count} children`;
  return [String(person.age), partnerText(world, person), children].filter((part) => part !== "").join(" · ");
}

/** The tree, as nodes { id, name, family, isDead, partner, children }. It starts from those
 * with no parents here. Someone whose partner has parents here hangs under them instead. */
export function familyTree(world) {
  const known = new Set(world.people.map((person) => person.id));
  const hasParents = (person) => person.parents.some((id) => known.has(id));
  const drawn = new Set();
  const node = (person) => {
    drawn.add(person.id);
    const partner = person.partner === null ? undefined : personOf(world, person.partner.villager_id);
    if (partner !== undefined) drawn.add(partner.id);
    const ids = new Set([person.id, partner?.id]);
    const children = world.people
      .filter((child) => child.parents.some((id) => ids.has(id)) && !drawn.has(child.id))
      .sort((a, b) => b.age - a.age);
    return {
      ...about(person),
      partner: partner === undefined ? null : about(partner),
      children: children.map(node),
    };
  };
  const roots = [];
  for (const person of [...world.people].sort((a, b) => b.age - a.age)) {
    if (drawn.has(person.id) || hasParents(person)) continue;
    const partner = person.partner === null ? undefined : personOf(world, person.partner.villager_id);
    if (partner !== undefined && hasParents(partner)) continue;
    roots.push(node(person));
  }
  return roots;
}

function about(person) {
  return { id: person.id, name: person.name, family: person.family, isDead: person.died !== undefined };
}

/** The lines shown when someone in the tree is tapped. `card` is a living one's card, if any. */
export function treeCard(world, id, card) {
  const person = personOf(world, id);
  if (person === undefined) return null;
  if (person.died !== undefined) {
    return { title: person.name, lines: [deathText(person.died.cause, person.age), capitalize(person.died.date)] };
  }
  const lines = [familyLine(world, id), capitalize(card?.activity ?? ""), capitalize(card?.job ?? "")];
  return { title: person.name, lines: lines.filter((line) => line !== "") };
}
