"use strict";

let endpoint = "";
let clientKey = "";
let sessionId = "";
let startedAt = 0;
let sequenceNo = 1000000;
let configured = false;
let gameReady = false;
let pageHidden = false;
let lastPulseAt = 0;
let stalled = false;
let stallStartedAt = 0;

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
  const body = JSON.stringify({ session_id: sessionId, events: [event] });
  fetch(endpoint, {
    method: "POST",
    mode: "cors",
    cache: "no-store",
    keepalive: true,
    headers: {
      "Content-Type": "application/json",
      "X-Telemetry-Key": clientKey
    },
    body: body
  }).then(function (response) {
    if (!response.ok) throw new Error("telemetry_http_" + response.status);
  }).catch(function () {
    // Network failure must not throw inside the watchdog.
  });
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
    lastPulseAt = Date.now();
    sendEvent("WATCHDOG_READY", {
      threshold_ms: 4000,
      line: "Worker is monitoring browser main-thread responsiveness"
    });
  } else if (data.type === "pulse") {
    const now = Number(data.at) || Date.now();
    if (stalled) {
      sendEvent("MAIN_THREAD_RECOVERED", {
        stall_duration_ms: Math.max(0, Date.now() - stallStartedAt),
        pulse_gap_ms: Math.max(0, now - lastPulseAt)
      });
      stalled = false;
      stallStartedAt = 0;
    }
    lastPulseAt = now;
  } else if (data.type === "visibility") {
    pageHidden = !!data.hidden;
    if (!pageHidden) {
      lastPulseAt = Date.now();
      if (stalled) {
        sendEvent("WATCHDOG_RESUMED", {
          line: "Monitoring resumed after page became visible"
        });
        stalled = false;
        stallStartedAt = 0;
      }
    }
  } else if (data.type === "event") {
    sendEvent(data.eventType || "BROWSER_EVENT", data.payload || {});
  }
});

setInterval(function () {
  if (!configured || !gameReady || pageHidden || stalled) return;
  const gap = Date.now() - lastPulseAt;
  if (gap > 4000) {
    stalled = true;
    stallStartedAt = Date.now();
    sendEvent("MAIN_THREAD_STALLED", {
      last_pulse_gap_ms: gap,
      threshold_ms: 4000,
      line: "Worker did not receive a main-thread pulse for more than 4 seconds"
    });
  }
}, 1000);