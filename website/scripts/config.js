(function (global) {
  "use strict";

  var ns = (global.RenaiSite = global.RenaiSite || {});

  // Public fallback snapshot aligned with root version.json (1.1.0+3)
  // Plus all 7 AppPalette definitions verbatim from lib/theme/palette.dart
  ns.CONFIG = {
    manifestCandidates: ["./version.json", "../version.json"],
    screensBasePath: "./assets/screens",
    links: {
      repo: "https://github.com/YOim1Ya2/renai-campus",
      releases: "https://github.com/YOim1Ya2/renai-campus/releases",
      iosReleases: "https://github.com/YOim1Ya2/renai-campus/releases",
      license: "https://github.com/YOim1Ya2/renai-campus/blob/integration/renai-campus/LICENSE",
      notices: "https://github.com/YOim1Ya2/renai-campus/blob/integration/renai-campus/THIRD_PARTY_NOTICES.md",
      icpUrl: "https://beian.miit.gov.cn/"
    },
    beian: {
      icpText: "津ICP备XXXXXXXX号-1（备案号待填）",
      psbText: "公网安备待备案"
    },
    palettes: [
      {
        key: "warmPaper",
        label: "暖纸白",
        note: "默认暖石纸白，素雅温和不刺眼",
        light: {
          paper: "#F2F0EA",
          header: "#E6E3DB",
          card: "#FFFEFC",
          ink: "#181816",
          muted: "#64615A",
          accent: "#181816",
          fluid: ["#1A5C39", "#2D8254", "#A8DFBE"]
        },
        dark: {
          paper: "#141413",
          header: "#2A2A27",
          card: "#1F1F1D",
          ink: "#F5F4EF",
          muted: "#9E9B94",
          accent: "#F5F4EF",
          fluid: ["#0E3B25", "#2EC478", "#72E8AB"]
        }
      },
      {
        key: "cream",
        label: "奶油橘猫",
        note: "温润奶油暖纸，点缀焦糖琥珀",
        light: {
          paper: "#F5F0E8",
          header: "#ECE4D8",
          card: "#FFFEFC",
          ink: "#231E19",
          muted: "#665E54",
          accent: "#B85A1F",
          fluid: ["#783B15", "#B85A1F", "#ECC09E"]
        },
        dark: {
          paper: "#161412",
          header: "#2C2824",
          card: "#211F1C",
          ink: "#F5F3EE",
          muted: "#A39C92",
          accent: "#F0A662",
          fluid: ["#4B250E", "#D67B39", "#F0B684"]
        }
      },
      {
        key: "mint",
        label: "薄荷森林",
        note: "轻盈薄荷微青，搭配松林绿点缀",
        light: {
          paper: "#EEF4F1",
          header: "#E1EBE6",
          card: "#FFFFFF",
          ink: "#17211E",
          muted: "#52635D",
          accent: "#147A5E",
          fluid: ["#165E4A", "#248F71", "#A8DEC9"]
        },
        dark: {
          paper: "#131615",
          header: "#282E2B",
          card: "#1E2220",
          ink: "#F1F5F3",
          muted: "#96A39E",
          accent: "#6FD4B0",
          fluid: ["#0D4234", "#2BB58E", "#7DE0C1"]
        }
      },
      {
        key: "sakura",
        label: "樱花校园",
        note: "微醺樱粉素纸，克制绯红强调",
        light: {
          paper: "#F5EEF1",
          header: "#ECE0E6",
          card: "#FFFFFF",
          ink: "#23191D",
          muted: "#66585F",
          accent: "#B83B6A",
          fluid: ["#782444", "#B53D69", "#EAB5C9"]
        },
        dark: {
          paper: "#161315",
          header: "#2C262B",
          card: "#211D20",
          ink: "#F6F2F4",
          muted: "#A4989E",
          accent: "#F29AB8",
          fluid: ["#4D162B", "#CC527F", "#F2A3BF"]
        }
      },
      {
        key: "sky",
        label: "晴空蓝",
        note: "澄明微蓝纸感，通透湛蓝强调",
        light: {
          paper: "#EEF2F7",
          header: "#E0E8F2",
          card: "#FFFFFF",
          ink: "#161E27",
          muted: "#53606E",
          accent: "#2D66CC",
          fluid: ["#1E4387", "#3268C4", "#B0C9F2"]
        },
        dark: {
          paper: "#131416",
          header: "#282B30",
          card: "#1E1F22",
          ink: "#F1F4F8",
          muted: "#97A2B0",
          accent: "#8FB8FF",
          fluid: ["#132B57", "#3F7DE0", "#99C0FF"]
        }
      },
      {
        key: "lavender",
        label: "香芋紫",
        note: "静谧藕紫浅纸，雅致丁香点缀",
        light: {
          paper: "#F2EFF7",
          header: "#E7E2F0",
          card: "#FFFFFF",
          ink: "#1D1924",
          muted: "#5E5869",
          accent: "#6F4DB8",
          fluid: ["#49317A", "#6E4DB3", "#C9BAEB"]
        },
        dark: {
          paper: "#151417",
          header: "#2B2830",
          card: "#201E23",
          ink: "#F4F2F7",
          muted: "#9F99A8",
          accent: "#C3A6FF",
          fluid: ["#2D1D4F", "#8361CF", "#C8B0FA"]
        }
      },
      {
        key: "mono",
        label: "极简黑白",
        note: "纯正黑白灰阶，极致克制极简",
        light: {
          paper: "#F2F2F7",
          header: "#E5E5EA",
          card: "#FFFFFF",
          ink: "#111112",
          muted: "#58585C",
          accent: "#18181A",
          fluid: ["#3E4249", "#636871", "#D5D8DE"]
        },
        dark: {
          paper: "#141415",
          header: "#2A2A2D",
          card: "#1F1F21",
          ink: "#F5F5F7",
          muted: "#9E9EA4",
          accent: "#F5F5F7",
          fluid: ["#2B2E35", "#707885", "#C5CCD6"]
        }
      }
    ],
    fallbackManifest: {
      latestVersion: "1.1.0",
      latestBuildNumber: 3,
      minSupportedBuildNumber: 1,
      releaseNotes: [
        "支持 Android 应用内下载更新、SHA-256 完整性校验与覆盖安装",
        "本次为 v1.1.0-rc1 应用内更新真机演练验证包"
      ],
      downloadUrl: "https://github.com/YOim1Ya2/renai-campus/releases/tag/v1.1.0-rc1",
      apkDownloadUrls: [
        "https://github.com/YOim1Ya2/renai-campus/releases/download/v1.1.0-rc1/Renai-v1.1.0-arm64.apk"
      ],
      apkSha256: "cf312cee9d8113d878c19223609e941bcf980cadce360bd6eb824d1f303d88d3",
      apkSizeBytes: 15002011,
      updatedAt: "2027-01-02"
    }
  };
})(window);
