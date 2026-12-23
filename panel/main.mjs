// Connects the panel to the world and shows it.

import { Connection } from "./connection.mjs";
import { commandBody, shownCommand, withAnswer, withoutFinished, withSpeedRequest } from "./controls.mjs";
import { showChronicle } from "./chronicle-view.mjs";
import { showFamilies } from "./families-view.mjs";
import { browserStorage, lastSeen } from "./last-seen.mjs";
import { showKnowledge } from "./knowledge-view.mjs";
import { onAim, showMap } from "./map-view.mjs";
import { worldUrl } from "./messages.mjs";
import { pressed, withAim, withoutPower, withPower, withSentPower } from "./powers.mjs";
import { showPowers } from "./powers-view.mjs";
import { withoutQuestion, withQuestion, withReply } from "./requests.mjs";
import { showRequests } from "./requests-view.mjs";
import { askUpdates, updatesCard } from "./updates.mjs";
import { show, showLink } from "./view.mjs";
import { apply, emptyWorld, withoutRecap } from "./world.mjs";

let world = emptyWorld();

const url = worldUrl(window.location);
const seen = lastSeen(browserStorage(window), url);

const connection = new Connection(url, {
  lastSeenTick: () => seen.read(),
  onMessage(message) {
    // Nobody sees what a page in the background gets.
    if (message.type === "snapshot" && document.visibilityState === "visible") seen.write(message.tick);
    update(apply(world, message));
  },
  onStatus: (isOpen, reason) => showLink(isOpen, reason, world.villagers !== null),
});

function update(newWorld) {
  world = newWorld;
  show(world);
  showRequests(world, boardButtons);
  showChronicle(world);
  showPowers(world, powerButtons);
  if (!document.getElementById("families-screen").hidden) showFamilies(world);
  if (!document.getElementById("knowledge-screen").hidden) showKnowledge(world);
  if (!document.getElementById("map-screen").hidden) showMap(world);
}

function onClick(id, run) {
  document.getElementById(id).addEventListener("click", run);
}

/** The page is "village", "powers", "map", "requests", "news", "families" or "knowledge". */
function openScreen(name) {
  for (const screen of ["village", "powers", "map", "requests", "news", "families", "knowledge"]) {
    document.getElementById(`${screen}-screen`).hidden = screen !== name;
    document.getElementById(`open-${screen}`).setAttribute("aria-pressed", String(screen === name));
  }
  if (name === "map") showMap(world);
  if (name === "families") showFamilies(world);
  if (name === "knowledge") showKnowledge(world);
}

const boardButtons = {
  ask: (id, reply) => update(withQuestion(world, id, reply)),
  cancel: () => update(withoutQuestion(world)),
  send(id, reply) {
    if (connection.send("request_answer", { request_id: id, answer: reply })) update(withReply(world, id));
  },
};

function askForSpeed(body) {
  if (connection.send("set_speed", body)) update(withSpeedRequest(world, body));
}

/** For the plan on the page, which is the one that was read. */
function answer(confirmed) {
  const command = shownCommand(world);
  if (!command?.canAnswer) return;
  if (connection.send("command_confirm", { command_id: command.id, confirmed })) update(withAnswer(world, command.id));
}

const powerButtons = {
  pick(id) {
    update(withPower(world, id));
    if (world.powers.find((power) => power.id === id)?.needs === "spot") openScreen("map");
  },
  change: (change) => update(withAim(world, change)),
  close: () => update(withoutPower(world)),
  use() {
    const next = pressed(world);
    if (next.body === null) return update(next.world);
    const id = connection.send("use_power", next.body);
    if (id !== null) update(withSentPower(next.world, id));
  },
};
onAim(powerButtons.change);

onClick("retry", () => connection.connect());
onClick("open-village", () => openScreen("village"));
onClick("open-powers", () => openScreen("powers"));
onClick("open-map", () => openScreen("map"));
onClick("open-requests", () => openScreen("requests"));
onClick("open-news", () => openScreen("news"));
onClick("open-families", () => openScreen("families"));
onClick("open-knowledge", () => openScreen("knowledge"));
onClick("normal", () => askForSpeed({ mode: "normal" }));
onClick("fast", () => askForSpeed({ mode: "fast" }));
onClick("morning", () => askForSpeed({ mode: "fast", until: { next: "morning" } }));
onClick("confirm", () => answer(true));
onClick("cancel", () => answer(false));
onClick("recap-close", () => update(withoutRecap(world)));
onClick("close", () => update(withoutFinished(world, shownCommand(world)?.id)));

document.getElementById("command").addEventListener("submit", (event) => {
  event.preventDefault();
  const input = document.getElementById("command-text");
  const body = commandBody(input.value);
  if (body === null || !connection.send("command", body)) return; // what was typed stays
  input.value = "";
  input.blur(); // puts the phone's keyboard away
  update(withoutFinished(world));
});

// A phone drops the link when it sleeps, so look again as soon as the panel is back.
document.addEventListener("visibilitychange", () => {
  if (document.visibilityState === "visible") connection.connect();
});

connection.connect();

/** Null keeps what's there after a press that didn't get through, so the button stays. */
async function showUpdates(frozen = null) {
  const card = updatesCard(await askUpdates((...what) => window.fetch(...what), frozen));
  if (card === null) return;
  const button = document.getElementById("updates-switch");
  document.getElementById("updates").hidden = false;
  document.getElementById("updates-text").textContent = card.text;
  button.textContent = card.button;
  button.onclick = () => showUpdates(card.next);
}

showUpdates();
