(function (global) {
  "use strict";

  var ns = (global.RenaiSite = global.RenaiSite || {});

  // Lightweight 2D Canvas watercolor silk fluid progress card (Dark Cinema Luminous Mode)
  // Exact 3-step silk palette & damped spring (stiffness: 260, damping: 24)
  // matching lib/features/campus/semester_fluid_card.dart.
  var TOTAL_WEEKS = 20;
  var CURRENT_WEEK = 12;
  var ACTUAL_PROGRESS = CURRENT_WEEK / TOTAL_WEEKS;
  var SPRING_STIFFNESS = 260;
  var SPRING_DAMPING = 24;

  function parseHex(hex) {
    var clean = String(hex || "").trim().replace("#", "");
    var n = parseInt(clean, 16);
    if (isNaN(n)) return [14, 59, 37];
    return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
  }

  function rgba(rgb, a) {
    return "rgba(" + rgb[0] + "," + rgb[1] + "," + rgb[2] + "," + a.toFixed(3) + ")";
  }

  ns.initFluidCard = function () {
    var card = document.getElementById("fluid-card");
    var canvas = document.getElementById("fluid-canvas");
    var weekLabel = document.getElementById("fluid-week-label");
    var percentNum = document.getElementById("fluid-percent-num");
    var railFill = document.getElementById("fluid-rail-fill");
    var railThumb = document.getElementById("fluid-rail-thumb");

    if (!card || !canvas) return;
    var ctx = canvas.getContext("2d");
    if (!ctx) return;

    var reducedQuery = window.matchMedia
      ? window.matchMedia("(prefers-reduced-motion: reduce)")
      : null;
    var isReduced = !!(reducedQuery && reducedQuery.matches);
    var isVisible = true;
    var width = 0;
    var height = 0;
    var dpr = 1;
    var rafId = 0;
    var lastTs = 0;

    var time = 0;
    var progress = ACTUAL_PROGRESS;
    var springVel = 0;
    var pointerVel = 0;
    var pointerY = 0.5;
    var dragIntensity = 0;
    var isDragging = false;
    var isReturning = false;
    var keyboardResetTimer = 0;

    // Fluid card sits inside the obsidian Dark Interlude room, always glowing on deep charcoal
    var palette = {
      base: "#171715",
      deep: [14, 59, 37],
      mid: [46, 196, 120],
      highlight: [114, 232, 171]
    };

    function readPalette() {
      var styles = getComputedStyle(document.documentElement);
      var baseHex = styles.getPropertyValue("--fluid-base").trim();
      var deepHex = styles.getPropertyValue("--fluid-deep").trim();
      var midHex = styles.getPropertyValue("--fluid-mid").trim();
      var hiHex = styles.getPropertyValue("--fluid-highlight").trim();
      palette.base = baseHex || "#171715";
      palette.deep = parseHex(deepHex || "#0E3B25");
      palette.mid = parseHex(midHex || "#2EC478");
      palette.highlight = parseHex(hiHex || "#72E8AB");
    }

    function weekForProgress(p) {
      return Math.max(1, Math.min(TOTAL_WEEKS, Math.round(p * TOTAL_WEEKS)));
    }

    function updateReadout(previewing) {
      var pct = Math.max(0, Math.min(100, Math.round(progress * 100)));
      var week = weekForProgress(progress);
      if (percentNum) percentNum.textContent = String(pct);
      if (weekLabel) {
        weekLabel.textContent = previewing
          ? "预览 · 第 " + week + " / " + TOTAL_WEEKS + " 周"
          : "第 " + CURRENT_WEEK + " / " + TOTAL_WEEKS + " 周";
      }
      if (railFill) railFill.style.width = pct + "%";
      if (railThumb) railThumb.style.left = pct + "%";
      card.classList.toggle("is-previewing", !!previewing);
      card.setAttribute("aria-valuenow", String(week));
      card.setAttribute("aria-valuetext", (previewing ? "预览 第 " : "第 ") + week + " / " + TOTAL_WEEKS + " 周，" + pct + "%");
    }

    function resize() {
      var rect = card.getBoundingClientRect();
      width = Math.max(1, Math.round(rect.width));
      height = Math.max(1, Math.round(rect.height));
      dpr = Math.min(window.devicePixelRatio || 1, 2);
      canvas.width = Math.round(width * dpr);
      canvas.height = Math.round(height * dpr);
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      draw();
    }

    function computeFrontX(yNorm) {
      var restWave =
        Math.sin(yNorm * 5.2 + time * 1.15) * 0.016 +
        Math.sin(yNorm * 9.6 - time * 0.85) * 0.007;
      var centered = (yNorm - 0.5) * 2;
      var parabola = Math.max(0, 1 - centered * centered);
      var velBend = pointerVel * 0.09 * parabola;
      var dy = yNorm - pointerY;
      var fingerGauss = Math.exp(-(dy * dy) / 0.045);
      var fingerBulge = dragIntensity * (0.028 + 0.048 * pointerVel) * fingerGauss;
      var xNorm = Math.max(0, Math.min(1.06, progress + restWave + velBend + fingerBulge));
      return xNorm * width;
    }

    function drawStaticFallback() {
      ctx.fillStyle = palette.base;
      ctx.fillRect(0, 0, width, height);
      if (progress <= 0.002) return;
      var grad = ctx.createLinearGradient(0, 0, width, 0);
      var pMid = Math.max(0.01, Math.min(0.98, progress * 0.86));
      var pEdge = Math.max(pMid, Math.min(0.99, progress * 0.98));
      var feather = Math.min(1, progress + 0.07);
      grad.addColorStop(0, rgba(palette.deep, 0.55));
      grad.addColorStop(pMid, rgba(palette.mid, 0.72));
      grad.addColorStop(pEdge, rgba(palette.highlight, 0.42));
      grad.addColorStop(feather, "rgba(0,0,0,0)");
      ctx.fillStyle = grad;
      ctx.fillRect(0, 0, width, height);
    }

    function draw() {
      if (width <= 1 || height <= 1) return;
      if (isReduced) {
        drawStaticFallback();
        return;
      }

      ctx.fillStyle = palette.base;
      ctx.fillRect(0, 0, width, height);
      if (progress <= 0.002) return;

      var steps = 28;
      var frontPoints = new Array(steps + 1);
      for (var i = 0; i <= steps; i++) {
        var yn = i / steps;
        frontPoints[i] = { x: computeFrontX(yn), y: yn * height };
      }

      ctx.save();
      ctx.beginPath();
      ctx.moveTo(0, 0);
      ctx.lineTo(frontPoints[0].x, 0);
      for (var k = 1; k <= steps; k++) {
        ctx.lineTo(frontPoints[k].x, frontPoints[k].y);
      }
      ctx.lineTo(0, height);
      ctx.closePath();
      ctx.clip();

      var maxX = Math.max(width * progress, 48);
      var baseGrad = ctx.createLinearGradient(0, 0, maxX, height * 0.35);
      baseGrad.addColorStop(0, rgba(palette.deep, 0.62));
      baseGrad.addColorStop(0.62, rgba(palette.mid, 0.76));
      baseGrad.addColorStop(1, rgba(palette.highlight, 0.54));
      ctx.fillStyle = baseGrad;
      ctx.fillRect(0, 0, width, height);

      for (var r = 0; r < 2; r++) {
        var cy = height * (r === 0 ? 0.32 : 0.68) + Math.sin(time * (0.72 + r * 0.35) + r * 2.1) * height * 0.14;
        var cx = maxX * (0.44 + 0.26 * Math.cos(time * 0.54 + r * 1.7));
        var rad = Math.max(width * 0.38, 110);
        var silkGrad = ctx.createRadialGradient(cx, cy, rad * 0.08, cx, cy, rad);
        silkGrad.addColorStop(0, rgba(r === 0 ? palette.highlight : palette.mid, 0.30));
        silkGrad.addColorStop(1, "rgba(0,0,0,0)");
        ctx.fillStyle = silkGrad;
        ctx.fillRect(0, 0, width, height);
      }
      ctx.restore();

      if (progress < 0.992) {
        ctx.save();
        ctx.beginPath();
        ctx.moveTo(frontPoints[0].x, frontPoints[0].y);
        for (var j = 1; j <= steps; j++) {
          ctx.lineTo(frontPoints[j].x, frontPoints[j].y);
        }
        ctx.lineCap = "round";
        ctx.lineJoin = "round";
        ctx.strokeStyle = rgba(palette.highlight, 0.40 * (0.85 + 0.25 * dragIntensity));
        ctx.lineWidth = 12 + dragIntensity * 6;
        ctx.stroke();

        ctx.strokeStyle = "rgba(232, 252, 242, " + (0.48 + 0.2 * dragIntensity).toFixed(2) + ")";
        ctx.lineWidth = 2.2;
        ctx.stroke();
        ctx.restore();
      }
    }

    function tick(ts) {
      rafId = 0;
      if (isReduced || !isVisible || document.hidden) return;
      var dt = lastTs ? Math.min(0.032, (ts - lastTs) / 1000) : 0.016;
      lastTs = ts;
      time += dt;

      if (isReturning && !isDragging) {
        var disp = progress - ACTUAL_PROGRESS;
        var accel = -SPRING_STIFFNESS * disp - SPRING_DAMPING * springVel;
        springVel += accel * dt;
        progress += springVel * dt;
        progress = Math.max(0, Math.min(1, progress));
        dragIntensity = Math.max(0, dragIntensity - dt * 3.8);
        pointerVel = Math.max(-1, Math.min(1, springVel * 0.45));

        if (Math.abs(progress - ACTUAL_PROGRESS) < 0.0012 && Math.abs(springVel) < 0.005) {
          progress = ACTUAL_PROGRESS;
          springVel = 0;
          pointerVel = 0;
          dragIntensity = 0;
          isReturning = false;
          updateReadout(false);
        } else {
          updateReadout(true);
        }
      } else if (!isDragging && Math.abs(pointerVel) > 0.001) {
        pointerVel *= Math.max(0, 1 - dt * 7.5);
      }

      draw();
      rafId = window.requestAnimationFrame(tick);
    }

    function syncLoop() {
      if (!isReduced && isVisible && !document.hidden) {
        if (!rafId) {
          lastTs = 0;
          rafId = window.requestAnimationFrame(tick);
        }
      } else if (rafId) {
        window.cancelAnimationFrame(rafId);
        rafId = 0;
      }
    }

    function applyPointer(clientX, clientY, prevX) {
      var rect = card.getBoundingClientRect();
      var w = Math.max(1, rect.width);
      var h = Math.max(1, rect.height);
      var nextProgress = Math.max(0.05, Math.min(1, (clientX - rect.left) / w));
      var dx = prevX !== null ? clientX - prevX : 0;
      var instVel = Math.max(-1, Math.min(1, (dx / w) * 16));
      pointerVel = pointerVel * 0.6 + instVel * 0.4;
      pointerY = Math.max(0, Math.min(1, (clientY - rect.top) / h));
      dragIntensity = 1;
      progress = nextProgress;
      updateReadout(true);
      if (isReduced) draw();
    }

    var lastClientX = null;

    card.addEventListener("pointerdown", function (e) {
      if (e.button !== 0 && e.pointerType === "mouse") return;
      if (keyboardResetTimer) {
        window.clearTimeout(keyboardResetTimer);
        keyboardResetTimer = 0;
      }
      isDragging = true;
      isReturning = false;
      springVel = 0;
      lastClientX = e.clientX;
      card.classList.add("is-dragging");
      try {
        card.setPointerCapture(e.pointerId);
      } catch (err) {}
      applyPointer(e.clientX, e.clientY, null);
    });

    card.addEventListener("pointermove", function (e) {
      if (!isDragging) return;
      applyPointer(e.clientX, e.clientY, lastClientX);
      lastClientX = e.clientX;
    });

    function endDrag(e) {
      if (!isDragging) return;
      isDragging = false;
      lastClientX = null;
      card.classList.remove("is-dragging");
      try {
        if (e && e.pointerId !== undefined) card.releasePointerCapture(e.pointerId);
      } catch (err) {}

      if (isReduced) {
        progress = ACTUAL_PROGRESS;
        dragIntensity = 0;
        pointerVel = 0;
        updateReadout(false);
        draw();
      } else {
        springVel = pointerVel * 0.35;
        isReturning = true;
        syncLoop();
      }
    }

    card.addEventListener("pointerup", endDrag);
    card.addEventListener("pointercancel", endDrag);

    card.addEventListener("keydown", function (e) {
      var week = weekForProgress(progress);
      var handled = true;
      if (e.key === "ArrowRight" || e.key === "ArrowUp") week = Math.min(TOTAL_WEEKS, week + 1);
      else if (e.key === "ArrowLeft" || e.key === "ArrowDown") week = Math.max(1, week - 1);
      else if (e.key === "Home") week = 1;
      else if (e.key === "End") week = TOTAL_WEEKS;
      else handled = false;

      if (!handled) return;
      e.preventDefault();
      isReturning = false;
      progress = week / TOTAL_WEEKS;
      dragIntensity = 0.7;
      updateReadout(week !== CURRENT_WEEK);
      if (isReduced) draw();

      if (keyboardResetTimer) window.clearTimeout(keyboardResetTimer);
      keyboardResetTimer = window.setTimeout(function () {
        if (isReduced) {
          progress = ACTUAL_PROGRESS;
          dragIntensity = 0;
          updateReadout(false);
          draw();
        } else {
          isReturning = true;
          syncLoop();
        }
      }, 1400);
    });

    readPalette();
    updateReadout(false);
    resize();
    syncLoop();

    if (window.ResizeObserver) {
      var ro = new ResizeObserver(resize);
      ro.observe(card);
    } else {
      window.addEventListener("resize", resize, { passive: true });
    }

    if (window.IntersectionObserver) {
      var io = new IntersectionObserver(
        function (entries) {
          isVisible = entries[0] ? entries[0].isIntersecting : true;
          syncLoop();
        },
        { threshold: 0.01 }
      );
      io.observe(card);
    }

    document.addEventListener("visibilitychange", syncLoop);
    window.addEventListener("renai:themechange", function () {
      readPalette();
      draw();
    });
    window.addEventListener("renai:palettechange", function () {
      readPalette();
      draw();
    });

    if (reducedQuery && reducedQuery.addEventListener) {
      reducedQuery.addEventListener("change", function (e) {
        isReduced = e.matches;
        if (isReduced) {
          progress = ACTUAL_PROGRESS;
          isReturning = false;
          updateReadout(false);
        }
        draw();
        syncLoop();
      });
    }
  };
})(window);
