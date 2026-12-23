// What Graeson asked the world for: commands and the speed. The sim decides what
// becomes of it, so a second panel or the PC client shows the same (sim-client.md).

/** As in the command schema. */
export const MAX_COMMAND = 500;

/** Snapshots after which a requested speed counts as answered, even if the world runs
 * at another one (someone else changed it, or it was over right away). The first one
 * may have been on its way when the request was sent. */
const MAX_REQUEST_SNAPSHOTS = 2;

const OVER = ["failed", "carried_out"];

/** `commands` has the last command_status of each one that's open, or that ended with
 * something to tell. `answered` are the plans confirmed or cancelled here. */
export function noControls() {
  return { commands: new Map(), answered: new Set(), requestedSpeed: null };
}

/** The `command` body for what was typed, or null if that's nothing. */
export function commandBody(text) {
  const trimmed = text.trim().slice(0, MAX_COMMAND);
  return trimmed === "" ? null : { text: trimmed, scope: { all: true } };
}

/** After a command_status. Carried out without a detail, and cancelled, need no words. */
export function withStatus(world, status) {
  const commands = new Map(world.commands);
  const answered = new Set(world.answered);
  const isOver = ["carried_out", "cancelled"].includes(status.status);
  if (isOver && status.detail === undefined) commands.delete(status.command_id);
  else commands.set(status.command_id, status);
  if (status.status !== "planned") answered.delete(status.command_id);
  return { ...world, commands, answered };
}

export function withAnswer(world, id) {
  return { ...world, answered: new Set(world.answered).add(id) };
}

/** Forgets the commands that are over: all of them, or only the one with this id. */
export function withoutFinished(world, id = null) {
  const isKept = ([key, { status }]) => !OVER.includes(status) || (id !== null && key !== id);
  return { ...world, commands: new Map([...world.commands].filter(isKept)) };
}

export function withSpeedRequest(world, body) {
  return { ...world, requestedSpeed: { body, snapshots: 0 } };
}

/** What's still requested once a snapshot says how fast the world runs. */
export function requestAfter(requested, speed) {
  if (requested === null) return null;
  const { body } = requested;
  const snapshots = requested.snapshots + 1;
  const isConfirmed = speed.mode === body.mode && (speed.until_tick !== null) === "until" in body;
  return isConfirmed || snapshots >= MAX_REQUEST_SNAPSHOTS ? null : { body, snapshots };
}

/** The command to show, or null: a plan that waits for an answer first, then what ended,
 * then what's being thought about. The oldest of each, as on the PC client. */
export function shownCommand(world) {
  for (const statuses of [["planned"], OVER, ["thinking"]]) {
    for (const [id, command] of world.commands) {
      if (!statuses.includes(command.status)) continue;
      const isAnswered = world.answered.has(id);
      return {
        id,
        text: commandText(command, isAnswered),
        canAnswer: command.status === "planned" && !isAnswered,
        confirm: command.confirm ?? "Confirm", // what can't be undone says what happens
        canClose: OVER.includes(command.status),
      };
    }
  }
  return null;
}

function commandText({ status, summary = "", detail }, isAnswered) {
  if (status === "thinking") return "The village is thinking…";
  if (status === "planned") return isAnswered ? `${summary}\nTelling the village…` : summary;
  return `${summary}\n${detail ?? "That didn't work."}`.trim();
}
