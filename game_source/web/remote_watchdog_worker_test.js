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
assert.equal(typeof messageHandler, "function");
assert.equal(typeof intervalHandler, "function");

function message(data) {
  messageHandler({ data: data });
}
function allEvents() {
  return sent.flatMap(function (batch) { return batch.events; });
}
function eventTypes() {
  return allEvents().map(function (event) { return event.event_type; });
}
function lastEvent(type) {
  return allEvents().filter(function (event) { return event.event_type === type; }).slice(-1)[0];
}

message({
  type: "configure",
  endpoint: "https://example.invalid/ingest",
  clientKey: "test-key",
  sessionId: "test-session",
  startedAt: now
});
message({ type: "checkpoint", stage: "game._ready:spawn_infected:start" });
message({
  type: "stage_complete",
  stage: "game._ready:build_environment",
  next_stage: "game._ready:build_chapter_layout:start",
  duration_ms: 312.6
});
assert.ok(eventTypes().includes("STARTUP_STAGE_COMPLETE"));
assert.equal(lastEvent("STARTUP_STAGE_COMPLETE").payload.stage, "game._ready:build_environment");
assert.equal(lastEvent("STARTUP_STAGE_COMPLETE").payload.duration_ms, 312.6);
assert.equal(lastEvent("STARTUP_STAGE_COMPLETE").payload.slow_stage, true);
assert.match(lastEvent("STARTUP_STAGE_COMPLETE").payload.line, /duration_ms=312\.6/);

/* The browser main thread stalls before Godot has finished its first scene. */
now += 5000;
intervalHandler();
assert.ok(eventTypes().includes("STARTUP_MAIN_THREAD_STALLED"));
assert.equal(lastEvent("STARTUP_MAIN_THREAD_STALLED").payload.game_ready, false);
assert.equal(lastEvent("STARTUP_MAIN_THREAD_STALLED").payload.last_checkpoint, "game._ready:spawn_infected:start");
assert.match(lastEvent("STARTUP_MAIN_THREAD_STALLED").payload.line, /browser_startup_main_thread_stalled=true/);

/* The browser becomes responsive again while Godot is still starting. */
now += 500;
message({ type: "browser_pulse", at: now, diagnostics: { checkpoint: "game._ready:spawn_infected:complete" } });
assert.ok(eventTypes().includes("STARTUP_MAIN_THREAD_RECOVERED"));

message({ type: "game_ready" });
assert.ok(eventTypes().includes("WATCHDOG_READY"));
assert.match(lastEvent("WATCHDOG_READY").payload.line, /watchdog_version=qzdiag-startup-v8/);

/* Browser JS is alive, but Godot stops sending _process() ticks. */
now += 5000;
message({ type: "browser_pulse", at: now, diagnostics: { memory: { used_bytes: 123456 } } });
now += 500;
intervalHandler();
assert.ok(eventTypes().includes("GODOT_LOOP_STALLED"));
assert.ok(!eventTypes().includes("MAIN_THREAD_STALLED"));
assert.match(lastEvent("GODOT_LOOP_STALLED").payload.line, /godot_loop_stalled=true/);
assert.equal(lastEvent("GODOT_LOOP_STALLED").payload.threshold_ms, 4000);

/* Worker keeps reporting while the Godot process is stalled. */
now += 5000;
message({ type: "browser_pulse", at: now });
intervalHandler();
assert.ok(eventTypes().includes("WATCHDOG_HEARTBEAT"));
assert.match(lastEvent("WATCHDOG_HEARTBEAT").payload.line, /godot_loop_stalled=true/);

/* Godot returns and the Worker reports recovery. */
now += 500;
message({ type: "godot_tick", at: now, diagnostics: { memory_used_bytes: 123456 } });
assert.ok(eventTypes().includes("GODOT_LOOP_RECOVERED"));

/* Both browser and Godot pulses stop: the browser main thread is stalled. */
now += 5500;
intervalHandler();
assert.ok(eventTypes().includes("MAIN_THREAD_STALLED"));
assert.match(lastEvent("MAIN_THREAD_STALLED").payload.line, /browser_main_thread_stalled=true/);

message({ type: "browser_pulse", at: now + 100 });
assert.ok(eventTypes().includes("MAIN_THREAD_RECOVERED"));

message({ type: "visibility", hidden: true });
const countBeforeHiddenTick = sent.length;
now += 30000;
intervalHandler();
assert.equal(sent.length, countBeforeHiddenTick, "hidden tabs pause stale-thread detection");

message({ type: "visibility", hidden: false });
now += 500;
intervalHandler();

console.log("REMOTE_WATCHDOG_WORKER_TEST_OK: Godot loop stall, browser stall, heartbeats, recoveries, visibility");
