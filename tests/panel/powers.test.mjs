import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import { test } from "node:test";
import { cardFor, hit, shapes, targetAt, WHOLE } from "../../panel/map.mjs";
import { aimHint, pictureOf, powerBody, pressed, targets, withAim, withoutPower, withPower, withSentPower } from "../../panel/powers.mjs";
import { apply, emptyWorld } from "../../panel/world.mjs";

function example(name) {
  return JSON.parse(readFileSync(new URL(`../contracts/client/examples/${name}.json`, import.meta.url), "utf8"));
}

const POWERS = [
  { id: "gift_wood", label: "Gift of wood", line: "Leaves wood.", needs: "spot", dangerous: false, count: 20 },
  { id: "heal", label: "Heal", line: "Gets well.", needs: "villager", dangerous: false },
  { id: "bless_field", label: "Bless a field", line: "More.", needs: "place", dangerous: false },
  { id: "dream", label: "Dream", line: "They dream.", needs: "villager", dangerous: false, asks: ["text"] },
  { id: "omen", label: "Lights", line: "Lights.", needs: "nothing", dangerous: false, asks: ["hour"] },
  { id: "strike", label: "Lightning", line: "It strikes.", needs: "villager", dangerous: true },
];

/** A village with these powers, a field and a building site. */
function village() {
  const statics = example("world_static_powers");
  statics.body.powers = POWERS;
  statics.body.places.push({ id: "field_1", label: "field", x: 20, z: 20, radius: 3, provides: [], building: "field" });
  const snapshot = example("snapshot_gifts");
  snapshot.body.fields = [{ place: "field_1", state: "growing" }];
  return [example("welcome"), statics, snapshot].reduce(apply, emptyWorld());
}

test("the powers come from the world", () => {
  assert.deepEqual(village().powers.map((power) => power.id), POWERS.map((power) => power.id));
  assert.deepEqual(apply(emptyWorld(), example("world_static")).powers, [], "an older world has none");
});

test("the pictures are the PC app's", () => {
  const folder = (path) => new URL(`../../${path}/`, import.meta.url);
  const [app, panel] = [folder("sim/client/look/ui/powers"), folder("panel/powers")];
  const names = readdirSync(app).filter((name) => name.endsWith(".svg"));
  assert.ok(names.includes("heal.svg"));
  assert.deepEqual(readdirSync(panel), names, "copy them from sim/client/look/ui/powers");
  for (const name of names) assert.equal(readFileSync(new URL(name, panel), "utf8"), readFileSync(new URL(name, app), "utf8"), name);
  assert.equal(pictureOf({ id: "heal" }), "powers/heal.svg");
});

test("a gift needs a spot and has the usual number", () => {
  let world = withPower(village(), "gift_wood");
  assert.equal(powerBody(world), null);
  assert.match(aimHint(world), /Tap the spot/);
  world = withAim(world, { at: { x: 6, z: 5 } });
  assert.deepEqual(powerBody(world), { power: "gift_wood", at: { x: 6, z: 5 }, count: 20 });
  for (const wrong of ["", "0", "2.5", "1001", "many"]) assert.equal(powerBody(withAim(world, { count: wrong })), null, wrong);
  assert.equal(powerBody(withAim(world, { count: "9" })).count, 9);
});

test("a second quick tap does nothing, and the sim's own words are shown", () => {
  const first = pressed(withAim(withPower(village(), "gift_wood"), { at: { x: 6, z: 5 } }));
  assert.equal(first.body.power, "gift_wood");
  let world = withSentPower(first.world, "client-000007");
  assert.equal(pressed(world).body, null);
  assert.equal(withAim(world, { count: "5" }), world, "what was sent stays");
  const answer = (re) => ({ type: "power_result", tick: 9, body: { re, power: "gift_wood", done: false, text: "Nobody could get it there." } });
  assert.equal(apply(world, answer("client-000006")).aim.step, "sent", "that was another one");
  world = apply(world, answer("client-000007"));
  assert.equal(aimHint(world), "Nobody could get it there.");
  assert.equal(pressed(world).body, null);
  assert.equal(withoutPower(world).aim, null);
});

test("a dangerous one asks once more, and a change asks again", () => {
  const tom = withAim(withPower(village(), "strike"), { target: "tom" });
  const asked = pressed(tom);
  assert.equal(asked.body, null);
  assert.equal(aimHint(asked.world), "Lightning: Tom Holt? This can't be taken back.");
  assert.deepEqual(pressed(asked.world).body, { power: "strike", target: "tom" });
  assert.equal(pressed(withAim(asked.world, { target: "mira" })).body, null);
});

test("the last step is only offered for somebody who had all the others", () => {
  const world = village();
  world.powers = [{ ...POWERS.at(-1), step: 5 }];
  assert.deepEqual(targets(withPower(world, "strike")), []);
  assert.match(aimHint(withPower(world, "strike")), /The other steps come first/);
  assert.equal(powerBody(withAim(withPower(world, "strike"), { target: "tom" })), null);
  world.villagers = world.villagers.map((who) => ({ ...who, punished: who.id === "tom" ? 4 : 3 }));
  assert.deepEqual(targets(withPower(world, "strike"))[0].list, [{ id: "tom", label: "Tom Holt" }]);
});

test("text and hour, for those that ask", () => {
  const dream = withAim(withPower(village(), "dream"), { target: "tom" });
  assert.equal(powerBody(dream), null);
  assert.deepEqual(powerBody(withAim(dream, { text: " The sea " })), { power: "dream", target: "tom", text: "The sea" });
  const omen = withPower(village(), "omen");
  assert.deepEqual(powerBody(omen), { power: "omen" }, "right now");
  assert.deepEqual(powerBody(withAim(omen, { hour: "21" })), { power: "omen", hour: 21 });
  assert.deepEqual(powerBody(withAim(omen, { hour: "0" })), { power: "omen", hour: 0 });
});

test("what it can be used on", () => {
  assert.deepEqual(targets(withPower(village(), "gift_wood")), []);
  const people = targets(withPower(village(), "heal"));
  assert.deepEqual(people.map((group) => group.label), ["Villagers"]);
  const places = targets(withPower(village(), "bless_field"));
  assert.deepEqual(places.find((group) => group.label === "Fields").list, [{ id: "field_1", label: "Field" }]);
  assert.equal(powerBody(withAim(withPower(village(), "heal"), { target: "gone" })), null);
});

test("a power for fields or building sites only offers those", () => {
  const world = village();
  const labels = (on) => {
    const powers = [{ ...POWERS[2], on }];
    return targets(withPower({ ...world, powers }, "bless_field")).map((group) => group.label);
  };
  assert.deepEqual(labels("field"), ["Fields"]);
  assert.ok(!labels("site").includes("Fields") && !labels("site").includes("Other places"));
  const bare = { ...world, powers: [{ ...POWERS[2], on: "field" }], fields: [] };
  assert.equal(aimHint(withPower(bare, "bless_field")), "There are no fields yet.");
});

test("the same name twice gets a number", () => {
  const world = village();
  world.places = [...world.places, { ...world.places.at(-1), id: "field_2" }];
  world.fields = [...world.fields, { place: "field_2", state: "empty" }];
  const fields = targets(withPower(world, "bless_field")).find((group) => group.label === "Fields");
  assert.deepEqual(fields.list.map((one) => one.label), ["Field 1", "Field 2"]);
});

test("a tap on the map finds what the power needs", () => {
  const world = village();
  const who = world.villagers[0];
  assert.equal(targetAt(world, WHOLE, { x: who.x, z: who.z }, "villager"), who.id);
  assert.equal(targetAt(world, WHOLE, { x: 20, z: 20 }, "place"), "field_1");
  assert.equal(targetAt(world, WHOLE, { x: -55, z: -55 }, "place"), null);
});

test("gifts that still lie there are on the map", () => {
  const world = village();
  const gifts = shapes(world).filter((shape) => shape.type === "gift");
  assert.equal(gifts.length, example("snapshot_gifts").body.gifts.length);
  const [gift] = gifts;
  assert.equal(cardFor(world, { type: "gift", id: gift.id }).title, `${gift.count} ${gift.item}`);
  assert.notEqual(hit(world, { ...WHOLE, zoom: 6 }, gift, (it) => it.type === "gift"), null);
});

test("when the link was lost in between, nobody knows", () => {
  const sent = withSentPower(pressed(withPower(village(), "omen")).world, "client-000003");
  assert.match(aimHint(apply(sent, example("welcome"))), /not sure/);
});
