"use strict";

const WATCHDOG_VERSION = "qzdiag-dual-v5";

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

let browserMainThreadStalled = false;
let godotLoopStalled = false;
let browserStallStartedAt = 0;
let godotStallStartedAt = 0;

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

self.addEventListener("message", function (event) {
  const data = event.data || {};
  if (data.type === "configure") {
    endpoint = data.endpoint;
    clientKey = data.clientKey;
    sessionId = data.sessionId;
    startedAt = Number(data.startedAt) || Date.now();
    configured = true;
    return;
  }

  if (!configured) return;

  if (data.type === "game_ready") {
    gameReady = true;
    lastBrowserPulseAt = Date.now();
    lastGodotTickAt = lastBrowserPulseAt;
    lastWorkerHeartbeatAt = lastBrowserPulseAt;
    sendEvent("WATCHDOG_READY", {
      version: WATCHDOG_VERSION,
      threshold_ms: 4000,
      line: "watchdog_version=" + WATCHDOG_VERSION + "; monitors_browser_and_godot_independently"
    });
  } else if (data.type === "browser_pulse") {
    const now = Number(data.at) || Date.now();
    lastBrowserDiagnostics = data.diagnostics || {};
    if (browserMainThreadStalled) {
      sendEvent("MAIN_THREAD_RECOVERED", {
        stall_duration_ms: Math.max(0, Date.now() - browserStallStartedAt),
        line: "browser_main_thread_recovered"
      });
      browserMainThreadStalled = false;
      browserStallStartedAt = 0;
    }
    lastBrowserPulseAt = now;
  } else if (data.type === "godot_tick") {
    const now = Number(data.at) || Date.now();
    lastGodotDiagnostics = Object.assign({}, data.diagnostics || {}, {
      tick_no: Number(data.tick_no) || 0,
      fps: Number(data.fps) || 0
    });
    if (godotLoopStalled) {
      sendEvent("GODOT_LOOP_RECOVERED", {
        stall_duration_ms: Math.max(0, Date.now() - godotStallStartedAt),
        line: "godot_process_recovered"
      });
      godotLoopStalled = false;
      godotStallStartedAt = 0;
    }
    lastGodotTickAt = now;
  } else if (data.type === "visibility") {
    pageHidden = !!data.hidden;
    if (!pageHidden) {
      const now = Date.now();
      lastBrowserPulseAt = now;
      lastGodotTickAt = now;
      lastWorkerHeartbeatAt = now;
      if (browserMainThreadStalled) {
        sendEvent("MAIN_THREAD_RECOVERED", { line: "browser_main_thread_recovered_after_visibility" });
        browserMainThreadStalled = false;
        browserStallStartedAt = 0;
      }
      if (godotLoopStalled) {
        sendEvent("GODOT_LOOP_RECOVERED", { line: "godot_process_recovered_after_visibility" });
        godotLoopStalled = false;
        godotStallStartedAt = 0;
      }
    }
  } else if (data.type === "event") {
    sendEvent(data.eventType || "BROWSER_EVENT", data.payload || {});
  }
});

setInterval(function () {
  if (!configured || !gameReady || pageHidden) return;
  const now = Date.now();
  const browserAge = browserGap(now);
  const godotAge = godotGap(now);

  if (!browserMainThreadStalled && browserAge > 4000) {
    browserMainThreadStalled = true;
    browserStallStartedAt = now;
    sendEvent("MAIN_THREAD_STALLED", {
      last_browser_pulse_gap_ms: browserAge,
      last_godot_tick_gap_ms: godotAge,
      threshold_ms: 4000,
      line: "browser_main_thread_stalled=true; browser_gap_ms=" + Math.round(browserAge) +
        "; godot_tick_gap_ms=" + Math.round(godotAge)
    });
  }

  if (!browserMainThreadStalled && !godotLoopStalled && godotAge > 4000 && browserAge <= 4000) {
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
    const statusLine = "worker_alive=true; browser_main_thread_stalled=" + browserMainThreadStalled +
      "; godot_loop_stalled=" + godotLoopStalled +
      "; browser_gap_ms=" + Math.round(browserAge) +
      "; godot_tick_gap_ms=" + Math.round(godotAge) +
      "; godot_tick_no=" + Number(lastGodotDiagnostics.tick_no || 0) +
      "; godot_fps=" + Number(lastGodotDiagnostics.fps || 0) +
      "; memory_used_bytes=" + Number(lastGodotDiagnostics.memory_used_bytes || 0);
    sendEvent("WATCHDOG_HEARTBEAT", {
      line: statusLine,
      main_thread_stalled: browserMainThreadStalled,
      godot_loop_stalled: godotLoopStalled,
      browser_main_thread_age_ms: browserAge,
      godot_loop_age_ms: godotAge
    });
  }
}, 1000);