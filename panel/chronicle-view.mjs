// Draws the News screen: the days' news and the history, each a paper note.

import { historyItems, newsItems } from "./chronicle.mjs";
import { make, makeIcon, setIcon, write } from "./view.mjs";

const find = (id) => document.getElementById(id);
const shown = { news: "", history: "" }; // what each list shows now, so it's drawn only when it changes

export function showChronicle(world) {
  showList("news", newsItems(world));
  showList("history", historyItems(world));
}

function showList(name, items) {
  find(`no-${name}`).hidden = items.length > 0;
  const about = JSON.stringify(items);
  if (about === shown[name]) return;
  shown[name] = about;
  find(name).replaceChildren(...items.map(noteFor));
}

function noteFor(item) {
  const note = make("li", "card entry");
  if (item.icon !== undefined) {
    const icon = makeIcon();
    setIcon(icon, item.icon);
    note.append(icon);
  }
  const about = make("div", "about");
  const [date, text] = [make("p", "date-line"), make("p", "")];
  write(date, item.date);
  write(text, item.text);
  about.append(date, text);
  note.append(about);
  return note;
}
