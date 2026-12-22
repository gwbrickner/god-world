// The panel's end of the link to the world. Says hello, passes messages on, and
// keeps trying when the world is away.

import { envelope, helloBody, read } from "./messages.mjs";

/** Waits between tries, in ms. The last one repeats. */
export const RETRY_MS = [1000, 2000, 5000];

/** A try that isn't welcomed by then has failed. */
export const WELCOME_MS = 10_000;

/** Snapshots come every few seconds. Phones can lose a link without noticing, so
 * after this long without any message the panel connects again. */
export const SILENCE_MS = 30_000;

export const UNREADABLE = "This panel can't read the world's messages. Reload the page to update it.";

export class Connection {
  #url;
  #onMessage;
  #onStatus;
  #lastSeenTick;
  #makeSocket;
  #timers;
  #socket = null;
  #isWelcomed = false;
  #timer = null;
  #failures = 0;
  #sent = 0;
  #tick = 0;

  /**
   * `onMessage(message)` gets every message from the sim. `onStatus(isOpen, reason)`
   * hears when the world is there or gone, and why if the sim said. `lastSeenTick()` is for
   * the hello, or null.
   */
  constructor(url, { onMessage, onStatus, lastSeenTick, makeSocket, timers }) {
    this.#url = url;
    this.#onMessage = onMessage;
    this.#onStatus = onStatus;
    this.#lastSeenTick = lastSeenTick ?? (() => null);
    this.#makeSocket = makeSocket ?? ((address) => new WebSocket(address));
    this.#timers = timers ?? {
      set: (run, ms) => setTimeout(run, ms),
      clear: (id) => clearTimeout(id),
    };
  }

  /** Connects now, without waiting for the next try. Does nothing while a link is up. */
  connect() {
    if (this.#socket !== null) return;
    this.#sent = 0;
    const socket = this.#makeSocket(this.#url);
    this.#socket = socket;
    this.#wait(WELCOME_MS, () => this.#lose(socket, ""));
    socket.onopen = () => this.#send(socket, "hello", helloBody(this.#lastSeenTick()));
    socket.onmessage = (event) => this.#receive(socket, event.data);
    socket.onclose = (event) => this.#lose(socket, event.reason ?? "");
  }

  /** Returns the message's id, or null if it wasn't sent: nothing is before the world's welcome,
   * or while it's away. */
  send(type, body) {
    if (!this.#isWelcomed) return null;
    return this.#send(this.#socket, type, body);
  }

  #send(socket, type, body) {
    if (socket !== this.#socket) return null;
    this.#sent += 1;
    const message = envelope(type, body, this.#sent, this.#tick);
    socket.send(JSON.stringify(message));
    return message.id;
  }

  #receive(socket, text) {
    if (socket !== this.#socket) return;
    const message = read(text);
    if (message === null) {
      this.#lose(socket, UNREADABLE);
      return;
    }
    this.#wait(SILENCE_MS, () => this.#lose(socket, ""));
    if (message.type === "snapshot") this.#tick = message.tick;
    if (message.type === "welcome") {
      this.#failures = 0;
      this.#isWelcomed = true;
      this.#onStatus(true, "");
    }
    this.#onMessage(message);
  }

  #lose(socket, reason) {
    if (socket !== this.#socket) return;
    this.#socket = null;
    this.#isWelcomed = false;
    socket.close();
    const wait = RETRY_MS[Math.min(this.#failures, RETRY_MS.length - 1)];
    this.#failures += 1;
    this.#wait(wait, () => this.connect());
    this.#onStatus(false, reason);
  }

  /** There's one timer: for a welcome, for the next message or for the next try. */
  #wait(ms, run) {
    this.#timers.clear(this.#timer);
    this.#timer = this.#timers.set(run, ms);
  }
}
