// The request board (decision 0036): what each card says, which answers it takes, and
// the GitHub page for something that has to be made.

import { capitalize } from "./format.mjs";

export const REPO_URL = "https://github.com/gwbrickner/god-world";

const ISSUE_LABEL = "villager-request";

/** Snapshots after which an answer that changed nothing counts as ignored. The first one
 * may have been on its way when the answer was sent. */
const MAX_ANSWER_SNAPSHOTS = 2;

/** What to ask before an answer is sent, and the button that sends it. */
export const QUESTIONS = {
  yes: { question: "Say yes? They start building.", button: "Yes" },
  no: { question: "Say no? It comes off the board.", button: "No" },
  build_it: { question: "Have it made? A GitHub page opens, and you tap Submit there.", button: "Build it" },
};

/** `requests` is the board as the sim last sent it. `asking` is { id, reply } while the
 * page asks whether that's the answer. `sent` counts the snapshots since an answer went
 * out, by request id. */
export function noRequests() {
  return { requests: [], asking: null, sent: new Map() };
}

export function openCount(world) {
  return world.requests.filter((request) => request.status === "open").length;
}

/** The answers that a request can still get. */
export function repliesFor(request) {
  if (request.status !== "open") return [];
  if (request.can_grant) return ["yes", "no"];
  return request.kind === "idea" ? ["build_it", "no"] : ["no"];
}

/** The cards: those that wait for an answer first, and the oldest first. */
export function requestCards(world) {
  const cards = world.requests.map((request) => ({
    id: request.id,
    title: capitalize(request.title),
    reason: `“${request.reason}”`,
    askers: askersText(request.askers.map((asker) => asker.name)),
    numbers: numbersText(request),
    isBeingMade: request.status === "being_made",
    replies: world.sent.has(request.id) ? [] : repliesFor(request),
    asking: world.asking?.id === request.id ? world.asking.reply : null,
    isSent: world.sent.has(request.id),
    issueUrl: request.kind === "idea" ? issueUrl(request) : null,
  }));
  return [...cards.filter((card) => !card.isBeingMade), ...cards.filter((card) => card.isBeingMade)];
}

/** The first one asked, and the others agree. */
function askersText([first, ...others]) {
  if (others.length === 0) return `${first} asks`;
  if (others.length === 1) return `${first} asks, and ${others[0]} agrees`;
  return `${first} asks, and ${others.length} others agree`;
}

function numbersText(request) {
  const near = request.near_label === undefined ? "" : `Near: ${request.near_label}`;
  const step = request.builds_on === undefined ? "" : `Grows out of: ${request.builds_on}`;
  return [capitalize(request.detail ?? ""), near, step].filter((line) => line !== "").join("\n");
}

/** GitHub's new-issue page, filled in. Nothing is sent until Graeson submits it there. */
export function issueUrl(request) {
  const fields = { title: `Villager request: ${request.title}`, body: request.issue_text, labels: ISSUE_LABEL };
  return `${REPO_URL}/issues/new?${new URLSearchParams(fields)}`;
}

/** Asks on the card whether that's the answer. */
export function withQuestion(world, id, reply) {
  return { ...world, asking: { id, reply } };
}

export function withoutQuestion(world) {
  return { ...world, asking: null };
}

export function withReply(world, id) {
  return { ...world, asking: null, sent: new Map(world.sent).set(id, 0) };
}

/** The board after a snapshot. */
export function boardAfter(world, requests) {
  const canReply = (id, reply) => requests.some((one) => one.id === id && repliesFor(one).includes(reply));
  const isOpen = (id) => requests.some((one) => one.id === id && one.status === "open");
  const sent = [...world.sent].map(([id, count]) => [id, count + 1]);
  return {
    requests,
    asking: world.asking !== null && canReply(world.asking.id, world.asking.reply) ? world.asking : null,
    sent: new Map(sent.filter(([id, count]) => isOpen(id) && count < MAX_ANSWER_SNAPSHOTS)),
  };
}
