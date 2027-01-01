import Foundation

// The rules added in 0.3 (his 41 picks of 16 Dec 2026), each kept apart from the screens so it has a small test.

// MARK: - Filters and saved searches

/// What kind of file, as the filter menu says it.
public enum FileKind: String, Codable, CaseIterable {
    case any, pdf, photo, sheet, text, other

    public var word: String {
        switch self {
        case .any: return "Any kind"
        case .pdf: return "PDF"
        case .photo: return "Photo"
        case .sheet: return "Spreadsheet"
        case .text: return "Text"
        case .other: return "Other"
        }
    }

    /// The kind of a file by its ending (folders are never filtered out by kind: they are `other`).
    public static func of(name: String) -> FileKind {
        switch (name as NSString).pathExtension.lowercased() {
        case "pdf": return .pdf
        case "jpg", "jpeg", "png", "heic", "heif", "gif", "tif", "tiff", "webp", "raw", "dng", "bmp": return .photo
        case "numbers", "xlsx", "xls", "csv", "tsv", "ods": return .sheet
        case "txt", "md", "rtf", "rtfd", "pages", "doc", "docx", "odt", "markdown": return .text
        default: return .other
        }
    }
}

/// How new a file must be (by the date it was last changed).
public enum DateRange: String, Codable, CaseIterable {
    case any, week, month, year

    public var word: String {
        switch self {
        case .any: return "Any date"
        case .week: return "This week"
        case .month: return "This month"
        case .year: return "This year"
        }
    }

    /// Whether a date falls in the range, counted the calendar's way (this week = since Monday of this week).
    public func contains(_ date: Date?, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard self != .any else { return true }
        guard let date else { return false }
        let unit: Calendar.Component = self == .week ? .weekOfYear : self == .month ? .month : .year
        guard let start = calendar.dateInterval(of: unit, for: now)?.start else { return true }
        return date >= start
    }
}

/// The filter above a list of files: kind, date, and tags (two tags = files with both; or files without any tag).
public struct ListFilter: Codable, Equatable, Hashable {
    public var kind: FileKind
    public var date: DateRange
    /// Every one of these tags must be on the file.
    public var tags: [String]
    /// Only files that carry no tag at all.
    public var noTag: Bool

    public init(kind: FileKind = .any, date: DateRange = .any, tags: [String] = [], noTag: Bool = false) {
        self.kind = kind; self.date = date; self.tags = tags; self.noTag = noTag
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = (try? c.decode(FileKind.self, forKey: .kind)) ?? .any
        date = (try? c.decode(DateRange.self, forKey: .date)) ?? .any
        tags = (try? c.decode([String].self, forKey: .tags)) ?? []
        noTag = (try? c.decode(Bool.self, forKey: .noTag)) ?? false
    }

    public var isEmpty: Bool { kind == .any && date == .any && tags.isEmpty && !noTag }

    /// Whether one file passes. A folder passes the kind filter only when no kind is asked for.
    public func passes(name: String, isFolder: Bool, modified: Date?, tags fileTags: [String], now: Date = Date()) -> Bool {
        if kind != .any && (isFolder || FileKind.of(name: name) != kind) { return false }
        if !date.contains(modified, now: now) { return false }
        if noTag && !fileTags.isEmpty { return false }
        let have = Set(fileTags.map { $0.lowercased() })
        return tags.allSatisfy { have.contains($0.lowercased()) }
    }

    /// In words, for a tile and the heading: "PDF · This month · Car + Insurance".
    public var words: String {
        var parts: [String] = []
        if kind != .any { parts.append(kind.word) }
        if date != .any { parts.append(date.word) }
        if noTag { parts.append("Without a tag") }
        if !tags.isEmpty { parts.append(tags.joined(separator: " + ")) }
        return parts.joined(separator: " · ")
    }
}

/// A search kept as a tile on the start page: the words typed and the filter.
public struct SavedSearch: Codable, Identifiable, Equatable {
    public var id: UUID
    public var name: String
    public var text: String
    public var filter: ListFilter
    public var changed: Date
    public var removed: Bool

    public init(id: UUID = UUID(), name: String, text: String, filter: ListFilter = ListFilter(), changed: Date = Date(), removed: Bool = false) {
        self.id = id; self.name = name; self.text = text; self.filter = filter; self.changed = changed; self.removed = removed
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decode(String.self, forKey: .name)) ?? "Search"
        text = (try? c.decode(String.self, forKey: .text)) ?? ""
        filter = (try? c.decode(ListFilter.self, forKey: .filter)) ?? ListFilter()
        changed = (try? c.decode(Date.self, forKey: .changed)) ?? .distantPast
        removed = (try? c.decode(Bool.self, forKey: .removed)) ?? false
    }
}

/// A rule: a file that arrives in a folder (or a folder inside it) gets a tag.
public struct TagRule: Codable, Identifiable, Equatable {
    public var id: UUID
    /// The folder inside iCloud Drive.
    public var folder: String
    public var tag: String
    /// Files added to the folder from this moment on get the tag.
    public var since: Date
    public var changed: Date
    public var removed: Bool

    public init(id: UUID = UUID(), folder: String, tag: String, since: Date = Date(), changed: Date = Date(), removed: Bool = false) {
        self.id = id; self.folder = folder; self.tag = tag; self.since = since; self.changed = changed; self.removed = removed
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        folder = (try? c.decode(String.self, forKey: .folder)) ?? ""
        tag = (try? c.decode(String.self, forKey: .tag)) ?? ""
        since = (try? c.decode(Date.self, forKey: .since)) ?? Date()
        changed = (try? c.decode(Date.self, forKey: .changed)) ?? .distantPast
        removed = (try? c.decode(Bool.self, forKey: .removed)) ?? false
    }

    /// Whether a file at this path, added to its folder at this time, gets the tag.
    public func applies(toPath path: String, added: Date?) -> Bool {
        guard !removed, !folder.isEmpty, path.hasPrefix(folder + "/"), let added else { return false }
        return added >= since
    }
}

// MARK: - The library, 0.3 parts

extension Library {
    public var liveSearches: [SavedSearch] { searches.filter { !$0.removed } }
    public var liveRules: [TagRule] { rules.filter { !$0.removed } }

    /// Pinned files, first pinned first.
    public var pinnedFiles: [FileRecord] {
        files.filter { !$0.removed && $0.pinned != nil }.sorted { $0.pinned! < $1.pinned! }
    }

    /// Files with a due date, soonest first.
    public var dueFiles: [FileRecord] {
        files.filter { !$0.removed && $0.due != nil }.sorted { $0.due! < $1.due! }
    }

    /// 0.3.1: groups with a due date that still have work in them, soonest first: not archived,
    /// and not every tick box of the note ticked (a note without tick boxes counts as not done).
    public var dueGroups: [FileGroup] {
        activeGroups.filter { g in
            guard g.due != nil else { return false }
            let boxes = Checklist.items(in: g.note)
            return boxes.isEmpty || boxes.contains { !$0.done }
        }.sorted { $0.due! < $1.due! }
    }

    public mutating func setGroupDue(_ date: Date?, group id: UUID, now: Date = Date()) {
        guard let g = groups.firstIndex(where: { $0.id == id && !$0.removed }), groups[g].due != date else { return }
        groups[g].due = date; groups[g].repeatFrom = date; groups[g].changed = now
    }

    public mutating func setPinned(_ on: Bool, path: String, now: Date = Date()) {
        let i = ensureRecord(forPath: path, now: now)
        guard (files[i].pinned != nil) != on else { return }
        files[i].pinned = on ? now : nil
        files[i].changed = now
    }

    public mutating func setDue(_ date: Date?, path: String, now: Date = Date()) {
        let i = ensureRecord(forPath: path, now: now)
        guard files[i].due != date else { return }
        files[i].due = date
        files[i].repeatFrom = date
        files[i].changed = now
    }

    /// The groups directly inside a group (nil = the top ones), by name.
    public func children(of parent: UUID?, archived: Bool = false) -> [FileGroup] {
        liveGroups.filter { $0.parent == parent && $0.archived == archived }
    }

    /// Whether a group may sit inside another: never inside itself or inside one of its own groups.
    public func canNest(_ child: UUID, under parent: UUID?) -> Bool {
        guard let parent else { return true }
        var at: UUID? = parent
        var steps = 0
        while let current = at, steps < 100 {
            if current == child { return false }
            at = groups.first { $0.id == current && !$0.removed }?.parent
            steps += 1
        }
        return true
    }

    /// The names from the top down to a group: "Home › Summer house".
    public func trail(of id: UUID) -> [FileGroup] {
        var out: [FileGroup] = []
        var at: UUID? = id
        while let current = at, let g = groups.first(where: { $0.id == current && !$0.removed }), out.count < 100 {
            out.insert(g, at: 0)
            at = g.parent
        }
        return out
    }

    /// Changes everything of a group the editor shows. A parent that would make a loop is refused (kept as it was).
    public mutating func updateGroup(id: UUID, name: String, colour: String, symbol: String, parent: UUID?, note: String, cover: UUID?, now: Date = Date()) {
        guard let g = groups.firstIndex(where: { $0.id == id }) else { return }
        groups[g].name = name; groups[g].colour = colour; groups[g].symbol = symbol
        if canNest(id, under: parent) { groups[g].parent = parent }
        groups[g].note = note; groups[g].cover = cover
        groups[g].changed = now
    }

    public mutating func setArchived(_ on: Bool, group id: UUID, now: Date = Date()) {
        guard let g = groups.firstIndex(where: { $0.id == id && !$0.removed }) else { return }
        groups[g].archived = on; groups[g].changed = now
    }

    public mutating func setGroupNote(_ note: String, group id: UUID, now: Date = Date()) {
        guard let g = groups.firstIndex(where: { $0.id == id && !$0.removed }), groups[g].note != note else { return }
        groups[g].note = note; groups[g].changed = now
    }

    /// A group was removed: the groups inside it move up to its place, so nothing is lost.
    public mutating func liftChildren(of id: UUID, now: Date = Date()) {
        let up = groups.first { $0.id == id }?.parent
        for g in groups.indices where groups[g].parent == id {
            groups[g].parent = up; groups[g].changed = now
        }
    }

    /// Puts the files of a group in a new order: the ones at `from` go before the file now at `to`
    /// (the way a dragged list row lands). Paths that are not in the group are ignored.
    public mutating func moveFiles(in id: UUID, paths: [String], before target: String?, now: Date = Date()) {
        guard let g = groups.firstIndex(where: { $0.id == id && !$0.removed }) else { return }
        let moving = paths.compactMap { record(forPath: $0)?.id }.filter { groups[g].files.contains($0) }
        guard !moving.isEmpty else { return }
        var rest = groups[g].files.filter { !moving.contains($0) }
        let at = target.flatMap { t in record(forPath: t)?.id }.flatMap { rest.firstIndex(of: $0) } ?? rest.count
        rest.insert(contentsOf: moving, at: at)
        guard rest != groups[g].files else { return }
        groups[g].files = rest
        groups[g].changed = now
    }

    /// The files whose links point at this path: the other way of a link.
    public func linkedFrom(_ path: String) -> [FileRecord] {
        files.filter { r in !r.removed && r.path != path && r.links.contains { ($0.kind == .file || $0.kind == .folder) && $0.target == path } }
    }

    public mutating func saveSearch(name: String, text: String, filter: ListFilter, now: Date = Date()) -> SavedSearch {
        let s = SavedSearch(name: name, text: text, filter: filter, changed: now)
        searches.append(s)
        return s
    }

    public mutating func removeSearch(id: UUID, now: Date = Date()) {
        guard let i = searches.firstIndex(where: { $0.id == id }) else { return }
        searches[i].removed = true; searches[i].changed = now
    }

    public mutating func addRule(folder: String, tag: String, now: Date = Date()) -> TagRule {
        let r = TagRule(folder: folder, tag: tag, since: now, changed: now)
        rules.append(r)
        return r
    }

    public mutating func removeRule(id: UUID, now: Date = Date()) {
        guard let i = rules.firstIndex(where: { $0.id == id }) else { return }
        rules[i].removed = true; rules[i].changed = now
    }

    /// A tag was renamed (or joined into another): rules and saved searches follow.
    public mutating func tagRenamed(from old: String, to new: String, now: Date = Date()) {
        for i in rules.indices where rules[i].tag.lowercased() == old.lowercased() { rules[i].tag = new; rules[i].changed = now }
        for i in searches.indices where searches[i].filter.tags.contains(where: { $0.lowercased() == old.lowercased() }) {
            searches[i].filter.tags = TagWork.renamed(searches[i].filter.tags, from: old, to: new)
            searches[i].changed = now
        }
        tagSetsRenamed(from: old, to: new, now: now)
        tagNestsRenamed(from: old, to: new, now: now)
        webLinkTagRenamed(from: old, to: new, now: now)
        for i in nameRules.indices where !nameRules[i].removed && nameRules[i].tag.lowercased() == old.lowercased() {
            nameRules[i].tag = new; nameRules[i].changed = now
        }
    }

    /// Undo: puts back every record, group, search and rule as it was in `before`. What changed since gets a new
    /// time, so it also wins on the other Macs. What was made since goes (marked removed).
    public mutating func restore(_ before: Library, now: Date = Date()) {
        func back<T: Identifiable & Equatable>(_ mine: inout [T], _ old: [T], stamp: (inout T) -> Void, drop: (inout T) -> Void) where T.ID == UUID {
            for i in mine.indices {
                if let was = old.first(where: { $0.id == mine[i].id }) {
                    if was != mine[i] { mine[i] = was; stamp(&mine[i]) }
                } else {
                    drop(&mine[i]); stamp(&mine[i])
                }
            }
            for was in old where !mine.contains(where: { $0.id == was.id }) {
                var copy = was; stamp(&copy); mine.append(copy)
            }
        }
        back(&files, before.files, stamp: { $0.changed = now }, drop: { $0.removed = true })
        back(&groups, before.groups, stamp: { $0.changed = now }, drop: { $0.removed = true; $0.files = [] })
        back(&searches, before.searches, stamp: { $0.changed = now }, drop: { $0.removed = true })
        back(&rules, before.rules, stamp: { $0.changed = now }, drop: { $0.removed = true })
        back(&tagSets, before.tagSets, stamp: { $0.changed = now }, drop: { $0.removed = true })
        back(&templates, before.templates, stamp: { $0.changed = now }, drop: { $0.removed = true })
        back(&folderPins, before.folderPins, stamp: { $0.changed = now }, drop: { $0.removed = true })
        back(&groupTemplates, before.groupTemplates, stamp: { $0.changed = now }, drop: { $0.removed = true })
        back(&nameRules, before.nameRules, stamp: { $0.changed = now }, drop: { $0.removed = true })
        back(&tagNests, before.tagNests, stamp: { $0.changed = now }, drop: { $0.removed = true })
        back(&putAwayRules, before.putAwayRules, stamp: { $0.changed = now }, drop: { $0.removed = true })
        back(&folderLooks, before.folderLooks, stamp: { $0.changed = now }, drop: { $0.removed = true })
        back(&webLinks, before.webLinks, stamp: { $0.changed = now }, drop: { $0.removed = true })
    }
}

// MARK: - Notes with tick boxes

/// A line of a note that starts with ☐ (open) or ☑ (done) is a tick box.
public enum Checklist {
    public static let open = "☐"
    public static let done = "☑"

    public struct Item: Equatable { public let line: Int; public let done: Bool; public let text: String }

    public static func items(in note: String) -> [Item] {
        note.components(separatedBy: "\n").enumerated().compactMap { i, raw in
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix(open) { return Item(line: i, done: false, text: line.dropFirst().trimmingCharacters(in: .whitespaces)) }
            if line.hasPrefix(done) { return Item(line: i, done: true, text: line.dropFirst().trimmingCharacters(in: .whitespaces)) }
            return nil
        }
    }

    /// Ticks or unticks the box on one line.
    public static func toggled(_ note: String, line: Int) -> String {
        var lines = note.components(separatedBy: "\n")
        guard lines.indices.contains(line) else { return note }
        if let r = lines[line].range(of: open) { lines[line].replaceSubrange(r, with: done) }
        else if let r = lines[line].range(of: done) { lines[line].replaceSubrange(r, with: open) }
        return lines.joined(separator: "\n")
    }

    /// Adds an empty tick box as a new last line.
    public static func adding(to note: String) -> String {
        let trimmed = note.replacingOccurrences(of: "\\n+$", with: "", options: .regularExpression)
        return trimmed.isEmpty ? open + " " : trimmed + "\n" + open + " "
    }

    /// "2 of 5 done", or nil without boxes.
    public static func summary(_ note: String) -> String? {
        let all = items(in: note)
        guard !all.isEmpty else { return nil }
        return "\(all.filter(\.done).count) of \(all.count) done"
    }
}

// MARK: - Renaming

public enum Renamer {
    public enum Step: Equatable {
        /// "2026-12-16 Name.pdf"; a date already in front is replaced.
        case dateInFront(Date)
        case replace(String, with: String)
        case addBefore(String)
        case addAfter(String)
        /// "Name 1.pdf", "Name 2.pdf" … in the order given.
        case number(base: String)
    }

    static let dayFormat: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f
    }()

    /// Splits "Name.pdf" into "Name" and ".pdf" (a folder or a name without an ending keeps it all).
    public static func split(_ name: String, isFolder: Bool = false) -> (stem: String, ext: String) {
        let ext = (name as NSString).pathExtension
        guard !isFolder, !ext.isEmpty, !ext.contains(" "), name.count > ext.count + 1 else { return (name, "") }
        return (String(name.dropLast(ext.count + 1)), "." + ext)
    }

    /// The new name of one file. `index` counts from 1. The ending (such as .pdf) is never touched.
    public static func apply(_ step: Step, to name: String, index: Int = 1, isFolder: Bool = false) -> String {
        let (stem, ext) = split(name, isFolder: isFolder)
        switch step {
        case .dateInFront(let date):
            let day = dayFormat.string(from: date)
            let bare = stem.replacingOccurrences(of: "^\\d{4}-\\d{2}-\\d{2}[ _-]*", with: "", options: .regularExpression)
            return day + " " + bare + ext
        case .replace(let find, let with):
            guard !find.isEmpty else { return name }
            return stem.replacingOccurrences(of: find, with: with, options: .caseInsensitive) + ext
        case .addBefore(let text): return text + stem + ext
        case .addAfter(let text): return stem + text + ext
        case .number(let base):
            let b = base.trimmingCharacters(in: .whitespaces)
            return (b.isEmpty ? stem : b) + " \(index)" + ext
        }
    }

    /// For each name the new one, and a problem when two would end the same or a name is not allowed.
    /// `parents` are the folders the files are in: two files only clash when they end up in the same folder
    /// (0.3.1 — a search list may hold "Invoice.pdf" from two folders).
    public static func plan(_ step: Step, names: [String], folders: [Bool] = [], parents: [String] = []) -> (names: [String], problem: String?) {
        let out = names.enumerated().map { i, n in apply(step, to: n, index: i + 1, isFolder: folders.indices.contains(i) ? folders[i] : false) }
        for n in out { if let p = Rules.nameProblem(n) { return (out, "\(n.isEmpty ? "A name" : n): \(p)") } }
        return (out, clash(out, parents: parents))
    }

    /// "Two files would both be called …" when two new names land in the same folder, else nil.
    public static func clash(_ names: [String], parents: [String] = []) -> String? {
        var seen = Set<String>()
        for (i, n) in names.enumerated() {
            let folder = parents.indices.contains(i) ? parents[i].lowercased() : ""
            if !seen.insert(folder + "/" + n.lowercased()).inserted { return "Two files in the same folder would both be called \"\(n)\"." }
        }
        return nil
    }
}

// MARK: - Tags

public enum TagWork {
    /// A file's tag list with one tag renamed; when the file already has the new one, the two become one.
    public static func renamed(_ tags: [String], from old: String, to new: String) -> [String] {
        var out: [String] = []
        for t in tags {
            let name = t.lowercased() == old.lowercased() ? new : t
            if !out.contains(where: { $0.lowercased() == name.lowercased() }) { out.append(name) }
        }
        return out
    }

    /// Tags worth offering for a file: known tags whose name is a word of the file's name or of its folders,
    /// then the tags most used on the other files of the same folder. Never one the file already has; at most `limit`.
    public static func suggestions(forPath path: String, known: [String], tagsInFolder: [String: Int], has: [String], limit: Int = 5) -> [String] {
        let have = Set(has.map { $0.lowercased() })
        let words = Set(path.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { $0.count > 1 })
        let text = path.lowercased()
        var out: [String] = []
        func add(_ t: String) {
            if !have.contains(t.lowercased()) && !out.contains(where: { $0.lowercased() == t.lowercased() }) { out.append(t) }
        }
        for tag in known.sorted() {
            let parts = tag.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
            guard !parts.isEmpty else { continue }
            // One word: it must be a whole word of the path. Several words: the whole tag must be in the path.
            if parts.count == 1 ? words.contains(parts[0]) : text.contains(tag.lowercased()) { add(tag) }
        }
        for (tag, _) in tagsInFolder.sorted(by: { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }) { add(tag) }
        return Array(out.prefix(limit))
    }
}

// MARK: - Links to other apps

public enum AppLinks {
    /// The link that opens a file's details in AMS File Mate.
    public static func fileLink(path: String) -> URL {
        var c = URLComponents(); c.scheme = "amsfilemate"; c.host = "file"
        c.queryItems = [URLQueryItem(name: "path", value: path)]
        return c.url ?? URL(string: "amsfilemate://file")!
    }

    /// The path of an amsfilemate://file link, when it is a safe one.
    public static func path(from url: URL) -> String? {
        guard url.scheme?.lowercased() == "amsfilemate", url.host?.lowercased() == "file",
              let p = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "path" })?.value,
              Rules.isSafePath(p), !p.contains("\0") else { return nil }
        return p
    }

    /// PARAGON's capture link: a task in PARAGON's Inbox, "File name [Open in File Mate](amsfilemate://…)".
    /// PARAGON itself is not changed; it already takes this link.
    public static func paragonTask(path: String, words: String? = nil) -> URL {
        let name = plain(words ?? (path as NSString).lastPathComponent)
        let text = "\(name.isEmpty ? "A file" : name) [Open in File Mate](\(fileLink(path: path).absoluteString))"
        var c = URLComponents(); c.scheme = "amspara"; c.host = "capture"
        c.queryItems = [URLQueryItem(name: "text", value: text), URLQueryItem(name: "target", value: "inbox")]
        return c.url ?? URL(string: "amspara://capture")!
    }

    /// Words that cannot act as PARAGON's own marks (a date, a tag, a link's brackets): look-alike letters instead.
    static func plain(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "[", with: "(").replacingOccurrences(of: "]", with: ")")
            .replacingOccurrences(of: ">", with: "›").replacingOccurrences(of: "#", with: "＃")
            .replacingOccurrences(of: "@", with: "＠").replacingOccurrences(of: "~", with: "∼").replacingOccurrences(of: "^", with: "ˆ")
        t = t.components(separatedBy: .newlines).joined(separator: " ")
        while t.hasPrefix("!") { t.removeFirst() }
        return t.trimmingCharacters(in: .whitespaces)
    }

    /// A mail link copied from Mail Companion (amsmailcompanion://m?id=…) or Apple Mail (message:…) → a link.
    public static func mailLink(from text: String) -> FileLink? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.contains(" "), !t.contains("\n"), let url = URL(string: t), let scheme = url.scheme?.lowercased() else { return nil }
        if scheme == "amsmailcompanion", url.host == "m" { return FileLink(kind: .app, target: t, title: "Mail") }
        if scheme == "message" { return FileLink(kind: .app, target: t, title: "Mail") }
        return nil
    }
}
