"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");

const source = fs.readFileSync(__dirname + "/remote_watchdog.js", "utf8");
let pulseHandler = null;
let nextWorkerId = 0;
const workers = [];
const windowListeners = {};
const documentListeners = {};

class FakeWorker {
  constructor(url, options) {
    this.url = url;
    this.options = options || {};
    this.messages = [];
    this.listeners = {};
    workers.push(this);
  }
  postMessage(data) {
    this.messages.push(data);
  }
  addEventListener(name, handler) {
    this.listeners[name] = handler;
  }
}

const fakeWindow = {
  QZDiag: undefined,
  location: { pathname: "/quarantine-zone-game/" },
  innerWidth: 1280,
  innerHeight: 720,
  setInterval: function (handler, milliseconds) {
    assert.equal(milliseconds, 1000);
    pulseHandler = handler;
    return ++nextWorkerId;
  },
  addEventListener: function (name, handler) {
    windowListeners[name] = handler;
  }
};

const fakeDocument = {
  currentScript: { src: "https://example.invalid/game/remote_watchdog.js?v=test" },
  baseURI: "https://example.invalid/game/",
  visibilityState: "visible",
  hidden: false,
  addEventListener: function (name, handler) {
    documentListeners[name] = handler;
  }
};

const fakePerformance = {
  now: function () { return 100; },
  memory: {
    usedJSHeapSize: 1024,
    totalJSHeapSize: 2048,
    jsHeapSizeLimit: 4096
  }
};

const context = {
  window: fakeWindow,
  document: fakeDocument,
  navigator: {
    userAgent: "QZ watchdog page test",
    hardwareConcurrency: 8
  },
  performance: fakePerformance,
  Worker: FakeWorker,
  URL: URL,
  Date: Date,
  Math: Math,
  JSON: JSON,
  Object: Object,
  String: String,
  Number: Number,
  fetch: function () {
    return Promise.resolve({ ok: true });
  }
};

vm.runInNewContext(source, context, { filename: "remote_watchdog.js" });

assert.equal(workers.length, 1, "watchdog should create its Worker immediately");
const worker = workers[0];
assert.equal(worker.options.name, "QZRemoteWatchdog");
assert.equal(worker.url.searchParams.get("v"), "qzdiag-startup-v8");
assert.equal(typeof pulseHandler, "function", "browser pulse timer should start before game-ready");

const configureIndex = worker.messages.findIndex(message => message.type === "configure");
const initialPulseIndex = worker.messages.findIndex(message => message.type === "browser_pulse");
assert.ok(configureIndex >= 0, "Worker should receive its configuration");
assert.ok(initialPulseIndex > configureIndex, "initial browser pulse should follow Worker configuration");

const initialPulse = worker.messages[initialPulseIndex];
assert.equal(initialPulse.diagnostics.game_ready, false);
assert.equal(initialPulse.diagnostics.checkpoint, "none");

/* The game reports checkpoints while the first Godot scene is still building. */
fakeWindow.QZDiag.checkpoint(
  "game._ready:spawn_infected:start",
  "game._ready:build_environment",
  312.6
);
assert.ok(worker.messages.some(message =>
  message.type === "checkpoint" &&
  message.stage === "game._ready:spawn_infected:start"
));
const stageTiming = worker.messages.find(message => message.type === "stage_complete");
assert.ok(stageTiming, "completed startup stage should be forwarded to Worker");
assert.equal(stageTiming.stage, "game._ready:build_environment");
assert.equal(stageTiming.next_stage, "game._ready:spawn_infected:start");
assert.equal(stageTiming.duration_ms, 312.6);

/* The periodic browser pulse must keep running before Godot is ready. */
pulseHandler();
const startupPulse = worker.messages.filter(message => message.type === "browser_pulse").slice(-1)[0];
assert.equal(startupPulse.diagnostics.game_ready, false);
assert.equal(startupPulse.diagnostics.checkpoint, "game._ready:spawn_infected:start");

/* GAME_READY changes the state, but must not create a second timer. */
fakeWindow.QZDiag.setGameReady();
assert.ok(worker.messages.some(message => message.type === "game_ready"));
assert.equal(typeof pulseHandler, "function");

fakeWindow.QZDiag.gameTick(1, 60);
const tick = worker.messages.filter(message => message.type === "godot_tick").slice(-1)[0];
assert.ok(tick);
assert.equal(tick.diagnostics.game_ready, true);
assert.equal(tick.diagnostics.checkpoint, "game._ready:spawn_infected:start");

console.log("REMOTE_WATCHDOG_PAGE_TEST_OK: early browser pulse, startup checkpoint, ready transition, Godot tick");
