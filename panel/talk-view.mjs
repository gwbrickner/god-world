// Draws the page of a talk. The box at the bottom, where commands go, is for speaking meanwhile.

import { isTalking, talkPage } from "./talk.mjs";
import { make, write } from "./view.mjs";

const find = (id) => document.getElementById(id);
const COMMAND_HINT = "Tell everyone to…";
let drawn = "";

export function showTalk(world, buttons) {
  const page = talkPage(world);
  const isOpen = isTalking(world);
  find("speeds").hidden = find("speeds").hidden || isOpen; // room for a thumb
  find("command-text").placeholder = isOpen ? `Say something to ${page.firstName}` : COMMAND_HINT;
  find("command-text").maxLength = isOpen ? 240 : 500;
  if (page === null) return;
  write(find("talk-name"), page.name);
  write(find("talk-leave"), page.isOver ? "Close" : "Say goodbye");
  find("talk-writing").hidden = page.writing === "";
  write(find("talk-writing"), page.writing);
  const about = JSON.stringify(page.lines);
  if (about !== drawn) {
    drawn = about;
    find("talk-lines").replaceChildren(...page.lines.map((line, number) => lineFor(line, number, buttons)));
  }
  if (!find("talk-screen").hidden) find("talk-end").scrollIntoView({ block: "end" });
}

function lineFor(line, number, buttons) {
  const item = make("li", `said ${line.from}`);
  const text = make("p");
  write(text, line.text);
  item.append(text);
  if (line.canOrder) {
    const order = make("button", "link");
    order.type = "button";
    write(order, "Make this an order");
    order.addEventListener("click", () => buttons.order(number, line.text));
    item.append(order);
  }
  return item;
}
