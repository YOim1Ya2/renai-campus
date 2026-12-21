# 仁爱校园（renai-campus）

面向**天津仁爱学院**的一站式校园 Android 应用（Flutter），基于开源项目 [`adnogpu/newclass`](https://github.com/adnogpu/newclass)（MIT 许可）进行二次开发。

## 路线与目标

- **当前阶段（第四阶段 MVP）**
  - 教务登录：通过内置 WebView 承载官方登录页（`http://jwgl.tjrac.edu.cn`）由用户手动登录，App 不自建密码表单、不保存用户密码，仅在登录成功后提取会话 Cookie（`JSESSIONID` + `route`）并存入系统安全存储。
  - 核心教务查询：个人课表、考试安排、成绩查询（均支持本地缓存与断网查看、学期切换与空学期自动回退、会话过期自动检测并重登）。
  - 保留骨架：今日页、课表页、校园页、学习/待办页、课表类桌面小组件与主题系统。
  - 易校园入口：先接入付款码深链（`pay.xiaofubao.com://school?pageId=payCode`），用水码/电费深链留占位。
- **后续阶段**
  - 易校园用水码、电费等深链与更多校园实用工具。
  - 按需配置仅限 Android、手动/Tag 触发的 GitHub Actions 自动构建。

## 开发环境要求

- Flutter `3.50.1+`（Dart SDK `^3.14.0`）
- JDK `17`
- Android SDK `36`（项目使用 Gradle `9.5.0` / AGP `9.3.1` / Kotlin `2.4.20`）

```bash
flutter pub get
flutter run
flutter build apk --release
```

## 仓库与分支规范

- `origin`：`https://github.com/YOim1Ya2/renai-campus.git`（本项目主仓库）
- `upstream`：`https://github.com/adnogpu/newclass.git`（只读上游参考，已禁用 push）
- 分支策略：
  - `main`：稳定主分支，仅合入已完成真机验收的代码；
  - `feat/phase4-tjrac-mvp`：第四阶段开发分支，按里程碑小步提交，验收后合并回 `main`。

## 隐私与红线

- 不请求选课、退课、评教、改密等任何写接口；
- 不保存用户教务账号密码，不将账号、密码、Cookie、个人课表/成绩原始数据或签名私钥提交到仓库或写入日志；
- 请求频率克制，不做后台高频轮询。

## 开源许可与致谢

本项目基于 [`adnogpu/newclass`](https://github.com/adnogpu/newclass) 二次开发，继续遵循原仓库的 [MIT License](LICENSE)，完整保留原作者版权声明。
