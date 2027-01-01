import Foundation

// 0.8 — a group handed to a PARAGON project, and the link that opens a group again:
// amsfilemate://group/<id>?name=<name>. The id finds the group; the name is the second way when the id is gone.
// A link comes from outside: nothing here changes the library.

public enum GroupLink {
    public static let nameLimit = 200

    /// What an amsfilemate://group link asks for. Either part may be missing or wrong.
    public struct Request: Equatable {
        public var id: UUID?
        public var name: String
        public init(id: UUID?, name: String) { self.id = id; self.name = name }
    }

    /// One line, spaces collapsed, at most 200 letters (never cut inside an emoji).
    public static func cleanName(_ raw: String) -> String {
        // Control marks count as spaces. (Not CharacterSet.controlCharacters: that holds the joiner inside emoji too.)
        var scalars = String.UnicodeScalarView()
        for s in raw.unicodeScalars.prefix(20_000) {
            scalars.append(s.properties.generalCategory == .control || s.properties.isWhitespace ? " " : s)
        }
        let line = String(scalars).split(separator: " ").joined(separator: " ")
        var out = "", count = 0, bytes = 0
        for c in line {
            bytes += c.utf8.count
            // The second limit is for names whose letters carry piles of marks.
            if count == nameLimit || bytes > 4_000 { break }
            out.append(c); count += 1
        }
        return out.trimmingCharacters(in: .whitespaces)
    }

    /// The words of the link in PARAGON's Material: no square brackets, never empty.
    public static func title(_ name: String) -> String {
        let t = cleanName(name).replacingOccurrences(of: "[", with: "(").replacingOccurrences(of: "]", with: ")")
        return t.isEmpty ? "Group" : t
    }

    /// Only plain letters, digits and -._~ stay as they are, so the address holds no space, bracket, & # % or +.
    private static func encoded(_ s: String) -> String {
        let plain = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return s.addingPercentEncoding(withAllowedCharacters: plain) ?? ""
    }

    public static func address(id: UUID, name: String) -> String {
        "amsfilemate://group/\(id.uuidString)?name=\(encoded(cleanName(name)))"
    }

    /// The one line handed over: [Title](address).
    public static func markdown(id: UUID, name: String) -> String { "[\(title(name))](\(address(id: id, name: name)))" }

    /// PARAGON's project chooser (PARAGON 421 and later).
    public static func chooser(id: UUID, name: String) -> URL? {
        capture("amspara-pick", [("text", markdown(id: id, name: name)), ("pick", "project"), ("note", "1")])
    }

    /// An older PARAGON without the chooser: its Inbox.
    public static func inbox(id: UUID, name: String) -> URL? {
        capture("amspara", [("text", markdown(id: id, name: name)), ("target", "inbox"), ("note", "1")])
    }

    private static func capture(_ scheme: String, _ items: [(String, String)]) -> URL? {
        var c = URLComponents(); c.scheme = scheme; c.host = "capture"
        c.queryItems = items.map { URLQueryItem(name: $0.0, value: $0.1) }
        // A plus sign would be read as a space by some readers.
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return c.url
    }

    /// Reads an amsfilemate://group link; nil when it is another link.
    public static func request(from url: URL) -> Request? {
        guard url.scheme?.lowercased() == "amsfilemate", url.host?.lowercased() == "group" else { return nil }
        let c = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let id = (c?.path ?? "").split(separator: "/").first.flatMap { UUID(uuidString: String($0)) }
        let name = c?.queryItems?.first { $0.name == "name" }?.value ?? ""
        return Request(id: id, name: cleanName(name))
    }
}

/// What was found for a group link.
public enum GroupFound: Equatable {
    /// The group to open. `joined`: the name of the group of the link, when it was joined into this one.
    case group(UUID, joined: String?)
    /// The id is gone and more than one group has the name.
    case several(String)
    /// Nothing; the name to say ("" when the link gives none).
    case gone(String)
}

extension Library {
    /// The group a link means: by id (inner and archived groups too); then the group it was joined into;
    /// then by name, when exactly one group has it (capitals and accents do not count).
    public func findGroup(_ request: GroupLink.Request) -> GroupFound {
        var oldName = ""
        if let id = request.id, let first = groups.first(where: { $0.id == id }) {
            if !first.removed { return .group(id, joined: nil) }
            oldName = GroupLink.cleanName(first.name)
            var at = first
            var seen: Set<UUID> = [id]
            // A joined group stays in the file as a mark whose `cover` is the id of the group it went into (see joinGroups).
            while let next = at.cover, seen.insert(next).inserted, let g = groups.first(where: { $0.id == next }) {
                if !g.removed { return .group(g.id, joined: oldName) }
                at = g
            }
        }
        func folded(_ s: String) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
        let wanted = folded(request.name)
        if !wanted.isEmpty {
            let hits = groups.filter { !$0.removed && folded(GroupLink.cleanName($0.name)) == wanted }
            if hits.count == 1 { return .group(hits[0].id, joined: nil) }
            if hits.count > 1 { return .several(request.name) }
        }
        return .gone(request.name.isEmpty ? oldName : request.name)
    }
}

// MARK: - Details: only what he changed is written

/// What Details shows of one file's record, as it was when Details opened and as it is when he saves.
public struct DetailsFields: Equatable {
    public var note: String
    public var links: [FileLink]
    public var due: Date?
    public var repeats: Repeat
    public var remindDays: Int

    public init(note: String = "", links: [FileLink] = [], due: Date? = nil, repeats: Repeat = .never, remindDays: Int = 0) {
        self.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        self.links = links; self.due = due
        // Without a date there is nothing to repeat or to remind of.
        self.repeats = due == nil ? .never : repeats
        self.remindDays = due == nil ? 0 : remindDays
    }

    public init(_ r: FileRecord?) {
        self.init(note: r?.note ?? "", links: r?.links ?? [], due: r?.due, repeats: r?.repeats ?? .never, remindDays: r?.remindDaysBefore ?? 0)
    }
}

extension Library {
    /// Writes a file's Details: only the fields that differ from what Details started with. The library may have been
    /// read or changed meanwhile; what he did not touch stays as it is there now.
    public mutating func saveDetails(from start: DetailsFields, to new: DetailsFields, path: String, now: Date = Date()) {
        guard new != start else { return }
        let here = DetailsFields(record(forPath: path))
        if new.note != start.note || new.links != start.links {
            var note = here.note, links = here.links
            if new.note != start.note {
                // A note that came meanwhile goes below his words, so neither is lost.
                let came = here.note != start.note && !here.note.isEmpty && !new.note.contains(here.note)
                note = !came ? new.note : new.note.isEmpty ? here.note : new.note + "\n" + here.note
            }
            if new.links != start.links {
                if here.links == start.links { links = new.links } else {
                    links.removeAll { start.links.contains($0) && !new.links.contains($0) }
                    for l in new.links where !start.links.contains(l) && !links.contains(where: { $0.kind == l.kind && $0.target == l.target }) { links.append(l) }
                }
            }
            setNote(note, links: links, forPath: path, now: now)
        }
        if new.due != start.due { setDue(new.due, path: path, now: now) }
        // A new date brings its own repeat and early reminder, also when those look the same as at the start.
        let newDue = new.due != start.due
        if newDue || new.repeats != start.repeats { setRepeat(new.repeats, path: path, now: now) }
        if newDue || new.remindDays != start.remindDays { setRemindDays(new.remindDays, path: path, now: now) }
    }
}
