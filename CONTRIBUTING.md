# Contributing to Niche / 参与 Niche 贡献

Thank you for your interest in contributing to **Niche**! Bug reports, feature ideas, translations, documentation improvements, and pull requests are all welcome.

感谢你关注并愿意参与 **Niche** 的开源共建！无论是问题反馈、功能建议、双语文案完善、文档改进，还是代码 PR，都非常欢迎。

---

## 1. Ways to Contribute / 参与方式

- **Report a bug / 反馈问题**: Open a [Bug Report](https://github.com/zzephyrxx/Niche/issues/new?template=bug_report.yml) with your Niche version, macOS version, and clear reproduction steps.
- **Suggest a feature / 功能建议**: Open a [Feature Request](https://github.com/zzephyrxx/Niche/issues/new?template=feature_request.yml) before implementing large changes so we can align on design and scope early.
- **Submit a Pull Request / 提交代码**: Look for issues tagged `good first issue` or `help wanted`, or fix a bug you ran into.

> **Note on automated / drive-by PRs**: GitHub Actions versions are managed automatically by Dependabot. Please make sure pull requests are genuinely tested and solve a real issue in Niche.

---

## 2. Local Development Setup / 本地开发环境

### Requirements / 环境要求
- macOS with **Swift 6.0+** (Xcode or Command Line Tools; building macOS 27 SDK features requires the matching SDK)
- Pure AppKit codebase — no external package dependencies required

### Common Commands / 常用命令

```bash
# Clone your fork / 克隆你 Fork 后的仓库
git clone https://github.com/<your-username>/Niche.git
cd Niche

# Build and run unit tests / 编译并运行单元测试
swift build
swift test

# Run tests, bundle, and launch locally (ad-hoc signed) / 本地测试打包并启动
NICHE_SIGN_IDENTITY=- ./Scripts/bundle-app.sh test
```

### Project Layout / 目录结构
- `Sources/NicheCore/` — Models, grouping, atomic JSON store, plist codecs, release metadata
- `Sources/NicheMenuBarEngine/` — Native hiding, Accessibility discovery, menu mirroring, input source bridge, auto-updater
- `Sources/NicheUI/` — Pure AppKit panel, icon layout, and Settings window
- `Sources/NicheApp/` — App lifecycle, login item, and self-test harness
- `Tests/NicheCoreTests/` — Swift Testing unit & interaction test suite
- `website/` — Official landing page deployed via GitHub Pages

---

## 3. Pull Request Workflow / 提交 PR 流程

1. **Fork & branch / 创建功能分支**: Fork the repository and create a dedicated branch from `main` (for example, `fix/menu-click-timing` or `feat/hotkey-toggle`). Avoid committing directly to `main`.
2. **Keep changes focused / 保持改动聚焦**: One PR should address one clear bug or feature. Avoid mixing unrelated refactors or formatting churn.
3. **Verify locally / 本地验证**: Run `swift test` and confirm all tests pass. For UI or menu bar interaction changes, test the bundled app on macOS and include screenshots or a short recording in the PR description if helpful.
4. **Commit messages / 提交规范**: We use [Conventional Commits](https://www.conventionalcommits.org/) style, e.g.:
   - `feat(ui): add keyboard shortcut to toggle panel`
   - `fix(engine): handle exited app cleanup during drag`
   - `docs: clarify Gatekeeper unlock step`
   - `ci: update workflow runner configuration`
5. **Open a PR / 发起 PR**: Fill out the Pull Request template, link related issues (`Closes #123`), and wait for the **CI (`Build & Test (macOS)`)** check to turn green. Maintainers typically merge PRs using **Squash and merge**.

---

## 4. Code & Localization Guidelines / 代码与双语规范

- **Zero third-party bloat**: Niche aims to stay ultra-lightweight and pure AppKit — avoid adding unnecessary dependencies.
- **Bilingual UI**: Any new user-facing copy should include both Simplified Chinese and English via `L10n.t(...)`.
- **Tests**: Add or update unit tests in `Tests/NicheCoreTests/` whenever you change core logic, layout math, persistence, or interaction routing.

---

## 5. License & Brand Policy / 许可与品牌声明

- By submitting a contribution, you agree that your code contributions will be licensed under the project's **GNU General Public License v3.0 ([LICENSE](LICENSE))**.
- The **Niche** name and original brand artwork remain protected under [TRADEMARK.md](TRADEMARK.md).
