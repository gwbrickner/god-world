// Draws the world on the page. Cards stay in place and only change what's new.

import { capitalize, healthText, jobIcon, seasonIcon, speedText, splitTime, villagerCount } from "./format.mjs";
import { shownCommand } from "./controls.mjs";
import { familyLine } from "./families.mjs";
import { eraSign } from "./knowledge.mjs";
import { cards } from "./world.mjs";

export const FAMILY_COLORS = 5; // --family-0 and on in style.css

const find = (id) => document.getElementById(id);
const drawn = new Map(); // villager id -> the parts of their card

/** `talk` opens a talk with somebody, by villager id. */
export function show(world, talk) {
  const { clock, date } = splitTime(world.timeText);
  write(find("clock"), clock);
  write(find("date"), date || "The village");
  write(find("speed"), speedText(world.speed, world.tick, world.requestedSpeed?.body.mode));
  write(find("era"), eraSign(world));
  const season = seasonIcon(world.timeText);
  find("season").toggleAttribute("hidden", season === null);
  if (season !== null) setIcon(find("season"), season);
  showVillagers(cards(world), world, talk);
  find("village-empty").hidden = !world.villageEmpty;
  showCommand(shownCommand(world));
  find("recap").hidden = world.recap === null;
  if (world.recap !== null) write(find("recap-text"), world.recap);
  const isFast = world.speed?.mode === "fast";
  press(find("normal"), world.speed?.mode === "normal");
  press(find("fast"), isFast && world.speed.until_tick === null);
}

function showCommand(command) {
  find("plan").hidden = command === null;
  if (command === null) return;
  write(find("plan-text"), command.text);
  find("plan-answers").hidden = !command.canAnswer;
  write(find("confirm"), command.confirm);
  find("close").hidden = !command.canClose;
}

function press(button, isPressed) {
  button.setAttribute("aria-pressed", String(isPressed));
}

/** `reason` is why the link was lost, if known. `hasShown` is whether there's old news on the page. */
export function showLink(isOpen, reason, hasShown) {
  document.body.classList.toggle("is-away", !isOpen);
  find("away").hidden = isOpen;
  find("controls").disabled = !isOpen;
  find("requests").toggleAttribute("inert", !isOpen); // an answer would get lost
  find("retry").hidden = false;
  const lost = hasShown ? "The village is out of reach. This is how it last looked." : "Can't reach the village.";
  write(find("away-text"), `${lost} Trying again… ${capitalize(reason)}`.trim());
}

function showVillagers(list, world, talk) {
  find("count").hidden = list === null || list.length === 0;
  write(find("count"), villagerCount(list?.length ?? 0));
  find("village-says").hidden = world.villageSays.length === 0;
  write(find("village-says"), world.villageSays.join("\n"));
  const present = new Set((list ?? []).map((card) => card.id));
  for (const [id, card] of drawn) {
    if (present.has(id)) continue;
    card.item.remove();
    drawn.delete(id);
  }
  for (const [index, about] of (list ?? []).entries()) {
    if (!drawn.has(about.id)) drawn.set(about.id, newCard(() => talk(about.id)));
    const card = drawn.get(about.id);
    const place = find("villagers").children[index];
    if (place !== card.item) find("villagers").insertBefore(card.item, place ?? null);
    card.face.style.setProperty("--family", `var(--family-${about.family % FAMILY_COLORS})`);
    write(card.name, about.name);
    write(card.activity, capitalize(about.activity));
    const family = familyLine(world, about.id);
    card.family.hidden = family === "";
    write(card.family, family);
    card.item.classList.toggle("is-unwell", about.health !== null);
    card.health.hidden = about.health === null;
    write(card.health, healthText(about.health));
    card.job.hidden = about.job === null;
    write(card.jobLabel, capitalize(about.job ?? ""));
    if (about.job !== null) setIcon(card.jobIcon, jobIcon(about.job));
  }
}

function newCard(talk) {
  const item = make("li", "card");
  const face = make("div", "face");
  const faceIcon = makeIcon();
  setIcon(faceIcon, "person");
  face.append(faceIcon);
  const [name, activity, job, jobLabel] = [make("p", "name"), make("p", "activity"), make("p", "job"), make("span")];
  const health = make("p", "health");
  const family = make("p", "family-line");
  const jobIconPart = makeIcon();
  job.append(jobIconPart, jobLabel);
  const about = make("div", "about");
  const button = make("button", "link");
  button.type = "button";
  write(button, "Talk");
  button.addEventListener("click", talk);
  about.append(name, health, family, activity, job, button);
  item.append(face, about);
  return { item, face, name, health, family, activity, job, jobIcon: jobIconPart, jobLabel };
}

export function make(tag, className = "") {
  const element = document.createElement(tag);
  element.className = className;
  return element;
}

export function makeIcon() {
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  svg.setAttribute("class", "icon");
  svg.setAttribute("aria-hidden", "true");
  svg.append(document.createElementNS("http://www.w3.org/2000/svg", "use"));
  return svg;
}

export function setIcon(svg, name) {
  const href = `icons.svg#${name}`;
  if (svg.firstElementChild.getAttribute("href") !== href) svg.firstElementChild.setAttribute("href", href);
}

/** Text only, never HTML: names and activities come from the world. */
export function write(element, text) {
  if (element.textContent !== text) element.textContent = text;
}
