// Draws the Powers screen, and the note at the bottom for the power that's being used.

import { aimed, aimHint, pictureOf, powerBody, targets } from "./powers.mjs";
import { make, makeIcon, setIcon, write } from "./view.mjs";

const find = (id) => document.getElementById(id);
let drawn = ""; // the powers on the page
let drawnTargets = "";
let drawnAim = null; // the power whose fields are filled in

export function showPowers(world, buttons) {
  find("no-powers").hidden = world.powers.length > 0;
  const about = JSON.stringify(world.powers);
  if (about !== drawn) {
    drawn = about;
    find("powers").replaceChildren(...world.powers.map((power) => cardFor(power, buttons)));
  }
  showAim(world, buttons);
}

function cardFor(power, buttons) {
  const card = make("li", "power-item");
  const button = make("button", "card power");
  button.type = "button";
  const icon = pictureFor(power);
  const about = make("span", "about");
  const [name, line] = [make("span", "name"), make("span", "line")];
  write(name, power.label);
  write(line, power.line);
  about.append(name, line);
  button.append(icon, about);
  button.addEventListener("click", () => buttons.pick(power.id));
  card.append(button);
  return card;
}

function pictureFor(power) {
  const picture = make("img", "picture");
  picture.alt = "";
  picture.addEventListener("error", () => {
    const star = makeIcon();
    setIcon(star, "star");
    picture.replaceWith(star);
  });
  picture.src = pictureOf(power);
  return picture;
}

function showAim(world, buttons) {
  const power = aimed(world);
  find("aim").hidden = power === null;
  for (const id of ["speeds", "command"]) find(id).hidden = power !== null; // room for a thumb
  if (power === null) {
    drawnAim = null;
    return;
  }
  const { aim } = world;
  const isOpen = ["aim", "sure"].includes(aim.step);
  write(find("aim-name"), power.label);
  write(find("aim-hint"), aimHint(world));
  find("aim-fields").hidden = !isOpen;
  find("aim-target-row").hidden = !["villager", "place"].includes(power.needs);
  find("aim-count-row").hidden = power.count === undefined;
  find("aim-text-row").hidden = !power.asks?.includes("text");
  find("aim-hour-row").hidden = !power.asks?.includes("hour");
  showTargets(world);
  if (drawnAim !== power.id) {
    drawnAim = power.id;
    find("aim-icon").replaceChildren(pictureFor(power));
    find("aim-count").value = aim.count;
    find("aim-text").value = aim.text;
    find("aim-hour").value = aim.hour;
    listen(buttons);
  }
  find("aim-use").hidden = !isOpen;
  find("aim-use").disabled = powerBody(world) === null;
  write(find("aim-use"), aim.step === "sure" ? "Yes, do it" : "Do it");
  find("aim-close").disabled = aim.step === "sent";
  write(find("aim-close"), isOpen ? "Cancel" : "Close");
}

function showTargets(world) {
  const groups = targets(world);
  const about = JSON.stringify(groups);
  const select = find("aim-target");
  if (about !== drawnTargets) {
    drawnTargets = about;
    const nobody = option("", "Pick one…");
    select.replaceChildren(nobody, ...groups.map(groupOf));
  }
  if (select.value !== (world.aim.target ?? "")) select.value = world.aim.target ?? "";
}

function groupOf({ label, list }) {
  const group = make("optgroup");
  group.label = label;
  group.append(...list.map((one) => option(one.id, one.label)));
  return group;
}

function option(value, text) {
  const one = make("option");
  one.value = value;
  write(one, text);
  return one;
}

let isListening = false;

/** Once: the note at the bottom is always the same one. */
function listen(buttons) {
  if (isListening) return;
  isListening = true;
  const hours = Array.from({ length: 24 }, (_, hour) => option(String(hour), `At ${String(hour).padStart(2, "0")}:00`));
  find("aim-hour").replaceChildren(option("", "Right now"), ...hours);
  find("aim-hour").value = "";
  for (const [id, key] of [["aim-count", "count"], ["aim-text", "text"], ["aim-hour", "hour"]]) {
    find(id).addEventListener("input", (event) => buttons.change({ [key]: event.target.value }));
  }
  find("aim-target").addEventListener("change", (event) => buttons.change({ target: event.target.value || null }));
  find("aim-use").addEventListener("click", () => buttons.use());
  find("aim-close").addEventListener("click", () => buttons.close());
}
