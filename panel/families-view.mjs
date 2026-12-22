// Draws the family tree: names to tap, each couple on one line, children below them.

import { familyTree, treeCard } from "./families.mjs";
import { cards } from "./world.mjs";
import { FAMILY_COLORS, make, write } from "./view.mjs";

const find = (id) => document.getElementById(id);
let shown = ""; // the tree that's drawn, so it's only drawn again when it changes
let chosen = null; // the id of who was tapped
let world = null;

export function showFamilies(newWorld) {
  world = newWorld;
  const tree = familyTree(world);
  find("no-families").hidden = tree.length > 0;
  const about = JSON.stringify([tree, chosen]);
  if (about !== shown) {
    shown = about;
    find("tree").replaceChildren(...tree.map(branch));
  }
  showCard();
}

function branch(node) {
  const item = make("li", "");
  const couple = make("div", "couple");
  couple.append(nameButton(node));
  if (node.partner !== null) couple.append(make("span", "and"), nameButton(node.partner));
  item.append(couple);
  if (node.children.length > 0) {
    const children = make("ul", "");
    children.append(...node.children.map(branch));
    item.append(children);
  }
  return item;
}

function nameButton(person) {
  const button = make("button", `person${person.isDead ? " is-dead" : ""}${person.id === chosen ? " is-chosen" : ""}`);
  button.type = "button";
  write(button, person.isDead ? `${person.name} †` : person.name);
  const families = [...new Set(world.people.map((one) => one.family))].sort();
  button.style.setProperty("--family", `var(--family-${families.indexOf(person.family) % FAMILY_COLORS})`);
  button.addEventListener("click", () => {
    chosen = chosen === person.id ? null : person.id;
    showFamilies(world);
  });
  return button;
}

function showCard() {
  const card = chosen === null ? null : treeCard(world, chosen, cards(world)?.find((one) => one.id === chosen));
  if (card === null) chosen = null;
  find("tree-card").hidden = card === null;
  write(find("tree-title"), card?.title ?? "");
  write(find("tree-lines"), card?.lines.join("\n") ?? "");
}
