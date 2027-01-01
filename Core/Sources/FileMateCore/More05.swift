import Foundation

// The rules added in 0.5 (his 19 picks of 16 Dec 2026), each kept apart from the screens so it has a small test.

// MARK: - 1 Group templates

/// A new group that starts with a ready checklist and a due date (e.g. "Tax year").
public struct GroupTemplate: Codable, Identifiable, Equatable {
    public var id: UUID
    public var name: String
    public var colour: String
    public var symbol: String
    /// The group's note: usually tick boxes (☐ …).
    public var note: String
    /// The due day of the year (month 1–12, day 1–31); nil = no due date.
    public var dueMonth: Int?
    public var dueDay: Int?
    public var repeats: Repeat
    /// 0.5 #3: a reminder this many days before the due date too (0 = only on the day).
    public var remindDaysBefore: Int
    public var changed: Date
    public var removed: Bool

    public init(id: UUID = UUID(), name: String, colour: String = "violet", symbol: String = "square.stack.3d.up",
                note: String = "", dueMonth: Int? = nil, dueDay: Int? = nil, repeats: Repeat = .never,
                remindDaysBefore: Int = 0, changed: Date = Date(), removed: Bool = false) {
        self.id = id; self.name = name; self.colour = colour; self.symbol = symbol; self.note = note
        self.dueMonth = dueMonth; self.dueDay = dueDay; self.repeats = repeats; self.remindDaysBefore = remindDaysBefore
        self.changed = changed; self.removed = removed
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decode(String.self, forKey: .name)) ?? "Template"
        colour = (try? c.decode(String.self, forKey: .colour)) ?? "violet"
        symbol = (try? c.decode(String.self, forKey: .symbol)) ?? "square.stack.3d.up"
        note = (try? c.decode(String.self, forKey: .note)) ?? ""
        dueMonth = try? c.decode(Int.self, forKey: .dueMonth)
        dueDay = try? c.decode(Int.self, forKey: .dueDay)
        repeats = (try? c.decode(Repeat.self, forKey: .repeats)) ?? .never
        remindDaysBefore = (try? c.decode(Int.self, forKey: .remindDaysBefore)) ?? 0
        changed = (try? c.decode(Date.self, forKey: .changed)) ?? .distantPast
        removed = (try? c.decode(Bool.self, forKey: .removed)) ?? false
    }

    /// The next time this day of the year comes, today included. A day the month does not have (31 Apr)
    /// becomes the month's last day. nil without a due day.
    public func nextDue(today: Date = Date(), calendar: Calendar = .current) -> Date? {
        guard let m = dueMonth, let d = dueDay, (1...12).contains(m), d >= 1 else { return nil }
        let start = calendar.startOfDay(for: today)
        let year = calendar.component(.year, from: start)
        for y in [year, year + 1] {
            guard let first = calendar.date(from: DateComponents(year: y, month: m, day: 1)),
                  let days = calendar.range(of: .day, in: .month, for: first) else { continue }
            let date = calendar.date(from: DateComponents(year: y, month: m, day: min(d, days.count)))!
            if date >= start { return date }
        }
        return nil
    }

    /// Ready to use from the first day; removable like any other.
    public static let starters: [GroupTemplate] = [
        GroupTemplate(id: UUID(uuidString: "0B000000-0000-4000-8000-000000000001")!, name: "Tax year", colour: "green",
                      symbol: "building.columns",
                      note: "☐ Payslips\n☐ Bank statements\n☐ Receipts and invoices\n☐ Send the tax return",
                      dueMonth: 5, dueDay: 2, repeats: .year, remindDaysBefore: 14, changed: .distantPast),
        GroupTemplate(id: UUID(uuidString: "0B000000-0000-4000-8000-000000000002")!, name: "Trip", colour: "blue",
                      symbol: "airplane",
                      note: "☐ Tickets\n☐ Hotel\n☐ Insurance\n☐ Passport valid", changed: .distantPast),
    ]
}

extension Library {
    public var liveGroupTemplates: [GroupTemplate] {
        var all = groupTemplates
        for s in GroupTemplate.starters where !all.contains(where: { $0.id == s.id }) { all.append(s) }
        return all.filter { !$0.removed }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public mutating func saveGroupTemplate(_ t: GroupTemplate, now: Date = Date()) {
        var n = t; n.changed = now
        if let i = groupTemplates.firstIndex(where: { $0.id == n.id }) { groupTemplates[i] = n } else { groupTemplates.append(n) }
    }

    public mutating func removeGroupTemplate(id: UUID, now: Date = Date()) {
        if let i = groupTemplates.firstIndex(where: { $0.id == id }) { groupTemplates[i].removed = true; groupTemplates[i].changed = now; return }
        if var s = GroupTemplate.starters.first(where: { $0.id == id }) { s.removed = true; s.changed = now; groupTemplates.append(s) }
    }

    /// A new group made from a template: its colour, symbol, checklist, due date, repeat and early reminder.
    @discardableResult
    public mutating func addGroup(from template: GroupTemplate, name: String? = nil, today: Date = Date(),
                                  calendar: Calendar = .current, now: Date = Date()) -> FileGroup {
        let typed = (name ?? "").trimmingCharacters(in: .whitespaces)
        var g = FileGroup(name: typed.isEmpty ? template.name : typed, colour: template.colour, symbol: template.symbol, changed: now)
        g.note = template.note
        g.due = template.nextDue(today: today, calendar: calendar)
        if g.due != nil {
            g.repeats = template.repeats
            g.repeatFrom = template.repeats == .never ? nil : g.due
            g.remindDaysBefore = max(0, template.remindDaysBefore)
        }
        groups.append(g)
        return g
    }

    /// A template made from a group as it is now (its tick boxes all open again).
    public func template(from groupID: UUID, calendar: Calendar = .current) -> GroupTemplate? {
        guard let g = groups.first(where: { $0.id == groupID && !$0.removed }) else { return nil }
        let due = g.due.map { calendar.dateComponents([.month, .day], from: $0) }
        return GroupTemplate(name: g.name, colour: g.colour, symbol: g.symbol, note: Checklist.unticked(g.note),
                             dueMonth: due?.month, dueDay: due?.day, repeats: g.repeats, remindDaysBefore: g.remindDaysBefore)
    }
}

// MARK: - 2 Checklist bar

extension Checklist {
    /// How much of a note's tick boxes are ticked, 0…1; nil without boxes.
    public static func progress(_ note: String) -> Double? {
        let all = items(in: note)
        guard !all.isEmpty else { return nil }
        return Double(all.filter(\.done).count) / Double(all.count)
    }
}

// MARK: - 3 Early reminder

public enum EarlyReminder {
    /// The choices offered: on the day only, 1 day, 3 days, 1 week, 2 weeks, 1 month before.
    public static let choices: [Int] = [0, 1, 3, 7, 14, 30]

    public static func word(_ days: Int) -> String {
        switch days {
        case 0: return "On the day only"
        case 1: return "1 day before too"
        case 7: return "1 week before too"
        case 14: return "2 weeks before too"
        case 30: return "1 month before too"
        default: return "\(days) days before too"
        }
    }

    /// The moments to remind at 9 in the morning: the early one (if any, and if still to come) and the due day.
    /// Only moments after `now` are given.
    public static func moments(due: Date, daysBefore: Int, now: Date = Date(), calendar: Calendar = .current) -> [Date] {
        let day = calendar.startOfDay(for: due)
        var out: [Date] = []
        if daysBefore > 0, let early = calendar.date(byAdding: .day, value: -daysBefore, to: day),
           let at = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: early) { out.append(at) }
        if let at = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) { out.append(at) }
        return out.filter { $0 > now }
    }
}

extension Library {
    public mutating func setRemindDays(_ days: Int, path: String, now: Date = Date()) {
        let i = ensureRecord(forPath: path, now: now)
        guard files[i].remindDaysBefore != days else { return }
        files[i].remindDaysBefore = max(0, days); files[i].changed = now
    }

    public mutating func setGroupRemindDays(_ days: Int, group id: UUID, now: Date = Date()) {
        guard let g = groups.firstIndex(where: { $0.id == id && !$0.removed }), groups[g].remindDaysBefore != days else { return }
        groups[g].remindDaysBefore = max(0, days); groups[g].changed = now
    }
}

// MARK: - 4 Join two groups

extension Library {
    /// Puts every file of `from` into `into` (no file twice), adds its note below, moves the groups inside it,
    /// keeps a due date if `into` has none, and removes `from`. The files themselves are not touched.
    /// Says false when either group is missing or they are the same.
    @discardableResult
    public mutating func joinGroups(_ from: UUID, into: UUID, now: Date = Date()) -> Bool {
        // Never into a group that sits inside `from` (its groups would end up inside each other and vanish).
        guard from != into, !trail(of: into).contains(where: { $0.id == from }),
              let a = groups.firstIndex(where: { $0.id == from && !$0.removed }),
              let b = groups.firstIndex(where: { $0.id == into && !$0.removed }) else { return false }
        let src = groups[a]
        for f in src.files where !groups[b].files.contains(f) { groups[b].files.append(f) }
        let note = src.note.trimmingCharacters(in: .whitespacesAndNewlines)
        if !note.isEmpty {
            let mine = groups[b].note.replacingOccurrences(of: "\\n+$", with: "", options: .regularExpression)
            groups[b].note = mine.isEmpty ? note : mine + "\n" + note
        }
        if groups[b].due == nil, let due = src.due {
            groups[b].due = due; groups[b].repeats = src.repeats; groups[b].repeatFrom = src.repeatFrom
            groups[b].remindDaysBefore = src.remindDaysBefore
        }
        if groups[b].cover == nil { groups[b].cover = src.cover }
        // Groups inside the old one now sit inside the joined one (never inside themselves).
        for i in groups.indices where groups[i].parent == from && !groups[i].removed {
            groups[i].parent = groups[i].id == into ? src.parent : into
            groups[i].changed = now
        }
        if groups[b].parent == from { groups[b].parent = src.parent }
        groups[b].changed = now
        groups[a].removed = true; groups[a].files = []; groups[a].changed = now
        // 0.8: the mark that stays remembers where the group went, so a link to it still opens the right one (findGroup).
        // `cover` has been in the file since 0.3 and nothing reads it on a removed group, so the format stays 5 and a Mac
        // with 0.7 keeps it when it saves. A group's id is never a file's id, so it cannot be taken for a cover picture.
        groups[a].cover = into
        webLinksJoined(from: from, into: into, now: now)
        return true
    }
}

// MARK: - 5 Due items in the Mac's Calendar app

/// One all-day item for the Mac's Calendar app.
public struct CalendarItem: Equatable {
    /// "file:<id>" or "group:<id>": the same item keeps its key, so it is changed, not made twice.
    public let key: String
    public let title: String
    public let day: Date
    /// The path or the group's name, put in the item's notes.
    public let detail: String
}

extension Library {
    /// Every due file and group that is not done, as Calendar items on their (next) due day.
    public func calendarItems() -> [CalendarItem] {
        var out: [CalendarItem] = []
        for f in dueFiles { out.append(CalendarItem(key: "file:\(f.id.uuidString)", title: "Due: \(f.name)", day: f.due!, detail: f.path)) }
        for g in dueGroups {
            out.append(CalendarItem(key: "group:\(g.id.uuidString)", title: "Due: \(g.name)", day: g.due!,
                                    detail: Checklist.summary(g.note).map { "Group · \($0)" } ?? "Group"))
        }
        return out
    }
}

// MARK: - 6 Name-word → tag rules

/// A word in a file's name gives it a tag (e.g. "Rechnung" → Invoice), for files that arrive from `since` on.
public struct NameRule: Codable, Identifiable, Equatable {
    public var id: UUID
    public var word: String
    public var tag: String
    public var since: Date
    public var changed: Date
    public var removed: Bool

    public init(id: UUID = UUID(), word: String, tag: String, since: Date = Date(), changed: Date = Date(), removed: Bool = false) {
        self.id = id; self.word = word; self.tag = tag; self.since = since; self.changed = changed; self.removed = removed
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        word = (try? c.decode(String.self, forKey: .word)) ?? ""
        tag = (try? c.decode(String.self, forKey: .tag)) ?? ""
        since = (try? c.decode(Date.self, forKey: .since)) ?? Date()
        changed = (try? c.decode(Date.self, forKey: .changed)) ?? .distantPast
        removed = (try? c.decode(Bool.self, forKey: .removed)) ?? false
    }

    /// The word is in the name (not the ending), any capitals: "rechnung" matches "2026 RECHNUNG Telekom.pdf".
    public func matches(name: String) -> Bool {
        let w = word.trimmingCharacters(in: .whitespaces)
        guard !removed, !w.isEmpty, !tag.isEmpty else { return false }
        let stem = Renamer.split(name).stem
        return stem.range(of: w, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    /// Whether a file of this name, added at this time, gets the tag now.
    public func applies(toName name: String, added: Date?) -> Bool {
        guard let added, added >= since else { return false }
        return matches(name: name)
    }
}

extension Library {
    public var liveNameRules: [NameRule] {
        nameRules.filter { !$0.removed }.sorted { $0.word.localizedCaseInsensitiveCompare($1.word) == .orderedAscending }
    }

    @discardableResult
    public mutating func addNameRule(word: String, tag: String, since: Date = Date(), now: Date = Date()) -> NameRule {
        let r = NameRule(word: word.trimmingCharacters(in: .whitespaces), tag: tag, since: since, changed: now)
        nameRules.append(r)
        return r
    }

    public mutating func removeNameRule(id: UUID, now: Date = Date()) {
        guard let i = nameRules.firstIndex(where: { $0.id == id }) else { return }
        nameRules[i].removed = true; nameRules[i].changed = now
    }

    /// The tags the name rules give a file of this name (no tag twice).
    public func nameRuleTags(for name: String, added: Date?) -> [String] {
        var out: [String] = []
        for r in liveNameRules where r.applies(toName: name, added: added) && !out.contains(where: { $0.lowercased() == r.tag.lowercased() }) {
            out.append(r.tag)
        }
        return out
    }
}

// MARK: - 7 / 9 Taking a tag off, pasting tags

extension TagWork {
    /// The tags without `tag` (any capitals). nil when it was not there (nothing to write).
    public static func removing(_ tag: String, from tags: [String]) -> [String]? {
        let low = tag.lowercased()
        guard tags.contains(where: { $0.lowercased() == low }) else { return nil }
        return tags.filter { $0.lowercased() != low }
    }

    /// Pasted tags added to a file's own (its own come first, none twice). nil when nothing is new.
    public static func pasting(_ copied: [String], onto tags: [String]) -> [String]? {
        var out = tags
        for t in copied where !out.contains(where: { $0.lowercased() == t.lowercased() }) { out.append(t) }
        return out.count == tags.count ? nil : out
    }
}

// MARK: - 8 Tags inside tags

/// "2026 sits inside Taxes". Finder's tags stay flat; only the Tags page folds them.
public struct TagNest: Codable, Identifiable, Equatable {
    public var id: UUID
    public var tag: String
    public var parent: String
    public var changed: Date
    public var removed: Bool

    public init(id: UUID = UUID(), tag: String, parent: String, changed: Date = Date(), removed: Bool = false) {
        self.id = id; self.tag = tag; self.parent = parent; self.changed = changed; self.removed = removed
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        tag = (try? c.decode(String.self, forKey: .tag)) ?? ""
        parent = (try? c.decode(String.self, forKey: .parent)) ?? ""
        changed = (try? c.decode(Date.self, forKey: .changed)) ?? .distantPast
        removed = (try? c.decode(Bool.self, forKey: .removed)) ?? false
    }
}

/// One line of the folded tag list.
public struct TagNode: Equatable, Identifiable {
    public var id: String { name }
    public let name: String
    public let depth: Int
    public let hasChildren: Bool
}

extension Library {
    /// The tag a tag sits inside (nil = at the top). The newest choice counts.
    public func parentTag(of tag: String) -> String? {
        let low = tag.lowercased()
        return tagNests.filter { !$0.removed && $0.tag.lowercased() == low }.max { $0.changed < $1.changed }?.parent
    }

    /// Whether `tag` may sit inside `parent`: never inside itself or inside a tag that sits inside it.
    public func canNestTag(_ tag: String, under parent: String?) -> Bool {
        guard let parent else { return true }
        var p: String? = parent
        var steps = 0
        while let cur = p, steps < 100 {
            if cur.lowercased() == tag.lowercased() { return false }
            p = parentTag(of: cur); steps += 1
        }
        return true
    }

    /// Puts a tag inside another (nil = back to the top). Says false when it would go inside itself.
    @discardableResult
    public mutating func setParentTag(_ parent: String?, of tag: String, now: Date = Date()) -> Bool {
        guard canNestTag(tag, under: parent) else { return false }
        let low = tag.lowercased()
        for i in tagNests.indices where !tagNests[i].removed && tagNests[i].tag.lowercased() == low {
            tagNests[i].removed = true; tagNests[i].changed = now
        }
        if let parent, !parent.isEmpty { tagNests.append(TagNest(tag: tag, parent: parent, changed: now)) }
        return true
    }

    /// A tag was renamed or joined into another: where it sits, and what sits inside it, follow.
    public mutating func tagNestsRenamed(from old: String, to new: String, now: Date = Date()) {
        let low = old.lowercased()
        for i in tagNests.indices where !tagNests[i].removed {
            if tagNests[i].tag.lowercased() == low { tagNests[i].tag = new; tagNests[i].changed = now }
            if tagNests[i].parent.lowercased() == low { tagNests[i].parent = new; tagNests[i].changed = now }
            if tagNests[i].tag.lowercased() == tagNests[i].parent.lowercased() { tagNests[i].removed = true; tagNests[i].changed = now }
        }
        // A join can close a loop (C inside A, B inside C, A joined into B): the joined tag goes back to the top.
        if let p = parentTag(of: new), !canNestTag(new, under: p) || p.lowercased() == new.lowercased() {
            for i in tagNests.indices where !tagNests[i].removed && tagNests[i].tag.lowercased() == new.lowercased() {
                tagNests[i].removed = true; tagNests[i].changed = now
            }
        }
    }

    /// The tags as a folded tree: each tag below the one it sits inside, by name. Tags in `open` show what is
    /// inside them; the others are folded. A tag whose parent is not among `names` shows at the top.
    public func tagTree(_ names: [String], open: Set<String>) -> [TagNode] {
        let byLow = Dictionary(names.map { ($0.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
        var kids: [String: [String]] = [:]
        var top: [String] = []
        for n in names {
            if let p = parentTag(of: n), let parent = byLow[p.lowercased()], parent.lowercased() != n.lowercased() {
                kids[parent.lowercased(), default: []].append(n)
            } else { top.append(n) }
        }
        let openLow = Set(open.map { $0.lowercased() })
        var out: [TagNode] = []
        var seen = Set<String>()
        func walk(_ list: [String], _ depth: Int) {
            for n in list.sorted(by: { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }) where seen.insert(n.lowercased()).inserted {
                let inside = kids[n.lowercased()] ?? []
                out.append(TagNode(name: n, depth: depth, hasChildren: !inside.isEmpty))
                if openLow.contains(n.lowercased()) { walk(inside, depth + 1) }
            }
        }
        walk(top, 0)
        // Tags caught in a loop (two Macs nested them inside each other) are never reached from the top: show them there.
        let topLow = Set(top.map { $0.lowercased() })
        func reachesTop(_ n: String) -> Bool {
            var cur = n.lowercased(), steps = 0
            while steps < 100 {
                if topLow.contains(cur) { return true }
                guard let p = parentTag(of: cur), let parent = byLow[p.lowercased()] else { return true }
                cur = parent.lowercased(); steps += 1
                if cur == n.lowercased() { return false }
            }
            return false
        }
        let loose = names.filter { !seen.contains($0.lowercased()) && !reachesTop($0) }
        if !loose.isEmpty { walk(loose, 0) }
        return out
    }
}

// MARK: - 10 Put-away rules

/// A word in a file's name sends it from the Inbox to a folder by itself (e.g. "Kontoauszug" → Bank/Statements).
public struct PutAwayRule: Codable, Identifiable, Equatable {
    public var id: UUID
    public var word: String
    /// The folder inside iCloud Drive.
    public var folder: String
    public var changed: Date
    public var removed: Bool

    public init(id: UUID = UUID(), word: String, folder: String, changed: Date = Date(), removed: Bool = false) {
        self.id = id; self.word = word; self.folder = folder; self.changed = changed; self.removed = removed
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        word = (try? c.decode(String.self, forKey: .word)) ?? ""
        folder = (try? c.decode(String.self, forKey: .folder)) ?? ""
        changed = (try? c.decode(Date.self, forKey: .changed)) ?? .distantPast
        removed = (try? c.decode(Bool.self, forKey: .removed)) ?? false
    }

    public func matches(name: String) -> Bool {
        let w = word.trimmingCharacters(in: .whitespaces)
        guard !removed, !w.isEmpty, Rules.isSafePath(folder) else { return false }
        return Renamer.split(name).stem.range(of: w, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }
}

extension Library {
    public var livePutAwayRules: [PutAwayRule] {
        putAwayRules.filter { !$0.removed }.sorted { $0.word.localizedCaseInsensitiveCompare($1.word) == .orderedAscending }
    }

    /// The folder a file of this name goes to; the longest matching word wins (more exact), then by word.
    public func putAwayFolder(for name: String) -> String? {
        livePutAwayRules.filter { $0.matches(name: name) }
            .sorted { ($0.word.count, $1.word) > ($1.word.count, $0.word) }.first?.folder
    }

    @discardableResult
    public mutating func addPutAwayRule(word: String, folder: String, now: Date = Date()) -> PutAwayRule {
        let r = PutAwayRule(word: word.trimmingCharacters(in: .whitespaces), folder: folder, changed: now)
        putAwayRules.append(r)
        return r
    }

    public mutating func removePutAwayRule(id: UUID, now: Date = Date()) {
        guard let i = putAwayRules.firstIndex(where: { $0.id == id }) else { return }
        putAwayRules[i].removed = true; putAwayRules[i].changed = now
    }
}

// MARK: - 12 Naming a scanned paper

public enum ScanName {
    /// "2026-12-16 Telekom Invoice.pdf" from the date, from whom and what. Slashes and colons become dashes;
    /// empty parts are left out; the ending is kept.
    public static func make(date: Date, from: String, what: String, ending: String, calendar: Calendar = .current) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.calendar = calendar
        f.timeZone = calendar.timeZone; f.dateFormat = "yyyy-MM-dd"
        func clean(_ s: String) -> String {
            s.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
                .components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        }
        let parts = [f.string(from: date), clean(from), clean(what)].filter { !$0.isEmpty }
        let end = ending.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return parts.joined(separator: " ") + (end.isEmpty ? "" : "." + end.lowercased())
    }
}

// MARK: - 14 People from Contacts

extension Library {
    /// Files linked to a person (by the Contacts card's id), by name.
    public func files(ofPerson contactID: String) -> [FileRecord] {
        files.filter { r in !r.removed && r.links.contains { $0.kind == .person && $0.target == contactID } }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Every person with linked files: card id, the name last written, how many files. By name.
    public func people() -> [(id: String, name: String, count: Int)] {
        var names: [String: String] = [:], counts: [String: Int] = [:]
        for r in files where !r.removed {
            for l in r.links where l.kind == .person && !l.target.isEmpty {
                if !l.title.isEmpty { names[l.target] = l.title }
                counts[l.target, default: 0] += 1
            }
        }
        return counts.map { (id: $0.key, name: names[$0.key] ?? "Someone", count: $0.value) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

// MARK: - 15 Everything in one readable file

public enum Export {
    static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    /// One web page with every group (files, note, due date), every tag (its files) and every file's note and links.
    /// Opens in any browser; nothing in it is needed by the app. `tags` = the tags of each path.
    public static func html(_ lib: Library, tags: [String: [String]], now: Date = Date(), calendar: Calendar = .current) -> String {
        let day = DateFormatter(); day.locale = Locale(identifier: "en_GB"); day.calendar = calendar
        day.timeZone = calendar.timeZone; day.dateFormat = "d MMM yyyy"
        var h = """
        <!DOCTYPE html><html><head><meta charset="utf-8"><title>AMS File Mate – everything</title>
        <style>body{font:14px -apple-system,sans-serif;max-width:820px;margin:24px auto;padding:0 16px;color:#222}
        h1{font-size:22px}h2{font-size:18px;margin-top:28px;border-bottom:1px solid #ddd}h3{font-size:15px;margin:16px 0 4px}
        .n{white-space:pre-wrap;background:#f6f6f6;padding:6px 8px;border-radius:6px}.s{color:#777}ul{margin:4px 0}</style></head><body>
        <h1>AMS File Mate – everything</h1><p class="s">Saved \(esc(day.string(from: now))). Groups, tags, notes and links; the files themselves stay where they are.</p>

        """
        h += "<h2>Groups (\(lib.liveGroups.count))</h2>\n"
        for g in lib.liveGroups {
            var line = "<h3>\(esc(g.name))</h3>"
            var facts: [String] = []
            if g.archived { facts.append("archived") }
            if let p = g.parent, let pg = lib.groups.first(where: { $0.id == p && !$0.removed }) { facts.append("inside \(esc(pg.name))") }
            if let d = g.due { facts.append("due \(esc(day.string(from: d)))" + (g.repeats == .never ? "" : ", \(esc(g.repeats.word.lowercased()))")) }
            if !facts.isEmpty { line += "<p class=\"s\">\(facts.joined(separator: " · "))</p>" }
            if g.hasNoteText { line += "<div class=\"n\">\(esc(g.note))</div>" }
            let paths = lib.paths(of: g)
            line += paths.isEmpty ? "<p class=\"s\">No files.</p>" : "<ul>" + paths.map { "<li>\(esc($0))</li>" }.joined() + "</ul>"
            h += line + "\n"
        }
        var byTag: [String: [String]] = [:]
        for (path, ts) in tags { for t in ts { byTag[t, default: []].append(path) } }
        h += "<h2>Tags (\(byTag.count))</h2>\n"
        for t in byTag.keys.sorted(by: { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }) {
            let inside = lib.parentTag(of: t).map { " <span class=\"s\">inside \(esc($0))</span>" } ?? ""
            h += "<h3>\(esc(t))\(inside)</h3><ul>" + byTag[t]!.sorted().map { "<li>\(esc($0))</li>" }.joined() + "</ul>\n"
        }
        // 0.6: saved web links, with their groups, tags and note.
        let web = lib.liveWebLinks
        if !web.isEmpty {
            h += "<h2>Web links (\(web.count))</h2>\n"
            for l in web {
                h += "<h3>\(esc(l.shownTitle))</h3><p><a href=\"\(esc(l.url))\">\(esc(l.url))</a></p>"
                var facts: [String] = []
                let gs = lib.groups(of: l).map(\.name)
                if !gs.isEmpty { facts.append((gs.count == 1 ? "group " : "groups ") + gs.map(esc).joined(separator: ", ")) }
                if !l.tags.isEmpty { facts.append((l.tags.count == 1 ? "tag " : "tags ") + l.tags.map(esc).joined(separator: ", ")) }
                if !facts.isEmpty { h += "<p class=\"s\">\(facts.joined(separator: " · "))</p>" }
                if l.hasNote { h += "<div class=\"n\">\(esc(l.note))</div>" }
                h += "\n"
            }
        }
        let noted = lib.files.filter { !$0.removed && ($0.hasNote || !$0.links.isEmpty || $0.due != nil) }
            .sorted { $0.path.localizedCaseInsensitiveCompare($1.path) == .orderedAscending }
        h += "<h2>Notes and links (\(noted.count) files)</h2>\n"
        for r in noted {
            h += "<h3>\(esc(r.path))</h3>"
            if let d = r.due { h += "<p class=\"s\">due \(esc(day.string(from: d)))</p>" }
            if r.hasNote { h += "<div class=\"n\">\(esc(r.note))</div>" }
            if !r.links.isEmpty {
                h += "<ul>" + r.links.map { l in
                    let what = l.kind == .person ? "Person" : l.kind == .web ? "Web" : l.kind == .app ? "App" : l.kind == .folder ? "Folder" : "File"
                    let target = l.kind == .person ? "" : " – " + esc(l.target)
                    return "<li>\(what): \(esc(l.title.isEmpty ? l.target : l.title))\(target)</li>"
                }.joined() + "</ul>"
            }
            h += "\n"
        }
        return h + "</body></html>\n"
    }

    public static func fileName(now: Date = Date()) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        return "AMS File Mate everything \(f.string(from: now)).html"
    }
}

extension FileGroup {
    var hasNoteText: Bool { !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

// MARK: - 17 History

/// What the app did to files, kept on this Mac for 90 days.
public struct HistoryEntry: Codable, Equatable, Identifiable {
    public enum Kind: String, Codable, CaseIterable { case tagged, untagged, moved, renamed, removed, putAway, grouped, noted }
    public var id: UUID
    public var when: Date
    public var kind: Kind
    /// In plain words: "Tagged Invoice", "Moved to Bank", "Renamed from Scan 3.pdf".
    public var words: String
    /// The paths it was about (after the change).
    public var paths: [String]

    public init(id: UUID = UUID(), when: Date = Date(), kind: Kind, words: String, paths: [String]) {
        self.id = id; self.when = when; self.kind = kind; self.words = words; self.paths = paths
    }
}

public struct HistoryLog: Codable, Equatable {
    public var entries: [HistoryEntry] = []
    public init(entries: [HistoryEntry] = []) { self.entries = entries }

    public static let keepDays = 90
    public static let keepMost = 3000

    /// Adds a step (newest last); steps older than 90 days, and the oldest past 3,000, go. A step about no file is not kept.
    public mutating func add(_ e: HistoryEntry, now: Date = Date()) {
        guard !e.paths.isEmpty else { return }
        entries.append(e)
        let cut = now.addingTimeInterval(-Double(Self.keepDays) * 86_400)
        entries.removeAll { $0.when < cut }
        if entries.count > Self.keepMost { entries.removeFirst(entries.count - Self.keepMost) }
    }

    /// Day by day, newest day first; inside a day newest first.
    public func days(calendar: Calendar = .current) -> [(day: Date, entries: [HistoryEntry])] {
        let by = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.when) }
        return by.keys.sorted(by: >).map { d in (day: d, entries: by[d]!.sorted { $0.when > $1.when }) }
    }
}

// MARK: - 19 Folder colour and symbol

public struct FolderLook: Codable, Identifiable, Equatable {
    public var id: UUID
    public var path: String
    public var colour: String
    public var symbol: String
    public var changed: Date
    public var removed: Bool

    public init(id: UUID = UUID(), path: String, colour: String, symbol: String, changed: Date = Date(), removed: Bool = false) {
        self.id = id; self.path = path; self.colour = colour; self.symbol = symbol; self.changed = changed; self.removed = removed
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        path = (try? c.decode(String.self, forKey: .path)) ?? ""
        colour = (try? c.decode(String.self, forKey: .colour)) ?? "blue"
        symbol = (try? c.decode(String.self, forKey: .symbol)) ?? "folder.fill"
        changed = (try? c.decode(Date.self, forKey: .changed)) ?? .distantPast
        removed = (try? c.decode(Bool.self, forKey: .removed)) ?? false
    }
}

extension Library {
    /// A folder's own colour and symbol (nil = the plain folder). The newest choice counts.
    public func look(ofFolder path: String) -> FolderLook? {
        folderLooks.filter { !$0.removed && $0.path == path }.max { $0.changed < $1.changed }
    }

    /// Gives a folder its own colour and symbol; nil takes it off.
    public mutating func setLook(colour: String?, symbol: String?, folder path: String, now: Date = Date()) {
        for i in folderLooks.indices where !folderLooks[i].removed && folderLooks[i].path == path {
            folderLooks[i].removed = true; folderLooks[i].changed = now
        }
        guard let colour, let symbol, Rules.isSafePath(path) else { return }
        folderLooks.append(FolderLook(path: path, colour: colour, symbol: symbol, changed: now))
    }
}

// MARK: - 20 When the other Mac last saved

/// One Mac's last save of the library.
public struct MacSave: Codable, Identifiable, Equatable {
    /// Made once per Mac and kept on it.
    public var id: UUID
    public var name: String
    public var changed: Date

    public init(id: UUID, name: String, changed: Date) { self.id = id; self.name = name; self.changed = changed }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decode(String.self, forKey: .name)) ?? "A Mac"
        changed = (try? c.decode(Date.self, forKey: .changed)) ?? .distantPast
    }
}

extension Library {
    /// Notes that this Mac saved now.
    public mutating func stampSave(mac id: UUID, name: String, now: Date = Date()) {
        if let i = saves.firstIndex(where: { $0.id == id }) { saves[i].name = name; saves[i].changed = now }
        else { saves.append(MacSave(id: id, name: name, changed: now)) }
    }

    /// The other Macs, last saved first.
    public func otherMacs(than id: UUID) -> [MacSave] {
        saves.filter { $0.id != id }.sorted { $0.changed > $1.changed }
    }
}

extension GroupTemplate: Joinable {}
extension NameRule: Joinable {}
extension TagNest: Joinable {}
extension PutAwayRule: Joinable {}
extension FolderLook: Joinable {}
extension MacSave: Joinable {}

// MARK: - Following paths that move (0.5 parts)

extension Library {
    /// Folder looks and put-away rules follow a renamed or moved folder.
    mutating func pathChanged05(from old: String, to new: String, now: Date) {
        func moved(_ path: String) -> String? {
            if path == old { return new }
            if path.hasPrefix(old + "/") { return new + path.dropFirst(old.count) }
            return nil
        }
        for i in folderLooks.indices where !folderLooks[i].removed {
            if let p = moved(folderLooks[i].path) { folderLooks[i].path = p; folderLooks[i].changed = now }
        }
        for i in putAwayRules.indices where !putAwayRules[i].removed {
            if let p = moved(putAwayRules[i].folder) { putAwayRules[i].folder = p; putAwayRules[i].changed = now }
        }
    }

    /// A folder went to the Trash: its look goes (put-away rules to it stay and show as missing).
    mutating func pathRemoved05(_ path: String, now: Date) {
        for i in folderLooks.indices where !folderLooks[i].removed && (folderLooks[i].path == path || folderLooks[i].path.hasPrefix(path + "/")) {
            folderLooks[i].removed = true; folderLooks[i].changed = now
        }
    }
}
