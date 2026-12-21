// Draws the request board: a paper note for each request.

import { openCount, QUESTIONS, requestCards } from "./requests.mjs";
import { make, write } from "./view.mjs";

const REPLY_LABELS = { yes: "Yes", no: "No", build_it: "Build it" };

const find = (id) => document.getElementById(id);
const drawn = new Map(); // request id -> { note, about }

/** `handlers` are ask(id, reply), send(id, reply) and cancel(), for the buttons. */
export function showRequests(world, handlers) {
  const waiting = openCount(world);
  find("badge").hidden = waiting === 0;
  write(find("badge"), String(waiting));
  const cards = requestCards(world);
  find("no-requests").hidden = cards.length > 0 || world.villagers === null;
  const present = new Set(cards.map((card) => card.id));
  for (const [id, { note }] of drawn) {
    if (present.has(id)) continue;
    note.remove();
    drawn.delete(id);
  }
  for (const [index, card] of cards.entries()) {
    const note = noteFor(card, handlers);
    const place = find("requests").children[index];
    if (place !== note) find("requests").insertBefore(note, place ?? null);
  }
}

/** A note is only drawn again when it changes, so a snapshot can't swallow a tap. */
function noteFor(card, handlers) {
  const about = JSON.stringify(card);
  const old = drawn.get(card.id);
  if (old?.about === about) return old.note;
  const note = make("li", "card request");
  note.append(...partsOf(card, handlers));
  old?.note.replaceWith(note);
  drawn.set(card.id, { note, about });
  return note;
}

function partsOf(card, handlers) {
  const parts = [line("name", card.title), line("reason", card.reason), line("askers", card.askers)];
  if (card.numbers !== "") parts.push(line("numbers", card.numbers));
  if (card.isBeingMade) {
    parts.unshift(line("ribbon", "Being made"));
    parts.push(link("quiet", "Open the GitHub page again", card.issueUrl));
  } else if (card.isSent) {
    parts.push(line("askers", "Telling the village…"));
  } else if (card.asking !== null) {
    parts.push(line("question", QUESTIONS[card.asking].question), answers(card, handlers));
  } else {
    const buttons = card.replies.map((reply) =>
      button(reply === "no" ? "quiet" : "", REPLY_LABELS[reply], () => handlers.ask(card.id, reply)),
    );
    parts.push(row(buttons));
  }
  return parts;
}

/** Build it is a link, because phones block pages that a script opens. */
function answers(card, handlers) {
  const send = () => handlers.send(card.id, card.asking);
  const label = QUESTIONS[card.asking].button;
  const yes = card.asking === "build_it" ? link("", label, card.issueUrl) : button("", label, send);
  // Sent once the page has opened, because sending draws this note again without the link.
  if (card.asking === "build_it") yes.addEventListener("click", () => setTimeout(send));
  return row([button("quiet", "Back", handlers.cancel), yes]);
}

function row(items) {
  const element = make("div", "row");
  element.append(...items);
  return element;
}

function line(className, text) {
  const element = make("p", className);
  write(element, text);
  return element;
}

function button(className, text, onClick) {
  const element = make("button", className);
  element.type = "button";
  write(element, text);
  element.addEventListener("click", onClick);
  return element;
}

function link(className, text, href) {
  const element = make("a", `button ${className}`.trim());
  element.href = href;
  element.target = "_blank";
  element.rel = "noopener noreferrer";
  write(element, text);
  return element;
}
