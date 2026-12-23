// The switch that stops updates of the real world (#386). Only its server has one: anywhere
// else there's no /updates, and nothing shows.

const PATH = "updates";

/** What the page says and what the button does, or null when there's no switch. */
export function updatesCard(state) {
  if (state === null) return null;
  const version = state.version === "" ? "" : ` The world runs version ${state.version}.`;
  if (!state.frozen) {
    return { text: `New versions of the game come by themselves.${version}`, button: "Stop updates", next: true };
  }
  const why = state.why === "" ? "" : ` (${state.why})`;
  return { text: `Updates are stopped${why}.${version}`, button: "Let updates come again", next: false };
}

/** Asks the server, or with `frozen` tells it. Null when it has no switch or can't be reached. */
export async function askUpdates(fetch, frozen = null) {
  const change = {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ frozen }),
  };
  try {
    const answer = await fetch(PATH, frozen === null ? {} : change);
    return answer.ok ? await answer.json() : null;
  } catch {
    return null;
  }
}
