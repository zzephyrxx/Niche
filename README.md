<div align="center">

<img src="assets/icon.png" width="128" height="128" alt="Niche App Icon" />

# Niche

**A quiet, restrained niche for your always-on macOS menu bar apps.**

Ultra-lightweight, pure AppKit menu bar manager with native Liquid Glass (macOS 15 Sequoia – macOS 27 Golden Gate).

<p>
  <strong>English</strong> · <a href="README_zh-CN.md">简体中文</a> · <a href="https://niche.zephyrxx.top/">Website</a> · <a href="CHANGELOG.md">Changelog</a>
</p>

<p>
  <a href="https://niche.zephyrxx.top/">
    <img src="https://img.shields.io/badge/Website-niche.zephyrxx.top-111216?style=flat-square" alt="Website" />
  </a>
  <a href="https://github.com/zzephyrxx/Niche/releases/latest">
    <img src="https://img.shields.io/github/v/release/zzephyrxx/Niche?include_prereleases&style=flat-square&color=0071E3&label=Release" alt="Latest Release" />
  </a>
  <a href="https://github.com/zzephyrxx/Niche/releases">
    <img src="https://img.shields.io/github/downloads/zzephyrxx/Niche/total?style=flat-square&color=16A34A&label=Downloads" alt="Downloads" />
  </a>
  <img src="https://img.shields.io/badge/macOS-15%20%E2%80%93%2027-111827?style=flat-square&logo=apple&logoColor=white" alt="macOS 15–27" />
  <img src="https://img.shields.io/badge/Swift-6-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6" />
  <img src="https://img.shields.io/badge/UI-Pure%20AppKit%20%2B%20Liquid%20Glass-6366F1?style=flat-square" alt="Pure AppKit + Liquid Glass" />
  <a href="LICENSE">
    <img src="https://img.shields.io/github/license/zzephyrxx/Niche?style=flat-square&color=57606A" alt="GPL-3.0 License" />
  </a>
</p>

<p>
  <a href="#-screenshots">Screenshots</a> •
  <a href="#-download--installation">Download</a> •
  <a href="#-features">Features</a> •
  <a href="#-privacy--permissions">Privacy & Permissions</a> •
  <a href="#-usage">Usage</a> •
  <a href="#-building-from-source">Build from Source</a> •
  <a href="#-star-history">Star History</a>
</p>

</div>

---

## 📸 Screenshots

<p align="center">
  <table>
    <tr>
      <td align="center" width="50%">
        <img src="assets/screenshots/alcove-light.png" alt="Niche Floating Liquid Glass Panel (Light)" width="100%" /><br />
        <sub><strong>Liquid Glass Panel · Light</strong> (Unread badges &amp; header update pill)</sub>
      </td>
      <td align="center" width="50%">
        <img src="assets/screenshots/alcove-dark.png" alt="Niche Floating Liquid Glass Panel (Dark)" width="100%" /><br />
        <sub><strong>Liquid Glass Panel · Dark</strong></sub>
      </td>
    </tr>
    <tr>
      <td align="center" width="50%">
        <img src="assets/screenshots/settings-appearance.png" alt="Niche 6-Tab Settings — Appearance" width="100%" /><br />
        <sub><strong>Appearance</strong> · Liquid Glass, 1-Row layout &amp; Icon Spacing</sub>
      </td>
      <td align="center" width="50%">
        <img src="assets/screenshots/settings-ignore.png" alt="Niche 6-Tab Settings — Ignore Apps" width="100%" /><br />
        <sub><strong>Ignore</strong> · Dual-column drag &amp; drop exclusion manager</sub>
      </td>
    </tr>
  </table>
</p>

---

## Why Niche?

Your macOS menu bar quickly fills up with input methods, screenshot tools, display utilities, proxies, and clipboard managers that only need to live quietly in the background. Many existing managers add extra divider glyphs, rely on simulated mouse drags that make the menu bar flicker, or ship heavy cross-platform runtimes consuming hundreds of megabytes of RAM.

**Niche** is built to stay native, quiet, and feather-light:

- **One single icon** in the top menu bar — click to drop down the clean Niche panel, completely clear of the MacBook camera notch.
- **100% Pure AppKit** — zero Electron, zero resident SwiftUI rendering overhead, ~2 MB DMG installer, and ~20 MB typical resident memory.

---

## ✨ Features

- **Native Zero-Simulation Hiding (macOS 27+)**
  - Uses macOS 27's per-app menu bar visibility settings with single-file authorization (no Full Disk Access needed) — zero extra `»` dividers; automatically falls back to compatibility mode on macOS 15–26.
- **Native Liquid Glass & Flexible Layout**
  - Uses native macOS 26/27 `NSGlassEffectView` sculpted into one seamless protruding-arrow silhouette synced with `NSGlassTintAmount` and **Reduce Transparency** (`Follow System` / `Clear Glass` / `Soft Matte`), plus **Icon Spacing** (`Tight` / `Compact` / `Standard`), true **1 Row** mode, and a **Clean Interface** toggle.
- **Unread Red Badges, Real-Time Exit Sync & Input Methods**
  - Surfaces unread red badges at the top-right of tucked icons (WeChat, QQ, Mail, Chat apps, etc.) and an optional adaptive unread dot on Niche's own menu bar icon.
  - Exited apps vanish instantly via kernel `kqueue` monitoring; first-class `TISInputSource` icons for system and third-party input methods.
- **Quieter In-Place Clicks & Rock-Solid Popups**
  - Left/right/Control-click forwards calmly with minimal cursor flicker; popups stay cleanly on top without premature dismissal. Hold `⌥ + Left-Click` or `⇧ + Click` for alternate menus; `⌥ + Right-Click` opens Niche's management menu.
- **Live Animated Reordering, Groups & Ignore List**
  - Hold `⌘` to drag from the top bar into Niche (toggleable in Settings), reorder within/across groups or drop back into **Shown in Menu Bar** with live slot previews.
  - Exclude unwanted or iconless apps in the dedicated **Settings → Ignore** dual-column tab or via `⌥ + Right-Click`.
- **Safe Recovery, Pause Hiding & Built-in Auto-Updater**
  - Right-click Niche's menu bar icon to **Pause Hiding** or **Restart Niche**; hold `Option (⌥)` while launching for emergency restore.
  - Pure-Foundation GitHub Release updater surfaces a tiny `↑ vX.Y.Z` header micro-pill, verifies SHA-256 checksums, and performs atomic self-replacement with rollback.
- **6-Tab Preferences & Full Bilingual UI (`English` / `简体中文`)**
  - Clean *General / Appearance / Organize / Ignore / Permissions / About* tabs with instant language switching (no relaunch) and immediate memory release on close.

---

## 📥 Download & Installation

1. Download the latest `.dmg` from the [**GitHub Releases**](https://github.com/zzephyrxx/Niche/releases/latest) page.
2. Open the `.dmg` and drag **Niche.app** into your **Applications** folder.
3. Launch **Niche** from Applications or Spotlight.

> [!IMPORTANT]
> **macOS Gatekeeper Notice ("Niche is damaged and can't be opened. You should move it to the Trash.")**
>
> Niche is currently distributed without a paid Apple Developer ID notarization certificate. When opening a freshly downloaded build from GitHub, macOS may quarantine the app and display a *"damaged / move to Trash"* warning.
>
> After moving `Niche.app` into `/Applications`, run the following command in **Terminal** once to remove the quarantine attribute:
>
> ```bash
> xattr -cr /Applications/Niche.app
> ```
>
> *(If macOS prompts for permissions, use `sudo xattr -dr com.apple.quarantine /Applications/Niche.app`.)*

### System Requirements

| Requirement | Supported |
| :--- | :--- |
| **OS** | macOS 15 Sequoia – macOS 27 Golden Gate |
| **Architecture** | Apple Silicon (`arm64`) — Intel (`x86_64`) can be built from source |
| **Memory Footprint** | ~20 MB typical |

---

## 🔒 Privacy & Permissions

Niche is **100% local-first** with zero analytics, telemetry, or data collection. The only network requests Niche ever makes are optional update checks to GitHub Releases (which you can disable anytime in **Settings → About**).

| Permission | Required? | Why Niche Needs It |
| :--- | :---: | :--- |
| **Accessibility** (`辅助功能`) | Required | Discovers menu bar status items, mirrors menus, and forwards clicks to hidden items. Never logs keystrokes. |
| **Native Hide Access** *(macOS 27+)* | Optional | Updates per-app menu bar visibility settings cleanly without simulated mouse drags. |
| **Screen Recording** | Optional | Samples backdrop brightness behind Clear Glass to keep labels legible. Processed strictly on-device — never saved or uploaded. |

> [!TIP]
> If clicks inside the Niche panel do not respond after updating an ad-hoc signed build, open **Niche Settings → Permissions** and re-toggle **Accessibility** for the new binary.

---

## 🖱️ Usage

| Action | Behavior |
| :--- | :--- |
| **Click / Hover Niche icon** | Click pins Niche open until you click outside; hover peeks and auto-closes cleanly |
| **Right-click Niche icon** | Quick menu to **Pause Hiding**, **Restart Niche**, or open Settings |
| **Left / Right / Control-click an icon** | Forward interaction to that app; `⌥ + Left-Click` / `⇧ + Click` passes through alternate menus |
| **`⌥` + Right-click an icon** | Open Niche's grouping, restore, and **Ignore in Niche** menu |
| **`⌘` + Drag from top bar into Niche** | Auto-opens Niche to tuck an icon; drag inside or to **Shown in Menu Bar** with live slot preview |
| **Hold `Option (⌥)` at launch** | Emergency restore all hidden menu bar icons |

---

## 🛠️ Building from Source

Requires **Swift 6.0+** (Xcode or macOS Command Line Tools):

```bash
# Clone the repository
git clone https://github.com/zzephyrxx/Niche.git
cd Niche

# Run unit tests
swift test

# Quit any running Niche, run tests, bundle & launch build/Niche.app
# (Use NICHE_SIGN_IDENTITY=- for ad-hoc signing without a dev certificate)
NICHE_SIGN_IDENTITY=- ./Scripts/bundle-app.sh test

# Build a clean release .app bundle
./Scripts/bundle-app.sh release

# Package a distributable DMG + SHA-256 checksum into dist/
./Scripts/build-dmg.sh
```

> Use `./Scripts/build-dmg.sh --tested` after `./Scripts/bundle-app.sh test` to package the exact tested bundle while preserving its signature.

---

## 📁 Project Structure

```text
Niche/
├── Sources/
│   ├── NicheCore/            # Models, grouping, atomic JSON store, ControlCenter plist codec, GitHub release model
│   ├── NicheMenuBarEngine/   # Native hiding (macOS 27+), AX discovery, menu mirroring, TIS input bridge, auto-updater
│   ├── NicheUI/              # Pure AppKit Liquid Glass panel, floating icon grid/list, 6-tab Settings window
│   └── NicheApp/             # App lifecycle, login item management, and --self-test harness
├── Tests/
│   └── NicheCoreTests/       # Swift Testing unit & interaction test suite
├── Scripts/                  # App bundle, AppIcon/DMG artwork, .DS_Store layout, and DMG packaging scripts
└── icons/                    # 9 built-in minimalist SVG menu bar glyphs
```

---

## 🗺️ Roadmap

- [x] Single-icon menu bar panel with Liquid Glass materials
- [x] Native zero-simulation hiding on macOS 27+ & fallback for macOS 15–26
- [x] In-place AX menu mirroring & first-class input method switching
- [x] Two-way `⌘`+Drag organization & custom groups
- [x] Built-in GitHub Release auto-updater with SHA-256 verification
- [x] Full English / Chinese in-app localization (live switching without relaunch)
- [ ] Universal (`arm64` + `x86_64`) release binaries
- [ ] Homebrew Cask distribution (`brew install --cask niche`)

---

## 🤝 Contributing

Bug reports, feature ideas, and pull requests are always welcome!

- Found a bug? Open a [Bug Report](https://github.com/zzephyrxx/Niche/issues/new?template=bug_report.yml).
- Have an idea? Open a [Feature Request](https://github.com/zzephyrxx/Niche/issues/new?template=feature_request.yml).
- Want to submit code? Read the [Contributing Guide](CONTRIBUTING.md) first.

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

## 📄 License & Brand Policy

- **Source Code**: Licensed under the **GNU General Public License v3.0 (GPL-3.0)** — see [LICENSE](LICENSE) for full terms. Any redistributed or modified versions must remain open source under GPL-3.0.
- **Brand & Artwork**: The **Niche** name, taglines, and all original logo/icon artwork (`icons/*.svg`, `AppIcon.icns`, DMG cover artwork) are Copyright © 2026–2027 Zephyrxx, **All Rights Reserved**. Forks and unofficial builds must use a distinct name and replace all Niche brand artwork — see [TRADEMARK.md](TRADEMARK.md).
