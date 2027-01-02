# 仁爱校园（renai-campus）

面向**天津仁爱学院**的开源 Android 一站式校园应用（Flutter + Android Jetpack Compose 原生混合架构），主打**暖石纸 / 深暖炭**双态视觉与流畅的容器变形交互。

> **免责与非商业声明**
> 本项目为非官方校园工具，仅供天津仁爱学院师生及开发者**个人学习、研究与校园日常非商业自用**，与天津仁爱学院官方及各第三方平台无任何隶属或背书关系。严禁将本项目或其衍生版本用于任何商业盈利用途。

---

## 核心功能

### 1. 今日看板
- **高频双入口**：顶部「用水码」与「快递取件」采用源卡容器变形（Container Transform）居中浮卡，支持 120Hz 顺滑展开与缩回。
- **最近考试横幅**：自动筛选最近一场待考或待公布考试，显示倒计时与考场信息，点击直达考试页。
- **今日 / 明日课程轻盈时间轴**：
  - 自动跟踪「进行中 / 下一节 / 已结束」状态，今日无课或全部结束后无缝切换为「明日课程预告」；
  - 明日预告自动标注 **`明早 08:00`** 或 **`无早八 · XX:XX`** 语义胶囊，并支持跨周提示；
  - 左侧竖条与周课表 8 色琉璃板同源配色；点击任意课程以一镜到底居中浮卡查看完整地点、教师、周次与备注。

### 2. 周课表
- 完整支持 1–12 节天津仁爱学院默认作息时间（可在设置页逐节自定义），支持同课连堂合并、8 色同源琉璃板、周末智能折叠、今日列当前时间指示线、左右滑动切周、长按空白节次手动添课以及单次/全周本地编辑。
- 支持 Android 桌面小组件，实时展示当日课程安排。

### 3. 教务只读查询与离线缓存
- **纯 WebView 会话登录**：通过官方教务页面（`http://jwgl.tjrac.edu.cn`）由用户手动登录，应用**不包含账号密码表单，也不采集或保存学号与密码**；仅将登录后的 `JSESSIONID` / `route` Cookie 保存在系统安全存储（`flutter_secure_storage`）。
- **课表 / 成绩 / 考试 / 空教室**：仅调用正方教务只读查询接口（含成绩与考试 100 条自动翻页、空学期自动回退上一学期），数据本地缓存，断网或重启后仍可离线查看。
- **会话过期感知**：自动识别重定向与登录页响应，保留已有缓存并提示重新登录；后台每日最多静默尝试一次刷新课表。

### 4. 校园服务、用水码与快递取件
- **校园页**：聚合学业速览（最新成绩、近期考试）、空教室查询、教务处校园快讯、本学期水韵流体进度卡与易校园快捷跳转（付款码、宿舍电费等）。
- **用水码**：支持绑定易校园一级入口链接，冷启动静默预热 + 内存快照 SWR 极速展示，可在应用内重新取码或结束用水。入口链接仅保存在本机。
- **原生快递取件**：内置多平台取件码、身份码及本地加密凭据管理，已统一适配暖石纸 / 深暖炭双态主题。

### 5. 视觉与交互
- 内置暖石纸白及多套可选配色主题，完整适配深浅色模式与系统无障碍减少动态效果（`disableAnimations`）。
- 自定义 GLSL 液态玻璃底部悬浮导航胶囊（`shaders/liquid_glass.frag`）与四档微触感反馈。

---

## 环境与自行构建

### 开发环境要求
- Flutter `>= 3.50.1`（当前开发基线 Flutter `3.50.3` / Dart `3.14.3`）
- JDK 17
- Android SDK 36 / Build-Tools 36.0.0
- Gradle `9.5.0` / AGP `9.3.1` / Kotlin `2.4.20`

### 常用命令

```bash
# 拉取依赖
flutter pub get

# 运行静态检查与全部单元测试
flutter analyze --no-fatal-infos
flutter test

# 构建调试包（无需正式签名）
flutter build apk --debug

# 构建正式签名 Release 包（需先配置 android/key.properties，拒绝回退 debug 签名）
flutter build apk --release
```

### Release 正式签名配置
Release 构建开启了 R8 压缩与强签名校验，请在本地新建 `android/key.properties`（已被 `.gitignore` 忽略，**切勿提交到仓库**），并将 `.jks` 签名文件放在 `android/app/` 目录下（或填写绝对路径）：

```properties
storePassword=你的keystore密码
keyPassword=你的key密码
keyAlias=你的alias
storeFile=renai-release.jks
```

---

## 隐私与安全边界

- **只读原则**：教务端仅请求课表、成绩、考试、空教室与公开快讯等只读接口，绝不调用选课、退课、评教、改密等写操作。
- **数据不出本机**：无自有后端服务器、无埋点与使用统计；所有缓存、Cookie、水控链接与快递凭据均仅保存在用户本机存储中。
- **明文 HTTP 说明**：Android 端默认禁止全局明文 HTTP，仅按白名单放行校园教务系统与水控链路必需域名；请仅在可信网络环境下使用官方入口。
- **读取短信（可选）**：仅在用户主动触发或开启快递取件码识别时，在本地匹配近几天驿站短信以提取取件码，不上传任何短信内容。
- **无障碍服务（可选）**：仅用于「全局开屏跳过」，全部在本地运行，可随时在系统设置中关闭。
- **忽略电池优化（可选）**：仅用于提升后台保活与定时提醒稳定性，拒绝授权不影响主功能正常使用。
- **安装应用内更新（Android）**：`REQUEST_INSTALL_PACKAGES` 仅用于 Android 端应用内检查并覆盖安装新版本。
- **第三方接口免责**：用水码与快递模块对接外部平台页面/接口，仅供个人便利自用；如第三方平台调整规则导致功能异常，请以对应官方客户端为准。

---

## 开源协议与致谢

本项目主体代码基于 **[MIT License](./LICENSE)** 开源，完整的第三方组件许可与版权声明见 **[THIRD_PARTY_NOTICES.md](./THIRD_PARTY_NOTICES.md)**。

衷心感谢以下开源项目与作者：

- **[adnogpu/newclass](https://github.com/adnogpu/newclass)**（MIT License，`Copyright (c) 2026 adnogpu`）：本项目二次开发的基础，提供了课表模型、主题体系与 Android 桌面小组件底座。
- **[Alansmaolt/SchedR](https://github.com/Alansmaolt/SchedR)**（MIT License + 非商业 `USE-POLICY.md`，基于 [f3ngka0/youwu](https://github.com/f3ngka0/youwu)）：原生快递界面设计系统与框架集成来源，遵循其非商业使用与署名要求。
- **[njpemo/MaShangQu-APP](https://github.com/njpemo/MaShangQu-APP)**（MIT License，`Copyright (c) 2026 njpemo`）：快递取件核心逻辑（码上取）来源。
- **[Kyant0/AndroidLiquidGlass](https://github.com/Kyant0/AndroidLiquidGlass)**（Apache License 2.0）：原生液态玻璃依赖（`backdrop` / `shapes`）与玻璃交互动效工具来源。
