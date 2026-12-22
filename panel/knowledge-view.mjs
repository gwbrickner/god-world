// Draws the Knowledge screen. Tapping a skill shows what it is and what it makes possible.

import { eraLine, eraTitle, known, learning } from "./knowledge.mjs";
import { make, makeIcon, setIcon, write } from "./view.mjs";

const find = (id) => document.getElementById(id);
const shown = { learning: "", known: "" }; // what each list shows now, so it's drawn only when it changes
const open = new Set(); // the ids of the skills that were tapped

export function showKnowledge(world) {
  write(find("era-title"), eraTitle(world) || "Knowledge");
  const line = eraLine(world);
  write(find("era-line"), line);
  find("era-line").hidden = line === "";
  showList("learning", learning(world));
  showList("known", known(world));
}

function showList(name, skills) {
  find(`no-${name}`).hidden = skills.length > 0;
  const about = JSON.stringify(skills);
  if (about === shown[name]) return;
  shown[name] = about;
  find(name).replaceChildren(...skills.map(cardFor));
}

/** A card that opens, with the browser's own way to do that. */
function cardFor(skill) {
  const card = make("li", "card skill");
  const details = make("details", "");
  details.open = open.has(skill.id);
  details.addEventListener("toggle", () => (details.open ? open.add(skill.id) : open.delete(skill.id)));
  const head = make("summary", "");
  const title = make("span", "name");
  write(title, skill.title);
  head.append(title);
  if (skill.isKey) {
    const icon = makeIcon();
    setIcon(icon, "star");
    const label = make("span", "key");
    write(label, "Key skill");
    label.prepend(icon);
    head.append(label);
  }
  if (skill.percent !== undefined) {
    const bar = make("progress", "learned");
    bar.max = 1;
    bar.value = skill.share;
    bar.setAttribute("aria-label", `${skill.title}: ${skill.percent}`);
    const text = make("span", "percent");
    write(text, skill.percent);
    head.append(bar, text);
  }
  details.append(head);
  if (skill.line !== "") details.append(paragraph("line", skill.line));
  if (skill.unlocks.length > 0) {
    details.append(paragraph("date-line", "Makes possible"));
    const list = make("ul", "unlocks");
    for (const unlock of skill.unlocks) {
      const item = make("li", "");
      write(item, unlock);
      list.append(item);
    }
    details.append(list);
  }
  card.append(details);
  return card;
}

function paragraph(style, text) {
  const made = make("p", style);
  write(made, text);
  return made;
}
