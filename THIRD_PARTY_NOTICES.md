# 第三方开源组件与许可声明（Third-Party Notices）

**仁爱校园（renai-campus）** 主体代码采用 [MIT License](./LICENSE)。项目在二次开发与模块集成过程中使用了以下第三方开源项目与依赖库，各部分均继续遵循其原开源许可证与使用要求。

---

## 1. adnogpu/newclass

- **仓库地址**：https://github.com/adnogpu/newclass
- **协议**：MIT License
- **用途**：本项目基于 `newclass` 二次开发，复用并演化了课表数据模型、主题色板体系与 Android 桌面小组件基础架构。

```text
MIT License

Copyright (c) 2026 adnogpu

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

---

## 2. Alansmaolt/SchedR（基于 f3ngka0/youwu）

- **仓库地址**：https://github.com/Alansmaolt/SchedR （上游：https://github.com/f3ngka0/youwu ）
- **协议**：MIT License（附带原作者 `USE-POLICY.md` 非商业使用要求）
- **用途**：`android/app/src/main/java/com/schedule/rachelding/` 中的原生 Compose 设计系统（CDS）、弹窗、底栏与快递入口集成框架移植自 `SchedR`，并针对本项目的「暖纸白 / 深暖炭」双态视觉体系做了裁剪与主题适配。
- **使用政策说明**：根据 `Alansmaolt/SchedR` 的 `USE-POLICY.md`，其衍生与二次分发仅限**个人学习、研究、校园非商业交流与自用**，严禁用于任何商业或盈利行为，且必须完整保留版权声明、许可文件以及 README / 应用内「关于与开源」页中的来源信息。

```text
MIT License

Copyright (c) 2026 Youwu contributors
Copyright (c) 2026 RachelDing contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

---

## 3. njpemo/MaShangQu-APP（码上取）

- **仓库地址**：https://github.com/njpemo/MaShangQu-APP
- **协议**：MIT License
- **用途**：`android/app/src/main/java/com/aggapp/` 中的快递取件码查询、身份码展示、本地加密凭据存储与后台巡检逻辑移植自 `MaShangQu-APP`（经 `SchedR` 裁剪适配并进一步对齐本项目主题）。

```text
MIT License

Copyright (c) 2026 njpemo

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

---

## 4. Kyant0/AndroidLiquidGlass

- **仓库地址**：https://github.com/Kyant0/AndroidLiquidGlass
- **协议**：Apache License 2.0
- **用途**：Android 原生液态玻璃依赖 `io.github.kyant0:backdrop`、`io.github.kyant0:shapes`，以及 `android/app/src/main/java/com/schedule/rachelding/ui/glass/` 中基于其改造的阻尼拖拽与高光交互组件。

```text
Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
```

---

## 5. 其他主要开源依赖

- **Flutter & Dart SDK**：BSD 3-Clause License
- **Flutter 插件**（`http`、`shared_preferences`、`webview_flutter`、`intl`、`flutter_secure_storage`、`home_widget`、`workmanager`、`url_launcher`、`cupertino_icons`）：BSD 3-Clause / MIT License
- **Android / Kotlin 依赖**（AndroidX、Jetpack Compose、Kotlin / kotlinx.serialization / coroutines、OkHttp、Coil、ZXing Core、javax.inject）：Apache License 2.0
