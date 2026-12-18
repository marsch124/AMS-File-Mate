import Foundation

// 0.7 — web links in the Go to box (⌘K), and links sent from Safari's Share menu.
//
// The Share sheet is its own small program (a Share extension). It never writes library.json: it puts each link
// as one small file into a waiting folder in the app's shared group folder on this Mac. The app takes the waiting
// links in — at once when it is open, otherwise the next time it opens — and saves them with its usual rules
// (join with the other Mac first, never into a newer format). A waiting file goes only after the library was written.

extension WebLinks {
    /// The saved links the Go to box (⌘K) shows for the words typed: every word must be in the title, the address
    /// or the note (any capitals). Links whose title fits come first, then by title. Nothing typed: none.
    public static func found(_ links: [WebLink], typed: String, limit: Int = 12) -> [WebLink] {
        let words = typed.lowercased().split(separator: " ")
        guard !words.isEmpty else { return [] }
        var inTitle: [WebLink] = []
        var elsewhere: [WebLink] = []
        for link in links where !link.removed {
            let title = link.shownTitle.lowercased()
            let hay = title + "\n" + link.url.lowercased() + "\n" + link.note.lowercased()
            guard words.allSatisfy({ hay.contains($0) }) else { continue }
            if words.allSatisfy({ title.contains($0) }) { inTitle.append(link) } else { elsewhere.append(link) }
        }
        let byTitle: (WebLink, WebLink) -> Bool = {
            let order = $0.shownTitle.localizedCaseInsensitiveCompare($1.shownTitle)
            return order != .orderedSame ? order == .orderedAscending : $0.id.uuidString < $1.id.uuidString
        }
        return Array((inTitle.sorted(by: byTitle) + elsewhere.sorted(by: byTitle)).prefix(max(limit, 0)))
    }
}

/// A link sent from the Share menu, waiting to be taken into the library.
public struct SharedLink: Codable, Equatable, Identifiable {
    /// The waiting file's own format. A newer Share sheet's file is left waiting, never half-read.
    public static let currentFormat = 1

    public var format: Int
    /// Becomes the saved link's id, so taking the same waiting file in twice never makes two links.
    public var id: UUID
    public var url: String
    public var title: String
    public var note: String
    public var tags: [String]
    public var groups: [UUID]
    public var shared: Date

    public init(id: UUID = UUID(), url: String, title: String, note: String = "", tags: [String] = [], groups: [UUID] = [],
                shared: Date = Date()) {
        format = Self.currentFormat
        self.id = id; self.url = url; self.title = title; self.note = note; self.tags = tags; self.groups = groups
        self.shared = shared
    }
}

/// The waiting folder for shared links (on this Mac, in the app's shared group folder). One small file per link.
public struct ShareInbox {
    public let folder: URL

    public init(folder: URL) { self.folder = folder }

    public struct Waiting: Equatable {
        public let file: URL
        public let link: SharedLink
    }

    private static func encoder() -> JSONEncoder {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.sortedKeys]; return e
    }

    private static func decoder() -> JSONDecoder {
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d
    }

    /// Puts a link into the waiting folder. Throws when it could not be written (the Share sheet says so then).
    /// The file is written whole or not at all, and read back before this says it worked.
    public func add(_ link: SharedLink) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent(link.id.uuidString + ".json")
        let data = try Self.encoder().encode(link)
        try data.write(to: file, options: .atomic)
        guard let back = try? Data(contentsOf: file), back == data else {
            throw CocoaError(.fileWriteUnknown)
        }
    }

    /// The waiting links, oldest first, and how many files in the folder could not be read
    /// (damaged, or written by a newer Share sheet). Those are left where they are.
    public func waiting() -> (links: [Waiting], unreadable: Int) {
        let fm = FileManager.default
        let names = ((try? fm.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasSuffix(".json") && !$0.hasPrefix(".") }
        var out: [Waiting] = []
        var bad = 0
        struct Peek: Decodable { let format: Int? }
        for name in names {
            let file = folder.appendingPathComponent(name)
            guard let data = try? Data(contentsOf: file),
                  ((try? Self.decoder().decode(Peek.self, from: data))?.format ?? 1) <= SharedLink.currentFormat,
                  let link = try? Self.decoder().decode(SharedLink.self, from: data) else { bad += 1; continue }
            out.append(Waiting(file: file, link: link))
        }
        out.sort { $0.link.shared != $1.link.shared ? $0.link.shared < $1.link.shared : $0.link.id.uuidString < $1.link.id.uuidString }
        return (out, bad)
    }

    /// Puts a waiting file aside (folder "Notes not added" inside the waiting folder) instead of letting it go:
    /// its link was joined, but its note did not fit and must not be lost. Says false when it could not be moved
    /// (the file then stays waiting).
    @discardableResult
    public func aside(_ waiting: Waiting) -> Bool {
        let fm = FileManager.default
        let to = folder.appendingPathComponent("Notes not added")
        do {
            try fm.createDirectory(at: to, withIntermediateDirectories: true)
            let target = to.appendingPathComponent(waiting.file.lastPathComponent)
            if fm.fileExists(atPath: target.path) { try fm.removeItem(at: target) }
            try fm.moveItem(at: waiting.file, to: target)
            return true
        } catch { return false }
    }

    /// Lets a waiting file go — only ever called after the library holding its link was written.
    public func done(_ waiting: Waiting) {
        try? FileManager.default.removeItem(at: waiting.file)
    }
}

extension Library {
    public enum SharedOutcome: Equatable {
        /// A new link was added.
        case added
        /// The address was saved before: its groups, tags and note were joined into that link.
        case joined
        /// Joined, but the shared note did not fit under the saved note (4,000 characters at most): the note was not added.
        case joinedWithoutNote
        /// This very waiting file was taken in before (the app closed before it could let the file go): nothing changes.
        case already
        /// The address is not a proper web link (the Share sheet never writes one): nothing is taken in and the
        /// waiting file stays (the library would not keep such an address).
        case notALink
    }

    /// Takes one link from the Share menu into the library.
    /// - A new address becomes a new link (with the waiting file's id).
    /// - An address saved before is not saved twice: the shared groups and tags are added to the saved link, a note
    ///   is added under its note, and its title stays unless it was only the site's name.
    @discardableResult
    public mutating func takeIn(_ shared: SharedLink, now: Date = Date()) -> SharedOutcome {
        // Any link with this id — also a removed one — means this file was taken in before.
        if webLinks.contains(where: { $0.id == shared.id }) { return .already }
        guard let address = WebLinks.url(from: shared.url)?.absoluteString else { return .notALink }
        let title = shared.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let note = shared.note.trimmingCharacters(in: .whitespacesAndNewlines)
        if var have = webLink(forURL: address) {
            have.tags = WebLinks.tidy(tags: have.tags + shared.tags)
            have.groups += shared.groups.filter { !have.groups.contains($0) }
            var noteLeft = false
            if !note.isEmpty && !have.note.contains(note) {
                let both = have.hasNote ? have.note + "\n" + note : note
                if both.count <= WebLinks.longestNote { have.note = both } else { noteLeft = true }
            }
            let old = have.title.trimmingCharacters(in: .whitespacesAndNewlines)
            if !title.isEmpty && (old.isEmpty || old == WebLinks.siteName(have.url)) { have.title = title }
            saveWebLink(have, now: now)
            return noteLeft ? .joinedWithoutNote : .joined
        }
        saveWebLink(WebLink(id: shared.id, url: address, title: title.isEmpty ? WebLinks.siteName(address) : title, note: note,
                            tags: shared.tags, groups: shared.groups, added: shared.shared, changed: now), now: now)
        return .added
    }
}

/// What the Share sheet offers to pick from: the app writes it into the shared group folder after every save.
public struct ShareChoices: Codable, Equatable {
    public struct Group: Codable, Equatable, Identifiable {
        public var id: UUID
        public var name: String
        public var symbol: String
        /// The group's colour by day and by night, as RRGGBB.
        public var day: String
        public var night: String
        public init(id: UUID, name: String, symbol: String, day: String, night: String) {
            self.id = id; self.name = name; self.symbol = symbol; self.day = day; self.night = night
        }
    }

    public var groups: [Group]
    public var tags: [String]
    /// False when the app cannot save right now (its file is from a newer app, or cannot be read):
    /// the sheet says the link will wait.
    public var canSave: Bool

    public init(groups: [Group] = [], tags: [String] = [], canSave: Bool = true) {
        self.groups = groups; self.tags = tags; self.canSave = canSave
    }

    public static func read(_ file: URL) -> ShareChoices? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(ShareChoices.self, from: data)
    }

    public func write(to file: URL) throws {
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try e.encode(self).write(to: file, options: .atomic)
    }

    /// The tags typed in the sheet's box ("Tax, Car") as names: split at commas, tidy.
    public static func typedTags(_ text: String) -> [String] {
        WebLinks.tidy(tags: text.components(separatedBy: CharacterSet(charactersIn: ",\n")))
    }
}

/// Where the Share sheet and the app meet on this Mac: the app's shared group folder
/// (~/Library/Group Containers/D24ENP83QQ.amsfilemate — the same one the desktop widgets use).
public enum SharePlaces {
    public static let group = "D24ENP83QQ.amsfilemate"
    /// The Share sheet posts this (a Mac-wide signal without content) after it wrote a waiting link.
    public static let signal = "com.schabbauer.AMSFileMate.shared-link"

    public static var folder: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) }
    public static var inbox: ShareInbox? { folder.map { ShareInbox(folder: $0.appendingPathComponent("Shared links")) } }
    public static var choicesFile: URL? { folder?.appendingPathComponent("share-choices.json") }
}
