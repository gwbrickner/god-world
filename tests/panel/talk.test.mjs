import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { isTalking, sayBody, talkPage, withOrdered, withTalkOpen } from "../../panel/talk.mjs";
import { apply, emptyWorld } from "../../panel/world.mjs";

const said = (from, text, more = {}) => ({ from, text, tick: 5, ...more });
const chat = (more = {}) => ({ villager_id: "mira", lines: [], is_thinking: false, ...more });

function village() {
  const villagers = [
    { id: "mira", name: "Mira Holt", family: "holt" },
    { id: "tom", name: "Tom Holt", family: "holt" },
  ];
  return apply(emptyWorld(), { type: "world_static", tick: 0, body: { island_radius: 60, places: [], villagers } });
}

const heard = (world, body) => apply(world, { type: "chat_state", tick: 5, body });

test("a talk shows the lines, what's being written, and what happened in between", () => {
  let world = withTalkOpen(village(), "mira");
  assert.equal(talkPage(world).lines[0].text, "Looking for Mira…");
  world = heard(world, chat({ lines: [said("god", "Hello.")], is_thinking: true }));
  assert.equal(talkPage(world).writing, "Mira is thinking…");
  world = heard(world, chat({ lines: [said("god", "Hello.")], is_thinking: true, so_far: "Good mor" }));
  assert.equal(talkPage(world).writing, "Good mor …");
  world = heard(world, chat({ lines: [said("god", "Hello."), said("villager", "Good morning."), said("note", "It rains.")] }));
  const page = talkPage(world);
  assert.deepEqual(page.lines.map((line) => line.from), ["god", "villager", "note"]);
  assert.equal(page.writing, "");
  assert.equal(page.firstName, "Mira");
});

test("he can speak only while the talk goes on", () => {
  let world = heard(withTalkOpen(village(), "mira"), chat());
  assert.deepEqual(sayBody(world, "  Hello. "), { villager_id: "mira", do: "say", text: "Hello." });
  assert.equal(sayBody(world, "   "), null);
  world = heard(world, chat({ lines: [said("god", "Hello.")], ended: "The talk is over." }));
  assert.equal(isTalking(world), false);
  assert.equal(sayBody(world, "One more thing"), null);
  assert.equal(talkPage(world).lines.at(-1).text, "The talk is over.");
});

test("a line can become an order once, unless they took it for one", () => {
  const lines = [said("god", "Go to the well.", { asks: true }), said("god", "Rest a bit.")];
  let world = heard(withTalkOpen(village(), "mira"), chat({ lines }));
  assert.deepEqual(talkPage(world).lines.map((line) => line.canOrder), [false, true]);
  world = withOrdered(world, 1);
  assert.deepEqual(talkPage(world).lines.map((line) => line.canOrder), [false, false]);
});

test("a talk that can't begin says why and leaves the other one alone", () => {
  let world = heard(withTalkOpen(village(), "mira"), chat({ lines: [said("god", "Hello.")] }));
  world = heard(withTalkOpen(world, "tom"), chat({ villager_id: "tom", ended: "You're talking with Mira Holt already." }));
  assert.equal(talkPage(world).lines[0].text, "You're talking with Mira Holt already.");
  assert.equal(world.chat.villager_id, "mira");
  assert.equal(talkPage(withTalkOpen(world, "mira")).lines[0].text, "Hello.");
});

test("it reads the contract's example", () => {
  const url = new URL("../contracts/client/examples/chat_state.json", import.meta.url);
  const example = JSON.parse(readFileSync(url, "utf8"));
  const world = apply(withTalkOpen(village(), example.body.villager_id), example);
  assert.equal(talkPage(world).lines.length >= example.body.lines.length, true);
});
