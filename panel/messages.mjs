// The envelope around every message (docs/contracts/sim-client.md).

export const VERSION = 1;
export const PATH = "/v1/client";
export const DEFAULT_PORT = 8770;
export const PANEL_VERSION = "0.1.0";

/** The world's address: the page's own host, on `?port=` or the default one. */
export function worldUrl(location) {
  const asked = new URLSearchParams(location.search).get("port") ?? "";
  const isPort = /^\d{1,5}$/.test(asked) && Number(asked) >= 1 && Number(asked) <= 65535;
  return `ws://${location.hostname}:${isPort ? Number(asked) : DEFAULT_PORT}${PATH}`;
}

/** `number` counts this connection's messages from 1, `tick` is the last snapshot's. */
export function envelope(type, body, number, tick) {
  return { v: VERSION, type, id: `client-${String(number).padStart(6, "0")}`, tick, body };
}

/** `lastSeenTick` is null for someone new, who missed nothing. */
export function helloBody(lastSeenTick = null) {
  const body = { client_version: PANEL_VERSION, kind: "panel" };
  return lastSeenTick === null ? body : { ...body, last_seen_tick: lastSeenTick };
}

/** The message in a frame from the sim, or null if this panel can't read it. */
export function read(text) {
  let message;
  try {
    message = JSON.parse(text);
  } catch {
    return null;
  }
  const isReadable =
    message?.v === VERSION &&
    typeof message.type === "string" &&
    Number.isInteger(message.tick) &&
    typeof message.body === "object" &&
    message.body !== null;
  return isReadable ? message : null;
}
