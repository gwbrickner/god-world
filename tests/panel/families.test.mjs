import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { childrenOf, familyLine, familyTree, partnerText, personOf, treeCard } from "../../panel/families.mjs";
import { apply, emptyWorld } from "../../panel/world.mjs";

function example(name) {
  return JSON.parse(readFileSync(new URL(`../contracts/client/examples/${name}.json`, import.meta.url), "utf8"));
}

const world = apply(emptyWorld(), example("families"));

const person = (id, age, parents = [], partner = null, more = {}) => ({
  id,
  name: id,
  family: "x",
  age,
  parents,
  partner: partner === null ? null : { villager_id: partner, stage: "married" },
  ...more,
});
const withPeople = (people) => apply(emptyWorld(), { type: "families", tick: 1, body: { people } });

test("a card says their age, who they're with and how many children they have", () => {
  assert.equal(familyLine(world, "v-oskar"), "41 · Married to Lise Fenn · 1 child");
  assert.equal(familyLine(world, "v-bram"), "2");
  assert.equal(familyLine(world, "nobody"), "", "before the families are known");
  const courting = { ...personOf(world, "v-lise"), partner: { villager_id: "v-oskar", stage: "courting" } };
  assert.equal(partnerText(world, courting), "Courting Oskar Fenn");
  assert.deepEqual(childrenOf(world, "v-hanne").map((one) => one.id), ["v-oskar"]);
});

test("the tree starts with the oldest who have no parents here, and each couple is drawn once", () => {
  const [hanne] = familyTree(world);
  assert.equal(familyTree(world).length, 1);
  assert.deepEqual([hanne.id, hanne.isDead, hanne.partner], ["v-hanne", true, null]);
  const [oskar] = hanne.children;
  assert.deepEqual([oskar.id, oskar.partner.id], ["v-oskar", "v-lise"], "Lise has no parents here, so she's with him");
  assert.deepEqual(oskar.children.map((child) => child.id), ["v-bram"]);
});

test("half-siblings, two founding couples and a couple of cousins", () => {
  const tree = familyTree(
    withPeople([
      person("ana", 60, [], "bo"),
      person("bo", 62, [], "ana"),
      person("cy", 58, [], "di"),
      person("di", 57, [], "cy"),
      person("ed", 30, ["ana", "bo"], "fay"),
      person("fay", 29, ["cy", "di"], "ed"),
      person("gil", 4, ["ed", "fay"]),
      person("hal", 20, ["bo"]),
    ]),
  );
  assert.deepEqual(
    tree.map((root) => [root.id, root.partner.id]),
    [["bo", "ana"], ["cy", "di"]],
  );
  assert.deepEqual(tree[0].children.map((child) => child.id), ["ed", "hal"]);
  assert.equal(tree[0].children[0].partner.id, "fay");
  assert.deepEqual(tree[1].children, [], "Fay is drawn once, with Ed");
  assert.deepEqual(tree[0].children[0].children.map((child) => child.id), ["gil"]);
});

test("a tap on someone says how they are, or when and why they died", () => {
  const card = { id: "v-oskar", activity: "chopping wood", job: "woodcutter" };
  assert.deepEqual(treeCard(world, "v-oskar", card), {
    title: "Oskar Fenn",
    lines: ["41 · Married to Lise Fenn · 1 child", "Chopping wood", "Woodcutter"],
  });
  assert.deepEqual(treeCard(world, "v-hanne", undefined), {
    title: "Hanne Fenn",
    lines: ["Died of old age at 74", "Autumn day 6, year 2"],
  });
  assert.equal(treeCard(world, "nobody", undefined), null);
});
