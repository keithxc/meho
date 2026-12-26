/* Meho Pages — Interactive Controller
 * - 2-state OS-reverting color-scheme toggle synced with keithxc.github.io (keithmo_theme)
 * - Native <dialog> scroll-snap drawer with double-rAF & non-scroll-timeline fallbacks
 * - Interactive Meho workbench: power glass button, privacy eye masking, Silex popovers,
 *   Go GC sparkles, VLESS selection, latency ping, expandable 4-line ring logs, copy code
 */
(function () {
  "use strict";

  var THEME_KEY = "keithmo_theme";
  var root = document.documentElement;

  /* Feature-detect native HTML <input type="checkbox" switch> */
  if (!("switch" in HTMLInputElement.prototype)) {
    root.classList.add("no-native-switch");
  }

  /* ==================== 1. Color-Scheme Toggle ==================== */
  var metaScheme = document.querySelector('meta[name="color-scheme"]');
  var darkMQ = window.matchMedia("(prefers-color-scheme: dark)");

  function getStoredTheme() {
    try {
      var v = localStorage.getItem(THEME_KEY);
      return v === "light" || v === "dark" ? v : null;
    } catch (e) {
      return null;
    }
  }

  function applyTheme(stored) {
    if (!metaScheme) return;
    root.setAttribute("data-theme-switching", "");
    metaScheme.content = stored || "light dark";
    void root.offsetWidth;
    root.removeAttribute("data-theme-switching");
  }

  var themeBtn = document.getElementById("themeToggle");
  if (themeBtn) {
    themeBtn.addEventListener("click", function () {
      var stored = getStoredTheme();
      var sys = darkMQ.matches ? "dark" : "light";
      var rendered = stored || sys;
      var target = rendered === "dark" ? "light" : "dark";
      if (target === sys) {
        try { localStorage.removeItem(THEME_KEY); } catch (e) {}
        applyTheme(null);
      } else {
        try { localStorage.setItem(THEME_KEY, target); } catch (e) {}
        applyTheme(target);
      }
    });
  }

  window.addEventListener("storage", function (e) {
    if (e.key === THEME_KEY) applyTheme(getStoredTheme());
  });

  /* ==================== 2. Mobile Navigation Drawer ==================== */
  var drawer = document.getElementById("navDrawer");
  var openBtn = document.getElementById("menuToggle");
  var closeBtn = document.getElementById("drawerClose");

  if (drawer && openBtn && closeBtn) {
    var scroller = drawer.querySelector(".drawer-scroller");
    var sheet = drawer.querySelector(".drawer-sheet");
    var supportsScrollTimeline = !!(window.CSS && CSS.supports && CSS.supports("animation-timeline: scroll()"));
    var supportsInitialTarget = !!(window.CSS && CSS.supports && CSS.supports("scroll-initial-target", "nearest"));
    var reducedMotionMQ = window.matchMedia("(prefers-reduced-motion: reduce)");
    var isOpening = false;
    var guardTimer = null;

    function clearGuard() {
      isOpening = false;
      if (guardTimer) { clearTimeout(guardTimer); guardTimer = null; }
    }

    function onDrawerClosed() {
      clearGuard();
      if (drawer.open) drawer.close();
      openBtn.setAttribute("aria-expanded", "false");
    }

    function openDrawer() {
      isOpening = true;
      if (guardTimer) clearTimeout(guardTimer);
      guardTimer = setTimeout(clearGuard, 500);
      if (!drawer.open) drawer.showModal();
      openBtn.setAttribute("aria-expanded", "true");
      if (!scroller) return;
      if (!supportsScrollTimeline) drawer.style.setProperty("--drawer-backdrop", "1");
      if (!supportsInitialTarget && !reducedMotionMQ.matches) {
        scroller.scrollTo({ left: scroller.offsetWidth, behavior: "instant" });
        requestAnimationFrame(function () {
          requestAnimationFrame(function () {
            if (drawer.open) scroller.scrollTo({ left: 0, behavior: "auto" });
          });
        });
      } else {
        scroller.scrollTo({ left: 0, behavior: "auto" });
      }
    }

    function closeDrawer() {
      clearGuard();
      if (!drawer.open) return;
      if (scroller && !reducedMotionMQ.matches) {
        scroller.scrollTo({ left: scroller.offsetWidth, behavior: "auto" });
      } else {
        onDrawerClosed();
      }
    }

    if (scroller && sheet && "IntersectionObserver" in window) {
      var threshold = Math.min(0.05, 1 / Math.max(window.innerWidth || 320, 320));
      var observer = new IntersectionObserver(function (entries) {
        if (!drawer.open) return;
        var entry = entries[entries.length - 1];
        if (entry.intersectionRatio < threshold && !isOpening) onDrawerClosed();
        if (entry.intersectionRatio >= 0.99) {
          clearGuard();
          openBtn.setAttribute("aria-expanded", "true");
        }
      }, { root: drawer, threshold: [threshold, 0.99] });
      observer.observe(sheet);
    }

    if (!supportsScrollTimeline && scroller && sheet) {
      scroller.addEventListener("scroll", function () {
        var ratio = Math.max(0, Math.min(1, 1 - scroller.scrollLeft / (sheet.offsetWidth || 1)));
        drawer.style.setProperty("--drawer-backdrop", String(ratio));
      }, { passive: true });
    }

    openBtn.addEventListener("click", openDrawer);
    closeBtn.addEventListener("click", closeDrawer);
    drawer.addEventListener("click", function (ev) {
      if (sheet && !sheet.contains(ev.target)) closeDrawer();
    });
    drawer.addEventListener("cancel", function (ev) {
      if (ev.cancelable) { ev.preventDefault(); closeDrawer(); }
      else openBtn.setAttribute("aria-expanded", "false");
    });
    drawer.querySelectorAll("a[href^='#']").forEach(function (a) {
      a.addEventListener("click", closeDrawer);
    });
  }

  /* ==================== 3. Interactive Meho Workbench ==================== */
  var wb = document.getElementById("mehoWorkbench");
  var liveStatus = document.getElementById("wbLiveStatus");

  function announce(msg) {
    if (liveStatus) liveStatus.textContent = msg;
  }

  if (wb) {
    var connected = true;
    var masked = true;
    var memMB = 19.4;
    var powerBtn = document.getElementById("powerBtn");
    var onDemandBtn = document.getElementById("onDemandBtn");
    var privacyBtn = document.getElementById("privacyBtn");
    var eyeOffIcon = document.getElementById("eyeOffIcon");
    var eyeOnIcon = document.getElementById("eyeOnIcon");
    var pingBtn = document.getElementById("pingBtn");
    var gcBtn = document.getElementById("gcBtn");
    var statusLabel = document.getElementById("wbStatusLabel");
    var downSpeed = document.getElementById("downSpeed");
    var upSpeed = document.getElementById("upSpeed");
    var memVal = document.getElementById("memVal");
    var memFill = document.getElementById("memFill");
    var uptimeWrap = document.getElementById("wbUptimeWrap");
    var connsWrap = document.getElementById("wbConnsWrap");
    var tsNote = document.getElementById("tsNote");
    var tsDot = document.getElementById("tsDot");
    var tsDelay = document.getElementById("tsDelay");
    var activeProxySub = document.getElementById("activeProxySub");

    function syncMask() {
      wb.setAttribute("data-masked", masked ? "true" : "false");
      if (privacyBtn) privacyBtn.setAttribute("aria-pressed", masked ? "true" : "false");
      if (eyeOffIcon) eyeOffIcon.hidden = !masked;
      if (eyeOnIcon) eyeOnIcon.hidden = masked;
      wb.querySelectorAll("[data-masked][data-plain]").forEach(function (el) {
        el.textContent = masked ? el.getAttribute("data-masked") : el.getAttribute("data-plain");
      });
    }

    function syncMemory() {
      var shown = connected ? memMB : 0;
      if (memVal) memVal.textContent = shown.toFixed(1) + " MB";
      if (memFill) memFill.style.setProperty("--mem-pct", Math.round((shown / 50) * 100) + "%");
    }

    function syncConnection() {
      wb.setAttribute("data-connected", connected ? "true" : "false");
      if (powerBtn) {
        powerBtn.setAttribute("aria-pressed", connected ? "true" : "false");
        powerBtn.setAttribute("aria-label", connected ? "Disconnect VPN" : "Connect VPN");
      }
      if (statusLabel) statusLabel.textContent = connected ? "Connected" : "Disconnected";
      if (downSpeed) downSpeed.textContent = connected ? "2.4 MB/s" : "0 B/s";
      if (upSpeed) upSpeed.textContent = connected ? "384 KB/s" : "0 B/s";
      if (uptimeWrap) uptimeWrap.hidden = !connected;
      if (connsWrap) connsWrap.hidden = !connected;
      if (tsNote) tsNote.textContent = connected ? "Connected inside single tunnel" : "Embedded tsnet ready";
      if (tsDot) tsDot.classList.toggle("node-dot-live", connected);
      wb.querySelectorAll(".node-delay").forEach(function (el) {
        var ms = Number(el.getAttribute("data-ms") || 0);
        if (!connected) {
          el.textContent = "—";
          el.className = "node-delay delay-off";
        } else {
          el.textContent = ms + " ms";
          el.className = "node-delay " + (ms < 180 ? "delay-fast" : "delay-mid");
        }
      });
      syncMemory();
    }

    if (powerBtn) {
      powerBtn.addEventListener("click", function () {
        connected = !connected;
        if (connected) memMB = 19.4;
        syncConnection();
        announce(connected ? "VPN connected." : "VPN disconnected.");
      });
    }

    if (onDemandBtn) {
      onDemandBtn.addEventListener("click", function () {
        var next = onDemandBtn.getAttribute("aria-pressed") !== "true";
        onDemandBtn.setAttribute("aria-pressed", next ? "true" : "false");
        announce(next ? "Auto reconnect enabled." : "Auto reconnect disabled.");
      });
    }

    if (privacyBtn) {
      privacyBtn.addEventListener("click", function () {
        masked = !masked;
        syncMask();
        announce(masked ? "Privacy masking enabled." : "Endpoints revealed.");
      });
    }

    if (gcBtn) {
      gcBtn.addEventListener("click", function () {
        if (!connected) return;
        memMB = memMB > 15 ? 14.2 : 18.6;
        syncMemory();
        announce("Go garbage collection ran: " + memMB.toFixed(1) + " MB.");
      });
    }

    if (pingBtn) {
      pingBtn.addEventListener("click", function () {
        if (!connected) return;
        var base = { "Edge-JP": 34, "Edge-SG": 58, "Edge-US": 188 };
        wb.querySelectorAll(".node-row[data-node]").forEach(function (row) {
          var name = row.getAttribute("data-node");
          var jitter = Math.floor(Math.random() * 14) - 5;
          var ms = Math.max(12, (base[name] || 50) + jitter);
          var badge = row.querySelector(".node-delay");
          if (badge) {
            badge.setAttribute("data-ms", String(ms));
            badge.textContent = ms + " ms";
            badge.className = "node-delay " + (ms < 180 ? "delay-fast" : "delay-mid");
          }
        });
        if (tsDelay) {
          var tsMs = 15 + Math.floor(Math.random() * 7);
          tsDelay.setAttribute("data-ms", String(tsMs));
          tsDelay.textContent = tsMs + " ms";
        }
        announce("Node latencies refreshed.");
      });
    }

    /* VLESS node selection */
    var nodeRows = wb.querySelectorAll(".node-row[data-node]");
    nodeRows.forEach(function (row) {
      row.addEventListener("click", function () {
        var picked = row.getAttribute("data-node");
        nodeRows.forEach(function (r) { r.setAttribute("aria-pressed", r === row ? "true" : "false"); });
        if (activeProxySub) activeProxySub.textContent = "select · " + picked;
        announce("Selected VLESS node " + picked + ".");
      });
    });

    /* Silex concentric popovers (Mode & Country Direct) */
    var modePop = document.getElementById("modePopover");
    var modeLabel = document.getElementById("modeLabel");
    if (modePop) {
      modePop.querySelectorAll(".pop-opt[data-mode]").forEach(function (opt) {
        opt.addEventListener("click", function () {
          var val = opt.getAttribute("data-mode");
          modePop.querySelectorAll(".pop-opt").forEach(function (o) {
            o.setAttribute("aria-pressed", o === opt ? "true" : "false");
          });
          if (modeLabel) modeLabel.textContent = val;
          if (modePop.hidePopover) modePop.hidePopover();
          announce("Routing mode switched to " + val + ".");
        });
      });
    }

    var countryPop = document.getElementById("countryPopover");
    var countryLabel = document.getElementById("countryLabel");
    var countryMeta = document.getElementById("wbCountryMeta");
    var countryDesc = document.getElementById("countryDesc");
    if (countryPop) {
      countryPop.querySelectorAll(".pop-opt[data-country]").forEach(function (opt) {
        opt.addEventListener("click", function () {
          var val = opt.getAttribute("data-country");
          var desc = opt.getAttribute("data-desc");
          countryPop.querySelectorAll(".pop-opt").forEach(function (o) {
            o.setAttribute("aria-pressed", o === opt ? "true" : "false");
          });
          if (countryLabel) countryLabel.textContent = val;
          if (countryMeta) countryMeta.textContent = val;
          if (countryDesc && desc) countryDesc.textContent = desc;
          if (countryPop.hidePopover) countryPop.hidePopover();
          announce("Country Direct switched to " + val + ".");
        });
      });
    }

    /* Expandable 4-line live logs */
    var logsBtn = document.getElementById("logsExpandBtn");
    var logsList = document.getElementById("logsList");
    function toggleLogs() {
      if (!logsList) return;
      var open = logsList.getAttribute("data-expanded") !== "true";
      logsList.setAttribute("data-expanded", open ? "true" : "false");
      if (logsBtn) logsBtn.setAttribute("aria-expanded", open ? "true" : "false");
    }
    if (logsBtn) logsBtn.addEventListener("click", toggleLogs);
    if (logsList) logsList.addEventListener("click", toggleLogs);

    /* Auto re-mask when tab goes to background (mirrors scenePhase / onStop) */
    document.addEventListener("visibilitychange", function () {
      if (document.hidden && !masked) {
        masked = true;
        syncMask();
      }
    });

    syncMask();
    syncConnection();
  }

  /* ==================== 4. Copy Code Buttons ==================== */
  document.querySelectorAll(".copy-btn[data-copy]").forEach(function (btn) {
    btn.addEventListener("click", function () {
      var target = document.getElementById(btn.getAttribute("data-copy"));
      if (!target || !navigator.clipboard) return;
      navigator.clipboard.writeText(target.textContent.trim()).then(function () {
        var orig = btn.textContent;
        btn.textContent = "Copied";
        setTimeout(function () { btn.textContent = orig; }, 1400);
      }).catch(function () {});
    });
  });
})();
