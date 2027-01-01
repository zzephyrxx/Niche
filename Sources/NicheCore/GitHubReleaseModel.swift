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
