// The talk with one villager (#332). All of it is what the sim sends, so every device shows the same.

import { whoIs } from "./world.mjs";

export const MAX_SAID = 240;

export function noTalk() {
  // `talkWith` is whose page is open, and `ordered` the lines he made an order himself, by number.
  return { chat: null, talkWith: null, refusal: null, ordered: new Set() };
}

/** After a chat_state. A talk that couldn't begin says why, and doesn't touch the one that goes on. */
export function withChat(world, body) {
  const isRefusal = body.ended !== undefined && body.lines.length === 0;
  if (isRefusal && world.chat?.villager_id !== body.villager_id) {
    return { ...world, refusal: { id: body.villager_id, text: body.ended } };
  }
  const isNew = world.chat === null || world.chat.ended !== undefined || world.chat.villager_id !== body.villager_id;
  return { ...world, chat: body, refusal: null, ordered: isNew ? new Set() : world.ordered };
}

export function withTalkOpen(world, id) {
  return { ...world, talkWith: id, refusal: null };
}

export function withOrdered(world, number) {
  return { ...world, ordered: new Set([...world.ordered, number]) };
}

/** What to send for what he typed, or null if there's nothing to say or nobody listens. */
export function sayBody(world, text) {
  const said = text.trim().slice(0, MAX_SAID);
  return said === "" || !isTalking(world) ? null : { villager_id: world.talkWith, do: "say", text: said };
}

/** Whether the open page is a talk that goes on. */
export function isTalking(world) {
  return world.talkWith !== null && world.chat?.villager_id === world.talkWith && world.chat.ended === undefined;
}

/** The page: who, the lines, and what they're saying right now. null when no page is open. */
export function talkPage(world) {
  if (world.talkWith === null) return null;
  const { name } = whoIs(world, world.talkWith);
  const firstName = name.split(" ")[0];
  if (world.chat?.villager_id !== world.talkWith) {
    const text = world.refusal?.id === world.talkWith ? world.refusal.text : `Looking for ${firstName}…`;
    return { name, firstName, lines: [{ from: "note", text, canOrder: false }], writing: "", isOver: true };
  }
  const { chat } = world;
  const isOver = chat.ended !== undefined;
  const lines = chat.lines.map((line, number) => ({
    from: line.from,
    text: line.text,
    canOrder: line.from === "god" && !line.asks && !isOver && !world.ordered.has(number),
  }));
  if (isOver) lines.push({ from: "note", text: chat.ended, canOrder: false });
  const writing = !chat.is_thinking ? "" : chat.so_far === undefined ? `${firstName} is thinking…` : `${chat.so_far} …`;
  return { name, firstName, lines, writing, isOver };
}
