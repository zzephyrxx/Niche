<div align="center">

<img src="assets/icon.png" width="128" height="128" alt="Niche 应用图标" />

# Niche

**给常驻后台的菜单栏应用，一方安静克制的「壁龛」。**

极致轻量、纯原生 AppKit 打造的 macOS 菜单栏收纳与液态玻璃隐藏工具（支持 macOS 15 Sequoia – macOS 27 Golden Gate）。

<p>
  <a href="README.md">English</a> · <strong>简体中文</strong> · <a href="https://zzephyrxx.github.io/Niche/">官方网站</a>
</p>

<p>
  <a href="https://zzephyrxx.github.io/Niche/">
    <img src="https://img.shields.io/badge/Website-zzephyrxx.github.io%2FNiche-111216?style=flat-square" alt="官方网站" />
  </a>
  <a href="https://github.com/zzephyrxx/Niche/releases/latest">
    <img src="https://img.shields.io/github/v/release/zzephyrxx/Niche?include_prereleases&style=flat-square&color=0071E3&label=Release" alt="最新版本" />
  </a>
  <a href="https://github.com/zzephyrxx/Niche/releases">
    <img src="https://img.shields.io/github/downloads/zzephyrxx/Niche/total?style=flat-square&color=16A34A&label=Downloads" alt="下载量" />
  </a>
  <img src="https://img.shields.io/badge/macOS-15%20%E2%80%93%2027-111827?style=flat-square&logo=apple&logoColor=white" alt="macOS 15–27" />
  <img src="https://img.shields.io/badge/Swift-6-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6" />
  <img src="https://img.shields.io/badge/UI-Pure%20AppKit%20%2B%20Liquid%20Glass-6366F1?style=flat-square" alt="Pure AppKit + Liquid Glass" />
  <a href="LICENSE">
    <img src="https://img.shields.io/github/license/zzephyrxx/Niche?style=flat-square&color=57606A" alt="MIT License" />
  </a>
</p>

<p>
  <a href="#-界面预览">界面预览</a> •
  <a href="#-下载与安装">下载安装</a> •
  <a href="#-核心特性">核心特性</a> •
  <a href="#-隐私与系统权限">隐私与权限</a> •
  <a href="#-使用方式">使用方式</a> •
  <a href="#-从源码构建">从源码构建</a> •
  <a href="#-star-history">Star History</a>
</p>

</div>

---

## 📸 界面预览

<p align="center">
  <table>
    <tr>
      <td align="center" width="50%">
        <img src="assets/screenshots/alcove-light-zh.png" alt="Niche 悬浮液态玻璃壁龛（浅色）" width="100%" /><br />
        <sub><strong>液态玻璃悬浮壁龛 · 浅色模式</strong></sub>
      </td>
      <td align="center" width="50%">
        <img src="assets/screenshots/alcove-dark-zh.png" alt="Niche 悬浮液态玻璃壁龛（深色）" width="100%" /><br />
        <sub><strong>液态玻璃悬浮壁龛 · 深色模式</strong></sub>
      </td>
    </tr>
  </table>
</p>

<p align="center">
  <table>
    <tr>
      <td align="center" width="33.3%">
        <img src="assets/screenshots/settings-general-zh.png" alt="Niche 设置 — 常规" width="100%" /><br />
        <sub><strong>常规</strong> · 顶栏图标预览与即时中英切换</sub>
      </td>
      <td align="center" width="33.3%">
        <img src="assets/screenshots/settings-appearance-zh.png" alt="Niche 设置 — 外观" width="100%" /><br />
        <sub><strong>外观</strong> · 原生液态玻璃材质与灵活网格</sub>
      </td>
      <td align="center" width="33.3%">
        <img src="assets/screenshots/settings-about-zh.png" alt="Niche 设置 — 关于与自动更新" width="100%" /><br />
        <sub><strong>关于</strong> · 内置 GitHub Release 自动更新</sub>
      </td>
    </tr>
  </table>
</p>

---

## 为什么做 Niche？

macOS 顶部菜单栏里常常堆满输入法、截图工具、显示器亮度、代理、剪贴板等只需要常驻后台的应用。许多现有收纳工具要么多出额外分隔图标、要么依赖模拟鼠标拖拽导致顶栏频繁闪烁、或者采用重量级跨端框架占用上百 MB 内存。

**Niche（壁龛）** 追求克制、原生与轻盈：

- 顶部菜单栏**仅保留唯一一个 Niche 图标**，点击后向下展开「壁龛」面板，彻底避开 MacBook 刘海屏裁切。
- 全部使用 **纯 AppKit** 构建（无 Electron、无常驻 SwiftUI 渲染开销），DMG 安装包约 **2 MB**，日常常驻内存约 **20 MB**。

---

## ✨ 核心特性

- **零鼠标模拟原生隐藏（macOS 27+）**
  - 接入 macOS 27 原生按应用菜单栏可见性配置，收纳时由系统隐藏图标，无需额外的 `»` 分隔符；macOS 15–26 自动回退兼容模式。
- **原生液态玻璃主题 · 同步系统强度**
  - 原生采用 macOS 26/27 `NSGlassEffectView`，一体勾勒圆角面板与顶部突出三角箭头，实时联动系统 `NSGlassTintAmount` 液态玻璃程度与「降低透明度」；提供 `跟随系统` / `清透玻璃` / `柔雾微透` 三档材质。
- **无框悬浮图标、实时退出同步 & 原生输入法支持**
  - 收纳栏统一使用 2× Retina 原色应用图标，并通过内核 `kqueue` 实时监听应用退出——在壁龛内退出应用后图标即刻消失，无需重开面板。
  - 一等支持系统与第三方输入法（`TextInputMenuAgent`），直接读取系统 `TISInputSource` 原生应用/菜单栏图标（零自绘），点击即在图标处就地切换。
- **在收纳栏图标下方展开菜单**
  - 左键、右键和 Control 点按直接转发给对应菜单栏图标；`⌥` + 右键打开 Niche 的分组与收纳管理菜单。
  - 可读取的标准文字菜单在被点击图标下方直接展开，子菜单按需读取；允许移动的独立弹窗自动对齐图标边缘；无法移动或完整镜像的自定义面板保留在应用原位置，关闭后自动收回。
- **直觉化双向拖拽与轻量分组**
  - 按住 `⌘` 从顶栏直接拖入壁龛，或从底部「主菜单栏」区拖入即可隐藏；拖至释放区、下方主栏或顶栏即放回。
  - 支持自由拖拽排序、自定义分组与原子化 JSON 持久化（`~/Library/Application Support/Niche/layout.json`）。
- **内置 GitHub Release 自动更新**
  - 纯 Foundation 实现的轻量更新器，零第三方框架依赖：自动检测 `zzephyrxx/Niche` 新版本、校验 SHA-256，并支持原子替换与自动重启（异常时自动回滚）。
- **宽敞简约的 5 页偏好设置 & 中英双语即时切换**
  - 提供「常规 / 外观 / 整理 / 权限 / 关于」五页设置，内置 9 款极简 SVG 顶栏图标实时预览与悬浮壁龛效果预览。
  - 默认跟随 macOS 系统语言，并支持在「设置 → 常规」中即时切换 **简体中文 / English**（无需重启 Niche）；关闭设置窗即刻释放内存。

---

## 📥 下载与安装

1. 前往 [**GitHub Releases**](https://github.com/zzephyrxx/Niche/releases/latest) 页面下载最新的 `.dmg` 安装包。
2. 双击打开 `.dmg`，将 **Niche.app** 拖入 **Applications（应用程序）** 文件夹。
3. 从应用程序或聚焦搜索启动 **Niche**。

> [!IMPORTANT]
> **首次打开提示「Niche 已损坏，无法打开。你应该将它移到废纸篓」怎么办？**
>
> 由于本项目目前为个人开源免费分发，暂未购买付费 Apple Developer ID 公证证书，macOS Gatekeeper 会对从网络下载的未公证应用添加隔离标记，从而弹出「移到废纸篓」提示。
>
> 将 `Niche.app` 拖入「应用程序」文件夹后，打开 **终端（Terminal）** 执行以下一行命令即可解除隔离并正常打开：
>
> ```bash
> xattr -cr /Applications/Niche.app
> ```
>
> *（如提示权限不足，可执行：`sudo xattr -dr com.apple.quarantine /Applications/Niche.app`。）*

### 系统要求

| 项目 | 支持范围 |
| :--- | :--- |
| **系统版本** | macOS 15 Sequoia – macOS 27 Golden Gate |
| **芯片架构** | Apple Silicon（`arm64`）—— Intel（`x86_64`）可自行从源码构建 |
| **内存占用** | 日常常驻约 20 MB |

---

## 🔒 隐私与系统权限

Niche 坚持 **100% 本地优先**，无任何埋点、统计或数据收集。应用唯一可能发起的网络请求是检查 GitHub Releases 更新（可在 **设置 → 关于** 中随时关闭）。

| 系统权限 | 是否必需 | 用途说明 |
| :--- | :---: | :--- |
| **辅助功能**（Accessibility） | 必需 | 发现菜单栏状态项、镜像菜单并转发点击操作，绝不记录任何键盘输入。 |
| **原生隐藏权限**（macOS 27+） | 可选 | 读写按应用菜单栏可见性配置，实现零鼠标模拟的无感隐藏。 |
| **屏幕录制**（Screen Recording） | 可选 | 仅用于采样清透玻璃背后的画面亮度以自适应文字对比度，画面仅在本地实时处理，不保存、不上传。 |

> [!TIP]
> 如果更新本地临时签名版本后出现点击无响应，请在 **Niche 设置 → 权限** 页重新勾选一次「辅助功能」即可生效。

---

## 🖱️ 使用方式

| 操作 | 效果 |
| :--- | :--- |
| **点击顶栏 Niche 图标** | 在菜单栏下方展开 / 收起液态玻璃壁龛面板 |
| **左键 / 右键 / Control 点按图标** | 将点击操作直接转发给原菜单栏应用 |
| **`⌥` + 右键点按图标** | 打开 Niche 分组与收纳管理菜单 |
| **按住 `⌘` 从顶栏拖入 Niche** | 将顶栏应用图标直接收纳进壁龛 |
| **将图标拖出至释放区 / 主栏** | 将应用图标放回顶部主菜单栏 |

---

## 🛠️ 从源码构建

需要 **Swift 6.0+**（macOS CommandLineTools 或 Xcode 均可）：

```bash
# 克隆仓库
git clone https://github.com/zzephyrxx/Niche.git
cd Niche

# 运行单元测试
swift test

# 退出正在运行的 Niche，运行单元测试并构建启动 build/Niche.app
# （本机无开发证书时可指定 NICHE_SIGN_IDENTITY=- 使用临时签名）
NICHE_SIGN_IDENTITY=- ./Scripts/bundle-app.sh test

# 仅构建 Release 版 build/Niche.app
./Scripts/bundle-app.sh release

# 打包可分发的 macOS DMG 及 SHA-256 校验文件到 dist/
./Scripts/build-dmg.sh
```

> 使用 `./Scripts/bundle-app.sh test` 验证交互无误后，可执行 `./Scripts/build-dmg.sh --tested` 直接复用已测试的应用包并保留原签名。

---

## 📁 项目结构

```text
Niche/
├── Sources/
│   ├── NicheCore/            # 数据模型、分组排序、原子 JSON 持久化、ControlCenter plist 编解码、Release 解析模型
│   ├── NicheMenuBarEngine/   # macOS 27 原生隐藏、AX 发现、菜单就地镜像、TIS 输入法桥接、GitHub 自动更新器
│   ├── NicheUI/              # 纯 AppKit 液态玻璃壁龛面板、悬浮图标网格/列表、5 页偏好设置窗口
│   └── NicheApp/             # 应用生命周期、登录自启与 --self-test 自检
├── Tests/
│   └── NicheCoreTests/       # Swift Testing 单元测试与交互测试套件
├── Scripts/                  # App 打包、AppIcon/DMG 封面生成、.DS_Store 布局与 DMG 构建脚本
└── icons/                    # 9 款内置极简 SVG 顶栏图标
```

---

## 🗺️ 路线图

- [x] 顶栏单图标液态玻璃壁龛面板
- [x] macOS 27+ 零鼠标模拟原生隐藏 & macOS 15–26 兼容回退
- [x] 菜单就地镜像展开 & 原生输入法图标一等支持
- [x] `⌘` 双向拖拽收纳与轻量自定义分组
- [x] 内置 GitHub Release 自动更新与 SHA-256 校验
- [x] 应用内完整中英文多语言界面（支持免重启即时切换）
- [ ] Universal 通用架构安装包（同时支持 Apple Silicon 与 Intel）
- [ ] Homebrew Cask 分发支持（`brew install --cask niche`）

---

## 🤝 参与贡献

欢迎任何形式的反馈、建议与 PR！

- 发现问题？欢迎提交 [Bug 反馈](https://github.com/zzephyrxx/Niche/issues/new?template=bug_report.yml)。
- 有新想法？欢迎提交 [功能建议](https://github.com/zzephyrxx/Niche/issues/new?template=feature_request.yml)。

---

## 📈 Star History

<a href="https://www.star-history.com/#zzephyrxx/Niche&Date">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=zzephyrxx/Niche&type=Date&theme=dark" />
   <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/svg?repos=zzephyrxx/Niche&type=Date" />
   <img alt="Star History Chart" src="https://api.star-history.com/svg?repos=zzephyrxx/Niche&type=Date" />
 </picture>
</a>

---

## 📄 开源协议

本项目基于 **MIT License** 开源，详情请参阅 [LICENSE](LICENSE)。
