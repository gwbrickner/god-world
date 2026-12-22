import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { envelope, helloBody, read, worldUrl } from "../../panel/messages.mjs";

/** The examples that tests/contracts checks against schemas/. */
function example(name) {
  return readFileSync(new URL(`../contracts/client/examples/${name}.json`, import.meta.url), "utf8");
}

test("the hello is the contract's example", () => {
  assert.deepEqual(envelope("hello", helloBody(), 1, 0), JSON.parse(example("hello_panel")));
  assert.deepEqual(envelope("hello", helloBody(6000), 1, 0), JSON.parse(example("hello_panel_recap")));
  assert.equal(helloBody(0).last_seen_tick, 0, "the very first tick counts too");
});

test("the world is on the page's host, on the port asked for", () => {
  const url = (search) => worldUrl({ hostname: "village", search });
  assert.equal(url(""), "ws://village:8770/v1/client");
  assert.equal(url("?port=9000"), "ws://village:9000/v1/client");
  for (const bad of ["?port=", "?port=0", "?port=99999", "?port=1@elsewhere"]) {
    assert.equal(url(bad), "ws://village:8770/v1/client", bad);
  }
});

test("the sim's messages can be read", () => {
  for (const name of ["welcome", "world_static", "snapshot"]) {
    assert.equal(read(example(name)).type, name);
  }
});

test("anything else is turned down", () => {
  const good = JSON.parse(example("welcome"));
  for (const bad of [{ v: 2 }, { type: 3 }, { tick: null }, { body: null }]) {
    assert.equal(read(JSON.stringify({ ...good, ...bad })), null);
  }
  for (const text of ["", "hello", "null", "[]"]) assert.equal(read(text), null, text);
});
