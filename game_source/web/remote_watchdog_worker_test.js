"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");

const source = fs.readFileSync(__dirname + "/remote_watchdog_worker.js", "utf8");
let now = 10000;
let messageHandler = null;
let intervalHandler = null;
const sent = [];

const context = {
  self: {
    addEventListener: function (name, handler) {
      if (name === "message") messageHandler = handler;
    }
  },
  setInterval: function (handler, milliseconds) {
    assert.equal(milliseconds, 1000);
    intervalHandler = handler;
    return 1;
  },
  fetch: function (_url, options) {
    sent.push(JSON.parse(options.body));
    return Promise.resolve({ ok: true });
  },
  Date: { now: function () { return now; } },
  JSON: JSON,
  Math: Math,
  Number: Number,
  String: String,
  Object: Object,
  Promise: Promise,
  Error: Error
};

vm.runInNewContext(source, context, { filename: "remote_watchdog_worker.js" });
assert.equal(typeof messageHandler, "function", "worker message handler must be installed");
assert.equal(typeof intervalHandler, "function", "watchdog interval must be installed");

function message(data) {
  messageHandler({ data: data });
}
function eventTypes() {
  return sent.flatMap(function (batch) {
    return batch.events.map(function (event) { return event.event_type; });
  });
}

message({
  type: "configure",
  endpoint: "https://example.invalid/ingest",
  clientKey: "test-key",
  sessionId: "test-session",
  startedAt: now
});
message({ type: "game_ready" });
assert.ok(eventTypes().includes("WATCHDOG_READY"), "ready event must be sent");

now += 5500;
intervalHandler();
assert.ok(eventTypes().includes("MAIN_THREAD_STALLED"), "missing main-thread pulses must be detected");

now += 1000;
message({
  type: "pulse",
  at: now,
  diagnostics: { memory: { used_bytes: 123456 } }
});
assert.ok(eventTypes().includes("MAIN_THREAD_RECOVERED"), "a fresh pulse must report recovery");

now += 10000;
intervalHandler();
const heartbeatBatch = sent.flatMap(function (batch) {
  return batch.events;
}).find(function (event) { return event.event_type === "WATCHDOG_HEARTBEAT"; });
assert.ok(heartbeatBatch, "worker must keep reporting while the main thread is stalled");
assert.equal(heartbeatBatch.payload.main_thread_stalled, true);
assert.equal(heartbeatBatch.payload.last_pulse_diagnostics.memory.used_bytes, 123456);

message({ type: "visibility", hidden: true });
const countBeforeHiddenTick = sent.length;
now += 30000;
intervalHandler();
assert.equal(sent.length, countBeforeHiddenTick, "hidden tabs must pause stale-main-thread detection");

message({ type: "visibility", hidden: false });
now += 500;
intervalHandler();
assert.ok(eventTypes().includes("WATCHDOG_RESUMED"), "watchdog must resume after tab visibility returns");

console.log("REMOTE_WATCHDOG_WORKER_TEST_OK: stalled, recovered, heartbeat, memory snapshot, visibility");
