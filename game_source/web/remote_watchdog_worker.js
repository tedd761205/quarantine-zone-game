"use strict";

const WATCHDOG_VERSION = "qzdiag-startup-v8";

let endpoint = "";
let clientKey = "";
let sessionId = "";
let startedAt = 0;
let sequenceNo = 1000000;
let configured = false;
let gameReady = false;
let pageHidden = false;

let lastBrowserPulseAt = 0;
let lastGodotTickAt = 0;
let lastWorkerHeartbeatAt = 0;
let lastBrowserDiagnostics = {};
let lastGodotDiagnostics = {};
let lastGodotCheckpoint = "browser_boot";

let browserMainThreadStalled = false;
let godotLoopStalled = false;
let browserStallStartedAt = 0;
let godotStallStartedAt = 0;
let browserStallWasStartup = false;

function sendEvent(eventType, payload) {
  if (!configured || !sessionId) return;
  const event = {
    sequence_no: sequenceNo++,
    event_type: String(eventType).slice(0, 48),
    client_elapsed_ms: Math.max(0, Date.now() - startedAt),
    payload: Object.assign({
      source: "browser_watchdog",
      visibility: pageHidden ? "hidden" : "visible"
    }, payload || {})
  };
  fetch(endpoint, {
    method: "POST",
    mode: "cors",
    cache: "no-store",
    keepalive: true,
    headers: {
      "Content-Type": "application/json",
      "X-Telemetry-Key": clientKey
    },
    body: JSON.stringify({ session_id: sessionId, events: [event] })
  }).then(function (response) {
    if (!response.ok) throw new Error("telemetry_http_" + response.status);
  }).catch(function () {
    // Network failure must not throw inside the watchdog.
  });
}

function browserGap(now) {
  return lastBrowserPulseAt > 0 ? Math.max(0, now - lastBrowserPulseAt) : Infinity;
}

function godotGap(now) {
  return lastGodotTickAt > 0 ? Math.max(0, now - lastGodotTickAt) : Infinity;
}

function recoverBrowserMainThread() {
  if (!browserMainThreadStalled) return;
  sendEvent(browserStallWasStartup ? "STARTUP_MAIN_THREAD_RECOVERED" : "MAIN_THREAD_RECOVERED", {
    stall_duration_ms: Math.max(0, Date.now() - browserStallStartedAt),
    last_checkpoint: lastGodotCheckpoint,
    line: browserStallWasStartup
      ? "browser_startup_main_thread_recovered"
      : "browser_main_thread_recovered"
  });
  browserMainThreadStalled = false;
  browserStallStartedAt = 0;
  browserStallWasStartup = false;
}

function recoverGodotLoop() {
  if (!godotLoopStalled) return;
  sendEvent("GODOT_LOOP_RECOVERED", {
    stall_duration_ms: Math.max(0, Date.now() - godotStallStartedAt),
    line: "godot_process_recovered"
  });
  godotLoopStalled = false;
  godotStallStartedAt = 0;
}

self.addEventListener("message", function (event) {
  const data = event.data || {};
  if (data.type === "configure") {
    endpoint = data.endpoint;
    clientKey = data.clientKey;
    sessionId = data.sessionId;
    startedAt = Number(data.startedAt) || Date.now();
    configured = true;
    const now = Date.now();
    lastBrowserPulseAt = now;
    lastWorkerHeartbeatAt = now;
    return;
  }

  if (!configured) return;

  if (data.type === "game_ready") {
    gameReady = true;
    const now = Date.now();
    lastBrowserPulseAt = now;
    lastGodotTickAt = now;
    lastWorkerHeartbeatAt = now;
    sendEvent("WATCHDOG_READY", {
      version: WATCHDOG_VERSION,
      threshold_ms: 4000,
      line: "watchdog_version=" + WATCHDOG_VERSION + "; monitors_browser_startup_and_godot_loop"
    });
  } else if (data.type === "browser_pulse") {
    const now = Number(data.at) || Date.now();
    lastBrowserDiagnostics = data.diagnostics || {};
    if (lastBrowserDiagnostics.checkpoint) {
      lastGodotCheckpoint = String(lastBrowserDiagnostics.checkpoint).slice(0, 140);
    }
    recoverBrowserMainThread();
    lastBrowserPulseAt = now;
  } else if (data.type === "godot_tick") {
    const now = Number(data.at) || Date.now();
    lastGodotDiagnostics = Object.assign({}, data.diagnostics || {}, {
      tick_no: Number(data.tick_no) || 0,
      fps: Number(data.fps) || 0
    });
    if (lastGodotDiagnostics.checkpoint) {
      lastGodotCheckpoint = String(lastGodotDiagnostics.checkpoint).slice(0, 140);
    }
    recoverGodotLoop();
    lastGodotTickAt = now;
  } else if (data.type === "checkpoint") {
    lastGodotCheckpoint = String(data.stage || "unknown").slice(0, 140);
  } else if (data.type === "stage_complete") {
    const durationMs = Math.max(0, Number(data.duration_ms) || 0);
    if (durationMs >= 8) {
      const stage = String(data.stage || "unknown").slice(0, 140);
      const nextStage = String(data.next_stage || lastGodotCheckpoint).slice(0, 140);
      sendEvent("STARTUP_STAGE_COMPLETE", {
        stage: stage,
        next_stage: nextStage,
        duration_ms: Math.round(durationMs * 10) / 10,
        slow_stage: durationMs >= 250,
        line: "startup_stage=" + stage +
          "; duration_ms=" + Math.round(durationMs * 10) / 10 +
          "; next_stage=" + nextStage
      });
    }
  } else if (data.type === "visibility") {
    pageHidden = !!data.hidden;
    if (!pageHidden) {
      const now = Date.now();
      lastBrowserPulseAt = now;
      if (gameReady) lastGodotTickAt = now;
      lastWorkerHeartbeatAt = now;
      recoverBrowserMainThread();
      recoverGodotLoop();
    }
  } else if (data.type === "event") {
    sendEvent(data.eventType || "BROWSER_EVENT", data.payload || {});
  }
});

setInterval(function () {
  if (!configured || pageHidden) return;
  const now = Date.now();
  const browserAge = browserGap(now);
  const godotAge = godotGap(now);

  if (!browserMainThreadStalled && browserAge > 4000) {
    browserMainThreadStalled = true;
    browserStallStartedAt = now;
    browserStallWasStartup = !gameReady;
    sendEvent(gameReady ? "MAIN_THREAD_STALLED" : "STARTUP_MAIN_THREAD_STALLED", {
      last_browser_pulse_gap_ms: browserAge,
      last_godot_tick_gap_ms: godotAge,
      threshold_ms: 4000,
      game_ready: gameReady,
      last_checkpoint: lastGodotCheckpoint,
      last_browser_diagnostics: lastBrowserDiagnostics,
      line: (gameReady ? "browser_main_thread_stalled=true" : "browser_startup_main_thread_stalled=true") +
        "; browser_gap_ms=" + Math.round(browserAge) +
        "; godot_tick_gap_ms=" + Math.round(godotAge) +
        "; game_ready=" + gameReady +
        "; last_checkpoint=" + lastGodotCheckpoint
    });
  }

  if (gameReady && !browserMainThreadStalled && !godotLoopStalled && godotAge > 4000 && browserAge <= 4000) {
    godotLoopStalled = true;
    godotStallStartedAt = now;
    sendEvent("GODOT_LOOP_STALLED", {
      last_godot_tick_gap_ms: godotAge,
      browser_pulse_gap_ms: browserAge,
      threshold_ms: 4000,
      last_godot_diagnostics: lastGodotDiagnostics,
      line: "godot_loop_stalled=true; godot_tick_gap_ms=" + Math.round(godotAge) +
        "; browser_gap_ms=" + Math.round(browserAge)
    });
  }

  if (now - lastWorkerHeartbeatAt >= 10000) {
    lastWorkerHeartbeatAt = now;
    const statusLine = "worker_alive=true; game_ready=" + gameReady +
      "; browser_main_thread_stalled=" + browserMainThreadStalled +
      "; godot_loop_stalled=" + godotLoopStalled +
      "; browser_gap_ms=" + Math.round(browserAge) +
      "; godot_tick_gap_ms=" + Math.round(godotAge) +
      "; godot_tick_no=" + Number(lastGodotDiagnostics.tick_no || 0) +
      "; godot_fps=" + Number(lastGodotDiagnostics.fps || 0) +
      "; memory_used_bytes=" + Number((lastGodotDiagnostics.memory || {}).used_bytes || 0) +
      "; last_checkpoint=" + lastGodotCheckpoint;
    sendEvent(gameReady ? "WATCHDOG_HEARTBEAT" : "STARTUP_WATCHDOG_HEARTBEAT", {
      line: statusLine,
      game_ready: gameReady,
      main_thread_stalled: browserMainThreadStalled,
      godot_loop_stalled: godotLoopStalled,
      last_checkpoint: lastGodotCheckpoint,
      browser_main_thread_age_ms: browserAge,
      godot_loop_age_ms: godotAge
    });
  }
}, 1000);
