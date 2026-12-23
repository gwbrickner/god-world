// Draws the letters: the unread ones first. A tap opens one, and then he has read it.

import { answerBody, letterCards, unreadCount } from "./letters.mjs";
import { make, write } from "./view.mjs";

const find = (id) => document.getElementById(id);
const drawn = new Map(); // letter id -> { item, about }

/** `buttons` are open(id), answer(body) and talk(villagerId, letterId). */
export function showLetters(world, buttons) {
  const unread = unreadCount(world);
  find("letters-badge").hidden = unread === 0;
  write(find("letters-badge"), String(unread));
  const cards = letterCards(world);
  find("no-letters").hidden = cards.length > 0;
  for (const [index, card] of cards.entries()) {
    const item = itemFor(card, buttons);
    const place = find("letters").children[index];
    if (place !== item) find("letters").insertBefore(item, place ?? null);
  }
  const present = new Set(cards.map((card) => card.id));
  for (const [id, { item }] of drawn) {
    if (present.has(id)) continue;
    item.remove();
    drawn.delete(id);
  }
}

/** Only drawn again when it changes, so a snapshot can't swallow what he's typing. */
function itemFor(card, buttons) {
  const about = JSON.stringify(card);
  const old = drawn.get(card.id);
  if (old?.about === about) return old.item;
  const item = make("li", `card letter${card.isRead ? "" : " is-new"}`);
  item.append(...partsOf(card, buttons));
  old?.item.replaceWith(item);
  drawn.set(card.id, { item, about });
  return item;
}

function partsOf(card, buttons) {
  const head = make("button", "letter-head");
  head.type = "button";
  head.setAttribute("aria-expanded", String(card.isOpen));
  head.append(line("span", "name", card.name), line("span", "askers", card.when));
  head.addEventListener("click", () => buttons.open(card.isOpen ? null : card.id));
  if (!card.isOpen) return [head];
  const parts = [head, line("p", "letter-text", card.text)];
  if (card.answer !== null) parts.push(line("p", "askers", `You wrote back: ${card.answer}`));
  if (card.canAnswer) parts.push(answerForm(card, buttons));
  if (card.canTalk) {
    const talk = make("button", "quiet");
    talk.type = "button";
    write(talk, `Talk with ${card.name.split(" ")[0]}`);
    talk.addEventListener("click", () => buttons.talk(card.villagerId, card.id));
    parts.push(talk);
  }
  return parts;
}

function answerForm(card, buttons) {
  const form = make("form", "row");
  const input = make("input");
  input.type = "text";
  input.maxLength = 240;
  input.autocomplete = "off";
  input.enterKeyHint = "send";
  input.placeholder = "One line back…";
  input.setAttribute("aria-label", `One line back to ${card.name}`);
  const send = make("button", "send");
  send.type = "submit";
  write(send, "Send");
  form.append(input, send);
  form.addEventListener("submit", (event) => {
    event.preventDefault();
    const body = answerBody(card.id, input.value);
    if (body !== null) buttons.answer(body);
  });
  return form;
}

function line(tag, className, text) {
  const part = make(tag, className);
  write(part, text);
  return part;
}
