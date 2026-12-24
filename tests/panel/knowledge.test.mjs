import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { eraLine, eraSign, eraTitle, known, learning } from "../../panel/knowledge.mjs";
import { apply, emptyWorld } from "../../panel/world.mjs";

function example(name) {
  return JSON.parse(readFileSync(new URL(`../contracts/client/examples/${name}.json`, import.meta.url), "utf8"));
}

const techs = (body) => ({ type: "techs", tick: 1, body: { known: [], learnable: [], ...body } });
const inEra = (label) => ({ ...emptyWorld(), era: { id: label.toLowerCase(), label } });

test("an older world's techs show too, closest to done first", () => {
  const world = [example("welcome"), example("techs")].reduce(apply, emptyWorld());
  assert.deepEqual(
    learning(world).map((skill) => [skill.title, Math.floor(skill.share * 100), skill.isKey]),
    [["Timber framing", 35, false], ["The wheel", 6, false]],
  );
  assert.deepEqual(known(world).map((skill) => skill.title), ["Carpentry"]);
  assert.deepEqual(known(world)[0].unlocks, []);
  assert.equal(eraLine(world), "");
});

test("a skill says that it's a key one, and what it makes possible", () => {
  const wheel = { id: "the_wheel", label: "The wheel", line: "It turns.", key: true, unlocks: ["Learning: milling"], progress: 700, cost: 600 };
  const [skill] = learning(apply(emptyWorld(), techs({ learnable: [wheel] })));
  assert.deepEqual([skill.isKey, skill.line, skill.unlocks, skill.share], [true, "It turns.", ["Learning: milling"], 1]);
});

test("what they learned last comes first", () => {
  const one = (id, tick) => ({ id, label: id, line: "x", tick });
  const world = apply(emptyWorld(), techs({ known: [one("a", 1), one("b", 2)] }));
  assert.deepEqual(known(world).map((skill) => skill.id), ["b", "a"]);
});

test("how far the next age is", () => {
  const at = (key) => eraLine(apply(inEra("Medieval"), techs({ key })));
  assert.equal(at({ known: 3, all: 8 }), "3 of 8 key skills known. With all of them, a new age begins.");
  assert.match(at({ known: 8, all: 8 }), /about to begin/);
  assert.equal(at({ known: 0, all: 0 }), "", "the last age there is");
});

test("the age is on the sign, and so is its festival", () => {
  assert.equal(eraTitle(emptyWorld()), "");
  assert.equal(eraSign(emptyWorld()), "");
  assert.equal(eraSign(inEra("Medieval")), "The Medieval age");
  const snapshot = example("snapshot");
  snapshot.body.era = { id: "renaissance", label: "Renaissance" };
  snapshot.body.festival = { until_tick: 9999999 };
  assert.equal(eraSign(apply(emptyWorld(), snapshot)), "They celebrate a new age: the Renaissance");
  delete snapshot.body.festival;
  delete snapshot.body.era;
  const after = apply(inEra("Renaissance"), snapshot);
  assert.equal(eraSign(after), "The Renaissance age", "a snapshot without it changes nothing");
});
