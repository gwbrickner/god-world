import assert from "node:assert/strict";
import { beforeEach, test } from "node:test";
import { Connection, RETRY_MS, SILENCE_MS, UNREADABLE, WELCOME_MS } from "../../panel/connection.mjs";

let sockets, timer, heard, statuses, connection;

class PretendSocket {
  sent = [];
  isClosed = false;
  constructor(url) {
    this.url = url;
    sockets.push(this);
  }
  send(text) {
    this.sent.push(JSON.parse(text));
  }
  close() {
    this.isClosed = true;
  }
  get(type, tick = 0) {
    this.onmessage({ data: JSON.stringify({ v: 1, type, id: "sim-1", tick, body: {} }) });
  }
}

beforeEach(() => {
  [sockets, heard, statuses, timer] = [[], [], [], null];
  connection = new Connection("ws://village", {
    onMessage: (message) => heard.push(message.type),
    onStatus: (isOpen, reason) => statuses.push([isOpen, reason]),
    makeSocket: (url) => new PretendSocket(url),
    timers: { set: (run, ms) => (timer = { run, ms }), clear: () => (timer = null) },
  });
  connection.connect();
});

const last = () => sockets.at(-1);

test("it says hello first, and passes messages on", () => {
  last().onopen();
  assert.deepEqual(last().sent.map((m) => [m.type, m.id, m.body.kind]), [["hello", "client-000001", "panel"]]);
  last().get("welcome");
  last().get("snapshot", 7);
  assert.deepEqual(heard, ["welcome", "snapshot"]);
  assert.deepEqual(statuses, [[true, ""]]);
});

test("it waits longer after each failed try, up to a limit", () => {
  const waits = [];
  for (let i = 0; i < RETRY_MS.length + 1; i++) {
    last().onclose({ reason: "" });
    waits.push(timer.ms);
    timer.run();
  }
  assert.deepEqual(waits, [...RETRY_MS, RETRY_MS.at(-1)]);
  assert.equal(sockets.length, waits.length + 1);
});

test("once welcomed, the waits start over and hello has the last tick", () => {
  last().onclose({ reason: "" });
  timer.run();
  last().onopen();
  last().get("welcome", 40);
  last().get("snapshot", 41);
  last().onclose({ reason: "" });
  assert.equal(timer.ms, RETRY_MS[0]);
  timer.run();
  last().onopen();
  assert.deepEqual([last().sent[0].tick, last().sent[0].id], [41, "client-000001"]);
});

test("a hello that gets no answer counts as a failed try", () => {
  last().onopen();
  assert.equal(timer.ms, WELCOME_MS);
  timer.run();
  assert.ok(last().isClosed);
  assert.equal(timer.ms, RETRY_MS[0]);
});

test("a link that went quiet is replaced, and its late events don't count", () => {
  last().get("welcome");
  assert.equal(timer.ms, SILENCE_MS);
  timer.run();
  const old = last();
  assert.ok(old.isClosed);
  timer.run();
  old.onclose({ reason: "" });
  old.get("snapshot");
  assert.equal(sockets.length, 2);
  assert.deepEqual(heard, ["welcome"]);
  assert.deepEqual(statuses, [[true, ""], [false, ""]]);
});

test("the sim's reason is passed on", () => {
  last().onclose({ reason: "bad hello" });
  assert.deepEqual(statuses, [[false, "bad hello"]]);
});

test("a message it can't read ends the link with a reason", () => {
  last().onmessage({ data: '{"v": 2}' });
  assert.ok(last().isClosed);
  assert.deepEqual(statuses, [[false, UNREADABLE]]);
});

test("trying now skips the wait, and never opens a second link", () => {
  connection.connect();
  assert.equal(sockets.length, 1);
  last().onclose({ reason: "" });
  connection.connect();
  assert.equal(sockets.length, 2);
  assert.equal(timer.ms, WELCOME_MS);
});

test("it only sends while the world is there", () => {
  last().onopen();
  assert.equal(connection.send("set_speed", { mode: "fast" }), null, "not welcomed yet");
  last().get("welcome");
  last().get("snapshot", 7);
  assert.equal(connection.send("set_speed", { mode: "fast" }), "client-000002", "the id, for the answer");
  assert.deepEqual(last().sent[1], { v: 1, type: "set_speed", id: "client-000002", tick: 7, body: { mode: "fast" } });
  last().onclose({ reason: "" });
  assert.equal(connection.send("set_speed", { mode: "fast" }), null);
  timer.run();
  assert.equal(connection.send("set_speed", { mode: "fast" }), null, "the new link isn't welcomed either");
});

test("hello says what this viewer saw last, fresh each time", () => {
  let tick = null;
  connection = new Connection("ws://village", {
    onMessage() {},
    onStatus() {},
    lastSeenTick: () => tick,
    makeSocket: (url) => new PretendSocket(url),
    timers: { set: (run, ms) => (timer = { run, ms }), clear: () => (timer = null) },
  });
  connection.connect();
  last().onopen();
  assert.ok(!("last_seen_tick" in last().sent[0].body), "someone new");
  last().onclose({ reason: "" });
  tick = 500;
  timer.run();
  last().onopen();
  assert.equal(last().sent[0].body.last_seen_tick, 500);
});
