import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import {
  MAX_COMMAND,
  commandBody,
  shownCommand,
  withAnswer,
  withSpeedRequest,
  withoutFinished,
} from "../../panel/controls.mjs";
import { apply, emptyWorld } from "../../panel/world.mjs";

function read(path) {
  return JSON.parse(readFileSync(new URL(path, import.meta.url), "utf8"));
}

const example = (name) => read(`../contracts/client/examples/${name}.json`);
const PLAN = "All 8 villagers walk to the well";

const status = (id, name, more) => ({
  type: "command_status",
  tick: 1,
  body: { re: "client-000002", command_id: id, status: name, ...more },
});
const planned = (id) => status(id, "planned", { summary: PLAN });

function after(...messages) {
  return messages.reduce(apply, apply(emptyWorld(), example("welcome")));
}

const shownText = (world) => shownCommand(world)?.text;

function snapshot(mode, untilTick = null) {
  return { type: "snapshot", tick: 1, body: { time_text: "t", speed: { mode, until_tick: untilTick }, villagers: [] } };
}

test("a command is what was typed, for everyone", () => {
  assert.deepEqual(commandBody("  everyone go to the well "), example("command").body);
  assert.equal(commandBody("   "), null);
  const schema = read("../../schemas/messages/client/command.schema.json");
  assert.equal(MAX_COMMAND, schema.properties.text.maxLength);
  assert.equal(commandBody("x".repeat(MAX_COMMAND + 1)).text.length, MAX_COMMAND);
});

test("what can't be undone says so on the button", () => {
  const world = after({ ...planned("c1"), body: { ...planned("c1").body, confirm: "Yes, Tom dies" } });
  assert.equal(shownCommand(world).confirm, "Yes, Tom dies");
});

test("a command goes from thinking to a plan, an answer and the end", () => {
  let world = after(status("c1", "thinking"));
  assert.deepEqual(shownCommand(world), {
    id: "c1",
    text: "The village is thinking…",
    canAnswer: false,
    confirm: "Confirm",
    canClose: false,
  });
  world = apply(world, planned("c1"));
  assert.deepEqual(shownCommand(world), { id: "c1", text: PLAN, canAnswer: true, confirm: "Confirm", canClose: false });
  world = withAnswer(world, "c1");
  assert.deepEqual(shownCommand(world), {
    id: "c1",
    text: `${PLAN}\nTelling the village…`,
    canAnswer: false,
    confirm: "Confirm",
    canClose: false,
  });
  assert.equal(shownCommand(apply(world, status("c1", "carried_out", { summary: PLAN }))), null);
  assert.equal(shownCommand(apply(world, status("c1", "cancelled"))), null);
});

test("what went wrong, or who refused, stays until it's closed", () => {
  let world = after(example("command_status_failed"));
  const { id, text, canClose } = shownCommand(world);
  assert.equal(text, example("command_status_failed").body.detail);
  assert.ok(canClose);
  world = apply(world, status("c9", "carried_out", { summary: PLAN, detail: "Tom refused." }));
  world = withoutFinished(world, id);
  assert.equal(shownText(world), `${PLAN}\nTom refused.`, "only that one was closed");
  assert.equal(shownCommand(withoutFinished(world)), null);
});

test("the oldest plan that waits for an answer comes first", () => {
  const world = after(status("c1", "thinking"), status("c2", "failed", { detail: "No." }), planned("c3"), planned("c4"));
  assert.equal(shownCommand(world).id, "c3");
  assert.equal(shownCommand(withoutFinished(world)).id, "c3", "open ones are never forgotten");
});

test("a plan answered elsewhere leaves this panel too", () => {
  assert.equal(shownCommand(after(planned("c1"), status("c1", "cancelled"))), null);
});

test("a new link starts without commands, because the sim sends the open ones again", () => {
  const world = withSpeedRequest(withAnswer(after(planned("c1")), "c1"), { mode: "fast" });
  const again = apply(world, example("welcome"));
  assert.equal(shownCommand(again), null);
  assert.equal(again.requestedSpeed, null);
  assert.ok(shownCommand(apply(again, planned("c1"))).canAnswer, "the answer may have been lost");
});

test("a requested speed is over once the world runs at it, or after two snapshots", () => {
  const asked = withSpeedRequest(after(snapshot("normal")), { mode: "fast" });
  assert.equal(apply(asked, snapshot("fast")).requestedSpeed, null);
  const waiting = apply(asked, snapshot("normal"));
  assert.equal(waiting.requestedSpeed.body.mode, "fast");
  assert.equal(apply(waiting, snapshot("normal")).requestedSpeed, null);
  const morning = withSpeedRequest(after(snapshot("fast")), { mode: "fast", until: { next: "morning" } });
  assert.notEqual(apply(morning, snapshot("fast")).requestedSpeed, null, "still without an end");
  assert.equal(apply(morning, snapshot("fast", 1800)).requestedSpeed, null);
});
