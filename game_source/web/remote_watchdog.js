(function () {
  "use strict";

  if (window.QZDiag) return;

  const ENDPOINT = "https://br-floral-sky-bi7zhi5x-qztelemetry.compute.c-5.ap-southeast-1.aws.neon.tech/ingest";
  const CLIENT_KEY = "qz-telemetry-public-ingest-v1";
  const WATCHDOG_VERSION = "qzdiag-startup-v9";
  const sessionId = "qzweb_" + Date.now() + "_" + Math.random().toString(16).slice(2, 10);
  const sessionStartedAt = Date.now();
  let mainSequence = 2000000;
  let worker = null;
  let pulseTimer = null;
  let gameReady = false;
  let lastGodotCheckpoint = "none";

  function postFromMain(eventType, payload) {
    const event = {
      sequence_no: mainSequence++,
      event_type: String(eventType).slice(0, 48),
      client_elapsed_ms: Math.max(0, Date.now() - sessionStartedAt),
      payload: Object.assign({
        source: "browser",
        path: window.location.pathname,
        visibility: document.visibilityState
      }, payload || {})
    };
    return fetch(ENDPOINT, {
      method: "POST",
      mode: "cors",
      cache: "no-store",
      keepalive: true,
      headers: {
        "Content-Type": "application/json",
        "X-Telemetry-Key": CLIENT_KEY
      },
      body: JSON.stringify({ session_id: sessionId, events: [event] })
    }).catch(function () {
      // Telemetry is best-effort and must never interrupt the game.
    });
  }

  function report(eventType, payload) {
    if (worker) {
      worker.postMessage({ type: "event", eventType: eventType, payload: payload || {} });
    } else {
      postFromMain(eventType, payload);
    }
  }

  try {
    const scriptUrl = document.currentScript && document.currentScript.src
      ? document.currentScript.src
      : document.baseURI;
    const workerUrl = new URL("remote_watchdog_worker.js", scriptUrl);
    workerUrl.searchParams.set("v", WATCHDOG_VERSION);
    worker = new Worker(workerUrl, { name: "QZRemoteWatchdog" });
    worker.postMessage({
      type: "configure",
      endpoint: ENDPOINT,
      clientKey: CLIENT_KEY,
      sessionId: sessionId,
      startedAt: sessionStartedAt
    });
    worker.addEventListener("error", function (event) {
      postFromMain("WATCHDOG_WORKER_ERROR", {
        message: event.message || "Worker error",
        filename: event.filename || "",
        lineno: event.lineno || 0
      });
    });
  } catch (error) {
    worker = null;
    postFromMain("WATCHDOG_UNAVAILABLE", {
      message: error && error.message ? String(error.message) : String(error)
    });
  }

  startBrowserPulse();

  function browserDiagnostics() {
    const memory = performance.memory ? {
      used_bytes: performance.memory.usedJSHeapSize,
      total_bytes: performance.memory.totalJSHeapSize,
      limit_bytes: performance.memory.jsHeapSizeLimit
    } : {};
    return {
      memory: memory,
      visibility: document.visibilityState,
      checkpoint: lastGodotCheckpoint,
      game_ready: gameReady
    };
  }

  function startBrowserPulse() {
    if (!worker || pulseTimer !== null) return;
    pulseTimer = window.setInterval(function () {
      if (!document.hidden && worker) {
        worker.postMessage({
          type: "browser_pulse",
          at: Date.now(),
          diagnostics: browserDiagnostics()
        });
      }
    }, 1000);
    if (!document.hidden) {
      worker.postMessage({
        type: "browser_pulse",
        at: Date.now(),
        diagnostics: browserDiagnostics()
      });
    }
  }

  function setGameReady() {
    if (gameReady) return;
    gameReady = true;
    report("GAME_READY", { line: "watchdog_version=" + WATCHDOG_VERSION + "; Godot scene ready" });
    if (worker) worker.postMessage({ type: "game_ready" });
  }

  function gameTick(tickNo, fps) {
    if (!worker || document.hidden) return;
    const diagnostics = browserDiagnostics();
    worker.postMessage({
      type: "godot_tick",
      at: Date.now(),
      tick_no: Number(tickNo) || 0,
      fps: Number(fps) || 0,
      diagnostics: diagnostics
    });
  }

  window.QZDiag = {
    getSessionId: function () { return sessionId; },
    setGameReady: setGameReady,
    gameTick: gameTick,
    report: report,
    checkpoint: function (stage, completedStage, durationMs) {
      lastGodotCheckpoint = String(stage || "unknown").slice(0, 140);
      if (worker) {
        worker.postMessage({ type: "checkpoint", stage: lastGodotCheckpoint });
        if (completedStage) {
          worker.postMessage({
            type: "stage_complete",
            stage: String(completedStage).slice(0, 140),
            next_stage: lastGodotCheckpoint,
            duration_ms: Math.max(0, Number(durationMs) || 0)
          });
        }
      }
    },
    getLastCheckpoint: function () { return lastGodotCheckpoint; }
  };

  window.addEventListener("error", function (event) {
    report("BROWSER_ERROR", {
      message: event.message || "Resource or script error",
      filename: event.filename || (event.target && (event.target.src || event.target.href)) || "",
      lineno: event.lineno || 0,
      colno: event.colno || 0,
      stack: event.error && event.error.stack ? String(event.error.stack).slice(0, 1800) : "",
      last_godot_checkpoint: lastGodotCheckpoint,
      line: "browser_error=" + String(event.message || "resource_or_script_error") +
        "; file=" + String(event.filename || (event.target && (event.target.src || event.target.href)) || "unknown") +
        "; line=" + String(event.lineno || 0) +
        "; column=" + String(event.colno || 0) +
        "; stack=" + String(event.error && event.error.stack ? event.error.stack : "").replace(/\\s+/g, " ").slice(0, 1200) +
        "; last_godot_checkpoint=" + lastGodotCheckpoint
    });
  }, true);

  window.addEventListener("unhandledrejection", function (event) {
    const reason = event.reason;
    report("UNHANDLED_REJECTION", {
      message: reason && reason.message ? String(reason.message) : String(reason),
      stack: reason && reason.stack ? String(reason.stack).slice(0, 1800) : "",
      line: "unhandled_rejection=" + String(reason && reason.message ? reason.message : reason).slice(0, 500)
    });
  });

  document.addEventListener("visibilitychange", function () {
    const hidden = document.hidden;
    if (worker) worker.postMessage({ type: "visibility", hidden: hidden });
    report("TAB_VISIBILITY", { hidden: hidden, state: document.visibilityState });
    if (!hidden && worker) {
      worker.postMessage({
        type: "browser_pulse",
        at: Date.now(),
        diagnostics: browserDiagnostics()
      });
    }
  });


  let lastLongTaskReportAt = 0;
  if ("PerformanceObserver" in window) {
    try {
      const longTaskObserver = new PerformanceObserver(function (list) {
        list.getEntries().forEach(function (entry) {
          const now = performance.now();
          if (entry.duration < 250 || now - lastLongTaskReportAt < 2000) return;
          lastLongTaskReportAt = now;
          report("BROWSER_LONG_TASK", {
            duration_ms: Math.round(entry.duration * 10) / 10,
            start_time_ms: Math.round(entry.startTime),
            name: entry.name || "unknown",
            line: "browser_long_task_ms=" + Math.round(entry.duration * 10) / 10 +
              "; start_ms=" + Math.round(entry.startTime) +
              "; name=" + String(entry.name || "unknown")
          });
        });
      });
      longTaskObserver.observe({ type: "longtask", buffered: true });
    } catch (error) {
      // Long Task API is optional; the worker watchdog remains available.
    }
  }

  let resourceTimingReports = 0;
  const MAX_RESOURCE_TIMING_REPORTS = 12;
  if ("PerformanceObserver" in window) {
    try {
      const resourceObserver = new PerformanceObserver(function (list) {
        list.getEntries().forEach(function (entry) {
          if (resourceTimingReports >= MAX_RESOURCE_TIMING_REPORTS) return;
          let resourceUrl;
          try {
            resourceUrl = new URL(String(entry.name || ""), document.baseURI);
          } catch (error) {
            return;
          }
          // Record only same-origin Godot runtime artifacts. Keep URLs free of
          // query strings and credentials; third-party resources are ignored.
          if (!window.location || resourceUrl.origin !== window.location.origin) return;
          const resourcePath = String(resourceUrl.pathname || "");
          if (!/\\.(?:wasm|pck)$/i.test(resourcePath) &&
              !/(?:godot|engine|game|index)(?:[-_.][^/]*)?\\.js$/i.test(resourcePath)) return;
          resourceTimingReports += 1;
          const durationMs = Math.round((Number(entry.duration) || 0) * 10) / 10;
          const startTimeMs = Math.round(Number(entry.startTime) || 0);
          const responseEndMs = Math.round(Number(entry.responseEnd) || 0);
          const transferBytes = Math.max(0, Number(entry.transferSize) || 0);
          report("BROWSER_RESOURCE_TIMING", {
            resource_path: resourcePath.slice(-160),
            initiator_type: String(entry.initiatorType || "unknown").slice(0, 32),
            duration_ms: durationMs,
            start_time_ms: startTimeMs,
            response_end_ms: responseEndMs,
            transfer_size_bytes: transferBytes,
            encoded_body_size_bytes: Math.max(0, Number(entry.encodedBodySize) || 0),
            decoded_body_size_bytes: Math.max(0, Number(entry.decodedBodySize) || 0),
            line: "browser_resource=" + resourcePath.slice(-100) +
              "; duration_ms=" + durationMs +
              "; transfer_bytes=" + transferBytes
          });
        });
      });
      resourceObserver.observe({ type: "resource", buffered: true });
    } catch (error) {
      // Resource Timing is optional; the rest of the watchdog remains active.
    }
  }

  window.addEventListener("online", function () {
    report("NETWORK_ONLINE", { line: "Browser reports network online" });
  });
  window.addEventListener("offline", function () {
    report("NETWORK_OFFLINE", { line: "Browser reports network offline" });
  });

  document.addEventListener("webglcontextlost", function (event) {
    report("WEBGL_CONTEXT_LOST", {
      target: event.target && event.target.tagName ? event.target.tagName : "unknown",
      line: "webgl_context_lost"
    });
  }, true);
  document.addEventListener("webglcontextrestored", function (event) {
    report("WEBGL_CONTEXT_RESTORED", {
      target: event.target && event.target.tagName ? event.target.tagName : "unknown",
      line: "webgl_context_restored"
    });
  }, true);

  window.addEventListener("pagehide", function (event) {
    postFromMain("PAGEHIDE", {
      persisted: !!event.persisted,
      line: "Page lifecycle entered pagehide"
    });
  });

  report("BROWSER_BOOT", {
    user_agent: navigator.userAgent,
    viewport: [window.innerWidth, window.innerHeight],
    hardware_concurrency: navigator.hardwareConcurrency || null,
    line: "watchdog_version=" + WATCHDOG_VERSION + "; browser_boot"
  });
})();