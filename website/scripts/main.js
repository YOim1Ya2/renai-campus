(function (global) {
  "use strict";

  var ns = (global.RenaiSite = global.RenaiSite || {});
  var THEME_STORAGE_KEY = "renai_theme_mode";

  var activeManifest = null;
  var activePaletteKey = "warmPaper";
  var toastTimer = 0;

  function prefersReducedMotion() {
    return !!(window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches);
  }

  function hexToRgba(hex, alpha) {
    var clean = String(hex || "").replace("#", "");
    if (clean.length !== 6) return "rgba(24,24,22," + alpha + ")";
    var n = parseInt(clean, 16);
    var r = (n >> 16) & 255;
    var g = (n >> 8) & 255;
    var b = n & 255;
    return "rgba(" + r + ", " + g + ", " + b + ", " + alpha + ")";
  }

  function showToast(message) {
    var el = document.getElementById("toast-banner");
    if (!el) return;
    el.textContent = message;
    el.classList.add("is-visible");
    if (toastTimer) window.clearTimeout(toastTimer);
    toastTimer = window.setTimeout(function () {
      el.classList.remove("is-visible");
    }, 2400);
  }
  ns.showToast = showToast;

  function copyText(text, successMsg) {
    if (!text) return;
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(text).then(
        function () { showToast(successMsg); },
        function () { fallbackCopy(text, successMsg); }
      );
      return;
    }
    fallbackCopy(text, successMsg);
  }

  function fallbackCopy(text, successMsg) {
    var ta = document.createElement("textarea");
    ta.value = text;
    ta.setAttribute("readonly", "");
    ta.style.position = "fixed";
    ta.style.left = "-9999px";
    document.body.appendChild(ta);
    ta.select();
    try {
      document.execCommand("copy");
      showToast(successMsg);
    } catch (e) {
      showToast("复制失败，请手动选中复制");
    }
    document.body.removeChild(ta);
  }

  function isInAppBrowser() {
    var ua = navigator.userAgent || "";
    return /MicroMessenger/i.test(ua) || /\bQQ\/|\bMQQBrowser\/.*\bQQ\b/i.test(ua);
  }

  /* ========================================================================
     1. Sticky Hairline Glass Header
     ======================================================================== */
  function initStickyHeader() {
    var header = document.getElementById("site-header");
    if (!header) return;
    function sync() {
      header.classList.toggle("is-scrolled", window.scrollY > 14);
    }
    sync();
    window.addEventListener("scroll", sync, { passive: true });
  }

  /* ========================================================================
     2. Restrained Apple Scroll Reveal
     ======================================================================== */
  function initScrollReveal() {
    var nodes = document.querySelectorAll("[data-reveal]");
    if (!nodes.length) return;
    if (prefersReducedMotion() || !window.IntersectionObserver) {
      nodes.forEach(function (n) { n.classList.add("is-revealed"); });
      return;
    }
    document.documentElement.classList.add("js-reveal");
    var io = new IntersectionObserver(
      function (entries) {
        entries.forEach(function (entry) {
          if (entry.isIntersecting) {
            entry.target.classList.add("is-revealed");
            io.unobserve(entry.target);
          }
        });
      },
      { threshold: 0.08, rootMargin: "0px 0px -36px 0px" }
    );
    nodes.forEach(function (n) { io.observe(n); });
  }

  /* ========================================================================
     3. Theme-Synced Real App Screenshots (Light <-> Dark WebP Swap)
     ======================================================================== */
  function syncThemedImages(resolvedTheme) {
    var imgs = document.querySelectorAll("img[data-light-src][data-dark-src]");
    imgs.forEach(function (img) {
      var target = resolvedTheme === "dark" ? img.dataset.darkSrc : img.dataset.lightSrc;
      if (target && img.getAttribute("src") !== target) {
        img.setAttribute("src", target);
      }
    });
  }

  /* ========================================================================
     4. Three-State Theme Switcher + View Transitions Circular Shockwave
     ======================================================================== */
  function initThemeSwitcher() {
    var buttons = document.querySelectorAll("[data-theme-choice]");
    var colorSchemeMeta = document.querySelector('meta[name="color-scheme"]');
    var mediaQuery = window.matchMedia
      ? window.matchMedia("(prefers-color-scheme: dark)")
      : null;

    function resolveTheme(mode) {
      if (mode === "light" || mode === "dark") return mode;
      return mediaQuery && mediaQuery.matches ? "dark" : "light";
    }

    function applyTheme(mode, dispatchEvent) {
      var resolved = resolveTheme(mode);
      var root = document.documentElement;
      root.dataset.themeMode = mode;
      root.dataset.theme = resolved;
      if (colorSchemeMeta) {
        colorSchemeMeta.content = mode === "system" ? "light dark" : mode;
      }
      buttons.forEach(function (btn) {
        btn.setAttribute("aria-pressed", String(btn.dataset.themeChoice === mode));
      });
      syncThemedImages(resolved);
      if (ns.applyActivePalette) ns.applyActivePalette(activePaletteKey, false);
      if (dispatchEvent) {
        window.dispatchEvent(new CustomEvent("renai:themechange", { detail: { mode: mode, theme: resolved } }));
      }
    }

    function switchThemeWithShockwave(nextMode, originEl, event) {
      var prevResolved = document.documentElement.dataset.theme;
      var nextResolved = resolveTheme(nextMode);
      try {
        localStorage.setItem(THEME_STORAGE_KEY, nextMode);
      } catch (e) {}

      if (
        prevResolved === nextResolved ||
        prefersReducedMotion() ||
        typeof document.startViewTransition !== "function"
      ) {
        applyTheme(nextMode, true);
        return;
      }

      var rect = originEl ? originEl.getBoundingClientRect() : null;
      var x = event && event.clientX ? event.clientX : rect ? rect.left + rect.width / 2 : window.innerWidth / 2;
      var y = event && event.clientY ? event.clientY : rect ? rect.top + rect.height / 2 : 24;
      var endRadius = Math.hypot(
        Math.max(x, window.innerWidth - x),
        Math.max(y, window.innerHeight - y)
      );

      var transition = document.startViewTransition(function () {
        applyTheme(nextMode, true);
      });

      transition.ready.then(function () {
        document.documentElement.animate(
          {
            clipPath: [
              "circle(0px at " + x + "px " + y + "px)",
              "circle(" + endRadius.toFixed(1) + "px at " + x + "px " + y + "px)"
            ]
          },
          {
            duration: 520,
            easing: "cubic-bezier(0.22, 1, 0.36, 1)",
            pseudoElement: "::view-transition-new(root)"
          }
        );
      }).catch(function () {});
    }

    var savedMode = "system";
    try {
      var stored = localStorage.getItem(THEME_STORAGE_KEY);
      if (stored === "light" || stored === "dark") savedMode = stored;
    } catch (e) {}
    applyTheme(savedMode, false);

    buttons.forEach(function (btn) {
      btn.addEventListener("click", function (e) {
        switchThemeWithShockwave(btn.dataset.themeChoice || "system", btn, e);
      });
    });

    if (mediaQuery && mediaQuery.addEventListener) {
      mediaQuery.addEventListener("change", function () {
        if (document.documentElement.dataset.themeMode === "system") {
          applyTheme("system", true);
        }
      });
    }
  }

  /* ========================================================================
     5. Hero 3-Phone Circular Focal Ring Carousel + Scroll Parallax Fallback
     Always maintains 3 symmetric focal slots (left / center / right):
       - Clicked side phone glides to center (z-index: 5)
       - Previous center phone glides to opposite shoulder (z-index: 3)
       - Third phone orbits cleanly behind center to the opposite edge (z-index: 1)
     ======================================================================== */
  function initHeroTriptych() {
    var stage = document.getElementById("hero-triptych");
    var shell = document.querySelector(".hero-triptych-shell");
    if (!stage) return;

    var phones = Array.prototype.slice.call(stage.querySelectorAll("[data-phone-index]"));
    var pills = Array.prototype.slice.call(document.querySelectorAll("[data-phone-pick]"));
    var count = phones.length;
    if (count !== 3) return;

    var activeIndex = 1; // Starts on "今日" in center
    var motionTimer = 0;

    function rotateTo(targetIdx, animate) {
      var next = ((targetIdx % count) + count) % count;
      if (animate && next === activeIndex) return;

      if (motionTimer) {
        window.clearTimeout(motionTimer);
        motionTimer = 0;
      }

      phones.forEach(function (el) {
        var idx = Number(el.dataset.phoneIndex);
        var prevPos = el.dataset.pos || "center";
        var rel = (idx - next + count) % count;
        var nextPos = rel === 0 ? "center" : rel === 1 ? "right" : "left";

        if (animate && prevPos !== nextPos) {
          var motion =
            nextPos === "center"
              ? "to-center"
              : prevPos === "center"
              ? "from-center"
              : "wrap-back";
          el.dataset.motion = motion;
        } else {
          delete el.dataset.motion;
        }

        el.dataset.pos = nextPos;
        el.setAttribute("aria-current", nextPos === "center" ? "true" : "false");
      });

      activeIndex = next;
      stage.dataset.activeIndex = String(activeIndex);

      pills.forEach(function (pill) {
        pill.setAttribute("aria-pressed", String(Number(pill.dataset.phonePick) === activeIndex));
      });

      if (animate) {
        motionTimer = window.setTimeout(function () {
          phones.forEach(function (el) {
            delete el.dataset.motion;
          });
        }, 700);
      }
    }

    var swipeStartX = 0;
    var swipeStartY = 0;
    var swipeActive = false;
    var suppressClick = false;

    // Click side phone -> bring to center; click active center phone -> step forward in ring
    phones.forEach(function (btn) {
      btn.addEventListener("click", function () {
        if (suppressClick) return;
        var idx = Number(btn.dataset.phoneIndex);
        if (idx === activeIndex) {
          rotateTo(activeIndex + 1, true);
        } else {
          rotateTo(idx, true);
        }
      });
    });

    pills.forEach(function (pill) {
      pill.addEventListener("click", function () {
        rotateTo(Number(pill.dataset.phonePick), true);
      });
    });

    // Horizontal touch/pointer swipe on the 3-phone stage
    stage.addEventListener("pointerdown", function (e) {
      if (e.pointerType === "mouse" && e.button !== 0) return;
      swipeStartX = e.clientX;
      swipeStartY = e.clientY;
      swipeActive = true;
    }, { passive: true });

    stage.addEventListener("pointerup", function (e) {
      if (!swipeActive) return;
      swipeActive = false;
      var dx = e.clientX - swipeStartX;
      var dy = e.clientY - swipeStartY;
      if (Math.abs(dx) > 42 && Math.abs(dx) > Math.abs(dy) * 1.2) {
        suppressClick = true;
        window.setTimeout(function () { suppressClick = false; }, 160);
        rotateTo(dx < 0 ? activeIndex + 1 : activeIndex - 1, true);
      }
    }, { passive: true });

    stage.addEventListener("pointercancel", function () {
      swipeActive = false;
    }, { passive: true });

    // Keyboard Left / Right arrow rotation when focused inside stage
    stage.addEventListener("keydown", function (e) {
      if (e.key === "ArrowLeft") {
        e.preventDefault();
        rotateTo(activeIndex - 1, true);
      } else if (e.key === "ArrowRight") {
        e.preventDefault();
        rotateTo(activeIndex + 1, true);
      }
    });

    rotateTo(1, false);

    // Progressive fallback ONLY when native CSS Scroll-Driven Animations are unavailable
    var supportsNativeSDA =
      typeof CSS !== "undefined" &&
      typeof CSS.supports === "function" &&
      CSS.supports("(animation-timeline: view()) and (animation-range: entry)");

    if (!supportsNativeSDA && !prefersReducedMotion() && shell && window.IntersectionObserver) {
      var rafTicking = false;

      function updateFallbackParallax() {
        rafTicking = false;
        if (window.innerWidth < 820) {
          stage.style.translate = "";
          return;
        }
        var rect = shell.getBoundingClientRect();
        var vh = window.innerHeight || 800;
        var progress = Math.max(0, Math.min(1, (vh - rect.top) / (vh + rect.height)));
        stage.style.translate = "0 " + (6 - 30 * progress).toFixed(1) + "px";
      }

      function onScroll() {
        if (!rafTicking) {
          rafTicking = true;
          window.requestAnimationFrame(updateFallbackParallax);
        }
      }

      var io = new IntersectionObserver(function (entries) {
        if (entries[0] && entries[0].isIntersecting) {
          window.addEventListener("scroll", onScroll, { passive: true });
          onScroll();
        } else {
          window.removeEventListener("scroll", onScroll);
        }
      }, { threshold: 0 });
      io.observe(shell);
    }
  }

  /* ========================================================================
     6. Apple Horizontal Feature Carousel (Modern Web Guidance Standard)
     ======================================================================== */
  function initFeatureCarousel() {
    var track = document.getElementById("feature-carousel");
    var markersNav = document.getElementById("carousel-markers");
    var statusRegion = document.getElementById("carousel-status");
    var prevBtn = document.getElementById("carousel-prev");
    var nextBtn = document.getElementById("carousel-next");

    if (!track) return;
    var slides = Array.prototype.slice.call(track.querySelectorAll(".gallery-card"));
    if (!slides.length) return;

    var markers = [];
    var currentIdx = 0;
    var lastSettledIdx = 0;
    var pendingTarget = null;
    var userNavigated = false;
    var scrollRaf = 0;
    var settleTimer = 0;

    // Build marker dots from data-marker-name
    if (markersNav) {
      markersNav.textContent = "";
      slides.forEach(function (slide, idx) {
        var name = slide.dataset.markerName || ("第 " + (idx + 1) + " 项");
        var btn = document.createElement("button");
        btn.type = "button";
        btn.className = "carousel-marker-btn";
        btn.setAttribute("aria-label", "查看：" + name);
        btn.setAttribute("aria-current", idx === 0 ? "true" : "false");

        var dot = document.createElement("span");
        dot.className = "carousel-marker-dot";
        dot.setAttribute("aria-hidden", "true");
        btn.appendChild(dot);

        btn.addEventListener("click", function () {
          userNavigated = true;
          goToSlide(idx);
        });

        markersNav.appendChild(btn);
        markers.push(btn);
      });
    }

    function getPaddingLeft() {
      var cs = getComputedStyle(track);
      return parseFloat(cs.paddingLeft) || 0;
    }

    function slideTargetScrollLeft(idx) {
      var slide = slides[idx];
      if (!slide) return 0;
      var padLeft = getPaddingLeft();
      var maxScroll = Math.max(0, track.scrollWidth - track.clientWidth);
      return Math.max(0, Math.min(maxScroll, slide.offsetLeft - padLeft));
    }

    function findNearestSlide() {
      var padLeft = getPaddingLeft();
      var currentLeft = track.scrollLeft;
      var bestIdx = 0;
      var bestDist = Infinity;
      for (var i = 0; i < slides.length; i++) {
        var target = Math.max(0, slides[i].offsetLeft - padLeft);
        var dist = Math.abs(target - currentLeft);
        if (dist < bestDist) {
          bestDist = dist;
          bestIdx = i;
        }
      }
      return bestIdx;
    }

    function syncMarkers(idx) {
      if (idx === currentIdx && markers.length && markers[idx].getAttribute("aria-current") === "true") {
        return;
      }
      currentIdx = idx;
      markers.forEach(function (btn, i) {
        btn.setAttribute("aria-current", i === idx ? "true" : "false");
      });
    }

    function syncArrows(idx) {
      var atStart = idx <= 0;
      var atEnd = idx >= slides.length - 1;
      if (prevBtn) {
        var prevHadFocus = document.activeElement === prevBtn;
        prevBtn.disabled = atStart;
        if (atStart && prevHadFocus && nextBtn && !nextBtn.disabled) {
          nextBtn.focus();
        }
      }
      if (nextBtn) {
        var nextHadFocus = document.activeElement === nextBtn;
        nextBtn.disabled = atEnd;
        if (atEnd && nextHadFocus && prevBtn && !prevBtn.disabled) {
          prevBtn.focus();
        }
      }
    }

    function goToSlide(idx) {
      var clamped = Math.max(0, Math.min(slides.length - 1, idx));
      pendingTarget = clamped;
      syncMarkers(clamped);
      syncArrows(clamped);
      track.scrollTo({
        left: slideTargetScrollLeft(clamped),
        behavior: prefersReducedMotion() ? "auto" : "smooth"
      });
    }

    function handleSettled() {
      var settled = pendingTarget !== null ? pendingTarget : findNearestSlide();
      pendingTarget = null;
      syncMarkers(settled);
      syncArrows(settled);
      if (userNavigated && settled !== lastSettledIdx && statusRegion) {
        var label = slides[settled].dataset.markerName || ("第 " + (settled + 1) + " 张");
        statusRegion.textContent = "第 " + (settled + 1) + " 张，共 " + slides.length + " 张：" + label;
      }
      lastSettledIdx = settled;
    }

    if (prevBtn) {
      prevBtn.addEventListener("click", function () {
        userNavigated = true;
        var base = pendingTarget !== null ? pendingTarget : findNearestSlide();
        goToSlide(base - 1);
      });
    }

    if (nextBtn) {
      nextBtn.addEventListener("click", function () {
        userNavigated = true;
        var base = pendingTarget !== null ? pendingTarget : findNearestSlide();
        goToSlide(base + 1);
      });
    }

    var hasScrollEnd = "onscrollend" in window;

    track.addEventListener("scroll", function () {
      userNavigated = true;
      if (pendingTarget === null && !scrollRaf) {
        scrollRaf = window.requestAnimationFrame(function () {
          scrollRaf = 0;
          var near = findNearestSlide();
          syncMarkers(near);
          syncArrows(near);
        });
      }
      if (!hasScrollEnd) {
        if (settleTimer) window.clearTimeout(settleTimer);
        settleTimer = window.setTimeout(handleSettled, 130);
      }
    }, { passive: true });

    if (hasScrollEnd) {
      track.addEventListener("scrollend", handleSettled, { passive: true });
    }

    syncMarkers(0);
    syncArrows(0);
  }

  /* ========================================================================
     7. Apple Color Picker — 7 Authentic Palettes from palette.dart
     ======================================================================== */
  function initPaletteShowcase() {
    var cfg = ns.CONFIG || {};
    var palettes = cfg.palettes || [];
    var swatchWrap = document.getElementById("palette-swatches");
    if (!swatchWrap || !palettes.length) return;

    var activeNameEl = document.getElementById("palette-active-name");
    var activeNoteEl = document.getElementById("palette-active-note");
    var silkNameEl = document.getElementById("picker-silk-name");
    var silkModeEl = document.getElementById("picker-silk-mode");

    var buttons = [];

    function applyPalette(key, shouldNotify) {
      var pal = palettes[0];
      for (var i = 0; i < palettes.length; i++) {
        if (palettes[i].key === key) {
          pal = palettes[i];
          break;
        }
      }
      activePaletteKey = pal.key;

      var isDark = document.documentElement.dataset.theme === "dark";
      var tone = isDark ? pal.dark : pal.light;
      var cinemaFluid = pal.dark.fluid; // Act 3 cinema room always uses luminous dark silk stops
      var root = document.documentElement;

      root.style.setProperty("--bg", tone.paper);
      root.style.setProperty("--surface", tone.card);
      root.style.setProperty("--surface-soft", tone.header);
      root.style.setProperty("--text", tone.ink);
      root.style.setProperty("--text-muted", tone.muted);
      root.style.setProperty("--palette-accent", tone.accent);
      root.style.setProperty("--palette-accent-soft", hexToRgba(tone.accent, isDark ? 0.16 : 0.10));
      root.style.setProperty("--nav-glass", hexToRgba(tone.paper, isDark ? 0.78 : 0.76));
      root.style.setProperty("--nav-solid", tone.paper);

      // Ambient halo + subtle paper tint harmony on real screen preview
      root.style.setProperty("--picker-halo", hexToRgba(tone.fluid[1], isDark ? 0.28 : 0.22));
      var isNeutral = pal.key === "warmPaper" || pal.key === "mono";
      root.style.setProperty("--picker-tint", isNeutral ? "transparent" : tone.accent);
      root.style.setProperty("--picker-tint-opacity", isNeutral ? "0" : (isDark ? "0.24" : "0.18"));

      // Silk ribbon pill colors match current light/dark mode
      root.style.setProperty("--silk-deep", tone.fluid[0]);
      root.style.setProperty("--silk-mid", tone.fluid[1]);
      root.style.setProperty("--silk-highlight", tone.fluid[2]);

      // Act 3 Dark Cinema fluid card stays luminous on obsidian
      root.style.setProperty("--fluid-base", "#171715");
      root.style.setProperty("--fluid-deep", cinemaFluid[0]);
      root.style.setProperty("--fluid-mid", cinemaFluid[1]);
      root.style.setProperty("--fluid-highlight", cinemaFluid[2]);

      if (activeNameEl) activeNameEl.textContent = pal.label;
      if (activeNoteEl) activeNoteEl.textContent = pal.note;
      if (silkNameEl) silkNameEl.textContent = pal.label;
      if (silkModeEl) silkModeEl.textContent = isDark ? "深色" : "浅色";

      buttons.forEach(function (btn) {
        btn.setAttribute("aria-pressed", String(btn.dataset.paletteKey === pal.key));
      });

      if (shouldNotify) {
        window.dispatchEvent(new CustomEvent("renai:palettechange", { detail: { key: pal.key } }));
      }
    }

    ns.applyActivePalette = applyPalette;

    swatchWrap.textContent = "";
    palettes.forEach(function (pal) {
      var btn = document.createElement("button");
      btn.type = "button";
      btn.className = "palette-swatch-btn";
      btn.dataset.paletteKey = pal.key;
      btn.setAttribute("aria-label", "切换配色：" + pal.label);
      btn.setAttribute("aria-pressed", String(pal.key === activePaletteKey));
      btn.title = pal.label;

      var dot = document.createElement("span");
      dot.className = "palette-swatch-dot";
      dot.setAttribute("aria-hidden", "true");
      dot.style.setProperty("--sw-paper", pal.light.paper);
      dot.style.setProperty("--sw-accent", pal.light.accent);
      btn.appendChild(dot);

      btn.addEventListener("click", function () {
        applyPalette(pal.key, true);
      });

      swatchWrap.appendChild(btn);
      buttons.push(btn);
    });

    applyPalette(activePaletteKey, false);
  }

  /* ========================================================================
     8. Native <dialog> Modals & WeChat / QQ Download Guard
     ======================================================================== */
  function openDialog(dialogEl) {
    if (!dialogEl) return;
    if (typeof dialogEl.showModal === "function") {
      if (!dialogEl.open) dialogEl.showModal();
    } else {
      dialogEl.setAttribute("open", "");
    }
  }

  function closeDialog(dialogEl) {
    if (!dialogEl) return;
    if (typeof dialogEl.close === "function") {
      if (dialogEl.open) dialogEl.close();
    } else {
      dialogEl.removeAttribute("open");
    }
  }

  function initDialogsAndGuards() {
    var iosDialog = document.getElementById("ios-dialog");
    var inappDialog = document.getElementById("inapp-dialog");
    var inappCopyUrlBtn = document.getElementById("inapp-copy-url-btn");
    var inappCopyShaBtn = document.getElementById("inapp-copy-sha-btn");

    document.querySelectorAll("[data-open-ios]").forEach(function (btn) {
      btn.addEventListener("click", function () {
        openDialog(iosDialog);
      });
    });

    [iosDialog, inappDialog].forEach(function (dlg) {
      if (!dlg) return;
      dlg.querySelectorAll("[data-dialog-close]").forEach(function (btn) {
        btn.addEventListener("click", function () { closeDialog(dlg); });
      });
      dlg.addEventListener("click", function (e) {
        if (e.target === dlg) closeDialog(dlg);
      });
    });

    document.querySelectorAll("[data-apk-download]").forEach(function (link) {
      link.addEventListener("click", function (e) {
        if (isInAppBrowser()) {
          e.preventDefault();
          openDialog(inappDialog);
        }
      });
    });

    if (inappCopyUrlBtn) {
      inappCopyUrlBtn.addEventListener("click", function () {
        var url = getPrimaryApkUrl(activeManifest);
        copyText(url, "已复制 APK 下载直链");
      });
    }

    if (inappCopyShaBtn) {
      inappCopyShaBtn.addEventListener("click", function () {
        var sha = activeManifest && activeManifest.apkSha256 ? activeManifest.apkSha256 : "";
        copyText(sha, "已复制 SHA-256 校验码");
      });
    }
  }

  /* ========================================================================
     9. Single-Source version.json Probing & Dynamic Binding
     ======================================================================== */
  function getPrimaryApkUrl(manifest) {
    if (!manifest) return "";
    if (Array.isArray(manifest.apkDownloadUrls) && manifest.apkDownloadUrls.length > 0) {
      return manifest.apkDownloadUrls[0];
    }
    return manifest.downloadUrl || "";
  }

  function formatSizeMb(bytes) {
    var num = Number(bytes);
    if (!isFinite(num) || num <= 0) return "-- MB";
    return (num / (1024 * 1024)).toFixed(1) + " MB";
  }

  function renderManifest(manifest) {
    activeManifest = manifest;
    var primaryApkUrl = getPrimaryApkUrl(manifest);
    var mirrorUrl = manifest.downloadUrl || (ns.CONFIG && ns.CONFIG.links.releases) || "#";

    var heroVer = document.getElementById("hero-version-text");
    if (heroVer) heroVer.textContent = "v" + manifest.latestVersion;

    var metaVer = document.getElementById("meta-version");
    if (metaVer) {
      metaVer.textContent = "v" + manifest.latestVersion + " (Build " + manifest.latestBuildNumber + ")";
    }

    var metaUpdated = document.getElementById("meta-updated");
    if (metaUpdated) metaUpdated.textContent = manifest.updatedAt || "--";

    var metaSize = document.getElementById("meta-size");
    if (metaSize) metaSize.textContent = formatSizeMb(manifest.apkSizeBytes);

    var shaEl = document.getElementById("sha256-value");
    if (shaEl) shaEl.textContent = manifest.apkSha256 || "--";

    document.querySelectorAll("[data-apk-download]").forEach(function (el) {
      if (primaryApkUrl) el.setAttribute("href", primaryApkUrl);
    });

    var mirrorLink = document.getElementById("mirror-release-link");
    if (mirrorLink && mirrorUrl) mirrorLink.setAttribute("href", mirrorUrl);

    var clSummaryVer = document.getElementById("changelog-summary-ver");
    if (clSummaryVer) clSummaryVer.textContent = "v" + manifest.latestVersion;

    var clVer = document.getElementById("changelog-version");
    if (clVer) clVer.textContent = "v" + manifest.latestVersion + " · Build " + manifest.latestBuildNumber;

    var clDate = document.getElementById("changelog-date");
    if (clDate) clDate.textContent = manifest.updatedAt || "--";

    var clMin = document.getElementById("changelog-min-build");
    if (clMin) clMin.textContent = "最低兼容 Build " + (manifest.minSupportedBuildNumber || 1);

    var clLink = document.getElementById("changelog-releases-link");
    if (clLink && mirrorUrl) clLink.setAttribute("href", mirrorUrl);

    var clList = document.getElementById("changelog-list");
    if (clList && Array.isArray(manifest.releaseNotes) && manifest.releaseNotes.length > 0) {
      clList.textContent = "";
      manifest.releaseNotes.forEach(function (note) {
        var li = document.createElement("li");
        li.textContent = String(note);
        clList.appendChild(li);
      });
    }
  }

  function isValidManifest(data) {
    return !!(
      data &&
      typeof data === "object" &&
      typeof data.latestVersion === "string" &&
      data.latestVersion.length > 0
    );
  }

  function probeManifest() {
    var cfg = ns.CONFIG || {};
    var fallback = cfg.fallbackManifest;
    var candidates = cfg.manifestCandidates || ["./version.json", "../version.json"];
    var loader = document.getElementById("version-loader");

    if (fallback) renderManifest(fallback);

    if (window.location.protocol === "file:" || typeof fetch !== "function") {
      if (loader) loader.hidden = true;
      return;
    }

    var idx = 0;
    function tryNext() {
      if (idx >= candidates.length) {
        if (loader) loader.hidden = true;
        return;
      }
      var url = candidates[idx++];
      fetch(url, { cache: "no-cache" })
        .then(function (res) {
          if (!res.ok) throw new Error("HTTP " + res.status);
          return res.json();
        })
        .then(function (json) {
          if (!isValidManifest(json)) throw new Error("Invalid manifest");
          renderManifest(json);
          if (loader) loader.hidden = true;
        })
        .catch(function () {
          tryNext();
        });
    }

    tryNext();
  }

  function initCopySha() {
    var btn = document.getElementById("copy-sha-btn");
    var label = document.getElementById("copy-sha-label");
    if (!btn) return;
    var resetTimer = 0;

    btn.addEventListener("click", function () {
      var sha = activeManifest && activeManifest.apkSha256 ? activeManifest.apkSha256 : "";
      copyText(sha, "已复制 SHA-256 校验码");
      if (label) {
        label.textContent = "已复制 ✓";
        if (resetTimer) window.clearTimeout(resetTimer);
        resetTimer = window.setTimeout(function () {
          label.textContent = "复制";
        }, 2000);
      }
    });
  }

  function initStaticLinks() {
    var cfg = ns.CONFIG;
    if (!cfg) return;
    var links = cfg.links || {};
    var map = {
      "ios-releases-link": links.iosReleases,
      "footer-github-link": links.repo,
      "footer-license-link": links.license,
      "footer-notices-link": links.notices,
      "icp-record": links.icpUrl
    };
    Object.keys(map).forEach(function (id) {
      var el = document.getElementById(id);
      if (el && map[id]) el.setAttribute("href", map[id]);
    });
    var icpEl = document.getElementById("icp-record");
    if (icpEl && cfg.beian && cfg.beian.icpText) icpEl.textContent = cfg.beian.icpText;
    var psbEl = document.getElementById("psb-record");
    if (psbEl && cfg.beian && cfg.beian.psbText) psbEl.textContent = cfg.beian.psbText;
  }

  /* ========================================================================
     Bootstrap
     ======================================================================== */
  document.addEventListener("DOMContentLoaded", function () {
    initStaticLinks();
    initStickyHeader();
    initScrollReveal();
    initPaletteShowcase();
    initThemeSwitcher();
    initHeroTriptych();
    initFeatureCarousel();
    initDialogsAndGuards();
    initCopySha();
    probeManifest();

    if (typeof ns.initWidgetDemo === "function") ns.initWidgetDemo();
    if (typeof ns.initFluidCard === "function") ns.initFluidCard();
  });
})(window);
