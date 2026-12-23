import assert from "node:assert/strict";
import { test } from "node:test";
import { askUpdates, updatesCard } from "../../panel/updates.mjs";

test("without a switch nothing shows", () => {
  assert.equal(updatesCard(null), null);
});

test("the button does the other thing", () => {
  const on = updatesCard({ frozen: false, why: "", version: "abc1234" });
  assert.match(on.text, /by themselves.*abc1234/);
  assert.equal(on.next, true);
  const off = updatesCard({ frozen: true, why: "a wedding", version: "" });
  assert.equal(off.text, "Updates are stopped (a wedding).");
  assert.equal(off.next, false);
});

test("it asks, and tells only when it's pressed", async () => {
  const sent = [];
  const state = { frozen: true, why: "", version: "" };
  const fetch = async (path, how) => {
    sent.push([path, how.method, how.body]);
    return { ok: true, json: async () => state };
  };
  assert.deepEqual(await askUpdates(fetch), state);
  assert.deepEqual(await askUpdates(fetch, false), state);
  assert.deepEqual(sent, [
    ["updates", undefined, undefined],
    ["updates", "POST", '{"frozen":false}'],
  ]);
});

test("no switch on this server, and no server", async () => {
  assert.equal(await askUpdates(async () => ({ ok: false })), null);
  assert.equal(
    await askUpdates(async () => {
      throw new TypeError("no network");
    }),
    null,
  );
});
