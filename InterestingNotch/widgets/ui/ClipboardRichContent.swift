//
//  ClipboardRichContent.swift
//  InterestingNotch
//
//  Content detection for clipboard cards: links (with site names and icons),
//  colors in several formats, code and shell commands, files, images, and
//  small developer types (emails, phone numbers, UUIDs, JWTs).
//

import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Detail

/// How a clip is presented. Computed once per item and cached by the page.
struct ClipDetail {
    enum Style {
        case text
        case link(ClipLink)
        case image
        case color(ClipColor)
        case code(language: String)
        case file(URL)
        /// Short single-value types: email, phone, UUID, JWT.
        case token(symbol: String)
    }

    let style: Style
    let symbol: String
    let meta: String

    init(item: ClipboardHistoryItem) {
        switch item.kind {
        case .image:
            style = .image
            symbol = "photo"
            if let w = item.imagePixelWidth, let h = item.imagePixelHeight {
                meta = "IMAGE · \(w)×\(h)"
            } else {
                meta = "IMAGE"
            }

        case .file:
            let url = item.fileURL ?? URL(fileURLWithPath: item.content ?? "")
            style = .file(url)
            symbol = "doc"
            let ext = url.pathExtension.uppercased()
            meta = url.hasDirectoryPath ? "FOLDER" : (ext.isEmpty ? "FILE" : "\(ext) FILE")

        case .link:
            let link = ClipLink(urlString: item.content ?? "")
            style = .link(link)
            symbol = link.isLocal ? "server.rack" : "link"
            meta = link.site.map { "\($0.name.uppercased()) · LINK" } ?? (link.isLocal ? "LOCAL SERVER" : "LINK")

        case .text:
            let trimmed = (item.content ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if let color = ClipColor(string: trimmed) {
                style = .color(color)
                symbol = "paintpalette"
                meta = "\(color.sourceFormat) COLOR"
            } else if let token = ClipDetail.token(in: trimmed) {
                style = .token(symbol: token.symbol)
                symbol = token.symbol
                meta = token.label
            } else if let language = ClipCodeDetector.language(of: trimmed) {
                style = .code(language: language)
                symbol = language == "Shell" ? "terminal" : "chevron.left.forwardslash.chevron.right"
                let lines = trimmed.split(separator: "\n", omittingEmptySubsequences: false).count
                meta = lines > 1 ? "\(language.uppercased()) · \(lines) LINES" : language.uppercased()
            } else {
                style = .text
                symbol = "text.alignleft"
                let count = trimmed.count
                meta = count == 1 ? "1 CHAR" : "\(count) CHARS"
            }
        }
    }

    private static let uuidPattern = try? NSRegularExpression(
        pattern: "^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$")
    private static let jwtPattern = try? NSRegularExpression(
        pattern: "^eyJ[A-Za-z0-9_-]+\\.eyJ[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]*$")

    /// Single-value types that fill the whole clip.
    private static func token(in string: String) -> (symbol: String, label: String)? {
        guard !string.isEmpty, !string.contains("\n"), string.count <= 2_000 else { return nil }
        let range = NSRange(location: 0, length: string.utf16.count)
        if jwtPattern?.firstMatch(in: string, range: range) != nil { return ("key.horizontal", "JWT") }
        if uuidPattern?.firstMatch(in: string, range: range) != nil { return ("number", "UUID") }
        let types: NSTextCheckingResult.CheckingType = [.link, .phoneNumber]
        if let detector = try? NSDataDetector(types: types.rawValue),
           let match = detector.firstMatch(in: string, range: range), match.range == range {
            if match.resultType == .phoneNumber { return ("phone", "PHONE") }
            if match.url?.scheme == "mailto" { return ("envelope", "EMAIL") }
        }
        return nil
    }
}

// MARK: - Links

struct KnownSite {
    let name: String
    /// Brand color, used behind the icon while it loads or if it can't.
    let color: Color
}

struct ClipLink {
    let url: URL?
    let host: String
    /// "owner/repo", "/r/swift", a video id… anything readable from the path.
    let detail: String
    let site: KnownSite?
    let isLocal: Bool
    /// YouTube video id, for the thumbnail.
    let youTubeID: String?

    init(urlString: String) {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        let url = URL(string: trimmed)
        self.url = url
        let rawHost = url?.host?.lowercased() ?? trimmed
        let host = rawHost.hasPrefix("www.") ? String(rawHost.dropFirst(4)) : rawHost
        self.isLocal = ["localhost", "127.0.0.1", "0.0.0.0", "::1"].contains(host) || host.hasSuffix(".local")
        self.host = isLocal ? (url?.port.map { "\(host):\($0)" } ?? host) : host
        self.site = Self.site(for: host)

        let parts = url?.pathComponents.filter { $0 != "/" } ?? []
        var youTubeID: String?
        if host == "youtu.be" {
            youTubeID = parts.first
        } else if host.hasSuffix("youtube.com") {
            if parts.first == "watch" {
                youTubeID = URLComponents(string: trimmed)?.queryItems?.first { $0.name == "v" }?.value
            } else if ["shorts", "embed", "live"].contains(parts.first ?? ""), parts.count > 1 {
                youTubeID = parts[1]
            }
        }
        self.youTubeID = youTubeID

        switch host {
        case "github.com", "gitlab.com", "bitbucket.org":
            detail = parts.prefix(2).joined(separator: "/") + (parts.count > 2 ? " · \(parts.dropFirst(2).joined(separator: "/"))" : "")
        case "reddit.com", "old.reddit.com":
            detail = parts.first == "r" && parts.count > 1 ? "r/\(parts[1])" : parts.joined(separator: "/")
        default:
            detail = parts.isEmpty ? "" : "/" + parts.joined(separator: "/")
        }
    }

    private static func site(for host: String) -> KnownSite? {
        let table: [(String, String, Color)] = [
            ("youtube.com", "YouTube", Color(red: 1, green: 0, blue: 0)),
            ("youtu.be", "YouTube", Color(red: 1, green: 0, blue: 0)),
            ("reddit.com", "Reddit", Color(red: 1, green: 0.27, blue: 0)),
            ("github.com", "GitHub", Color(white: 0.85)),
            ("gist.github.com", "Gist", Color(white: 0.85)),
            ("gitlab.com", "GitLab", Color(red: 0.99, green: 0.43, blue: 0.15)),
            ("stackoverflow.com", "Stack Overflow", Color(red: 0.96, green: 0.5, blue: 0.14)),
            ("x.com", "X", Color(white: 0.9)),
            ("twitter.com", "X", Color(white: 0.9)),
            ("linkedin.com", "LinkedIn", Color(red: 0.04, green: 0.4, blue: 0.76)),
            ("figma.com", "Figma", Color(red: 0.64, green: 0.35, blue: 1)),
            ("notion.so", "Notion", Color(white: 0.9)),
            ("linear.app", "Linear", Color(red: 0.37, green: 0.42, blue: 0.82)),
            ("vercel.com", "Vercel", Color(white: 0.9)),
            ("npmjs.com", "npm", Color(red: 0.8, green: 0.2, blue: 0.2)),
            ("developer.apple.com", "Apple Developer", Color(white: 0.9)),
            ("apple.com", "Apple", Color(white: 0.9)),
            ("docs.google.com", "Google Docs", Color(red: 0.26, green: 0.52, blue: 0.96)),
            ("google.com", "Google", Color(red: 0.26, green: 0.52, blue: 0.96)),
            ("slack.com", "Slack", Color(red: 0.88, green: 0.12, blue: 0.35)),
            ("discord.com", "Discord", Color(red: 0.35, green: 0.4, blue: 0.95)),
            ("supabase.com", "Supabase", Color(red: 0.24, green: 0.81, blue: 0.56)),
            ("cloudflare.com", "Cloudflare", Color(red: 0.96, green: 0.51, blue: 0.13)),
            ("expo.dev", "Expo", Color(white: 0.9)),
            ("sentry.io", "Sentry", Color(red: 0.42, green: 0.3, blue: 0.62)),
            ("medium.com", "Medium", Color(white: 0.9)),
            ("wikipedia.org", "Wikipedia", Color(white: 0.9)),
            ("spotify.com", "Spotify", Color(red: 0.11, green: 0.73, blue: 0.33)),
            ("instagram.com", "Instagram", Color(red: 0.88, green: 0.19, blue: 0.42)),
            ("ravelry.com", "Ravelry", Color(red: 0.9, green: 0.25, blue: 0.4)),
            ("claude.ai", "Claude", Color(red: 0.85, green: 0.47, blue: 0.34)),
            ("anthropic.com", "Anthropic", Color(red: 0.85, green: 0.47, blue: 0.34)),
            ("chatgpt.com", "ChatGPT", Color(red: 0.06, green: 0.64, blue: 0.5)),
        ]
        for (domain, name, color) in table where host == domain || host.hasSuffix(".\(domain)") {
            return KnownSite(name: name, color: color)
        }
        return nil
    }
}

/// Site icons fetched from the site itself (apple-touch-icon, then
/// favicon.ico), cached in memory and on disk. Nothing goes to a third party.
@MainActor
final class ClipFaviconLoader: ObservableObject {
    static let shared = ClipFaviconLoader()

    @Published private(set) var icons: [String: NSImage] = [:]
    private var inFlight: Set<String> = []
    private var failed: Set<String> = []

    private var cacheDirectory: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("InterestingNotch/Favicons", isDirectory: true)
    }

    /// Icon for a host or YouTube thumbnail key; starts loading if needed.
    func image(for key: String, from candidates: @autoclosure () -> [URL]) -> NSImage? {
        if let icon = icons[key] { return icon }
        guard !inFlight.contains(key), !failed.contains(key) else { return nil }
        let file = cacheDirectory.appendingPathComponent(key.replacingOccurrences(of: "/", with: "_") + ".img")
        if let data = try? Data(contentsOf: file), let image = NSImage(data: data) {
            DispatchQueue.main.async { self.icons[key] = image }
            return image
        }
        inFlight.insert(key)
        let urls = candidates()
        let cacheDirectory = cacheDirectory
        Task.detached(priority: .utility) {
            var result: Data?
            for url in urls {
                var request = URLRequest(url: url, timeoutInterval: 6)
                request.setValue("InterestingNotch", forHTTPHeaderField: "User-Agent")
                guard let (data, response) = try? await URLSession.shared.data(for: request),
                      (response as? HTTPURLResponse)?.statusCode == 200,
                      data.count < 2_000_000,
                      NSImage(data: data) != nil
                else { continue }
                result = data
                break
            }
            try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
            if let result { try? result.write(to: file, options: .atomic) }
            await MainActor.run {
                self.inFlight.remove(key)
                if let result, let image = NSImage(data: result) {
                    self.icons[key] = image
                } else {
                    self.failed.insert(key)
                }
            }
        }
        return nil
    }

    func siteIcon(for link: ClipLink) -> NSImage? {
        guard !link.isLocal, let scheme = link.url?.scheme, scheme.hasPrefix("http"), let host = link.url?.host else { return nil }
        return image(for: host, from: [
            URL(string: "https://\(host)/apple-touch-icon.png"),
            URL(string: "https://\(host)/favicon.ico"),
        ].compactMap { $0 })
    }

    func youTubeThumbnail(for link: ClipLink) -> NSImage? {
        guard let id = link.youTubeID, id.range(of: "^[A-Za-z0-9_-]{6,20}$", options: .regularExpression) != nil else { return nil }
        return image(for: "yt-\(id)", from: [URL(string: "https://i.ytimg.com/vi/\(id)/mqdefault.jpg")].compactMap { $0 })
    }
}

// MARK: - Colors

/// A color parsed from hex, rgb()/rgba() or hsl()/hsla(), with conversions.
struct ClipColor {
    let red: Double, green: Double, blue: Double, alpha: Double
    /// "HEX", "RGB" or "HSL".
    let sourceFormat: String

    var color: Color { Color(red: red, green: green, blue: blue, opacity: alpha) }

    init?(string: String) {
        let s = string.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard s.count <= 40 else { return nil }
        if s.hasPrefix("#") {
            let hex = String(s.dropFirst())
            guard [3, 4, 6, 8].contains(hex.count), let value = UInt64(hex, radix: 16) else { return nil }
            let expanded: UInt64
            let hasAlpha = hex.count == 4 || hex.count == 8
            if hex.count <= 4 {
                // #rgb(a) → #rrggbb(aa)
                expanded = hex.reduce(UInt64(0)) { acc, ch in
                    let n = UInt64(String(ch), radix: 16) ?? 0
                    return acc << 8 | (n << 4 | n)
                }
            } else {
                expanded = value
            }
            let a = hasAlpha ? Double(expanded & 0xFF) / 255 : 1
            let rgb = hasAlpha ? expanded >> 8 : expanded
            red = Double((rgb >> 16) & 0xFF) / 255
            green = Double((rgb >> 8) & 0xFF) / 255
            blue = Double(rgb & 0xFF) / 255
            alpha = a
            sourceFormat = "HEX"
            return
        }
        guard let open = s.firstIndex(of: "("), s.hasSuffix(")") else { return nil }
        let fn = String(s[..<open])
        let args = s[s.index(after: open)..<s.index(before: s.endIndex)]
            .replacingOccurrences(of: "/", with: " ")
            .split(whereSeparator: { $0 == "," || $0 == " " })
            .map(String.init)
        guard args.count == 3 || args.count == 4 else { return nil }
        func number(_ text: String, percentOf scale: Double) -> Double? {
            text.hasSuffix("%") ? Double(text.dropLast()).map { $0 / 100 * scale } : Double(text)
        }
        let a = args.count == 4 ? (number(args[3], percentOf: 1) ?? 1) : 1
        switch fn {
        case "rgb", "rgba":
            guard let r = number(args[0], percentOf: 255), let g = number(args[1], percentOf: 255),
                  let b = number(args[2], percentOf: 255) else { return nil }
            red = r / 255; green = g / 255; blue = b / 255
            sourceFormat = "RGB"
        case "hsl", "hsla":
            guard let h = Double(args[0].replacingOccurrences(of: "deg", with: "")),
                  let sat = number(args[1], percentOf: 1), let light = number(args[2], percentOf: 1) else { return nil }
            (red, green, blue) = Self.rgb(h: h, s: sat, l: light)
            sourceFormat = "HSL"
        default:
            return nil
        }
        alpha = min(1, max(0, a))
    }

    var hex: String {
        let v = [red, green, blue].map { Int(($0 * 255).rounded()) }
        let base = String(format: "#%02X%02X%02X", v[0], v[1], v[2])
        return alpha < 1 ? base + String(format: "%02X", Int((alpha * 255).rounded())) : base
    }

    var rgbString: String {
        let v = [red, green, blue].map { Int(($0 * 255).rounded()) }
        return alpha < 1
            ? "rgba(\(v[0]), \(v[1]), \(v[2]), \(String(format: "%.2g", alpha)))"
            : "rgb(\(v[0]), \(v[1]), \(v[2]))"
    }

    var hslString: String {
        let maxV = max(red, green, blue), minV = min(red, green, blue)
        let l = (maxV + minV) / 2
        let d = maxV - minV
        var h = 0.0, s = 0.0
        if d > 0 {
            s = d / (1 - abs(2 * l - 1))
            switch maxV {
            case red: h = 60 * ((green - blue) / d).truncatingRemainder(dividingBy: 6)
            case green: h = 60 * ((blue - red) / d + 2)
            default: h = 60 * ((red - green) / d + 4)
            }
            if h < 0 { h += 360 }
        }
        let base = "\(Int(h.rounded())), \(Int((s * 100).rounded()))%, \(Int((l * 100).rounded()))%"
        return alpha < 1 ? "hsla(\(base), \(String(format: "%.2g", alpha)))" : "hsl(\(base))"
    }

    /// The other formats, for one-click copies.
    var conversions: [(label: String, value: String)] {
        [("HEX", hex), ("RGB", rgbString), ("HSL", hslString)].filter { $0.0 != sourceFormat }
    }

    private static func rgb(h: Double, s: Double, l: Double) -> (Double, Double, Double) {
        let c = (1 - abs(2 * l - 1)) * s
        let hp = (h.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) / 60
        let x = c * (1 - abs(hp.truncatingRemainder(dividingBy: 2) - 1))
        let (r, g, b): (Double, Double, Double)
        switch hp {
        case ..<1: (r, g, b) = (c, x, 0)
        case ..<2: (r, g, b) = (x, c, 0)
        case ..<3: (r, g, b) = (0, c, x)
        case ..<4: (r, g, b) = (0, x, c)
        case ..<5: (r, g, b) = (x, 0, c)
        default: (r, g, b) = (c, 0, x)
        }
        let m = l - c / 2
        return (r + m, g + m, b + m)
    }
}

// MARK: - Code

/// Cheap heuristics for "this is code", with a best-guess language.
enum ClipCodeDetector {
    private static let shellCommands: Set<String> = [
        "git", "npm", "npx", "yarn", "pnpm", "bun", "brew", "cd", "ls", "mkdir", "rm", "mv", "cp", "cat",
        "curl", "wget", "docker", "kubectl", "ssh", "scp", "sudo", "python", "python3", "pip", "pip3", "node",
        "swift", "xcodebuild", "xcrun", "make", "cargo", "go", "chmod", "chown", "export", "echo", "grep",
        "rg", "find", "open", "defaults", "launchctl", "supabase", "expo", "eas", "gh", "wrangler", "deno",
        "tar", "unzip", "killall", "pkill", "touch", "source", "zsh", "bash", "code", "cursor", "opencode",
    ]

    static func language(of text: String) -> String? {
        guard text.count >= 2, text.count <= 50_000 else { return nil }
        let lines = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let first = lines.first else { return nil }

        if (text.hasPrefix("{") && text.hasSuffix("}")) || (text.hasPrefix("[") && text.hasSuffix("]")),
           let data = text.data(using: .utf8),
           (try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])) != nil,
           text.contains(":") || text.hasPrefix("[") {
            return "JSON"
        }

        let firstWord = first.drop(while: { $0 == "$" || $0 == " " }).split(separator: " ").first.map(String.init) ?? ""
        if first.hasPrefix("$ ") || (shellCommands.contains(firstWord) && lines.count <= 6 && first.contains(" ")) {
            return "Shell"
        }

        let lower = text.lowercased()
        if lower.range(of: "^\\s*(select|insert into|update|delete from|create table|alter table|with) ", options: .regularExpression) != nil {
            return "SQL"
        }
        if text.hasPrefix("<") && text.contains(">") && text.contains("</") { return "HTML" }

        // Everything below needs code-like structure.
        let codeSignals = ["{", "}", ";", "=>", "()", " = ", "->", "::", "):\n"].filter { text.contains($0) }.count
        let keywordHits: [(String, [String])] = [
            ("Swift", ["import SwiftUI", "import Foundation", "func ", "guard ", "@State", "struct ", "let ", "var "]),
            ("TypeScript", ["interface ", ": string", ": number", "export type", "import type"]),
            ("JavaScript", ["const ", "function ", "=> ", "export default", "require(", "import "]),
            ("Python", ["def ", "self.", "elif ", "import ", "print(", "    return"]),
            ("CSS", ["px;", "color:", "display:", "margin:", "padding:"]),
            ("Rust", ["fn ", "let mut ", "impl ", "pub fn"]),
            ("Go", ["func (", "package ", ":= "]),
        ].map { entry in (entry.0, entry.1.filter { keyword in text.contains(keyword) }) }
        let best = keywordHits.max { $0.1.count < $1.1.count }
        guard let best, !best.1.isEmpty, best.1.count + codeSignals >= 3 else { return nil }
        // "let " and "var " alone are plain English often; need structure too.
        return codeSignals >= 1 || best.1.count >= 3 ? best.0 : nil
    }
}

// MARK: - Files

enum ClipFileIcon {
    /// The Finder icon for the file's type. Works without file access, which
    /// the sandboxed app doesn't have for arbitrary paths.
    static func icon(for url: URL) -> NSImage {
        if url.hasDirectoryPath { return NSWorkspace.shared.icon(for: .folder) }
        let type = UTType(filenameExtension: url.pathExtension) ?? .data
        return NSWorkspace.shared.icon(for: type)
    }
}
