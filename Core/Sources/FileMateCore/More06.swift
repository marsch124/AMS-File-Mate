import Foundation

// 0.6 — web links kept in the library: a page on the web that sits in groups and under tags, next to the files.
// Not a file in iCloud Drive: everything about it is in library.json.

/// A saved web link. Its tags are the app's own (a web page cannot carry a Finder tag); the names are shared with
/// the files' tags, so a tag's page shows both.
public struct WebLink: Codable, Identifiable, Equatable {
    public var id: UUID
    /// The whole address, as pasted (http or https).
    public var url: String
    public var title: String
    public var note: String
    public var tags: [String]
    /// The groups it is in (group ids).
    public var groups: [UUID]
    public var added: Date
    /// When it last changed (the newer one wins when two Macs disagree).
    public var changed: Date
    /// A removed link stays as a mark, so another Mac does not bring it back.
    public var removed: Bool

    public init(id: UUID = UUID(), url: String, title: String, note: String = "", tags: [String] = [], groups: [UUID] = [],
                added: Date = Date(), changed: Date = Date(), removed: Bool = false) {
        self.id = id; self.url = url; self.title = title; self.note = note; self.tags = tags; self.groups = groups
        self.added = added; self.changed = changed; self.removed = removed
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        url = (try? c.decode(String.self, forKey: .url)) ?? ""
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
        note = (try? c.decode(String.self, forKey: .note)) ?? ""
        tags = (try? c.decode([String].self, forKey: .tags)) ?? []
        groups = (try? c.decode([UUID].self, forKey: .groups)) ?? []
        changed = (try? c.decode(Date.self, forKey: .changed)) ?? .distantPast
        added = (try? c.decode(Date.self, forKey: .added)) ?? changed
        removed = (try? c.decode(Bool.self, forKey: .removed)) ?? false
    }

    /// What a row shows: the title, or the site's name when there is none.
    public var shownTitle: String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? WebLinks.siteName(url) : t
    }

    public var hasNote: Bool { !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

extension WebLink: Joinable {}

/// The rules for pasted web links.
public enum WebLinks {
    /// The longest address and title the app keeps.
    public static let longestURL = 2000
    public static let longestTitle = 200
    public static let longestNote = 4000

    /// The web address in a pasted text, or nil when the text is not one web link.
    /// Takes http and https; "www.site.com/page" and "site.com/page" get https in front.
    /// Several words, several lines, other kinds of links (file, mailto, app links) and plain words are refused.
    public static func url(from text: String) -> URL? {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Some apps copy a link as <https://…>.
        if t.hasPrefix("<") && t.hasSuffix(">") { t = String(t.dropFirst().dropLast()) }
        guard !t.isEmpty, t.count <= longestURL, t.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
              t.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        let low = t.lowercased()
        if !low.hasPrefix("http://") && !low.hasPrefix("https://") {
            // Anything else with a scheme (mailto:, file:, javascript:, an app's own link) is not a web link.
            if let colon = t.firstIndex(of: ":") {
                let before = t[..<colon]
                let after = t[t.index(after: colon)...]
                let port = !after.isEmpty && after.prefix(while: { $0 != "/" }).allSatisfy(\.isNumber)
                if !(before.contains(".") && port) { return nil }
            }
            // Without https:// in front, only what is clearly an address: "www.…" or a site with a page behind it.
            // (A bare "Invoice.pdf" or "end.Next" is a file name or words, not a link.)
            guard low.hasPrefix("www.") || t.contains("/") else { return nil }
            t = "https://" + t
        }
        guard let comps = URLComponents(string: t), let scheme = comps.scheme?.lowercased(), scheme == "http" || scheme == "https",
              comps.user == nil, comps.password == nil,
              let host = comps.host, isHost(host), let url = comps.url else { return nil }
        return url
    }

    /// A real site name: letters, digits, dots and hyphens with a dot and an ending of two letters or more,
    /// or "localhost", or a number address.
    static func isHost(_ host: String) -> Bool {
        let h = host.lowercased()
        if h == "localhost" { return true }
        if h.hasPrefix("[") && h.hasSuffix("]") { return h.count > 2 }
        let parts = h.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2, parts.allSatisfy({ !$0.isEmpty }) else { return false }
        if parts.count == 4, parts.allSatisfy({ Int($0).map { (0...255).contains($0) } ?? false }) { return true }
        guard let last = parts.last, last.count >= 2, last.contains(where: { !$0.isNumber }) else { return false }
        return h.unicodeScalars.allSatisfy { !CharacterSet.whitespacesAndNewlines.contains($0) && !"/\\@:?#%<>\"".unicodeScalars.contains($0) }
    }

    /// The site's name for a title: the host without "www.".
    public static func siteName(_ address: String) -> String {
        guard let host = URLComponents(string: address)?.host, !host.isEmpty else { return address }
        return host.lowercased().hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// Two addresses are the same link when they only differ in capitals of the site name, "www.", http/https,
    /// a slash at the end, or the part after #.
    public static func key(_ address: String) -> String {
        guard var c = URLComponents(string: address.trimmingCharacters(in: .whitespacesAndNewlines)) else { return address.lowercased() }
        // A part after # that names a page ("#/page/2", "#!/x") belongs to the address; a place on a page does not.
        let page = c.percentEncodedFragment.flatMap { $0.hasPrefix("/") || $0.hasPrefix("!") ? "#" + $0 : nil } ?? ""
        c.fragment = nil
        var host = (c.host ?? "").lowercased()
        if host.hasPrefix("www.") { host = String(host.dropFirst(4)) }
        var path = c.percentEncodedPath
        while path.hasSuffix("/") { path.removeLast() }
        let port = c.port.map { ":\($0)" } ?? ""
        let query = c.percentEncodedQuery.map { "?" + $0 } ?? ""
        return host + port + path + query + page
    }

    /// The page's title from its HTML (the first <title>), tidy; nil when there is none or it says nothing
    /// (a waiting page of the site's guard, a sign-in page).
    public static func title(fromHTML html: String) -> String? {
        guard let open = html.range(of: "<title", options: .caseInsensitive),
              let start = html.range(of: ">", range: open.upperBound..<html.endIndex),
              let close = html.range(of: "</title", options: .caseInsensitive, range: start.upperBound..<html.endIndex) else { return nil }
        var t = unescaped(String(html[start.upperBound..<close.lowerBound]))
        t = t.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        if t.count > longestTitle { t = String(t.prefix(longestTitle)) }
        guard !t.isEmpty else { return nil }
        let low = t.lowercased()
        let empty = ["just a moment", "attention required", "access denied", "403 forbidden", "404 not found", "not found",
                     "sign in", "log in", "login", "error", "redirecting", "loading", "one moment, please", "are you a robot"]
        if empty.contains(where: { low == $0 || low.hasPrefix($0 + "...") || low.hasPrefix($0 + "…") || low.hasPrefix($0 + " |") || low.hasPrefix($0 + " -") }) { return nil }
        return t
    }

    /// The few HTML marks that show up in titles.
    static func unescaped(_ s: String) -> String {
        var out = s
        // Numbered marks first (&#228; and &#xE4;), named ones after, &amp; last: nothing is decoded twice.
        if out.contains("&#"), let re = try? NSRegularExpression(pattern: "&#(x[0-9a-fA-F]{1,6}|[0-9]{1,7});") {
            let ns = out as NSString
            for m in re.matches(in: out, range: NSRange(location: 0, length: ns.length)).reversed() {
                let code = ns.substring(with: m.range(at: 1))
                let value = code.lowercased().hasPrefix("x") ? UInt32(code.dropFirst(), radix: 16) : UInt32(code)
                // Invisible marks (direction changes and the like) are left out.
                if let value, let scalar = Unicode.Scalar(value), value >= 32, scalar.properties.generalCategory != .format {
                    out = (out as NSString).replacingCharacters(in: m.range, with: String(Character(scalar)))
                } else {
                    out = (out as NSString).replacingCharacters(in: m.range, with: "")
                }
            }
        }
        for (mark, to) in [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&apos;", "'"), ("&nbsp;", " "), ("&ndash;", "–"),
                           ("&mdash;", "—"), ("&middot;", "·"), ("&amp;", "&")] {
            out = out.replacingOccurrences(of: mark, with: to, options: .caseInsensitive)
        }
        return out
    }

    /// Whether a link fits the words typed in the search box: every word in its title, address, note or a tag.
    public static func matches(_ link: WebLink, search: String, groupNames: [String] = []) -> Bool {
        let words = search.lowercased().split(separator: " ")
        guard !words.isEmpty else { return false }
        let hay = ([link.title, link.url, link.note] + link.tags + groupNames).joined(separator: "\n").lowercased()
        return words.allSatisfy { hay.contains($0) }
    }

    /// Tag names tidy: trimmed, none empty, none twice (capitals aside).
    public static func tidy(tags: [String]) -> [String] {
        var out: [String] = []
        for t in tags.map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) }) where !t.isEmpty {
            if !out.contains(where: { $0.lowercased() == t.lowercased() }) { out.append(t) }
        }
        return out
    }
}

extension Library {
    /// The links to show: not removed, newest first.
    public var liveWebLinks: [WebLink] {
        webLinks.filter { !$0.removed }.sorted { $0.added != $1.added ? $0.added > $1.added : $0.id.uuidString < $1.id.uuidString }
    }

    public func webLink(id: UUID) -> WebLink? { webLinks.first { $0.id == id && !$0.removed } }

    /// The saved link with the same address (see `WebLinks.key`), if there is one.
    public func webLink(forURL address: String) -> WebLink? {
        let key = WebLinks.key(address)
        return liveWebLinks.first { WebLinks.key($0.url) == key }
    }

    /// The links in a group, in the order they were added (oldest first, like its files).
    public func webLinks(inGroup group: UUID) -> [WebLink] {
        liveWebLinks.filter { $0.groups.contains(group) }.reversed()
    }

    /// The links that carry a tag (capitals aside), by title.
    public func webLinks(tagged tag: String) -> [WebLink] {
        let low = tag.lowercased()
        return liveWebLinks.filter { $0.tags.contains { $0.lowercased() == low } }
            .sorted { $0.shownTitle.localizedCaseInsensitiveCompare($1.shownTitle) == .orderedAscending }
    }

    /// How many live links carry a tag (no sorting: tiles ask this on every redraw).
    public func webLinkCount(tagged tag: String) -> Int {
        let low = tag.lowercased()
        return webLinks.reduce(0) { $0 + (!$1.removed && $1.tags.contains { $0.lowercased() == low } ? 1 : 0) }
    }

    public func webLinkCount(inGroup group: UUID) -> Int {
        webLinks.reduce(0) { $0 + (!$1.removed && $1.groups.contains(group) ? 1 : 0) }
    }

    /// Every tag name on a live link, each once.
    public var webLinkTags: [String] { WebLinks.tidy(tags: liveWebLinks.flatMap(\.tags)) }

    /// The groups of a link that are still there.
    public func groups(of link: WebLink) -> [FileGroup] { liveGroups.filter { link.groups.contains($0.id) } }

    /// Adds a link or changes one. Tags are tidied, groups that are gone are dropped.
    public mutating func saveWebLink(_ link: WebLink, now: Date = Date()) {
        var l = link
        l.title = String(l.title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(WebLinks.longestTitle))
        l.tags = WebLinks.tidy(tags: l.tags)
        if l.note.count > WebLinks.longestNote { l.note = String(l.note.prefix(WebLinks.longestNote)) }
        var seen = Set<UUID>()
        l.groups = l.groups.filter { id in groups.contains { $0.id == id && !$0.removed } && seen.insert(id).inserted }
        l.changed = now; l.removed = false
        if let i = webLinks.firstIndex(where: { $0.id == l.id }) { l.added = webLinks[i].added; webLinks[i] = l } else { webLinks.append(l) }
    }

    public mutating func removeWebLink(id: UUID, now: Date = Date()) {
        guard let i = webLinks.firstIndex(where: { $0.id == id }) else { return }
        webLinks[i].removed = true; webLinks[i].changed = now
        webLinks[i].note = ""; webLinks[i].tags = []; webLinks[i].groups = []
    }

    /// A tag was renamed or joined: the links follow.
    public mutating func webLinkTagRenamed(from old: String, to new: String, now: Date = Date()) {
        let low = old.lowercased()
        for i in webLinks.indices where !webLinks[i].removed && webLinks[i].tags.contains(where: { $0.lowercased() == low }) {
            webLinks[i].tags = WebLinks.tidy(tags: webLinks[i].tags.map { $0.lowercased() == low ? new : $0 })
            webLinks[i].changed = now
        }
    }

    /// A group was joined into another: its links go along.
    mutating func webLinksJoined(from: UUID, into: UUID, now: Date) {
        for i in webLinks.indices where !webLinks[i].removed && webLinks[i].groups.contains(from) {
            var g = webLinks[i].groups.filter { $0 != from }
            if !g.contains(into) { g.append(into) }
            webLinks[i].groups = g; webLinks[i].changed = now
        }
    }
}
