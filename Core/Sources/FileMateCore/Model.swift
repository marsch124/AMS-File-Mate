import Foundation

// What AMS File Mate keeps of its own. The files themselves stay where they are in iCloud Drive;
// this is only the layer on top: groups, notes and links. Tags are Apple's own and live on the files.

/// A link from a file to something else.
public struct FileLink: Codable, Identifiable, Equatable, Hashable {
    /// 0.5: person = a card in Contacts (target = the card's id, title = the name).
    public enum Kind: String, Codable { case file, folder, web, app, person }
    public var id: UUID
    public var kind: Kind
    /// For file and folder: the path inside iCloud Drive. For web and app: the whole address.
    public var target: String
    public var title: String

    public init(id: UUID = UUID(), kind: Kind, target: String, title: String) {
        self.id = id; self.kind = kind; self.target = target; self.title = title
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        kind = (try? c.decode(Kind.self, forKey: .kind)) ?? .web
        target = (try? c.decode(String.self, forKey: .target)) ?? ""
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
    }
}

/// What the app knows about one file or folder. `path` is inside iCloud Drive, without a leading slash.
public struct FileRecord: Codable, Identifiable, Equatable {
    public var id: UUID
    public var path: String
    public var note: String
    public var links: [FileLink]
    /// When it was last opened or changed in the app (for Recent files).
    public var lastUsed: Date?
    /// When the record itself last changed (the newer one wins when two Macs disagree).
    public var changed: Date
    /// The file went to the Trash in the app. The record stays as a mark, so another Mac does not bring it back.
    public var removed: Bool
    /// 0.3: pinned on the start page (when it was pinned; the first pinned shows first).
    public var pinned: Date?
    /// 0.3: a due date; a reminder comes at 9 in the morning of that day.
    public var due: Date?
    /// 0.4: the due date comes back every month or every year.
    public var repeats: Repeat
    /// 0.4: the date he picked; a repeating date is counted from it, so 31 Jan → 28 Feb → 31 Mar (not 28 Mar).
    public var repeatFrom: Date?
    /// 0.5: a reminder this many days before the due date too (0 = only on the day).
    public var remindDaysBefore: Int

    public init(id: UUID = UUID(), path: String, note: String = "", links: [FileLink] = [],
                lastUsed: Date? = nil, changed: Date = Date(), removed: Bool = false, pinned: Date? = nil, due: Date? = nil,
                repeats: Repeat = .never) {
        self.id = id; self.path = path; self.note = note; self.links = links
        self.lastUsed = lastUsed; self.changed = changed; self.removed = removed
        self.pinned = pinned; self.due = due; self.repeats = repeats; self.remindDaysBefore = 0
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        path = (try? c.decode(String.self, forKey: .path)) ?? ""
        note = (try? c.decode(String.self, forKey: .note)) ?? ""
        links = (try? c.decode([FileLink].self, forKey: .links)) ?? []
        lastUsed = try? c.decode(Date.self, forKey: .lastUsed)
        changed = (try? c.decode(Date.self, forKey: .changed)) ?? .distantPast
        removed = (try? c.decode(Bool.self, forKey: .removed)) ?? false
        pinned = try? c.decode(Date.self, forKey: .pinned)
        due = try? c.decode(Date.self, forKey: .due)
        repeats = (try? c.decode(Repeat.self, forKey: .repeats)) ?? .never
        repeatFrom = try? c.decode(Date.self, forKey: .repeatFrom)
        remindDaysBefore = (try? c.decode(Int.self, forKey: .remindDaysBefore)) ?? 0
    }

    public var name: String { (path as NSString).lastPathComponent }
    public var hasNote: Bool { !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

/// A list of files from any folders. Nothing is moved; the group only remembers which files belong to it.
public struct FileGroup: Codable, Identifiable, Equatable {
    public var id: UUID
    public var name: String
    /// A colour name of the app's palette.
    public var colour: String
    /// An SF Symbol name.
    public var symbol: String
    /// Record ids, in the order they were added.
    public var files: [UUID]
    public var changed: Date
    /// A removed group stays in the file as a mark, so another Mac does not bring it back.
    public var removed: Bool
    /// 0.3: the group this one sits inside (nil = at the top).
    public var parent: UUID?
    /// 0.3: a finished group: kept, but out of the way.
    public var archived: Bool
    /// 0.3: a note on the whole group.
    public var note: String
    /// 0.3: the record of the file whose picture is the group's cover (nil = its symbol).
    public var cover: UUID?
    /// 0.3.1: a due date for the whole group; it shows under Due soon until every tick box of its note is ticked.
    public var due: Date?
    /// 0.4: the due date comes back every month or every year (the tick boxes start again).
    public var repeats: Repeat
    /// 0.4: the date he picked; a repeating date is counted from it (see FileRecord).
    public var repeatFrom: Date?
    /// 0.5: a reminder this many days before the due date too (0 = only on the day).
    public var remindDaysBefore: Int

    public init(id: UUID = UUID(), name: String, colour: String = "violet", symbol: String = "square.stack.3d.up",
                files: [UUID] = [], changed: Date = Date(), removed: Bool = false,
                parent: UUID? = nil, archived: Bool = false, note: String = "", cover: UUID? = nil, due: Date? = nil,
                repeats: Repeat = .never) {
        self.id = id; self.name = name; self.colour = colour; self.symbol = symbol
        self.files = files; self.changed = changed; self.removed = removed
        self.parent = parent; self.archived = archived; self.note = note; self.cover = cover; self.due = due
        self.repeats = repeats; self.remindDaysBefore = 0
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        name = (try? c.decode(String.self, forKey: .name)) ?? "Group"
        colour = (try? c.decode(String.self, forKey: .colour)) ?? "violet"
        symbol = (try? c.decode(String.self, forKey: .symbol)) ?? "square.stack.3d.up"
        files = (try? c.decode([UUID].self, forKey: .files)) ?? []
        changed = (try? c.decode(Date.self, forKey: .changed)) ?? .distantPast
        removed = (try? c.decode(Bool.self, forKey: .removed)) ?? false
        parent = try? c.decode(UUID.self, forKey: .parent)
        archived = (try? c.decode(Bool.self, forKey: .archived)) ?? false
        note = (try? c.decode(String.self, forKey: .note)) ?? ""
        cover = try? c.decode(UUID.self, forKey: .cover)
        due = try? c.decode(Date.self, forKey: .due)
        repeats = (try? c.decode(Repeat.self, forKey: .repeats)) ?? .never
        repeatFrom = try? c.decode(Date.self, forKey: .repeatFrom)
        remindDaysBefore = (try? c.decode(Int.self, forKey: .remindDaysBefore)) ?? 0
    }
}

/// Everything the app keeps, in one file.
public struct Library: Codable, Equatable {
    /// 2 since 0.3 (pins, due dates, group notes, groups inside groups, saved searches, tag rules):
    /// a 0.2 app reads a format-2 file as "newer" and never writes over the new parts.
    /// 3 since 0.4 (repeating due dates, tag sets, note templates, favourite folders): a 0.3 app would drop
    /// these when it saves, so it reads a format-3 file as "newer" and never writes over it.
    /// 4 since 0.5 (group templates, early reminders, name rules, tags inside tags, put-away rules, people links,
    /// folder looks, Mac saves): a 0.4 app would drop these when it saves, so it reads a format-4 file as "newer".
    /// 5 since 0.6 (web links): a 0.5 app would drop them when it saves, so it reads a format-5 file as "newer".
    public static let currentFormat = 5
    public var format: Int
    public var files: [FileRecord]
    public var groups: [FileGroup]
    public var searches: [SavedSearch]
    public var rules: [TagRule]
    /// 0.4
    public var tagSets: [TagSet]
    public var templates: [NoteTemplate]
    public var folderPins: [FolderPin]
    /// 0.5
    public var groupTemplates: [GroupTemplate] = []
    public var nameRules: [NameRule] = []
    public var tagNests: [TagNest] = []
    public var putAwayRules: [PutAwayRule] = []
    public var folderLooks: [FolderLook] = []
    public var saves: [MacSave] = []
    /// 0.6: saved web links (in groups and under tags, next to the files).
    public var webLinks: [WebLink] = []

    public init(format: Int = Library.currentFormat, files: [FileRecord] = [], groups: [FileGroup] = [],
                searches: [SavedSearch] = [], rules: [TagRule] = [], tagSets: [TagSet] = [], templates: [NoteTemplate] = [],
                folderPins: [FolderPin] = []) {
        self.format = format; self.files = files; self.groups = groups; self.searches = searches; self.rules = rules
        self.tagSets = tagSets; self.templates = templates; self.folderPins = folderPins
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = (try? c.decode(Int.self, forKey: .format)) ?? 1
        // A record without a proper path would point at iCloud Drive itself: never keep one.
        files = ((try? c.decode([FileRecord].self, forKey: .files)) ?? []).filter { Rules.isSafePath($0.path) }
        groups = (try? c.decode([FileGroup].self, forKey: .groups)) ?? []
        searches = (try? c.decode([SavedSearch].self, forKey: .searches)) ?? []
        rules = (try? c.decode([TagRule].self, forKey: .rules)) ?? []
        tagSets = (try? c.decode([TagSet].self, forKey: .tagSets)) ?? []
        templates = (try? c.decode([NoteTemplate].self, forKey: .templates)) ?? []
        folderPins = ((try? c.decode([FolderPin].self, forKey: .folderPins)) ?? []).filter { Rules.isSafePath($0.path) }
        groupTemplates = (try? c.decode([GroupTemplate].self, forKey: .groupTemplates)) ?? []
        nameRules = (try? c.decode([NameRule].self, forKey: .nameRules)) ?? []
        tagNests = (try? c.decode([TagNest].self, forKey: .tagNests)) ?? []
        putAwayRules = (try? c.decode([PutAwayRule].self, forKey: .putAwayRules)) ?? []
        folderLooks = ((try? c.decode([FolderLook].self, forKey: .folderLooks)) ?? []).filter { Rules.isSafePath($0.path) }
        saves = (try? c.decode([MacSave].self, forKey: .saves)) ?? []
        // Only real web addresses are kept: a link is opened from here, so nothing else may ever sit in the list.
        webLinks = ((try? c.decode([WebLink].self, forKey: .webLinks)) ?? []).filter { $0.removed || WebLinks.url(from: $0.url) != nil }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        // Written as the current format: what this app writes has every 0.3 part.
        try c.encode(max(format, Library.currentFormat), forKey: .format)
        try c.encode(files, forKey: .files)
        try c.encode(groups, forKey: .groups)
        try c.encode(searches, forKey: .searches)
        try c.encode(rules, forKey: .rules)
        try c.encode(tagSets, forKey: .tagSets)
        try c.encode(templates, forKey: .templates)
        try c.encode(folderPins, forKey: .folderPins)
        try c.encode(groupTemplates, forKey: .groupTemplates)
        try c.encode(nameRules, forKey: .nameRules)
        try c.encode(tagNests, forKey: .tagNests)
        try c.encode(putAwayRules, forKey: .putAwayRules)
        try c.encode(folderLooks, forKey: .folderLooks)
        try c.encode(saves, forKey: .saves)
        try c.encode(webLinks, forKey: .webLinks)
    }

    // MARK: Reading

    /// The groups to show: not removed, by name (archived ones included).
    public var liveGroups: [FileGroup] {
        groups.filter { !$0.removed }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// The groups in use: not removed, not archived, by name.
    public var activeGroups: [FileGroup] { liveGroups.filter { !$0.archived } }

    public func record(forPath path: String) -> FileRecord? {
        files.first { $0.path == path && !$0.removed }
    }

    public func record(id: UUID) -> FileRecord? {
        files.first { $0.id == id && !$0.removed }
    }

    public func groups(ofPath path: String) -> [FileGroup] {
        guard let id = record(forPath: path)?.id else { return [] }
        return liveGroups.filter { $0.files.contains(id) }
    }

    /// The paths of a group's files, in the order they were added.
    public func paths(of group: FileGroup) -> [String] {
        group.files.compactMap { record(id: $0)?.path }
    }

    /// The files last used in the app, newest first.
    public func recent(limit: Int) -> [FileRecord] {
        Array(files.filter { $0.lastUsed != nil && !$0.removed }.sorted { $0.lastUsed! > $1.lastUsed! }.prefix(limit))
    }

    // MARK: Changing

    /// The record of a path; made if there is none yet. Returns its place in `files`.
    @discardableResult
    public mutating func ensureRecord(forPath path: String, now: Date = Date()) -> Int {
        if let i = files.firstIndex(where: { $0.path == path && !$0.removed }) { return i }
        if let i = files.firstIndex(where: { $0.path == path }) {
            files[i].removed = false; files[i].changed = now
            return i
        }
        files.append(FileRecord(path: path, changed: now))
        return files.count - 1
    }

    /// Marks a file as just used, so it shows on top of Recent files.
    public mutating func touch(path: String, now: Date = Date()) {
        let i = ensureRecord(forPath: path, now: now)
        files[i].lastUsed = now
        files[i].changed = now
    }

    public mutating func setNote(_ note: String, links: [FileLink], forPath path: String, now: Date = Date()) {
        let i = ensureRecord(forPath: path, now: now)
        files[i].note = note
        files[i].links = links
        files[i].lastUsed = now
        files[i].changed = now
    }

    /// Puts a file in a group or takes it out. Says false when the group is not there.
    @discardableResult
    public mutating func setMember(path: String, of groupID: UUID, member: Bool, now: Date = Date()) -> Bool {
        guard let g = groups.firstIndex(where: { $0.id == groupID && !$0.removed }) else { return false }
        let id = files[ensureRecord(forPath: path, now: now)].id
        let has = groups[g].files.contains(id)
        if member && !has { groups[g].files.append(id) }
        if !member && has { groups[g].files.removeAll { $0 == id } }
        if member != has { groups[g].changed = now }
        return true
    }

    @discardableResult
    public mutating func addGroup(name: String, colour: String, symbol: String, now: Date = Date()) -> FileGroup {
        let group = FileGroup(name: name, colour: colour, symbol: symbol, changed: now)
        groups.append(group)
        return group
    }

    public mutating func updateGroup(id: UUID, name: String, colour: String, symbol: String, now: Date = Date()) {
        guard let g = groups.firstIndex(where: { $0.id == id }) else { return }
        groups[g].name = name; groups[g].colour = colour; groups[g].symbol = symbol; groups[g].changed = now
    }

    /// Removes a group. Its files are not touched.
    public mutating func removeGroup(id: UUID, now: Date = Date()) {
        guard let g = groups.firstIndex(where: { $0.id == id }) else { return }
        groups[g].removed = true; groups[g].files = []; groups[g].changed = now
    }

    /// A file or folder was renamed or moved: its record, everything inside a moved folder,
    /// and every link that points there follow along.
    public mutating func pathChanged(from old: String, to new: String, now: Date = Date()) {
        guard old != new, !old.isEmpty else { return }
        func moved(_ path: String) -> String? {
            if path == old { return new }
            if path.hasPrefix(old + "/") { return new + path.dropFirst(old.count) }
            return nil
        }
        // An old mark for the new place would be a second record of the same path.
        files.removeAll { $0.removed && moved($0.path) == nil && ($0.path == new || $0.path.hasPrefix(new + "/")) }
        // A record of a file that used to be at the new place and is gone ("Not found") makes way.
        let stale = Set(files.filter { !$0.removed && moved($0.path) == nil && ($0.path == new || $0.path.hasPrefix(new + "/")) }.map(\.id))
        if !stale.isEmpty {
            for i in files.indices where stale.contains(files[i].id) {
                files[i].removed = true; files[i].note = ""; files[i].links = []; files[i].lastUsed = nil; files[i].changed = now
                files[i].pinned = nil; files[i].due = nil; files[i].repeats = .never; files[i].repeatFrom = nil
                files[i].remindDaysBefore = 0
            }
            for g in groups.indices where groups[g].files.contains(where: stale.contains) {
                groups[g].files.removeAll(where: stale.contains)
                groups[g].changed = now
            }
        }
        for i in folderPins.indices where !folderPins[i].removed {
            if let p = moved(folderPins[i].path) { folderPins[i].path = p; folderPins[i].changed = now }
        }
        pathChanged05(from: old, to: new, now: now)
        for i in files.indices {
            if let p = moved(files[i].path) { files[i].path = p; files[i].changed = now }
            for l in files[i].links.indices where files[i].links[l].kind == .file || files[i].links[l].kind == .folder {
                if let p = moved(files[i].links[l].target) {
                    files[i].links[l].target = p
                    files[i].changed = now
                }
            }
        }
    }

    /// A file went to the Trash: its record goes, and it leaves its groups. Links to it stay and show as missing.
    public mutating func pathRemoved(_ path: String, now: Date = Date()) {
        for i in folderPins.indices where !folderPins[i].removed && (folderPins[i].path == path || folderPins[i].path.hasPrefix(path + "/")) {
            folderPins[i].removed = true; folderPins[i].changed = now
        }
        pathRemoved05(path, now: now)
        let gone = Set(files.filter { !$0.removed && ($0.path == path || $0.path.hasPrefix(path + "/")) }.map(\.id))
        guard !gone.isEmpty else { return }
        for i in files.indices where gone.contains(files[i].id) {
            files[i].removed = true; files[i].note = ""; files[i].links = []; files[i].lastUsed = nil; files[i].changed = now
            files[i].pinned = nil; files[i].due = nil; files[i].repeats = .never; files[i].repeatFrom = nil
            files[i].remindDaysBefore = 0
        }
        for g in groups.indices where groups[g].files.contains(where: gone.contains) {
            groups[g].files.removeAll(where: gone.contains)
            groups[g].changed = now
        }
    }

    // MARK: Two Macs

    /// Joins another copy of the library into this one, record by record: the newer one wins.
    /// Nothing is lost when both Macs changed different files or groups.
    public mutating func merge(_ other: Library) {
        format = max(format, other.format)
        for theirs in other.files {
            if let i = files.firstIndex(where: { $0.id == theirs.id }) {
                if theirs.changed > files[i].changed { files[i] = theirs }
            } else if let i = files.firstIndex(where: { $0.path == theirs.path }), files[i].removed || theirs.removed {
                // One Mac put it in the Trash, the other made a fresh record: the newer one stands.
                if theirs.changed > files[i].changed {
                    remap[files[i].id] = theirs.id
                    files[i] = theirs
                } else {
                    remap[theirs.id] = files[i].id
                }
            } else if let i = files.firstIndex(where: { $0.path == theirs.path }) {
                // The same file noted on both Macs before they met: keep the newer words, and both sets of links.
                var joined = theirs.changed > files[i].changed ? theirs : files[i]
                let older = theirs.changed > files[i].changed ? files[i] : theirs
                if !joined.hasNote { joined.note = older.note }
                for link in older.links where !joined.links.contains(where: { $0.kind == link.kind && $0.target == link.target }) {
                    joined.links.append(link)
                }
                let keep = files[i].id, drop = theirs.id
                joined.id = keep
                files[i] = joined
                remap[drop] = keep
            } else {
                files.append(theirs)
            }
        }
        for theirs in other.groups {
            if let g = groups.firstIndex(where: { $0.id == theirs.id }) {
                if theirs.changed > groups[g].changed { groups[g] = theirs }
            } else {
                groups.append(theirs)
            }
        }
        for theirs in other.searches {
            if let i = searches.firstIndex(where: { $0.id == theirs.id }) {
                if theirs.changed > searches[i].changed { searches[i] = theirs }
            } else { searches.append(theirs) }
        }
        for theirs in other.rules {
            if let i = rules.firstIndex(where: { $0.id == theirs.id }) {
                if theirs.changed > rules[i].changed { rules[i] = theirs }
            } else { rules.append(theirs) }
        }
        Library.join(&tagSets, other.tagSets)
        Library.join(&templates, other.templates)
        Library.join(&folderPins, other.folderPins)
        Library.join(&groupTemplates, other.groupTemplates)
        Library.join(&nameRules, other.nameRules)
        Library.join(&tagNests, other.tagNests)
        Library.join(&putAwayRules, other.putAwayRules)
        Library.join(&folderLooks, other.folderLooks)
        Library.join(&saves, other.saves)
        Library.join(&webLinks, other.webLinks)
        if !remap.isEmpty {
            for g in groups.indices {
                var seen = Set<UUID>()
                groups[g].files = groups[g].files.map { remap[$0] ?? $0 }.filter { seen.insert($0).inserted }
                if let c = groups[g].cover, let to = remap[c] { groups[g].cover = to }
            }
            remap = [:]
        }
    }

    /// Ids that were folded into another record during a merge (not saved).
    private var remap: [UUID: UUID] = [:]

    private enum CodingKeys: String, CodingKey { case format, files, groups, searches, rules, tagSets, templates, folderPins
        case groupTemplates, nameRules, tagNests, putAwayRules, folderLooks, saves, webLinks }

    public static func == (a: Library, b: Library) -> Bool {
        a.format == b.format && a.files == b.files && a.groups == b.groups && a.searches == b.searches && a.rules == b.rules
            && a.tagSets == b.tagSets && a.templates == b.templates && a.folderPins == b.folderPins
            && a.groupTemplates == b.groupTemplates && a.nameRules == b.nameRules && a.tagNests == b.tagNests
            && a.putAwayRules == b.putAwayRules && a.folderLooks == b.folderLooks && a.saves == b.saves
            && a.webLinks == b.webLinks
    }
}
