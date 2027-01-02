(function (global) {
  "use strict";

  var ns = (global.RenaiSite = global.RenaiSite || {});

  // Exact 6-group subject fluid palette ported from WidgetGlassBackgroundRenderer.kt
  var SUBJECT_PALETTE = [
    {
      name: "翡翠松绿",
      bar: "#1D8A5E",
      washMain: "#7BD3B8",
      washDeep: "#2E9A7A",
      washGlow: "#CCF0E3"
    },
    {
      name: "晴空琉璃",
      bar: "#2F7AD1",
      washMain: "#7CB9F5",
      washDeep: "#3B7CC2",
      washGlow: "#D2E8FC"
    },
    {
      name: "暖阳琥珀",
      bar: "#C97A16",
      washMain: "#F0BA72",
      washDeep: "#BD7A28",
      washGlow: "#FAE3BE"
    },
    {
      name: "绯陶暖红",
      bar: "#C24B36",
      washMain: "#EB9686",
      washDeep: "#B85140",
      washGlow: "#F8D3CB"
    },
    {
      name: "藕荷雅紫",
      bar: "#7D5CC6",
      washMain: "#B49EE8",
      washDeep: "#6E52B0",
      washGlow: "#DFD5F8"
    },
    {
      name: "雾青石纸",
      bar: "#7A8580",
      washMain: "#A6BEB6",
      washDeep: "#6C857D",
      washGlow: "#D6E3DF"
    }
  ];

  var WEEKDAY_NAMES = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"];

  // Desensitized synthetic schedule spanning Mon (0)..Sun (6)
  var MOCK_WEEK_SCHEDULE = {
    0: [
      { name: "高等数学（下）", time: "08:00–09:35", room: "逸夫楼 B204", hue: 1 },
      { name: "大学物理实验", time: "14:00–15:35", room: "实验楼 208", hue: 4 },
      { name: "数据结构上机", time: "16:00–17:35", room: "机房 502", hue: 0 }
    ],
    1: [
      { name: "概率论与数理统计", time: "10:05–11:40", room: "仁爱楼 A302", hue: 3 },
      { name: "软件工程导论", time: "14:00–15:35", room: "仁爱楼 B210", hue: 0 },
      { name: "Python 数据分析", time: "18:30–20:05", room: "实验楼 410", hue: 2 }
    ],
    2: [
      { name: "数据结构与算法", time: "10:05–11:40", room: "实验楼 305", hue: 0 },
      { name: "大学英语 IV", time: "14:00–15:35", room: "仁爱楼 C108", hue: 2 },
      { name: "离散数学研讨", time: "16:00–17:35", room: "逸夫楼 A205", hue: 1 }
    ],
    3: [
      { name: "计算机网络", time: "08:00–09:35", room: "实验楼 402", hue: 1 },
      { name: "概率论与数理统计", time: "14:00–15:35", room: "仁爱楼 A302", hue: 3 },
      { name: "形势与政策", time: "16:00–17:35", room: "大礼堂报告厅", hue: 4 }
    ],
    4: [
      { name: "操作系统原理", time: "10:05–11:40", room: "逸夫楼 A106", hue: 2 },
      { name: "体育与健康（羽毛球）", time: "14:00–15:35", room: "风雨体育馆", hue: 0 }
    ],
    5: [
      { name: "数字图像处理选修", time: "09:00–11:20", room: "艺术实验楼 301", hue: 4 }
    ],
    6: []
  };

  ns.initWidgetDemo = function () {
    var stage = document.getElementById("widget-stage");
    var card = document.getElementById("widget-card");
    var dateBtn = document.getElementById("widget-date-btn");
    var prevBtn = document.getElementById("widget-prev-btn");
    var nextBtn = document.getElementById("widget-next-btn");
    var refreshBtn = document.getElementById("widget-refresh-btn");
    var focusSlot = document.getElementById("widget-focus-slot");
    var queueSlot = document.getElementById("widget-queue-slot");
    var hueSwatch = document.getElementById("widget-hue-swatch");
    var hueLabel = document.getElementById("widget-hue-label");
    var wpButtons = document.querySelectorAll("[data-wallpaper-choice]");

    if (!stage || !card || !focusSlot || !queueSlot) return;

    var anchorDate = new Date(2026, 10, 18); // Synthetic Wed of Week 12
    var anchorWeekdayIdx = 2;
    var anchorWeek = 12;
    var dayOffset = 0;
    var wallpaperMode = stage.dataset.wallpaper === "light" ? "light" : "dark";

    function applyWallpaper(mode) {
      wallpaperMode = mode === "light" ? "light" : "dark";
      stage.dataset.wallpaper = wallpaperMode;
      wpButtons.forEach(function (btn) {
        btn.setAttribute("aria-pressed", String(btn.dataset.wallpaperChoice === wallpaperMode));
      });
    }

    function formatHeading(offset) {
      var target = new Date(anchorDate.getTime());
      target.setDate(target.getDate() + offset);
      var weekdayIdx = ((anchorWeekdayIdx + offset) % 7 + 7) % 7;
      var weekNum = anchorWeek + Math.floor((anchorWeekdayIdx + offset) / 7);
      var dayTag;
      if (offset === 0) dayTag = "今天";
      else if (offset === 1) dayTag = "明天";
      else if (offset === -1) dayTag = "昨天";
      else dayTag = (target.getMonth() + 1) + "/" + target.getDate();

      var weekTag = weekNum >= 1 && weekNum <= 20 ? "第" + weekNum + "周" : "非教学周";
      return {
        text: dayTag + " · " + WEEKDAY_NAMES[weekdayIdx] + " · " + weekTag,
        weekdayIdx: weekdayIdx,
        inTerm: weekNum >= 1 && weekNum <= 20
      };
    }

    function createEl(tag, className, text) {
      var el = document.createElement(tag);
      if (className) el.className = className;
      if (text !== undefined) el.textContent = text;
      return el;
    }

    function render() {
      var info = formatHeading(dayOffset);
      var courses = info.inTerm ? (MOCK_WEEK_SCHEDULE[info.weekdayIdx] || []) : [];
      var hueIdx = courses.length > 0 ? courses[0].hue : 5;
      var pal = SUBJECT_PALETTE[hueIdx] || SUBJECT_PALETTE[5];

      card.style.setProperty("--w-bar", pal.bar);
      card.style.setProperty("--w-wash-main", pal.washMain);
      card.style.setProperty("--w-wash-deep", pal.washDeep);
      card.style.setProperty("--w-wash-glow", pal.washGlow);

      if (dateBtn) dateBtn.textContent = info.text;

      focusSlot.textContent = "";
      queueSlot.textContent = "";

      if (courses.length === 0) {
        var emptyWrap = createEl("div", "widget-empty");
        emptyWrap.appendChild(createEl("p", "widget-empty-title", "今日无课 · 好好休息"));
        emptyWrap.appendChild(createEl("p", "widget-empty-sub", "无课日自动切换至雾青石纸水韵"));
        focusSlot.appendChild(emptyWrap);
        queueSlot.style.display = "none";
      } else {
        queueSlot.style.display = "";
        var first = courses[0];
        var focus = createEl("div", "widget-focus");
        focus.appendChild(createEl("span", "widget-focus-bar"));
        var body = createEl("div", "widget-focus-body");
        body.appendChild(createEl("p", "widget-focus-title", first.name));
        body.appendChild(createEl("p", "widget-focus-meta", first.time + " · " + first.room));
        focus.appendChild(body);
        focusSlot.appendChild(focus);

        var upcoming = courses.slice(1, 3);
        if (upcoming.length === 0) {
          queueSlot.style.display = "none";
        } else {
          upcoming.forEach(function (course) {
            var qPal = SUBJECT_PALETTE[course.hue] || SUBJECT_PALETTE[5];
            var row = createEl("div", "widget-queue-row");
            var left = createEl("span", "widget-queue-left");
            var dot = createEl("span", "widget-queue-dot");
            dot.style.backgroundColor = qPal.bar;
            left.appendChild(dot);
            left.appendChild(createEl("span", "widget-queue-name", course.name));
            row.appendChild(left);
            row.appendChild(
              createEl("span", "widget-queue-meta", course.time.split("–")[0] + " · " + course.room)
            );
            queueSlot.appendChild(row);
          });
        }
      }

      if (hueSwatch) hueSwatch.style.backgroundColor = pal.bar;
      if (hueLabel) {
        hueLabel.textContent = pal.name + (courses.length === 0 ? "（无课）" : "");
      }
    }

    if (prevBtn) {
      prevBtn.addEventListener("click", function () {
        dayOffset = Math.max(-365, dayOffset - 1);
        render();
      });
    }

    if (nextBtn) {
      nextBtn.addEventListener("click", function () {
        dayOffset = Math.min(365, dayOffset + 1);
        render();
      });
    }

    if (dateBtn) {
      dateBtn.addEventListener("click", function () {
        dayOffset = 0;
        render();
      });
    }

    if (refreshBtn) {
      refreshBtn.addEventListener("click", function () {
        refreshBtn.classList.remove("is-spinning");
        void refreshBtn.offsetWidth;
        refreshBtn.classList.add("is-spinning");
        render();
        if (ns.showToast) ns.showToast("已刷新桌面小组件预览");
      });
    }

    wpButtons.forEach(function (btn) {
      btn.addEventListener("click", function () {
        applyWallpaper(btn.dataset.wallpaperChoice);
      });
    });

    // Subtle pointer-tracked specular sheen over frosted glass
    var prefersReduced = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    if (!prefersReduced) {
      card.addEventListener("pointermove", function (e) {
        if (e.pointerType !== "mouse") return;
        var rect = card.getBoundingClientRect();
        var x = Math.max(0, Math.min(100, ((e.clientX - rect.left) / rect.width) * 100));
        var y = Math.max(0, Math.min(100, ((e.clientY - rect.top) / rect.height) * 100));
        card.style.setProperty("--glare-x", x.toFixed(1) + "%");
        card.style.setProperty("--glare-y", y.toFixed(1) + "%");
        card.style.setProperty("--glare-opacity", "1");
      });
      card.addEventListener("pointerleave", function () {
        card.style.setProperty("--glare-opacity", "0");
      });
    }

    applyWallpaper(wallpaperMode);
    render();
  };
})(window);
