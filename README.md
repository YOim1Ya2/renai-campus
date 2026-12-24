# 仁爱校园（renai-campus）

面向**天津仁爱学院**的 Android 一站式校园应用（Flutter），基于 [`adnogpu/newclass`](https://github.com/adnogpu/newclass)（MIT 许可）二次开发。

## 功能（第四阶段 MVP）

- **教务只读查询**：个人课表、成绩、考试安排。通过官方 WebView（`http://jwgl.tjrac.edu.cn`）由用户手动登录，应用不包含账号密码表单，也不保存学号或密码；只把登录后的 `JSESSIONID`、`route` Cookie 保存到系统安全存储。
- **课表**：仁爱正方 `POST /kbcx/xskbcx_cxXsgrkb.html`，`xnm` + `xqm`（`3` 第一学期 / `12` 第二学期），默认 1–12 节，支持在设置里自定义每节作息时间。
- **成绩**：`POST /cjcx/cjcx_cxXsgrcj.html?doType=query`，每页 100 条并循环翻页直到 `totalCount`，支持各学期/全部学期。
- **考试**：`POST /kwgl/kscx_cxXsksxxIndex.html?doType=query`，同样 100 条翻页。
- **空学期回退**：默认按开学月份推算当前学期；默认学期无数据自动请求上一学期并在页面顶部提示。手动选择学期时不回退。
- **缓存与离线**：三类数据均落本地 SharedPreferences；断网或杀进程重开后显示上次缓存。后台每日最多一次仅用 Cookie 尝试刷新课表，失效时静默跳过，不清缓存。
- **会话过期**：统一识别 302/901、登录页 Location、HTML 响应、非 JSON 或缺少预期字段，置会话过期并弹 WebView 重登。手动刷新任何时间均可用（无夜间禁窗）。
- **用水码** 在「今日」首次使用时粘贴易校园提供的一级入口链接。应用在同一网页会话中进入「我的用水码」并获取水码，可在应用内重新获取或立即结束。入口链接保存在本机，请勿分享。若提示缺少融合凭证，点「更换链接」重新粘贴最初的一级入口链接。
- **校园入口** 付款码、宿舍电费等快捷入口可打开易校园。未检测到应用时可前往应用商店下载。
- **悬浮导航** 点击或拖动底部胶囊可切换「今日」「课表」「校园」「设置」。从「今日」还能打开成绩和考试详情。

## 已移除的上游耦合模块

宿舍电费/电表组件与快捷方式、外卖柜、离线泰州校园地图与资产、空教室、泰州校历数据源与远程抓取、官网使用统计、原项目自动更新、泰州天气坐标（已停用天气模块）、旧自动登录与本地验证码 OCR（含 onnxruntime 与 ddddocr.onnx）。

## 环境与构建

- Flutter `3.50.3`（要求 >= 3.50.1），Dart `3.14.3`
- JDK 17
- Android SDK 36 / Build-Tools 36.0.0（部分上游插件还要求 platform 35）
- Gradle `9.5.0`、AGP `9.3.1`、Kotlin `2.4.20`

```bash
flutter pub get
flutter build apk --debug
flutter build apk --release
flutter test
```

## 隐私与安全红线

- 只请求上述三个只读查询接口；不调用选课、退课、评教、改密等写操作。
- 不保存、不记录账号密码，不把 Cookie、成绩/课表原始抓包、签名私钥提交到仓库或写到日志。
- 为兼容教务和用户粘贴的水控入口，Android 允许应用全局使用明文 HTTP。明文链接中的凭证可能被截获或篡改，请仅使用可信网络和官方入口，支持 HTTPS 时优先使用 HTTPS。

## 仓库与分支

- origin: `https://github.com/YOim1Ya2/renai-campus.git`；upstream: `adnogpu/newclass`（no_push）
- 集成 PR 合入 `feat/phase4-tjrac-mvp` 前，以 `integration/renai-campus` 作为后续开发和真机测试的基线。真机验收通过前不合并到 `main`。
- 在 GitHub Actions 中选择 `build-apk.yml`，点击 Run workflow 并选择集成分支。完成后下载 `renai-campus-debug-apk`，解压安装 ARM64 测试包。普通 PR 仅执行检查，带 `build-apk` 标签的 PR 额外打包。
- 上游 `.github/workflows/` 与 `website/` 已移除。

## 许可与致谢

继续遵循 MIT License，完整保留 `LICENSE` 中 `Copyright (c) 2026 adnogpu`。感谢 newclass 作者提供的课表模型、主题系统与 Android 小组件基础。
