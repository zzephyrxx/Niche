<div align="center">

<img src="assets/icon.png" width="128" height="128" alt="Niche App Icon" />

# Niche

**A quiet, restrained alcove for your always-on macOS menu bar apps.**

Ultra-lightweight, pure AppKit menu bar manager with native Liquid Glass (macOS 15 Sequoia – macOS 27 Golden Gate).

<p>
  <strong>English</strong> · <a href="README_zh-CN.md">简体中文</a> · <a href="https://zzephyrxx.github.io/Niche/">Website</a>
</p>

<p>
  <a href="https://zzephyrxx.github.io/Niche/">
    <img src="https://img.shields.io/badge/Website-zzephyrxx.github.io%2FNiche-111216?style=flat-square" alt="Website" />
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
    <img src="https://img.shields.io/github/license/zzephyrxx/Niche?style=flat-square&color=57606A" alt="MIT License" />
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
        <img src="assets/screenshots/alcove-light-en.png" alt="Niche Floating Liquid Glass Alcove (Light)" width="100%" /><br />
        <sub><strong>Liquid Glass Alcove · Light</strong></sub>
      </td>
      <td align="center" width="50%">
        <img src="assets/screenshots/alcove-dark-en.png" alt="Niche Floating Liquid Glass Alcove (Dark)" width="100%" /><br />
        <sub><strong>Liquid Glass Alcove · Dark</strong></sub>
      </td>
    </tr>
  </table>
</p>

<p align="center">
  <table>
    <tr>
      <td align="center" width="33.3%">
        <img src="assets/screenshots/settings-general-en.png" alt="Niche Settings — General" width="100%" /><br />
        <sub><strong>General</strong> · Menu bar icon &amp; instant language switch</sub>
      </td>
      <td align="center" width="33.3%">
        <img src="assets/screenshots/settings-appearance-en.png" alt="Niche Settings — Appearance" width="100%" /><br />
        <sub><strong>Appearance</strong> · Liquid Glass materials &amp; grid layouts</sub>
      </td>
      <td align="center" width="33.3%">
        <img src="assets/screenshots/settings-about-en.png" alt="Niche Settings — About & Auto-Updates" width="100%" /><br />
        <sub><strong>About</strong> · Built-in GitHub Release auto-updater</sub>
      </td>
    </tr>
  </table>
</p>

---

## Why Niche?

Your macOS menu bar quickly fills up with input methods, screenshot tools, display utilities, proxies, and clipboard managers that only need to live quietly in the background. Many existing managers add extra divider glyphs, rely on simulated mouse drags that make the menu bar flicker, or ship heavy cross-platform runtimes consuming hundreds of megabytes of RAM.

**Niche** is built to stay native, quiet, and feather-light:

- **One single icon** in the top menu bar — click to drop down the clean Alcove panel, completely clear of the MacBook camera notch.
- **100% Pure AppKit** — zero Electron, zero resident SwiftUI rendering overhead, ~2 MB DMG installer, and ~20 MB typical resident memory.

---

## ✨ Features

- **Native Zero-Simulation Hiding (macOS 27+)**
  - Integrates with macOS 27's per-app menu bar visibility settings so tucked apps are hidden natively by the system — no extra `»` divider needed. Automatically falls back to compatibility mode on macOS 15–26.
- **Native Liquid Glass · Synced with System Material**
  - Uses native macOS 26/27 `NSGlassEffectView` sculpted into a single seamless protruding-arrow popover silhouette with automatic adaptation to `NSGlassTintAmount` and **Reduce Transparency**. Choose from `Follow System`, `Clear Glass`, or `Soft Matte`.
- **Crisp Floating App Icons, Real-Time Exit Sync & Input Methods**
  - Displays 2× Retina full-color app icons in the alcove and removes exited apps immediately via kernel `kqueue` monitoring — no reopen needed.
  - First-class support for system and third-party input methods (`TextInputMenuAgent`) via native `TISInputSource` icons — click directly in place to switch.
- **In-Place Menu & Popover Mirroring**
  - Left-click, right-click, and Control-click forward directly to the underlying menu bar item; `⌥` + Right-click opens Niche's own grouping and management menu.
  - Readable standard menus expand right below the clicked alcove icon; movable popovers align neatly to the icon edge; custom panels that cannot be relocated fall back gracefully to the app's native position and auto-rehide on dismiss.
- **Intuitive Two-Way Drag & Lightweight Grouping**
  - Hold `⌘` and drag directly from the top menu bar into the alcove (or drag from the bottom *Main Menu Bar* strip) to hide; drag back out to restore.
  - Reorder freely, organize into lightweight custom groups, and persist atomically to `~/Library/Application Support/Niche/layout.json`.
- **Built-in GitHub Release Auto-Updater**
  - Pure-Foundation updater checks `zzephyrxx/Niche` releases, verifies SHA-256 checksums, and performs atomic self-replacement + relaunch with automatic rollback — zero third-party frameworks.
- **Spacious 5-Tab Preferences & Full Bilingual UI (`English` / `简体中文`)**
  - Clean *General / Appearance / Organize / Permissions / About* tabs with live menu-bar icon preview (9 built-in SVG glyphs) and live Liquid Glass preview.
  - Follows macOS system language automatically and switches instantly between English and Simplified Chinese without relaunching. Memory is released immediately when the window closes.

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
> If clicks inside the alcove do not respond after updating an ad-hoc signed build, open **Niche Settings → Permissions** and re-toggle **Accessibility** for the new binary.

---

## 🖱️ Usage

| Action | Behavior |
| :--- | :--- |
| **Click Niche icon** | Toggle the Liquid Glass alcove panel below the menu bar |
| **Left / Right / Control-click an icon** | Forward interaction to that app's menu bar item |
| **`⌥` + Right-click an icon** | Open Niche's grouping & management context menu |
| **`⌘` + Drag from top bar into Niche** | Tuck a menu bar icon directly into the alcove |
| **Drag icon to release zone / main bar** | Restore the app back to the top menu bar |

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
│   ├── NicheUI/              # Pure AppKit Liquid Glass alcove panel, floating icon grid/list, 5-tab Settings window
│   └── NicheApp/             # App lifecycle, login item management, and --self-test harness
├── Tests/
│   └── NicheCoreTests/       # Swift Testing unit & interaction test suite
├── Scripts/                  # App bundle, AppIcon/DMG artwork, .DS_Store layout, and DMG packaging scripts
└── icons/                    # 9 built-in minimalist SVG menu bar glyphs
```

---

## 🗺️ Roadmap

- [x] Single-icon menu bar alcove with Liquid Glass materials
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

## 📄 License

Distributed under the **MIT License**. See [LICENSE](LICENSE) for details.
