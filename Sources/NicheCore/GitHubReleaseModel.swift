import Foundation

/// Parsed semantic version supporting tags like `v1.0.0`, `1.2`, `V2.3.4-beta.1`.
public struct SemanticVersion: Comparable, Equatable, Hashable, Sendable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int
    public let prerelease: String?

    public init(major: Int, minor: Int, patch: Int, prerelease: String? = nil) {
        self.major = max(0, major)
        self.minor = max(0, minor)
        self.patch = max(0, patch)
        self.prerelease = prerelease?.isEmpty == true ? nil : prerelease
    }

    public init?(parsing raw: String) {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("v") || trimmed.hasPrefix("V") {
            trimmed.removeFirst()
        }
        // Strip optional build metadata (`+...`)
        if let plusIdx = trimmed.firstIndex(of: "+") {
            trimmed = String(trimmed[..<plusIdx])
        }
        let prereleasePart: String?
        let corePart: String
        if let dashIdx = trimmed.firstIndex(of: "-") {
            corePart = String(trimmed[..<dashIdx])
            let rawPre = String(trimmed[trimmed.index(after: dashIdx)...])
            // Restrict prerelease identifiers strictly to valid SemVer characters to prevent path traversal
            guard !rawPre.isEmpty,
                  !rawPre.contains(".."),
                  rawPre.unicodeScalars.allSatisfy({
                      ($0.value >= 48 && $0.value <= 57) // 0-9
                          || ($0.value >= 65 && $0.value <= 90) // A-Z
                          || ($0.value >= 97 && $0.value <= 122) // a-z
                          || $0 == "-" || $0 == "."
                  }) else {
                return nil
            }
            prereleasePart = rawPre
        } else {
            corePart = trimmed
            prereleasePart = nil
        }

        let parts = corePart.split(separator: ".").map(String.init)
        guard !parts.isEmpty, parts.count <= 3 else { return nil }
        let nums = parts.compactMap { Int($0) }
        guard nums.count == parts.count else { return nil }

        self.major = nums[0]
        self.minor = nums.count > 1 ? nums[1] : 0
        self.patch = nums.count > 2 ? nums[2] : 0
        self.prerelease = prereleasePart?.isEmpty == true ? nil : prereleasePart
    }

    public var description: String {
        let base = "\(major).\(minor).\(patch)"
        if let prerelease { return "\(base)-\(prerelease)" }
        return base
    }

    public static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }
        // Stable release > prerelease of the same core version
        switch (lhs.prerelease, rhs.prerelease) {
        case (nil, nil): return false
        case (_?, nil): return true
        case (nil, _?): return false
        case (let l?, let r?):
            return l.compare(r, options: .numeric) == .orderedAscending
        }
    }
}

public struct GitHubReleaseAsset: Equatable, Sendable {
    public let name: String
    public let browserDownloadURL: URL
    public let size: Int64
    public let digest: String?

    public init(name: String, browserDownloadURL: URL, size: Int64, digest: String? = nil) {
        self.name = name
        self.browserDownloadURL = browserDownloadURL
        self.size = size
        self.digest = digest
    }

    /// Extracts lowercase 64-char SHA-256 hex if GitHub returned `"sha256:<hex>"`.
    public var sha256DigestHex: String? {
        guard let digest else { return nil }
        let lower = digest.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let prefix = "sha256:"
        guard lower.hasPrefix(prefix) else { return nil }
        let hex = String(lower.dropFirst(prefix.count))
        return hex.count == 64 ? hex : nil
    }
}

public struct GitHubReleaseInfo: Equatable, Sendable {
    public let tagName: String
    public let version: SemanticVersion
    public let title: String
    public let body: String
    public let htmlURL: URL
    public let publishedAt: Date?
    public let isPrerelease: Bool
    public let isDraft: Bool
    public let assets: [GitHubReleaseAsset]

    public init(
        tagName: String,
        version: SemanticVersion,
        title: String,
        body: String,
        htmlURL: URL,
        publishedAt: Date?,
        isPrerelease: Bool,
        isDraft: Bool,
        assets: [GitHubReleaseAsset]
    ) {
        self.tagName = tagName
        self.version = version
        self.title = title
        self.body = body
        self.htmlURL = htmlURL
        self.publishedAt = publishedAt
        self.isPrerelease = isPrerelease
        self.isDraft = isDraft
        self.assets = assets
    }

    /// Compact single-line summary extracted from the first meaningful line of release notes.
    public var shortReleaseSummary: String {
        let lines = body
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .map { line -> String in
                var s = line
                while s.hasPrefix("#") || s.hasPrefix("-") || s.hasPrefix("*") || s.hasPrefix("•") || s.hasPrefix(">") {
                    s.removeFirst()
                    s = s.trimmingCharacters(in: .whitespaces)
                }
                return s
            }
            .filter { !$0.isEmpty && $0 != "---" }
        return lines.first ?? title
    }

    /// Extracts clean, readable bullet highlights matching the user's preferred language section
    /// (`## 简体中文` / `## English`) when bilingual, stripping raw markdown bold/code/heading syntax.
    public func releaseHighlights(preferChinese: Bool = L10n.isChinese, maxItems: Int = 8) -> [String] {
        guard maxItems > 0 else { return [] }
        let rawLines = body.components(separatedBy: .newlines)
        var sectionLines: [String] = []
        var hasChineseSection = false
        var hasEnglishSection = false
        for line in rawLines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("## ") {
                if trimmed.contains("中文") { hasChineseSection = true }
                if trimmed.localizedCaseInsensitiveContains("English") { hasEnglishSection = true }
            }
        }

        if hasChineseSection && hasEnglishSection {
            var inTarget = false
            for line in rawLines {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("## ") {
                    if preferChinese {
                        inTarget = trimmed.contains("中文")
                    } else {
                        inTarget = trimmed.localizedCaseInsensitiveContains("English")
                    }
                    continue
                }
                if inTarget {
                    sectionLines.append(line)
                }
            }
        } else {
            sectionLines = rawLines
        }

        var result: [String] = []
        var inCodeBlock = false
        for raw in sectionLines {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("```") {
                inCodeBlock.toggle()
                continue
            }
            guard !inCodeBlock,
                  !trimmed.isEmpty,
                  trimmed != "---",
                  !trimmed.hasPrefix("#"),
                  !trimmed.localizedCaseInsensitiveContains("SHA-256"),
                  !trimmed.hasPrefix("xattr ") else {
                continue
            }
            var s = trimmed
            if s.hasPrefix(">") {
                s = String(s.dropFirst()).trimmingCharacters(in: .whitespaces)
            }
            let isBullet = s.hasPrefix("- ") || s.hasPrefix("* ") || s.hasPrefix("• ")
            if isBullet {
                s = String(s.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            }
            // Strip inline markdown bold `**` and backticks cleanly for native AppKit text display
            s = s.replacingOccurrences(of: "**", with: "")
                .replacingOccurrences(of: "`", with: "")
            guard !s.isEmpty else { continue }
            if isBullet || result.isEmpty {
                result.append(s)
            }
            if result.count >= maxItems { break }
        }
        return result.isEmpty ? [shortReleaseSummary] : result
    }
}

public struct SelectedReleasePackage: Equatable, Sendable {
    public let packageAsset: GitHubReleaseAsset
    public let checksumAsset: GitHubReleaseAsset?

    public init(packageAsset: GitHubReleaseAsset, checksumAsset: GitHubReleaseAsset?) {
        self.packageAsset = packageAsset
        self.checksumAsset = checksumAsset
    }
}

/// Selects the best downloadable macOS package (`.dmg` preferred over `.zip`, matching CPU architecture)
/// and optional `.sha256` checksum sidecar from a GitHub Release's asset list.
public enum ReleaseAssetSelector {
    public static var currentArchitecture: String {
        #if arch(arm64)
        return "arm64"
        #elseif arch(x86_64)
        return "x86_64"
        #else
        return "arm64"
        #endif
    }

    public static func selectBestPackage(
        from assets: [GitHubReleaseAsset],
        architecture: String = currentArchitecture
    ) -> SelectedReleasePackage? {
        let arch = architecture.lowercased()
        let otherArch = (arch == "arm64") ? "x86_64" : "arm64"

        let candidates = assets.filter { asset in
            let lower = asset.name.lowercased()
            return (lower.hasSuffix(".dmg") || lower.hasSuffix(".zip"))
                && !lower.contains("dsym")
                && !lower.contains("source")
        }

        func score(_ asset: GitHubReleaseAsset) -> Int {
            let lower = asset.name.lowercased()
            var pts = 0
            // Prefer .dmg over .zip
            if lower.hasSuffix(".dmg") { pts += 100 }
            else if lower.hasSuffix(".zip") { pts += 50 }

            // Match architecture strongly, penalize explicit mismatch
            let mentionsArch = lower.contains(arch)
                || (arch == "arm64" && (lower.contains("apple-silicon") || lower.contains("aarch64")))
                || (arch == "x86_64" && (lower.contains("intel") || lower.contains("amd64")))
            let mentionsOther = lower.contains(otherArch)
                || (otherArch == "arm64" && (lower.contains("apple-silicon") || lower.contains("aarch64")))
                || (otherArch == "x86_64" && (lower.contains("intel") || lower.contains("amd64")))
            let mentionsUniversal = lower.contains("universal")

            if mentionsArch { pts += 40 }
            else if mentionsUniversal { pts += 30 }
            else if mentionsOther { pts -= 200 }
            else { pts += 10 }

            if lower.contains("niche") { pts += 10 }
            return pts
        }

        guard let best = candidates.max(by: { score($0) < score($1) }), score(best) > 0 else {
            return nil
        }

        let expectedShaName = (best.name + ".sha256").lowercased()
        let shaAsset = assets.first { $0.name.lowercased() == expectedShaName }
            ?? assets.first {
                let lower = $0.name.lowercased()
                return lower.hasSuffix(".sha256") && lower.contains(best.name.lowercased())
            }

        return SelectedReleasePackage(packageAsset: best, checksumAsset: shaAsset)
    }

    /// Parses a standard `shasum -a 256` line (`<64-hex>  <filename>`) or bare 64-hex string.
    public static func parseSHA256Text(_ text: String, expectedFilename: String? = nil) -> String? {
        let lines = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let targetLower = expectedFilename?.lowercased()
        var fallback: String?

        for line in lines {
            let tokens = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard let first = tokens.first else { continue }
            let hex = first.lowercased()
            guard hex.count == 64, hex.allSatisfy({ $0.isHexDigit }) else { continue }
            if let targetLower, tokens.count >= 2 {
                let name = tokens.dropFirst().joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: "* "))
                if name.lowercased().hasSuffix(targetLower) {
                    return hex
                }
            }
            if fallback == nil {
                fallback = hex
            }
        }
        return fallback
    }
}

/// Pure JSON parser for GitHub's `/repos/{owner}/{repo}/releases/latest` payload.
public enum GitHubReleaseParser {
    private struct RawAsset: Decodable {
        let name: String
        let browser_download_url: String
        let size: Int64?
        let digest: String?
    }

    private struct RawRelease: Decodable {
        let tag_name: String
        let name: String?
        let body: String?
        let html_url: String
        let published_at: String?
        let prerelease: Bool?
        let draft: Bool?
        let assets: [RawAsset]?
    }

    public static func parseRelease(from data: Data) throws -> GitHubReleaseInfo? {
        let raw = try JSONDecoder().decode(RawRelease.self, from: data)
        guard let version = SemanticVersion(parsing: raw.tag_name),
              let htmlURL = URL(string: raw.html_url),
              htmlURL.scheme?.lowercased() == "https" else {
            return nil
        }
        let iso = ISO8601DateFormatter()
        let published = raw.published_at.flatMap { iso.date(from: $0) }
        let assets: [GitHubReleaseAsset] = (raw.assets ?? []).compactMap { a in
            guard let url = URL(string: a.browser_download_url),
                  url.scheme?.lowercased() == "https" else { return nil }
            return GitHubReleaseAsset(
                name: a.name,
                browserDownloadURL: url,
                size: a.size ?? 0,
                digest: a.digest
            )
        }
        return GitHubReleaseInfo(
            tagName: raw.tag_name,
            version: version,
            title: (raw.name?.isEmpty == false) ? raw.name! : raw.tag_name,
            body: raw.body ?? "",
            htmlURL: htmlURL,
            publishedAt: published,
            isPrerelease: raw.prerelease ?? false,
            isDraft: raw.draft ?? false,
            assets: assets
        )
    }

    /// Parses the lightweight JSON returned by `https://github.com/{owner}/{repo}/releases/latest`
    /// with `Accept: application/json` (used as an automatic fallback when `api.github.com` is
    /// rate-limited on shared proxy/VPN IPs).
    public static func parseWebLatestTag(from data: Data) -> String? {
        struct WebLatest: Decodable {
            let tag_name: String?
        }
        guard let decoded = try? JSONDecoder().decode(WebLatest.self, from: data),
              let tag = decoded.tag_name?.trimmingCharacters(in: .whitespacesAndNewlines),
              !tag.isEmpty else {
            return nil
        }
        return tag
    }

    /// Extracts downloadable release assets from GitHub's `/releases/expanded_assets/{tag}` HTML fragment.
    public static func parseExpandedAssetsHTML(
        _ html: String,
        owner: String,
        repo: String,
        tag: String
    ) -> [GitHubReleaseAsset] {
        let escapedOwner = NSRegularExpression.escapedPattern(for: owner)
        let escapedRepo = NSRegularExpression.escapedPattern(for: repo)
        let pattern = #"href="(/\#(escapedOwner)/\#(escapedRepo)/releases/download/[^"]+)""#
            .replacingOccurrences(of: #"\#(escapedOwner)"#, with: escapedOwner)
            .replacingOccurrences(of: #"\#(escapedRepo)"#, with: escapedRepo)
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return []
        }
        let nsHTML = html as NSString
        let matches = regex.matches(in: html, range: NSRange(location: 0, length: nsHTML.length))
        var assets: [GitHubReleaseAsset] = []
        var seen = Set<String>()
        for m in matches where m.numberOfRanges >= 2 {
            let relPath = nsHTML.substring(with: m.range(at: 1))
            guard let fullURL = URL(string: "https://github.com" + relPath) else { continue }
            let rawName = fullURL.lastPathComponent
            let decodedName = rawName.removingPercentEncoding ?? rawName
            guard !decodedName.isEmpty, seen.insert(decodedName).inserted else { continue }
            assets.append(GitHubReleaseAsset(
                name: decodedName,
                browserDownloadURL: fullURL,
                size: 0,
                digest: nil
            ))
        }
        return assets
    }
}

/// Resolves ordered download candidate URLs using third-party public GitHub acceleration proxies
/// (with guaranteed direct GitHub fallback and strict SHA-256 verification).
public enum ReleaseDownloadMirrorResolver {
    public struct DownloadCandidate: Equatable, Sendable {
        public let url: URL
        public let isMirror: Bool
        public let mirrorHost: String?

        public init(url: URL, isMirror: Bool, mirrorHost: String?) {
            self.url = url
            self.isMirror = isMirror
            self.mirrorHost = mirrorHost
        }
    }

    /// Public third-party GitHub reverse-proxy prefixes (`<prefix><originalGitHubURL>`).
    /// Untrusted transport only — Niche ALWAYS enforces SHA-256 + `codesign --verify --deep --strict`.
    public static let defaultChinaMirrorPrefixes: [String] = [
        "https://gh-proxy.com/",
        "https://ghfast.top/",
        "https://ghproxy.net/",
        "https://github.akams.cn/"
    ]

    public static func isGitHubDownloadHost(_ host: String?) -> Bool {
        guard let h = host?.lowercased() else { return false }
        return h == "github.com"
            || h.hasSuffix(".github.com")
            || h == "objects.githubusercontent.com"
            || h.hasSuffix(".githubusercontent.com")
    }

    public static func proxiedURL(for originalURL: URL, prefix: String) -> URL? {
        guard originalURL.scheme?.lowercased() == "https",
              isGitHubDownloadHost(originalURL.host) else {
            return nil
        }
        let cleanPrefix = prefix.hasSuffix("/") ? prefix : (prefix + "/")
        guard let combined = URL(string: cleanPrefix + originalURL.absoluteString),
              combined.scheme?.lowercased() == "https" else {
            return nil
        }
        return combined
    }

    /// Builds an ordered failover chain of candidate URLs for `originalURL`.
    public static func candidateURLs(
        for originalURL: URL,
        source: UpdateDownloadSource,
        preferChinaInAuto: Bool = L10n.isChinese,
        mirrorPrefixes: [String] = defaultChinaMirrorPrefixes
    ) -> [DownloadCandidate] {
        let direct = DownloadCandidate(url: originalURL, isMirror: false, mirrorHost: nil)
        guard isGitHubDownloadHost(originalURL.host) else {
            return [direct]
        }

        let mirrors: [DownloadCandidate] = mirrorPrefixes.compactMap { prefix in
            guard let url = proxiedURL(for: originalURL, prefix: prefix) else { return nil }
            return DownloadCandidate(url: url, isMirror: true, mirrorHost: url.host)
        }

        switch source {
        case .githubDirect:
            return [direct]
        case .chinaMirror:
            return mirrors + [direct]
        case .auto:
            return preferChinaInAuto ? (mirrors + [direct]) : ([direct] + mirrors)
        }
    }
}

/// Structured bilingual release history entry rendered by Niche's post-update & About Changelog window.
public struct ReleaseHistoryEntry: Equatable, Identifiable, Sendable {
    public struct Section: Equatable, Sendable {
        public let titleZh: String
        public let titleEn: String
        public let itemsZh: [String]
        public let itemsEn: [String]

        public init(titleZh: String, titleEn: String, itemsZh: [String], itemsEn: [String]) {
            self.titleZh = titleZh
            self.titleEn = titleEn
            self.itemsZh = itemsZh
            self.itemsEn = itemsEn
        }

        public var localizedTitle: String { L10n.t(titleZh, titleEn) }
        public var localizedItems: [String] { L10n.isChinese ? itemsZh : itemsEn }
    }

    public let tagName: String
    public let version: SemanticVersion
    public let date: String
    public let summaryZh: String
    public let summaryEn: String
    public let sections: [Section]

    public var id: String { tagName }
    public var localizedSummary: String { L10n.t(summaryZh, summaryEn) }

    public init(
        tagName: String,
        version: SemanticVersion,
        date: String,
        summaryZh: String,
        summaryEn: String,
        sections: [Section]
    ) {
        self.tagName = tagName
        self.version = version
        self.date = date
        self.summaryZh = summaryZh
        self.summaryEn = summaryEn
        self.sections = sections
    }
}

/// Bundled offline bilingual changelog catalog + version-upgrade detection helpers.
public enum ReleaseHistoryCatalog {
    /// Returns `true` strictly when Niche upgraded from an older recorded version to a newer one
    /// (returns `false` on fresh first-ever install or same/downgraded launch).
    public static func shouldPresentPostUpdateChangelog(
        previousVersion: String?,
        currentVersion: String
    ) -> Bool {
        guard let previousVersion,
              let prev = SemanticVersion(parsing: previousVersion),
              let cur = SemanticVersion(parsing: currentVersion) else {
            return false
        }
        return cur > prev
    }

    public static let builtInEntries: [ReleaseHistoryEntry] = [
        ReleaseHistoryEntry(
            tagName: "v0.5.0",
            version: SemanticVersion(major: 0, minor: 5, patch: 0),
            date: "2027-01-02",
            summaryZh: "国内镜像加速、更新日志时间线、真素材动态预览、减少动画与多账号/Sequoia 稳定性全面修复",
            summaryEn: "China mirror acceleration, changelog history, real-asset live preview, Reduce Motion & multi-account / Sequoia fixes",
            sections: [
                .init(
                    titleZh: "新增",
                    titleEn: "New",
                    itemsZh: [
                        "国内加速镜像下载：支持第三方公共 GitHub 镜像加速节点自动接力与回退，保留严格 SHA-256 与代码签名校验，可在「设置 → 关于」自由切换下载源。",
                        "更新后历史更新日志：升级重启后自动弹出完整中英双语更新日志时间线，也可在「设置 → 关于」随时回顾各版本变化。",
                        "闪退自动安全释放图标：新增无界面应急恢复守护机制，意外闪退或强退时自动释放 Niche 隐藏的全部菜单栏图标与实时活动配置。",
                        "减少动画开关与底层内存瘦身：新增「减少动画」开关支持 0ms 瞬切零补间；面板收起后自动释放模糊蒙版与过期图标缓存。",
                        "功能绑定按需授权提醒：未开启的可选功能静默不打扰，一旦开启且对应权限缺失即在面板顶部一键提示授权，并精简移除无用的屏幕录制权限项。"
                    ],
                    itemsEn: [
                        "China Mirror Acceleration: automatic multi-proxy failover with direct GitHub fallback and strict SHA-256 + code signature verification, configurable in Settings → About.",
                        "Post-Update & Historical Changelog: opens a clean bilingual release history timeline after updating, and stays accessible anytime from Settings → About.",
                        "Crash-Safe Automatic Icon Release: zero-CPU guardian restores all Niche-hidden menu bar icons automatically if Niche ever exits unexpectedly.",
                        "Reduce Motion & Memory Slimming: opt-in instant zero-animation mode plus automatic idle blur/mask release and dead-process icon cache pruning.",
                        "Feature-Bound Permission Prompts: optional features stay silent when off and prompt on the panel only when enabled without permission; removed unused Screen Recording entry."
                    ]
                ),
                .init(
                    titleZh: "优化",
                    titleEn: "Improved",
                    itemsZh: [
                        "设置页实时预览全面丰富：外显预览跟随「底部顶栏显示区」「输入法切换条」「仅显示图标」等全部开关，全部采用当前用户系统的真实应用与原生输入法素材。",
                        "重构「顶栏显示」区拖拽重排与异步扫描：移除主线程阻塞扫描卡顿，提升菜单栏排序成功率，消除拖动后弹回原位。",
                        "优化「⌘ 拖动自动展开」：仅向下拖离菜单栏或拖近 Niche 图标时自动展开，纯水平重排顶栏图标零干扰。"
                    ],
                    itemsEn: [
                        "Enriched Live Settings Preview: reflects Menu Bar Section, Input Method Strip, Icons Only, and unread dots using real system app & native IME assets.",
                        "Rebuilt Main-Bar Drag Reordering & Async Discovery: eliminates main-thread AX stalls, improves reorder reliability, and prevents snap-back.",
                        "Smarter ⌘-Drag Auto-Open: opens only when dragging downward off the bar or onto Niche, keeping horizontal menu bar reordering completely unobstructed."
                    ]
                ),
                .init(
                    titleZh: "修复",
                    titleEn: "Fixed",
                    itemsZh: [
                        "修复 QQ 多账号登录时同 Bundle ID 重复键值导致的闪退，并在 Niche 中为多账号保留独立图标、点击精准路由对应进程。",
                        "修复 macOS 15 Sequoia 点击墙纸「显示桌面」后点击 Niche 图标无法重新展开面板的问题（改用 `.stationary` 行为避免被 Exposé 隐藏）。",
                        "修复 macOS 15 Sequoia 收纳 LiteBar 等菜单栏工具时把隐藏占位项一并收录导致出现两个重复图标的问题。",
                        "修复顶栏 `⌘` 拖动时因阻塞事件监听或落点判定区越界导致无法重排、面板不展开或图标被误吞消失的问题。"
                    ],
                    itemsEn: [
                        "Fixed crash when running multi-account QQ (duplicate Bundle ID key) and surfaced distinct per-account icons routed to their exact PID.",
                        "Fixed panel failing to reopen after Click Wallpaper to Reveal Desktop on macOS 15 Sequoia (switched from `.transient` to `.stationary`).",
                        "Fixed duplicate icons when tucking menu bar utilities like LiteBar on macOS 15 Sequoia by filtering degenerate spacer status items.",
                        "Fixed intermittent ⌘-drag auto-open misses, blocked native menu bar reordering, and accidental icon tucking caused by oversized drop bounds."
                    ]
                )
            ]
        ),
        ReleaseHistoryEntry(
            tagName: "v0.4.0",
            version: SemanticVersion(major: 0, minor: 4, patch: 0),
            date: "2027-01-01",
            summaryZh: "更新确认缓冲、全宽度自适应升级提示、顶栏轻滑方向与树形折线子项",
            summaryEn: "Buffered update confirmation, responsive header badge, custom scroll direction & Tree-Branch Settings",
            sections: [
                .init(
                    titleZh: "新增与优化",
                    titleEn: "Highlights",
                    itemsZh: [
                        "更新检测缓冲确认与跨版本直达最新，支持「跳过此版」与随时撤销。",
                        "面板顶栏全宽度自适应升级提示：宽面板系统蓝微胶囊，窄面板无外框升级图标。",
                        "「顶栏轻滑」支持自定义下滑/上滑方向；输入法切换条新增「仅显示图标」。",
                        "设置页树形折线子项引导、第三方输入法图标光学对齐与更轻盈的 4.5pt 细滚动条。",
                        "开源协议更新为 GNU GPL-3.0；修复实时活动白图标闪现与关闭设置后菜单高亮卡顿。"
                    ],
                    itemsEn: [
                        "Buffered update confirmation with skip-version watermark and direct jump to latest release.",
                        "Responsive header update indicator: System Blue pill on wide panels, frameless icon on narrow columns.",
                        "Configurable down/up menu bar scroll direction and Icon-Only Input Method strip.",
                        "Tree-Branch Settings sub-rows, optical third-party IME icon normalization, and 4.5pt slim overlay scrollbar.",
                        "Updated license to GNU GPL-3.0; fixed Live Activity white-icon flash and post-Settings menu lag."
                    ]
                )
            ]
        ),
        ReleaseHistoryEntry(
            tagName: "v0.3.0",
            version: SemanticVersion(major: 0, minor: 3, patch: 0),
            date: "2026-12-31",
            summaryZh: "4 档原生材质、全局深色模式、隐藏实时活动胶囊与原生输入法图标",
            summaryEn: "4 native materials, global Dark Mode, Live Activity pill hider & native input icons",
            sections: [
                .init(
                    titleZh: "新增与修复",
                    titleEn: "Highlights",
                    itemsZh: [
                        "4 档原生材质（跟随系统 / 纸感 / 玻璃 / 纯色）与全局浅色/深色模式。",
                        "macOS 27.3+ 隐藏蓝色实时活动胶囊与残留图标开关（单文件免全盘授权）。",
                        "系统输入法原生无框 [A]/[拼] 图标、设置页全 6 页重修与「精简图标」开关。",
                        "修复二次点击未收起、右键误触悬停与点击面板内部变透问题。"
                    ],
                    itemsEn: [
                        "4 native materials (System / Paper / Glass / Solid) and global Light/Dark appearance.",
                        "macOS 27.3+ Hide Live Activity Pill & leftover icon toggles with single-file access.",
                        "Frameless native [A]/[拼] IME icons, 6-pane Settings polish & Minimal Icons toggle.",
                        "Fixed second-click toggle reopen, right-click hover misfire, and interior transparency jump."
                    ]
                )
            ]
        ),
        ReleaseHistoryEntry(
            tagName: "v0.2.0",
            version: SemanticVersion(major: 0, minor: 2, patch: 0),
            date: "2026-12-30",
            summaryZh: "未读红点提醒、独立「忽略」页、实时空位拖拽与顶栏更新微胶囊",
            summaryEn: "Unread badges, Ignore tab, live slot drag reordering & header update pill",
            sections: [
                .init(
                    titleZh: "新增与修复",
                    titleEn: "Highlights",
                    itemsZh: [
                        "隐藏应用未读红点角标与顶栏图标红点、独立双栏「忽略」设置页、一键暂停隐藏与无感重启。",
                        "实时空位预览拖拽排序、横向铺平一行模式、图标间距调节与修饰键透传。",
                        "修复自藏/藏不住边界问题、弹窗层级遮挡、误拖应用主窗口及多屏/全屏定位异常。"
                    ],
                    itemsEn: [
                        "Unread Dock badges & trigger dot, dual-column Ignore tab, Pause Hiding & seamless restart.",
                        "Live slot drag preview, true single-row mode, icon spacing density & modifier passthrough.",
                        "Fixed self-hiding edge cases, popover z-order occlusion, accidental main-window moves & multi-display positioning."
                    ]
                )
            ]
        ),
        ReleaseHistoryEntry(
            tagName: "v0.1.1",
            version: SemanticVersion(major: 0, minor: 1, patch: 1),
            date: "2026-12-30",
            summaryZh: "完整中英双语即时切换与 2× Retina 实机展示",
            summaryEn: "Instant bilingual English / Chinese switching & Retina documentation",
            sections: [
                .init(
                    titleZh: "新增",
                    titleEn: "Highlights",
                    itemsZh: ["支持跟随系统 / 简体中文 / English 即时切换，无需重启应用。"],
                    itemsEn: ["Live System / English / Simplified Chinese switching without relaunching."]
                )
            ]
        ),
        ReleaseHistoryEntry(
            tagName: "v0.1.0",
            version: SemanticVersion(major: 0, minor: 1, patch: 0),
            date: "2026-12-30",
            summaryZh: "首个公开预览版 · 纯原生 AppKit 菜单栏收纳",
            summaryEn: "Initial public preview — Pure AppKit macOS menu bar alcove",
            sections: [
                .init(
                    titleZh: "首发",
                    titleEn: "Launch",
                    itemsZh: ["单图标菜单栏收纳、macOS 27 原生按应用隐藏（15–26 自动回退）、⌘ 双向拖拽与自动更新。"],
                    itemsEn: ["Single-icon alcove, native macOS 27 per-app hiding (15–26 fallback), ⌘ drag & auto-updater."]
                )
            ]
        )
    ]

    /// Merges any strictly newer online GitHub Release entries ahead of `builtInEntries` without duplicates.
    public static func mergedEntries(with remoteReleases: [GitHubReleaseInfo]) -> [ReleaseHistoryEntry] {
        var byVersion: [SemanticVersion: ReleaseHistoryEntry] = [:]
        for entry in builtInEntries {
            byVersion[entry.version] = entry
        }
        let dateFmt = DateFormatter()
        dateFmt.locale = Locale(identifier: "en_US_POSIX")
        dateFmt.dateFormat = "yyyy-MM-dd"

        for rel in remoteReleases where !rel.isDraft && !rel.isPrerelease {
            guard byVersion[rel.version] == nil else { continue }
            let zhBullets = rel.releaseHighlights(preferChinese: true, maxItems: 10)
            let enBullets = rel.releaseHighlights(preferChinese: false, maxItems: 10)
            let dateStr = rel.publishedAt.map { dateFmt.string(from: $0) } ?? ""
            byVersion[rel.version] = ReleaseHistoryEntry(
                tagName: rel.tagName,
                version: rel.version,
                date: dateStr,
                summaryZh: rel.title,
                summaryEn: rel.title,
                sections: [
                    .init(
                        titleZh: "更新内容",
                        titleEn: "What's New",
                        itemsZh: zhBullets,
                        itemsEn: enBullets
                    )
                ]
            )
        }
        return byVersion.values.sorted { $0.version > $1.version }
    }
}
