// Connects the panel to the world and shows it.

import { Connection } from "./connection.mjs";
import { worldUrl } from "./messages.mjs";
import { show, showLink } from "./view.mjs";
import { apply, emptyWorld } from "./world.mjs";

let world = emptyWorld();

const connection = new Connection(worldUrl(window.location), {
  onMessage(message) {
    world = apply(world, message);
    show(world);
  },
  onStatus: (isOpen, reason) => showLink(isOpen, reason, world.villagers !== null),
});

document.getElementById("retry").addEventListener("click", () => connection.connect());

// A phone drops the link when it sleeps, so look again as soon as the panel is back.
document.addEventListener("visibilitychange", () => {
  if (document.visibilityState === "visible") connection.connect();
});

connection.connect();
