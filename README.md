<div align="center">

<h1>Niche</h1>

<p><strong>给常驻后台的菜单栏应用，一方安静克制的「壁龛」。</strong></p>

<p>一款极致轻量、纯原生 AppKit 打造的 macOS 菜单栏收纳与隐藏工具（支持 macOS 15 Sequoia – macOS 27 Golden Gate）。</p>

<p>
  <img src="https://img.shields.io/badge/macOS-15%20–%2027-0071E3?style=flat" alt="macOS 15-27" />
  <img src="https://img.shields.io/badge/Swift-6-F05138?style=flat&logo=swift&logoColor=white" alt="Swift 6" />
  <img src="https://img.shields.io/badge/UI-Pure%20AppKit%20%2B%20Liquid%20Glass-6366F1?style=flat" alt="Pure AppKit + Liquid Glass" />
  <img src="https://img.shields.io/badge/Memory-~20%20MB-16A34A?style=flat" alt="~20 MB Memory" />
  <img src="https://img.shields.io/badge/License-MIT-57606a?style=flat" alt="MIT License" />
</p>

</div>

---

## 为什么做 Niche？

macOS 顶部菜单栏里常常堆满输入法、截图工具、显示器亮度、代理、剪贴板等只需要常驻后台的应用。许多现有收纳工具要么多出额外分隔图标、要么依赖模拟鼠标拖拽导致顶栏频繁闪烁、或者采用重量级跨端框架占用上百 MB 内存。

**Niche（壁龛）** 追求克制、原生与轻盈：
- 顶部菜单栏**仅保留唯一一个 Niche 图标**，点击后向下展开「壁龛」面板，彻底避开 MacBook 刘海屏裁切。
- 全部使用 **纯 AppKit** 构建（无 Electron、无常驻 SwiftUI 渲染开销），Release 安装包约 **1.2 MB**，日常常驻内存约 **20 MB**。

## 核心特性

- **零鼠标模拟原生隐藏（macOS 27+）**
  - 接入 macOS 27 原生按应用菜单栏可见性配置，收纳即真正隐藏，**零光标劫持、零顶栏闪烁、零 `»` 溢出双箭头**；macOS 15–26 自动回退兼容模式。
- **原生液态玻璃主题 · 同步系统强度**
  - 原生采用 macOS 26/27 Interactive `NSGlassEffectView`（无矩形外框阴影），实时读取系统 `NSGlassTintAmount` 液态玻璃程度与「降低透明度」偏好自动联动；同时提供 `跟随系统` / `清透玻璃` / `标准玻璃` / `柔雾玻璃` 四档选择。
- **无框悬浮图标 & 原生输入法支持**
  - 默认以 2× Retina 原色应用图标无框悬浮呈现，亦可选单色模板模式。
  - 一等支持系统与第三方输入法（`TextInputMenuAgent`），直接读取系统 `TISInputSource` 原生应用/菜单栏图标（零自绘），点击即在图标处就地切换。
- **左 / 右键菜单就地镜像展开**
  - 针对标准菜单栏下拉菜单（`AXMenu`），异步镜像并在**被点击图标下方**直接弹出原生菜单并回放动作；独立弹窗应用则自动重定位至壁龛侧边。
- **直觉化双向拖拽与轻量分组**
  - 按住 `⌘` 从顶栏拖入或直接从底部「主菜单栏」区拖入即隐藏；拖至底部释放区、下方主栏或顶栏即放回。
  - 支持自由拖拽排序、自定义分组与原子化 JSON 持久化（`~/Library/Application Support/Niche/layout.json`）。
- **宽敞简约的 5 页偏好设置**
  - 提供「常规 / 外观 / 整理 / 权限 / 关于」五页设置，内置顶栏单图标实时预览与液态玻璃壁龛实时效果实例，关闭设置窗即刻释放内存。

## 快速构建与运行

需要 Swift 6.0+（macOS CommandLineTools 或 Xcode 均可）：

```bash
# 运行单元测试
swift test

# 编译并打包 Release 版 build/Niche.app
./Scripts/bundle-app.sh release

# 打包为可分发的 macOS DMG 安装包（输出到 dist/Niche-1.0.0-macOS-arm64.dmg）
./Scripts/build-dmg.sh

# 启动 Niche
open build/Niche.app
```

> 首次启动后，请在 **系统设置 → 隐私与安全性 → 辅助功能** 中允许 Niche；在 macOS 27 上开启「原生隐藏权限」（支持单文件授权或完全磁盘访问）即可启用零鼠标模拟的无感隐藏。

## 项目结构

```text
Sources/
├── NicheCore/            # 数据模型、分组排序、原子 JSON 持久化、ControlCenter 二进制 plist 编解码、内存遥测
├── NicheMenuBarEngine/   # macOS 27 原生隐藏、4 路有界并发 AX 发现、AXMenu 光标处镜像、TIS 原生输入法桥接、双层图标缓存
├── NicheUI/              # 纯 AppKit Liquid Glass 壁龛面板、无框悬浮图标网格/列表、多模态触发、带实时实例的 5 页设置窗口
└── NicheApp/             # 应用生命周期、登录自启与自动化自检 (--self-test)
Tests/
└── NicheCoreTests/       # Swift Testing 单元测试
docs/
└── PRD-and-Architecture.md
```

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。
