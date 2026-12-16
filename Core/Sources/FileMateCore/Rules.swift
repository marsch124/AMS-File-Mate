import Foundation

/// The small rules of the app, kept apart from the screens so each has a test.
public enum Rules {
    /// The path of a file inside the root folder (iCloud Drive), without a leading slash.
    /// nil when the file is not inside it; "" for the root itself.
    /// `aliases`: folders of iCloud Drive that really live elsewhere on the Mac (Desktop and Documents are
    /// links to the home folder). A file given by its real place is then still inside iCloud Drive.
    public static func relativePath(of url: URL, root: URL, aliases: [(name: String, target: URL)] = []) -> String? {
        let file = url.standardizedFileURL.path
        func inside(_ folder: URL) -> String? {
            var base = folder.standardizedFileURL.path
            if base.hasSuffix("/") && base.count > 1 { base.removeLast() }
            if file == base { return "" }
            guard file.hasPrefix(base + "/") else { return nil }
            var rel = String(file.dropFirst(base.count + 1))
            while rel.hasSuffix("/") { rel.removeLast() }
            return rel
        }
        if let rel = inside(root) { return rel }
        for alias in aliases {
            if let rel = inside(alias.target) { return rel.isEmpty ? alias.name : alias.name + "/" + rel }
        }
        return nil
    }

    /// A path that may be kept: inside iCloud Drive, never the drive itself, never climbing out.
    public static func isSafePath(_ path: String) -> Bool {
        if path.isEmpty || path.hasPrefix("/") { return false }
        return !path.split(separator: "/", omittingEmptySubsequences: false).contains { $0 == ".." || $0 == "." || $0.isEmpty }
    }

    public static func url(forPath path: String, root: URL) -> URL {
        path.isEmpty ? root : root.appendingPathComponent(path)
    }

    /// The folder a path is in ("" = iCloud Drive itself).
    public static func parent(of path: String) -> String {
        let p = (path as NSString).deletingLastPathComponent
        return p == "/" ? "" : p
    }

    public static func join(_ folder: String, _ name: String) -> String {
        folder.isEmpty ? name : folder + "/" + name
    }

    /// Why a new file name cannot be used; nil when it is fine.
    public static func nameProblem(_ name: String) -> String? {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if n.isEmpty { return "Type a name." }
        if n.contains("/") || n.contains(":") { return "A name cannot have / or : in it." }
        if n.hasPrefix(".") { return "A name cannot start with a full stop." }
        if n.count > 240 { return "This name is too long." }
        return nil
    }

    /// Why a folder cannot be moved to a place; nil when it is fine.
    public static func moveProblem(path: String, toFolder folder: String) -> String? {
        if parent(of: path) == folder { return "It is already in that folder." }
        if folder == path || folder.hasPrefix(path + "/") { return "A folder cannot be moved into itself." }
        return nil
    }

    /// Turns what was typed or pasted into a link. Web pages may be typed without https://.
    /// nil when it is not an address.
    public static func link(fromTyped typed: String, title: String = "") -> FileLink? {
        var text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(" ") else { return nil }
        let lower = text.lowercased()
        var kind = FileLink.Kind.web
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
            kind = .web
        } else if let r = text.range(of: "://"), isScheme(String(text[..<r.lowerBound])) {
            kind = .app
        } else if text.contains(".") {
            text = "https://" + text
        } else {
            return nil
        }
        guard let url = URL(string: text) else { return nil }
        if kind == .web, (url.host ?? "").isEmpty { return nil }
        var name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { name = kind == .web ? (url.host ?? text) : appName(forScheme: url.scheme ?? "") + " link" }
        return FileLink(kind: kind, target: text, title: name)
    }

    private static func isScheme(_ s: String) -> Bool {
        guard let first = s.unicodeScalars.first, CharacterSet.letters.contains(first) else { return false }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "+-."))
        return s.unicodeScalars.allSatisfy(allowed.contains)
    }

    /// The app a link of this kind opens, in words.
    public static func appName(forScheme scheme: String) -> String {
        switch scheme.lowercased() {
        case "amspara": return "PARAGON"
        case "obsidian": return "Obsidian"
        case "message": return "Mail"
        case "amsmail", "amsmailcompanion": return "Mail Companion"
        case "notion": return "Notion"
        default: return "App"
        }
    }

    /// Whether a file matches what was typed in the search box: every word must be in its name,
    /// one of its tags, one of its groups or its note.
    public static func matches(search: String, name: String, tags: [String], groups: [String], note: String) -> Bool {
        let words = search.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return false }
        let hay = ([name, note] + tags + groups).joined(separator: "\n").lowercased()
        return words.allSatisfy { hay.contains($0) }
    }
}

/// Apple's seven tag colours, by the number Finder keeps beside a tag's name.
public enum TagColour: Int, CaseIterable {
    case none = 0, grey, green, purple, blue, yellow, red, orange

    public var word: String {
        switch self {
        case .none: return "No colour"
        case .grey: return "Grey"
        case .green: return "Green"
        case .purple: return "Purple"
        case .blue: return "Blue"
        case .yellow: return "Yellow"
        case .red: return "Red"
        case .orange: return "Orange"
        }
    }
}

/// One tag as Finder keeps it on a file: "Name" or "Name\n6".
public struct FinderTag: Equatable, Hashable {
    public var name: String
    public var colour: TagColour

    public init(name: String, colour: TagColour = .none) { self.name = name; self.colour = colour }

    public init(stored: String) {
        let parts = stored.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        name = String(parts.first ?? "")
        colour = parts.count > 1 ? TagColour(rawValue: Int(parts[1]) ?? 0) ?? .none : .none
    }

    public var stored: String { colour == .none ? name : "\(name)\n\(colour.rawValue)" }
}
