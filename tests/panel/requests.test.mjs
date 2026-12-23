import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import {
  QUESTIONS,
  REPO_URL,
  issueUrl,
  openCount,
  repliesFor,
  requestCards,
  withQuestion,
  withReply,
} from "../../panel/requests.mjs";
import { apply, emptyWorld } from "../../panel/world.mjs";

function read(path) {
  return JSON.parse(readFileSync(new URL(path, import.meta.url), "utf8"));
}

const asker = (name) => ({ villager_id: name.toLowerCase(), name });
const building = {
  id: "request-1",
  kind: "building",
  title: "A storehouse",
  reason: "Logs everywhere!",
  askers: [asker("Mira")],
  status: "open",
  can_grant: true,
  building: "storehouse",
  near: "forest_1",
  near_label: "The forest",
  detail: "2 builders, 30 wood",
};
const idea = {
  id: "request-2",
  kind: "idea",
  title: "a windmill",
  reason: "My arms hurt.",
  askers: [asker("Ana"), asker("Tom"), asker("Jory")],
  status: "open",
  can_grant: false,
  issue_text: "Ana asked for: a windmill & more\n\nrequest: w1/request-2",
};

const snapshot = (...requests) => ({
  type: "snapshot",
  tick: 1,
  body: { time_text: "t", speed: { mode: "normal", until_tick: null }, villagers: [], requests },
});
const board = (...requests) => apply(emptyWorld(), snapshot(...requests));

test("a card says what, why, who and how much", () => {
  const [first, second] = requestCards(board(building, idea));
  assert.equal(first.title, "A storehouse");
  assert.equal(first.reason, "“Logs everywhere!”");
  assert.equal(first.askers, "Mira asks");
  assert.equal(first.numbers, "2 builders, 30 wood\nNear: The forest");
  assert.deepEqual([second.title, second.numbers], ["A windmill", ""]);
  assert.equal(second.askers, "Ana asks, and 2 others agree");
  const two = { ...idea, askers: idea.askers.slice(0, 2) };
  assert.equal(requestCards(board(two))[0].askers, "Ana asks, and Tom agrees");
});

test("a card says what an idea grows out of", () => {
  const idea = { ...building, id: "request-3", kind: "idea", builds_on: "field", issue_text: "Why: hm" };
  delete idea.near_label;
  delete idea.detail;
  const [card] = requestCards({ ...emptyWorld(), requests: [idea] });
  assert.equal(card.numbers, "Grows out of: field");
});

test("yes is only for what the game has, and build it for what it doesn't", () => {
  assert.deepEqual(repliesFor(building), ["yes", "no"]);
  assert.deepEqual(repliesFor({ ...building, can_grant: false }), ["no"], "no room for it anymore");
  assert.deepEqual(repliesFor(idea), ["build_it", "no"]);
  assert.deepEqual(repliesFor({ ...idea, status: "being_made" }), []);
});

test("every answer in the contract has its question", () => {
  const schema = read("../../schemas/messages/client/request_answer.schema.json");
  assert.deepEqual(Object.keys(QUESTIONS).sort(), [...schema.properties.answer.enum].sort());
});

test("the lead's example board shows", () => {
  const example = read("../contracts/client/examples/snapshot_requests.json");
  const world = apply(emptyWorld(), example);
  assert.equal(requestCards(world).length, example.body.requests.length);
  assert.ok(requestCards(world).every((card) => card.title !== "" && card.askers !== ""));
});

test("what's being made comes last, and doesn't count as waiting", () => {
  const world = board({ ...idea, status: "being_made" }, building);
  assert.deepEqual(requestCards(world).map((card) => [card.id, card.isBeingMade]), [
    ["request-1", false],
    ["request-2", true],
  ]);
  assert.equal(openCount(world), 1);
  assert.equal(openCount(emptyWorld()), 0);
});

test("build it leads to a filled-in GitHub page", () => {
  const url = new URL(issueUrl(idea));
  assert.equal(url.origin + url.pathname, `${REPO_URL}/issues/new`);
  assert.equal(url.searchParams.get("title"), "Villager request: a windmill");
  assert.equal(url.searchParams.get("body"), idea.issue_text);
  assert.equal(url.searchParams.get("labels"), "villager-request");
  assert.equal(requestCards(board(building))[0].issueUrl, null);
});

test("a question stays through snapshots, until that answer isn't possible anymore", () => {
  let world = withQuestion(board(building), "request-1", "yes");
  assert.equal(requestCards(world)[0].asking, "yes");
  world = apply(world, snapshot(building));
  assert.equal(requestCards(world)[0].asking, "yes");
  world = apply(world, snapshot({ ...building, can_grant: false }));
  assert.equal(requestCards(world)[0].asking, null);
});

test("an answer is sent once, and can be given again if nothing came of it", () => {
  let world = withReply(withQuestion(board(building), "request-1", "yes"), "request-1");
  const card = () => requestCards(world)[0];
  assert.deepEqual([card().replies, card().isSent, card().asking], [[], true, null]);
  world = apply(world, snapshot(building));
  assert.ok(card().isSent, "that snapshot may have been on its way");
  world = apply(world, snapshot(building));
  assert.deepEqual(card().replies, ["yes", "no"]);
  world = apply(withReply(world, "request-1"), snapshot());
  assert.equal(world.sent.size, 0, "answered and gone");
});

test("a new link forgets the answers, because they may have been lost", () => {
  const world = apply(withReply(board(building), "request-1"), read("../contracts/client/examples/welcome.json"));
  assert.equal(world.sent.size, 0);
});
