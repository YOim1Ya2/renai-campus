# 真机精修截图清单（`website/assets/screens/`）

本目录存放经过净屏裁切、隐私脱敏核查与 WebP 压缩后的仁爱校园真机视觉图（单张 35–128 KB），直接驱动首页三机视差舞台、横向特性画廊与七套纸感选色台。

## 当前资产映射

| 文件名 | 用途 | 处理说明 |
|---|---|---|
| `today-light.webp` / `today-dark.webp` | Hero 居中主屏 & 选色台真机视图 | 裁除顶部状态栏杂项，与硬件刘海条无缝融合 |
| `timetable-light.webp` / `timetable-dark.webp` | Hero 左侧副屏 | 完整 7 列琉璃周课表（浅/深双态随主题切换） |
| `campus-light.webp` / `widget-dark-phone.webp` | Hero 右侧副屏 | 浅色展示校园学业页，深色无缝切至夜景小组件整屏 |
| `timetable-macro-light.webp` / `timetable-macro-dark.webp` | 横向画廊第 1 屏（出血特写） | 放大突出跨节半透玻璃块与水墨像素锦鲤 |
| `widget-hero.webp` | 横向画廊第 2 屏（全幅实拍） | 裁除状态栏与系统底栏，聚焦 4×2 水韵毛玻璃小组件 |
| `water-modal.webp` | 横向画廊第 3 屏 | 居中聚焦「15 秒断网获取长效链接」暖石纸浮窗 |
| `notif-card.webp` | 横向画廊第 4 屏 | 聚焦通知中心透明毛玻璃提醒卡，已彻底裁除底部个人流量信息 |
| `express-modal.webp` | 横向画廊第 5 屏 | 居中聚焦多平台「快递取件」四格浮窗 |
| `campus-macro.webp` | 横向画廊第 6 屏（出血特写） | 展示成绩速览、考试倒计时、水韵进度与校园工具 |

## 更新截图注意事项

1. 替换前务必核对截图中不含真实姓名、学号、真实 6 位水码、真实快递取件码或手机号。
2. 推荐保持 `WebP` 格式（质量 `88–90`），单图尽量控制在 `150 KB` 以内以保证阿里云 OSS 首屏秒开。
