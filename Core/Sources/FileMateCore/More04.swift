import Foundation

// The rules added in 0.4 (his 19 picks of 16 Dec 2026), each kept apart from the screens so it has a small test.

// MARK: - Repeating due dates

/// How a due date comes back.
public enum Repeat: String, Codable, CaseIterable {
    case never, month, year

    public var word: String {
        switch self {
        case .never: return "Once"
        case .month: return "Every month"
        case .year: return "Every year"
        }
    }

    /// The next due date after `date`: one month or one year later, and again until it is today or later
    /// (an old bill marked done jumps to the coming one). Counted from `anchor` (the date he picked), so a bill on the
    /// 31st goes 31 Jan → 28 Feb → 31 Mar, not 28 Mar. `never` gives nil.
    public func next(after date: Date, from anchor: Date? = nil, today: Date = Date(), calendar: Calendar = .current) -> Date? {
        let unit: Calendar.Component
        switch self {
        case .never: return nil
        case .month: unit = .month
        case .year: unit = .year
        }
        let start = calendar.startOfDay(for: today)
        let after = calendar.startOfDay(for: date)
        let base = anchor ?? date
        var steps = 1
        var out = calendar.date(byAdding: unit, value: 1, to: base) ?? date
        while (calendar.startOfDay(for: out) <= after || out < start) && steps < 2400 {
            steps += 1
            out = calendar.date(byAdding: unit, value: steps, to: base) ?? out
        }
        return out
    }

    /// Every day this due date falls on inside `range`: the date itself, and for a repeating one the ones after it
    /// (counted from `anchor`, as in `next`).
    public func days(from date: Date, anchor: Date? = nil, in range: DateInterval, calendar: Calendar = .current) -> [Date] {
        var out: [Date] = []
        // The end of the month is the first moment of the next one: it does not count.
        if date >= range.start && date < range.end { out.append(date) }
        guard self != .never else { return out }
        let unit: Calendar.Component = self == .month ? .month : .year
        let after = calendar.startOfDay(for: date)
        let base = anchor ?? date
        var step = 1
        while step < 2400, let d = calendar.date(byAdding: unit, value: step, to: base), d < range.end {
            if d >= range.start && calendar.startOfDay(for: d) > after { out.append(d) }
            step += 1
        }
        return out
    }
}

extension Checklist {
    /// Every tick box open again (a repeating group starts its next round).
    public static func unticked(_ note: String) -> String {
        note.components(separatedBy: "\n").map { line in
            guard let r = line.range(of: done), line.trimmingCharacters(in: .whitespaces).hasPrefix(done) else { return line }
            var l = line; l.replaceSubrange(r, with: open); return l
        }.joined(separator: "\n")
    }
}

extension Library {
    public mutating func setRepeat(_ r: Repeat, path: String, now: Date = Date()) {
        let i = ensureRecord(forPath: path, now: now)
        guard files[i].repeats != r else { return }
        files[i].repeats = r; files[i].changed = now
    }

    public mutating func setGroupRepeat(_ r: Repeat, group id: UUID, now: Date = Date()) {
        guard let g = groups.firstIndex(where: { $0.id == id && !$0.removed }), groups[g].repeats != r else { return }
        groups[g].repeats = r; groups[g].changed = now
    }

    /// A file's due day is done: a repeating one moves on to the next date, a single one loses its date.
    /// Returns the new date (nil = no date any more).
    @discardableResult
    public mutating func fileDone(path: String, today: Date = Date(), now: Date = Date(), calendar: Calendar = .current) -> Date? {
        guard let i = files.firstIndex(where: { $0.path == path && !$0.removed }), let due = files[i].due else { return nil }
        let next = files[i].repeats.next(after: due, from: files[i].repeatFrom, today: today, calendar: calendar)
        files[i].due = next
        if next == nil { files[i].repeats = .never; files[i].repeatFrom = nil }
        files[i].changed = now
        return next
    }

    /// A group's due day is done: a repeating one moves on and its tick boxes start again; a single one loses its date.
    @discardableResult
    public mutating func groupDone(_ id: UUID, today: Date = Date(), now: Date = Date(), calendar: Calendar = .current) -> Date? {
        guard let g = groups.firstIndex(where: { $0.id == id && !$0.removed }), let due = groups[g].due else { return nil }
        let next = groups[g].repeats.next(after: due, from: groups[g].repeatFrom, today: today, calendar: calendar)
        groups[g].due = next
        if next == nil { groups[g].repeats = .never; groups[g].repeatFrom = nil } else { groups[g].note = Checklist.unticked(groups[g].note) }
        groups[g].changed = now
        return next
    }

    /// After a tick: a repeating group whose boxes are now all ticked moves on to its next date (boxes open again).
    /// Says the new date when it moved.
    @discardableResult
    public mutating func rollIfAllTicked(_ id: UUID, today: Date = Date(), now: Date = Date(), calendar: Calendar = .current) -> Date? {
        guard let g = groups.first(where: { $0.id == id && !$0.removed }), g.due != nil, g.repeats != .never else { return nil }
        let boxes = Checklist.items(in: g.note)
        guard !boxes.isEmpty, boxes.allSatisfy(\.done) else { return nil }
        return groupDone(id, today: today, now: now, calendar: calendar)
    }
}

// MARK: - Tag sets, note templates, favourite folders

/// Several tags (and maybe a group) put on a file in one click.
public struct TagSet: Codable, Identifiable, Equatable {
    public var id: UUID
    public var name: String
    public var tags: [String]
    public var group: UUID?
    public var changed: Date
    public var removed: Bool

    public init(id: UUID = UUID(), name: String, tags: [String], group: UUID? = nil, changed: Date = Date(), removed: Bool = false) {
        self.id = id; self.name = name; self.tags = tags; self.group = group; self.changed = changed; self.removed = removed
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decode(String.self, forKey: .name)) ?? "Set"
        tags = (try? c.decode([String].self, forKey: .tags)) ?? []
        group = try? c.decode(UUID.self, forKey: .group)
        changed = (try? c.decode(Date.self, forKey: .changed)) ?? .distantPast
        removed = (try? c.decode(Bool.self, forKey: .removed)) ?? false
    }
}

/// A ready text for a note, such as Invoice: amount, paid on, paid by.
public struct NoteTemplate: Codable, Identifiable, Equatable {
    public var id: UUID
    public var name: String
    public var text: String
    public var changed: Date
    public var removed: Bool

    public init(id: UUID = UUID(), name: String, text: String, changed: Date = Date(), removed: Bool = false) {
        self.id = id; self.name = name; self.text = text; self.changed = changed; self.removed = removed
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decode(String.self, forKey: .name)) ?? "Template"
        text = (try? c.decode(String.self, forKey: .text)) ?? ""
        changed = (try? c.decode(Date.self, forKey: .changed)) ?? .distantPast
        removed = (try? c.decode(Bool.self, forKey: .removed)) ?? false
    }

    /// The two that come with the app. Their ids are fixed, so two Macs never make them twice.
    public static let starters: [NoteTemplate] = [
        NoteTemplate(id: UUID(uuidString: "0A000000-0000-4000-8000-000000000001")!, name: "Invoice",
                     text: "Amount: \nPaid on: \nPaid by: ", changed: .distantPast),
        NoteTemplate(id: UUID(uuidString: "0A000000-0000-4000-8000-000000000002")!, name: "Contract",
                     text: "Ends on: \nNotice period: \n☐ Cancelled", changed: .distantPast),
    ]

    /// A note with the template's text added at the end (on its own lines).
    public static func inserted(_ text: String, into note: String) -> String {
        let trimmed = note.replacingOccurrences(of: "\\n+$", with: "", options: .regularExpression)
        return trimmed.isEmpty ? text : trimmed + "\n" + text
    }
}

/// A folder kept at the top of the Folders page.
public struct FolderPin: Codable, Identifiable, Equatable {
    public var id: UUID
    public var path: String
    public var changed: Date
    public var removed: Bool

    public init(id: UUID = UUID(), path: String, changed: Date = Date(), removed: Bool = false) {
        self.id = id; self.path = path; self.changed = changed; self.removed = removed
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        path = (try? c.decode(String.self, forKey: .path)) ?? ""
        changed = (try? c.decode(Date.self, forKey: .changed)) ?? .distantPast
        removed = (try? c.decode(Bool.self, forKey: .removed)) ?? false
    }
}

protocol Joinable: Identifiable where ID == UUID { var changed: Date { get } }
extension TagSet: Joinable {}
extension NoteTemplate: Joinable {}
extension FolderPin: Joinable {}

extension Library {
    /// Joins another Mac's list: the newer `changed` wins, new ones are added.
    static func join<T: Joinable>(_ mine: inout [T], _ theirs: [T]) {
        for t in theirs {
            if let i = mine.firstIndex(where: { $0.id == t.id }) {
                if t.changed > mine[i].changed { mine[i] = t }
            } else { mine.append(t) }
        }
    }

    public var liveTagSets: [TagSet] {
        tagSets.filter { !$0.removed }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// The templates to offer: the starters (unless removed or changed) and his own, by name.
    public var liveTemplates: [NoteTemplate] {
        var all = templates
        for s in NoteTemplate.starters where !all.contains(where: { $0.id == s.id }) { all.append(s) }
        return all.filter { !$0.removed }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Favourite folders, in the order they were added; each path once.
    public var favouriteFolders: [String] {
        var seen = Set<String>()
        return folderPins.filter { !$0.removed }.sorted { $0.changed < $1.changed }.map(\.path).filter { seen.insert($0).inserted }
    }

    public mutating func saveTagSet(_ set: TagSet, now: Date = Date()) {
        var s = set; s.changed = now
        if let i = tagSets.firstIndex(where: { $0.id == s.id }) { tagSets[i] = s } else { tagSets.append(s) }
    }

    public mutating func removeTagSet(id: UUID, now: Date = Date()) {
        guard let i = tagSets.firstIndex(where: { $0.id == id }) else { return }
        tagSets[i].removed = true; tagSets[i].changed = now
    }

    public mutating func saveTemplate(_ t: NoteTemplate, now: Date = Date()) {
        var n = t; n.changed = now
        if let i = templates.firstIndex(where: { $0.id == n.id }) { templates[i] = n } else { templates.append(n) }
    }

    public mutating func removeTemplate(id: UUID, now: Date = Date()) {
        if let i = templates.firstIndex(where: { $0.id == id }) { templates[i].removed = true; templates[i].changed = now; return }
        if var s = NoteTemplate.starters.first(where: { $0.id == id }) { s.removed = true; s.changed = now; templates.append(s) }
    }

    public mutating func setFavourite(_ on: Bool, folder path: String, now: Date = Date()) {
        if on {
            guard !favouriteFolders.contains(path) else { return }
            folderPins.append(FolderPin(path: path, changed: now))
        } else {
            for i in folderPins.indices where folderPins[i].path == path && !folderPins[i].removed {
                folderPins[i].removed = true; folderPins[i].changed = now
            }
        }
    }

    /// A tag was renamed or joined: tag sets follow (0.4; rules and searches follow in `tagRenamed`).
    public mutating func tagSetsRenamed(from old: String, to new: String, now: Date = Date()) {
        for i in tagSets.indices where tagSets[i].tags.contains(where: { $0.lowercased() == old.lowercased() }) {
            tagSets[i].tags = TagWork.renamed(tagSets[i].tags, from: old, to: new); tagSets[i].changed = now
        }
    }

    /// Tag names the app keeps somewhere (automatic tags, kept searches, tag sets) that no file carries.
    public func unusedTags(onFiles used: Set<String>) -> [String] {
        let have = Set(used.map { $0.lowercased() })
        var out: [String] = []
        let named = liveRules.map(\.tag) + liveSearches.flatMap(\.filter.tags) + liveTagSets.flatMap(\.tags) + liveNameRules.map(\.tag)
        for t in named where !have.contains(t.lowercased()) && !out.contains(where: { $0.lowercased() == t.lowercased() }) { out.append(t) }
        return out.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    /// Takes a tag name out of automatic tags (the rule goes), kept searches and tag sets.
    public mutating func forgetTag(_ name: String, now: Date = Date()) {
        let low = name.lowercased()
        for i in rules.indices where !rules[i].removed && rules[i].tag.lowercased() == low { rules[i].removed = true; rules[i].changed = now }
        for i in nameRules.indices where !nameRules[i].removed && nameRules[i].tag.lowercased() == low { nameRules[i].removed = true; nameRules[i].changed = now }
        for i in searches.indices where searches[i].filter.tags.contains(where: { $0.lowercased() == low }) {
            searches[i].filter.tags.removeAll { $0.lowercased() == low }; searches[i].changed = now
        }
        for i in tagSets.indices where tagSets[i].tags.contains(where: { $0.lowercased() == low }) {
            tagSets[i].tags.removeAll { $0.lowercased() == low }; tagSets[i].changed = now
        }
    }
}

// MARK: - Tags that look the same

extension TagWork {
    /// Whether two tag names are probably meant to be one: the same but for capitals, one letter apart
    /// (both 5 letters or more), or one is the other plus s, es, n or en.
    public static func lookAlike(_ a: String, _ b: String) -> Bool {
        let x = a.lowercased().trimmingCharacters(in: .whitespaces), y = b.lowercased().trimmingCharacters(in: .whitespaces)
        guard a != b, !x.isEmpty, !y.isEmpty else { return false }
        if x == y { return true }
        for end in ["s", "es", "n", "en"] where x + end == y || y + end == x { return x.count >= 3 && y.count >= 3 }
        if x.count >= 5 && y.count >= 5 && abs(x.count - y.count) <= 1 { return distance(x, y) <= 1 }
        return false
    }

    /// Groups of tags that look the same (each group two or more names, most used first).
    public static func lookAlikes(_ names: [String], uses: [String: Int] = [:]) -> [[String]] {
        var parent = Array(names.indices)
        func root(_ i: Int) -> Int { var i = i; while parent[i] != i { i = parent[i] }; return i }
        for i in names.indices { for j in names.indices where j > i && lookAlike(names[i], names[j]) { parent[root(j)] = root(i) } }
        var groups: [Int: [String]] = [:]
        for i in names.indices { groups[root(i), default: []].append(names[i]) }
        return groups.values.filter { $0.count > 1 }
            .map { $0.sorted { (uses[$0] ?? 0, $1) > (uses[$1] ?? 0, $0) } }
            .sorted { $0[0].localizedCaseInsensitiveCompare($1[0]) == .orderedAscending }
    }

    /// How many letters must change to turn one word into the other.
    static func distance(_ a: String, _ b: String) -> Int {
        let s = Array(a), t = Array(b)
        if s.isEmpty { return t.count }
        if t.isEmpty { return s.count }
        var row = Array(0...t.count)
        for i in 1...s.count {
            var prev = row[0]; row[0] = i
            for j in 1...t.count {
                let keep = row[j]
                row[j] = min(row[j] + 1, row[j - 1] + 1, prev + (s[i - 1] == t[j - 1] ? 0 : 1))
                prev = keep
            }
        }
        return row[t.count]
    }
}

// MARK: - Inbox: where similar files went

/// What this Mac learned from putting Inbox files away: a file's kind and name words, and the folder it went to.
public struct InboxMemory: Codable, Equatable {
    public struct Seen: Codable, Equatable { public var words: [String]; public var kind: FileKind; public var folder: String; public var when: Date }
    public var seen: [Seen] = []
    public init(seen: [Seen] = []) { self.seen = seen }

    /// The words of a file name that say something: letters only, 3 or more, no plain numbers, no ending.
    public static func words(of name: String) -> [String] {
        let stem = Renamer.split(name).stem.lowercased()
        let parts = stem.components(separatedBy: CharacterSet.letters.inverted).filter { $0.count >= 3 }
        var out: [String] = []
        for p in parts where !out.contains(p) { out.append(p) }
        return out
    }

    public mutating func learn(name: String, folder: String, now: Date = Date(), limit: Int = 300) {
        let w = Self.words(of: name)
        guard !w.isEmpty else { return }
        seen.append(Seen(words: w, kind: FileKind.of(name: name), folder: folder, when: now))
        if seen.count > limit { seen.removeFirst(seen.count - limit) }
    }

    /// The folder files like this one went to: at least one name word the same; two points a word, one for the
    /// same kind; the newest wins a tie. Nil when nothing fits.
    public func suggest(for name: String, exists: (String) -> Bool = { _ in true }) -> String? {
        let w = Set(Self.words(of: name))
        let kind = FileKind.of(name: name)
        var best: (score: Int, when: Date, folder: String)?
        for s in seen {
            let shared = s.words.filter(w.contains).count
            guard shared > 0 else { continue }
            let score = shared * 2 + (s.kind == kind ? 1 : 0)
            if best == nil || score > best!.score || (score == best!.score && s.when > best!.when) {
                if exists(s.folder) { best = (score, s.when, s.folder) }
            }
        }
        return best?.folder
    }
}

// MARK: - Screenshots

public enum Screenshots {
    static let stamp: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd 'Screenshot' HH.mm.ss"; return f
    }()

    /// "2026-12-16 Screenshot 17.30.12.png"
    public static func newName(made: Date, ending: String) -> String {
        stamp.string(from: made) + (ending.isEmpty ? "" : "." + ending.lowercased())
    }

    /// A screenshot the Mac named itself (English or German names), not one already renamed.
    public static func looksLikeScreenshot(_ name: String) -> Bool {
        let n = name.lowercased()
        guard FileKind.of(name: name) == .photo else { return false }
        if n.range(of: "^\\d{4}-\\d{2}-\\d{2} screenshot", options: .regularExpression) != nil { return false }
        return n.hasPrefix("screenshot") || n.hasPrefix("screen shot") || n.hasPrefix("bildschirmfoto")
    }
}
