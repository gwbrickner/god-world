import assert from "node:assert/strict";
import { test } from "node:test";
import { browserStorage, lastSeen } from "../../panel/last-seen.mjs";

function pretendStorage() {
  const kept = new Map();
  return { kept, getItem: (key) => kept.get(key) ?? null, setItem: (key, text) => kept.set(key, text) };
}

test("the tick is kept, also by the next page", () => {
  const storage = pretendStorage();
  assert.equal(lastSeen(storage, "ws://village").read(), null, "someone new");
  lastSeen(storage, "ws://village").write(0);
  assert.equal(lastSeen(storage, "ws://village").read(), 0);
  lastSeen(storage, "ws://village").write(4321);
  assert.equal(lastSeen(storage, "ws://village").read(), 4321);
});

test("each world has its own", () => {
  const storage = pretendStorage();
  lastSeen(storage, "ws://village:8770").write(9);
  assert.equal(lastSeen(storage, "ws://village:9000").read(), null);
});

test("something else in the storage doesn't count", () => {
  for (const text of ["", "soon", "-4", "1.5", "1e9"]) {
    assert.equal(lastSeen({ getItem: () => text }, "ws://village").read(), null, text);
  }
});

test("without storage there's just no recap", () => {
  const refuse = () => {
    throw new Error("not allowed");
  };
  for (const storage of [null, { getItem: refuse, setItem: refuse }]) {
    const seen = lastSeen(storage, "ws://village");
    seen.write(5);
    assert.equal(seen.read(), null);
  }
  assert.equal(browserStorage({ get localStorage() { return refuse(); } }), null);
  assert.equal(browserStorage({ localStorage: 3 }), 3);
});
