# Brotato-iOS (土豆兄弟 iOS 原生免 JIT 移植版)

将《土豆兄弟 Brotato》PC `v1.2.0.6`（含 **深海魔怪 Abyssal Terrors** + **原始恐惧 Primal Dread** 双 DLC）原生移植到 iOS `arm64`（iOS 16+ / **LiveContainer 3.8.14 Ultimate 三合一**），**无需模拟器、无需 JIT、无需越狱**。

> 本仓库仅包含开源引擎补丁、原生桥接、Mod 自动兼容修复引擎与 SwiftUI 工坊/简约触控源码，不包含任何版权游戏文件或资源（本地通过 `scripts/package_local_ipa.ps1` 注入你本机正版 `Brotato.pck`）。

## 核心特性

1. **原生 Godot `3.7.dev` iOS arm64 引擎 + 60/120 FPS 动态切换**
   - 直接匹配 PC v1.2.0.6 使用的 Godot `3.7.dev`（`GDSC v13` + GLES3 + 无损 WebP `.stex`），免 JIT 满速运行。
   - 实时支持 **60 FPS（省电）↔ 120 FPS（ProMotion 高刷 + Godot 3.7 原生 2D 物理插值平滑）** 切换与全面屏无黑边（`expand` / `keep`）切换。
   - 内置轻量级 C++ `Steam` 单例垫片（`brotato_steam_shim`），原生解锁双 DLC、持久化成就并将游戏内工坊入口直接桥接到内置 SwiftUI 工坊。
2. **设备端 Mod 自动修复、兼容分级诊断与崩溃哨兵 (`BrotatoAutoCompat`)**
   - 引擎级打通 **`Documents/override.cfg` 可写重定向**（让 `ContentLoader` / `ModOptions` / `Brotils` 等全局类前置库 100% 正常工作）与 **C++ 层 `res://` 大小写不敏感查找**。
   - 启动前与安装后自动识别并清晰标注每个 Mod 状态：
     - **原生兼容** / **自动修复**（目录归一化、manifest 1.2 版本门禁放宽、ModLoader v5→v6 接口自动升级、Windows 路径修正、PC S3TC `.stex` 转 RGBA8） / **风险或缺失前置依赖**（一键跳转搜索依赖） / **不支持（拦截 Windows `.dll`/`OS.execute`/Godot 4 包）** / **崩溃隔离**（`ModCrashSentinel` 日志精准定位自动隔离）。
3. **内置 Steam 创意工坊 + N 网工坊 + 主动适配三合一模块（不改三合一模块）**
   - 内置 `SwiftSteam` 协议栈（正版许可校验 AppID `1942280`）+ N 网 (`brotato`) GraphQL 浏览与多线程/网页免会员拦截下载，下载前即展示兼容性预检标签。
   - `Bundle ID` 为 `cv.o.brotato`，**零修改主动适配**你的 `LiveContainer-3.8.14-Ultimate` 三合一与内置 `LCModHub.dylib`：自动读取 `.lcmodhub_bridge.json`、复用 `LCModHub` 中的 Nexus API Key 与下载并发数、自动归一化 `LCModHub` 部署的散装目录与嵌套工坊 `.zip`，且游戏内安装的 Mod 按标准子目录落盘供 `LCModHub` 自动识别。
4. **星露谷同款简约触控按键**
   - 默认清爽极简布局（左下模拟摇杆 + 右下暂停/确认），支持双摇杆手动瞄准与 `F1`/`Tab` Mod 快捷键预设、实时拖拽自定义键位、透明度/缩放调节、物理手柄接入自动隐藏与右侧悬浮「隐藏 / 齿轮 / 60·120f RAM」胶囊条。
