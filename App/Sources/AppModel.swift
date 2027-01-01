import SwiftUI
import AppKit
import FileMateCore

/// The pages of the main window.
enum Page: Hashable {
    case start, folders, tags, tag(String), groups, group(UUID), recent, inbox, calendar, settings
    /// 0.5: History (what the app did to files), People (linked from Contacts) and one person's files.
    case history, people, person(String)
}

/// One file or folder as a row shows it.
struct Entry: Identifiable, Hashable {
    let path: String
    var id: String { path }
    let isFolder: Bool
    let exists: Bool
    /// False when the file is in iCloud but not on this Mac.
    let downloaded: Bool
    /// When the file was last changed (for the date filter and the months view).
    var modified: Date? = nil
    var name: String { (path as NSString).lastPathComponent }
}

/// A short message at the bottom of the window: what was done, or why something could not be done.
struct Notice: Equatable {
    let text: String
    let isError: Bool
    /// 0.3: the line has an Undo button.
    var undo = false
    let id = UUID()
}

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    /// iCloud Drive (or the invented demo folder).
    let root: URL
    let isDemo: Bool
    let store: LibraryStore
    let bookmarks: BookmarkStore
    /// The app's own folder inside iCloud Drive; not shown in the lists.
    nonisolated static let ownFolder = "AMS File Mate"

    @Published var library = Library()
    @Published var page: Page = .start
    @Published var folderPath = ""
    @Published var search = ""
    @Published var searchResults: [String] = []
    @Published var searching = false
    /// Tag name → the paths that carry it.
    @Published var tagIndex: [String: [String]] = [:]
    @Published var tagColours: [String: TagColour] = [:]
    @Published var readingTags = false
    @Published var notice: Notice?
    /// A lasting problem with the app's own file (shown as a band on top).
    @Published var storeProblem: String?
    /// His file could not be read and the app had to start empty: what is here is not what he saved.
    var startedEmpty = false
    /// A good file has been read since the start.
    var hasRead = false
    /// The file was written by a newer AMS File Mate (0.8: a link then says so instead of waiting).
    var libraryTooNew = false
    /// Why no reminder can come, for Settings; nil when all is well.
    @Published var reminderProblem: String?
    /// The files whose details sheet is open in the main window.
    @Published var detailsPaths: [String]?
    /// Raised when files change, so lists read the folder again.
    @Published var tick = 0
    @Published var rootMissing = false
    /// The file being renamed (sheet), the files about to be removed (question), the group being made or changed (sheet).
    @Published var renaming: String?
    @Published var removing: [String]?
    @Published var groupEdit: GroupEdit?
    /// 0.3: the filter above the lists (kind, date, tags); emptied when another page opens.
    @Published var filter = ListFilter()
    /// 0.3: the last thing done that Undo (⌘Z) can take back.
    @Published var undoStep: UndoStep?
    /// True only during the work that made the undo step: its own saves keep the step; any later save
    /// (a change without an undo step of its own, or one from another Mac) drops it, so Undo never wipes that change.
    var undoArmed = false
    /// Automatic tags are being looked at in the background.
    var rulesRunning = false
    /// 0.3: sheets — several files renamed at once, a tag renamed or recoloured, an automatic tag, a search kept as a tile.
    @Published var renamingMany: [String]?
    @Published var tagEdit: String?
    @Published var ruleFolder: String?
    @Published var savingSearch = false
    /// 0.3: new files in Downloads (the Inbox page).
    @Published var inbox: [InboxItem] = []
    /// 0.4: the jump box (⌘K), the sheets for tagging a whole folder, empty folders, files removed in the app,
    /// a tag set, a note template; the month the calendar shows; the line of a copy that is running.
    @Published var jumping = false
    @Published var tagInsideFolder: String?
    @Published var emptyFoldersIn: String?
    @Published var removedOpen = false
    @Published var tagSetEdit: TagSet?
    @Published var templateEdit: NoteTemplate?
    @Published var calendarMonth = Date()
    @Published var copyProgress: String?
    /// 0.5: History changed (the History page reads again).
    @Published var historyTick = 0
    /// Where files from the Inbox were put away (this Mac only), for the one-click suggestion.
    var inboxMemory = InboxMemory()
    var screenshotsRunning = false

    var tagCache: [String: [FinderTag]] = [:]
    /// 0.4.3: "Tag everything inside" is running (one at a time).
    var tagging = false
    private var searchTask: Task<Void, Never>?

    init() {
        let args = ProcessInfo.processInfo.arguments
        let fm = FileManager.default
        if args.contains("-demo") || args.contains("-pictures") {
            isDemo = true
            let base = fm.temporaryDirectory.appendingPathComponent("AMS File Mate Demo")
            root = base.appendingPathComponent("iCloud Drive")
            store = LibraryStore(fileURL: base.appendingPathComponent("library.json"), backupFolder: nil)
            bookmarks = BookmarkStore(file: base.appendingPathComponent("bookmarks.plist"))
            Demo.build(base: base, root: root)
        } else {
            isDemo = false
            root = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs")
            let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("AMS File Mate")
            try? fm.createDirectory(at: support, withIntermediateDirectories: true)
            store = LibraryStore(fileURL: root.appendingPathComponent(Self.ownFolder).appendingPathComponent("library.json"),
                                 backupFolder: support.appendingPathComponent("Safety copies"))
            bookmarks = BookmarkStore(file: support.appendingPathComponent("bookmarks.plist"))
        }
        rootMissing = !fm.fileExists(atPath: root.path)
        loadLibrary()
        History.shared.start(demo: isDemo)
        if isDemo { Demo.fill(self); Demo.fill05Groups(self); Demo.fill05Tags(self); Demo.fill05Inbox(self); Demo.fill05More(self); Demo.fill06(self) }
        heal()
        readAllTags()
        loadInboxMemory()
        readInbox()
    }

    // MARK: The app's own file

    func loadLibrary() {
        libraryTooNew = false
        switch store.load() {
        case .fresh:
            storeProblem = nil
        case .ok(let lib):
            library = lib
            hasRead = true; startedEmpty = false
            storeProblem = nil
        case .newer:
            libraryTooNew = true
            storeProblem = "Your groups, notes and links were saved by a newer AMS File Mate on another Mac. Update this Mac's app to change them; until then nothing is saved here."
        case .damaged(copy: ""):
            storeProblem = "The file with your groups, notes and links is there but cannot be read right now (it may still be coming from iCloud). Nothing is saved until it can be read. Bring the app to the front again in a moment."
        case .damaged(let copy): sayDamaged(copy)
        }
    }

    private func sayDamaged(_ copy: String) {
        startedEmpty = !hasRead
        storeProblem = "The file with your groups, notes and links could not be read. A copy was kept as \"\(copy)\" in iCloud Drive › AMS File Mate. The app starts empty. Reminders set before still come; new ones are set after the next start."
    }

    /// Writes the library now. Says so when it cannot.
    /// Says true when the file was written.
    @discardableResult
    func save(keepsUndo: Bool = false) -> Bool {
        if !undoArmed && !keepsUndo { undoStep = nil }
        bookmarks.flush()
        stampThisMac05()
        do {
            try store.save(&library)
            syncCalendar05()
            refreshWidgets05()
            writeShareChoices07()
            return true
        } catch LibraryStore.SaveError.newerFormat {
            storeProblem = "Not saved: your groups, notes and links were saved by a newer AMS File Mate on another Mac. Update this Mac's app."
        } catch LibraryStore.SaveError.unreadable {
            storeProblem = "Not saved: the file with your groups, notes and links cannot be read right now (it may still be coming from iCloud). Bring the app to the front again in a moment."
        } catch {
            say("Could not save your groups, notes and links: \(error.localizedDescription)", error: true)
        }
        return false
    }

    /// Reads what another device saved meanwhile, or the file itself when it could not be read before.
    func pickUpLibrary() {
        if store.readOnly {
            loadLibrary()
        } else if store.changedOnDisk() {
            switch store.load() {
            case .ok(let theirs):
                library.merge(theirs)
                hasRead = true; startedEmpty = false; storeProblem = nil
                undoStep = nil   // the other Mac's changes must not be undone from here
            // Started while iCloud Drive was not there, and the file that came back cannot be read: the same as a damaged start.
            case .damaged(let copy) where !copy.isEmpty && !hasRead && library.dueFiles.isEmpty && library.dueGroups.isEmpty: sayDamaged(copy)
            case .newer: loadLibrary()   // 0.8: says so at once (the band) and notes it; the library here stays as it is
            default: break
            }
        }
    }

    /// Called when the app comes to the front: picks up what another device saved, and files moved in Finder.
    func cameToFront() {
        pickUpLibrary()
        rootMissing = !FileManager.default.fileExists(atPath: root.path)
        heal()
        tagCache = [:]
        tick += 1
        readInbox()
        runRules()
        runScreenshots()
        Reminders.shared.planAll(self)
        takeInShared07()
        writeShareChoices07()
    }

    func say(_ text: String, error: Bool = false, undo: Bool = false, seconds: UInt64? = nil) {
        let n = Notice(text: text, isError: error, undo: undo && undoStep != nil)
        notice = n
        // A line with Undo stays longer, so there is time to press it.
        let wait: UInt64 = seconds.map { $0 * 1_000_000_000 } ?? (error ? 8_000_000_000 : (n.undo ? 8_000_000_000 : 3_000_000_000))
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: wait)
            if self?.notice == n { self?.notice = nil }
        }
    }

    // MARK: Paths

    func url(_ path: String) -> URL { Rules.url(forPath: path, root: root) }

    func path(of url: URL) -> String? { Rules.relativePath(of: url, root: root, aliases: aliases) }

    /// Folders at the top of iCloud Drive that are links to another place on the Mac
    /// (Desktop and Documents, when they are kept in iCloud).
    private(set) lazy var aliases: [(name: String, target: URL)] = {
        let fm = FileManager.default
        var out: [(name: String, target: URL)] = []
        for name in (try? fm.contentsOfDirectory(atPath: root.path)) ?? [] {
            let u = root.appendingPathComponent(name)
            if let to = try? fm.destinationOfSymbolicLink(atPath: u.path) {
                out.append((name, URL(fileURLWithPath: to, relativeTo: root).standardizedFileURL))
            }
        }
        return out
    }()

    /// The top folders that are links (Desktop, Documents): they can be opened, never renamed, moved or removed.
    func isFixed(_ path: String) -> Bool { aliases.contains { $0.name == path } }

    /// Whether something is a folder to go into; a link to a folder counts, a package (such as an app) does not.
    private func isFolder(_ u: URL) -> Bool {
        let real = u.resolvingSymlinksInPath()
        let v = try? real.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        return (v?.isDirectory ?? false) && !(v?.isPackage ?? false)
    }

    func entry(_ path: String) -> Entry {
        let u = url(path)
        let keys: Set<URLResourceKey> = [.ubiquitousItemDownloadingStatusKey, .contentModificationDateKey]
        guard !path.isEmpty, FileManager.default.fileExists(atPath: u.path), let v = try? u.resourceValues(forKeys: keys) else {
            return Entry(path: path, isFolder: false, exists: false, downloaded: true)
        }
        let folder = isFolder(u)
        let status = v.ubiquitousItemDownloadingStatus
        if isDemo { return Entry(path: path, isFolder: folder, exists: true, downloaded: !Demo.cloudOnly.contains(path), modified: v.contentModificationDate) }
        return Entry(path: path, isFolder: folder, exists: true, downloaded: status == nil || status != .notDownloaded, modified: v.contentModificationDate)
    }

    /// What is in a folder: folders first, then files, by name. Hidden files and the app's own folder are left out.
    func contents(of folder: String) -> [Entry] {
        let u = url(folder)
        let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey, .ubiquitousItemDownloadingStatusKey, .contentModificationDateKey]
        let items = (try? FileManager.default.contentsOfDirectory(at: u, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
        var out: [Entry] = []
        for item in items {
            let name = item.lastPathComponent
            if folder.isEmpty && name == Self.ownFolder { continue }
            let v = try? item.resourceValues(forKeys: Set(keys))
            let status = v?.ubiquitousItemDownloadingStatus
            let p = Rules.join(folder, name)
            out.append(Entry(path: p, isFolder: isFolder(item), exists: true,
                             downloaded: isDemo ? !Demo.cloudOnly.contains(p) : (status == nil || status != .notDownloaded),
                             modified: v?.contentModificationDate))
        }
        return out.sorted {
            if $0.isFolder != $1.isFolder { return $0.isFolder }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    // MARK: Tags

    func tags(of path: String) -> [FinderTag] {
        if let t = tagCache[path] { return t }
        let t = FileTags.read(url(path))
        tagCache[path] = t
        return t
    }

    /// Every tag the app has seen, by name.
    var allTags: [FinderTag] {
        // 0.6: a tag that only saved web links carry counts too (its name is kept in the app, not on a file).
        var names = Array(tagIndex.keys)
        let have = Set(names.map { $0.lowercased() })
        names += library.webLinkTags.filter { !have.contains($0.lowercased()) }
        return names.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            .map { FinderTag(name: $0, colour: tagColours[$0] ?? .none) }
    }

    /// Finder's seven colour tags, offered even before any file carries them.
    var offeredTags: [FinderTag] {
        var out = allTags
        let have = Set(out.map { $0.name.lowercased() })
        let labels = NSWorkspace.shared.fileLabels
        let order: [TagColour] = [.red, .orange, .yellow, .green, .blue, .purple, .grey]
        for colour in order {
            if let name = labels.first(where: { $0.lowercased() == colour.word.lowercased() }), !have.contains(name.lowercased()) {
                out.append(FinderTag(name: name, colour: colour))
            }
        }
        return out
    }

    /// Looks through iCloud Drive for every file that carries a tag (in the background).
    func readAllTags() {
        guard !readingTags else { return }
        readingTags = true
        let root = self.root
        let demo = isDemo
        let aliases = self.aliases
        let known = library.files.filter { !$0.removed }.map(\.path)
        Task.detached(priority: .utility) {
            var paths = Set<String>()
            if !demo {
                for place in [root] + aliases.map(\.target) {
                    for line in Shell.lines("/usr/bin/mdfind", ["-onlyin", place.path, "kMDItemUserTags == '*'"]) {
                        if let p = Rules.relativePath(of: URL(fileURLWithPath: line), root: root, aliases: aliases), !p.isEmpty { paths.insert(p) }
                    }
                }
            } else {
                paths = Set(Shell.walk(root, limit: 5000))
            }
            paths.formUnion(known)
            var index: [String: [String]] = [:]
            var colours: [String: TagColour] = [:]
            var cache: [String: [FinderTag]] = [:]
            for p in paths.sorted() {
                let tags = FileTags.read(Rules.url(forPath: p, root: root))
                if tags.isEmpty { continue }
                cache[p] = tags
                for t in tags {
                    index[t.name, default: []].append(p)
                    if t.colour != .none || colours[t.name] == nil { colours[t.name] = t.colour }
                }
            }
            await MainActor.run { [index, colours, cache] in
                self.tagIndex = index
                self.tagColours = colours
                self.tagCache.merge(cache) { _, new in new }
                self.readingTags = false
                self.tick += 1
                self.writeShareChoices07()
            }
        }
    }

    /// Sets the tags of one file and keeps the app's lists in step. Says false (and why) when it cannot.
    @discardableResult
    func setTags(_ names: [String], on path: String, colourOverride: [String: TagColour] = [:]) -> Bool {
        let before = tags(of: path).map(\.name)
        do {
            try FileTags.write(names, to: url(path), colours: tagColours, override: colourOverride)
        } catch {
            say("Could not change the tags of \((path as NSString).lastPathComponent): \(error.localizedDescription)", error: true)
            return false
        }
        tagCache[path] = nil
        let after = tags(of: path)
        for name in before where !after.contains(where: { $0.name == name }) {
            tagIndex[name]?.removeAll { $0 == path }
            if tagIndex[name]?.isEmpty == true { tagIndex[name] = nil }
        }
        for tag in after {
            if tagIndex[tag.name]?.contains(path) != true { tagIndex[tag.name, default: []].append(path) }
            if tag.colour != .none || tagColours[tag.name] == nil || colourOverride[tag.name] != nil { tagColours[tag.name] = tag.colour }
        }
        return true
    }

    // MARK: Files

    func open(_ paths: [String]) {
        for path in paths {
            let e = entry(path)
            guard e.exists else { say("\(e.name) was not found. It may have been moved or removed outside the app.", error: true); continue }
            if e.isFolder {
                folderPath = path
                page = .folders
                save()
                return
            }
            if !NSWorkspace.shared.open(url(path)) {
                say("The Mac could not open \(e.name).", error: true)
                continue
            }
            library.touch(path: path)
            remember(path)
        }
        save(keepsUndo: true)
    }

    func reveal(_ paths: [String]) {
        let urls = paths.map(url).filter { FileManager.default.fileExists(atPath: $0.path) }
        if urls.isEmpty { say("Not found in iCloud Drive.", error: true); return }
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }

    /// Renames a file or folder. Returns why it could not, or nil when done.
    func rename(_ path: String, to newName: String) -> String? {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        if let problem = Rules.nameProblem(name) { return problem }
        if path.isEmpty || isFixed(path) { return "This folder belongs to the Mac and cannot be renamed here." }
        let target = Rules.join(Rules.parent(of: path), name)
        if target == path { return nil }
        let fm = FileManager.default
        let sameButCase = target.lowercased() == path.lowercased()
        if fm.fileExists(atPath: url(target).path) && !sameButCase { return "There is already something called \"\(name)\" in this folder." }
        let step = startUndo("Rename")
        do {
            try fm.moveItem(at: url(path), to: url(target))
        } catch {
            return "Could not rename: \(error.localizedDescription)"
        }
        step.moves.append((now: url(target), back: url(path)))
        followMove(from: path, to: target)
        log(.renamed, "Renamed from \((path as NSString).lastPathComponent)", [target])
        keepUndo(step)
        say("Renamed to \(name)", undo: true)
        return nil
    }

    /// Moves files to another folder of iCloud Drive. Nothing is ever overwritten.
    func move(_ paths: [String], toFolder folder: String) {
        let fm = FileManager.default
        let step = startUndo("Move")
        var moved = 0
        var problems: [String] = []
        for path in paths {
            let name = (path as NSString).lastPathComponent
            if path.isEmpty || isFixed(path) { problems.append("\(name): this folder belongs to the Mac and cannot be moved here."); continue }
            if folder == Self.ownFolder || folder.hasPrefix(Self.ownFolder + "/") {
                problems.append("\(name): that is the app's own folder; choose another.")
                continue
            }
            if let problem = Rules.moveProblem(path: path, toFolder: folder) { problems.append("\(name): \(problem)"); continue }
            let target = Rules.join(folder, name)
            if fm.fileExists(atPath: url(target).path) { problems.append("\(name): the folder already has something with this name."); continue }
            do {
                try fm.moveItem(at: url(path), to: url(target))
                step.moves.append((now: url(target), back: url(path)))
                followMove(from: path, to: target)
                moved += 1
            } catch {
                problems.append("\(name): \(error.localizedDescription)")
            }
        }
        let place = folder.isEmpty ? "iCloud Drive" : (folder as NSString).lastPathComponent
        if moved > 0 {
            keepUndo(step); Recents.shared.used(folders: [folder])
            log(.moved, "Moved to \(place)", step.moves.compactMap { path(of: $0.now) })
        }
        if problems.isEmpty {
            say(moved == 1 ? "Moved to \(place)" : "Moved \(moved) to \(place)", undo: true)
        } else {
            say((moved > 0 ? "Moved \(moved). " : "") + "Not moved — " + problems.joined(separator: " "), error: true)
        }
    }

    private func followMove(from old: String, to new: String) {
        library.pathChanged(from: old, to: new)
        for (name, list) in tagIndex {
            tagIndex[name] = list.map { $0 == old ? new : ($0.hasPrefix(old + "/") ? new + $0.dropFirst(old.count) : $0) }
        }
        tagCache = [:]
        if folderPath == old || folderPath.hasPrefix(old + "/") { folderPath = new + folderPath.dropFirst(old.count) }
        for record in library.files where !record.removed && (record.path == new || record.path.hasPrefix(new + "/")) {
            bookmarks.set(record.id, url: url(record.path))
        }
        save()
        tick += 1
    }

    /// Puts files in the Mac's Trash, where they can be taken back.
    func remove(_ paths: [String]) {
        let step = startUndo("Remove")
        var done = 0
        var problems: [String] = []
        for path in paths {
            if path.isEmpty || isFixed(path) {
                problems.append("\((path as NSString).lastPathComponent): this folder belongs to the Mac and cannot be removed here.")
                continue
            }
            do {
                var inTrash: NSURL?
                try FileManager.default.trashItem(at: url(path), resultingItemURL: &inTrash)
                if let inTrash { step.moves.append((now: inTrash as URL, back: url(path))); RemovedLog.add(path: path, trash: inTrash as URL, demo: isDemo) }
                library.pathRemoved(path)
                for (name, list) in tagIndex {
                    let kept = list.filter { $0 != path && !$0.hasPrefix(path + "/") }
                    tagIndex[name] = kept.isEmpty ? nil : kept
                }
                done += 1
            } catch {
                problems.append("\((path as NSString).lastPathComponent): \(error.localizedDescription)")
            }
        }
        tagCache = [:]
        if done > 0 { keepUndo(step); log(.removed, "Removed (to the Mac's Trash)", paths.filter { !$0.isEmpty && !isFixed($0) }) }
        save()
        tick += 1
        if problems.isEmpty {
            say(done == 1 ? "Removed. It is in the Mac's Trash." : "Removed \(done). They are in the Mac's Trash.", undo: true)
        } else {
            say("Not removed — " + problems.joined(separator: " "), error: true)
        }
    }

    // MARK: Groups

    func setMember(_ paths: [String], of group: UUID, member: Bool) {
        keepUndo(startUndo(member ? "Add to group" : "Take out of group"))
        for path in paths {
            library.setMember(path: path, of: group, member: member)
            remember(path)
        }
        logMember05(paths, of: group, member: member)
        save()
    }

    /// Adds files dropped or chosen from Finder to a group. Files outside iCloud Drive are refused, with words.
    func add(urls: [URL], to group: UUID) {
        var inside: [String] = []
        var outside = 0
        for u in urls {
            if let p = path(of: u), !p.isEmpty { inside.append(p) } else { outside += 1 }
        }
        if !inside.isEmpty { setMember(inside, of: group, member: true) }
        if outside > 0 {
            say(outside == 1 ? "One file is not in iCloud Drive, so it was not added." : "\(outside) files are not in iCloud Drive, so they were not added.", error: true)
        } else if !inside.isEmpty {
            say(inside.count == 1 ? "Added to the group" : "Added \(inside.count) to the group")
        }
    }

    // MARK: Files moved in Finder

    func remember(_ path: String) {
        guard let record = library.record(forPath: path) else { return }
        bookmarks.set(record.id, url: url(path))
    }

    /// A file that was renamed or moved in Finder is found again through the Mac's own pointer to it.
    func heal() {
        let fm = FileManager.default
        var changed = false
        for record in library.files where !record.removed {
            if fm.fileExists(atPath: url(record.path).path) {
                if !bookmarks.has(record.id) { bookmarks.set(record.id, url: url(record.path)) }
                continue
            }
            guard let found = bookmarks.resolve(record.id), fm.fileExists(atPath: found.path),
                  let newPath = path(of: found), !newPath.isEmpty, newPath != record.path,
                  library.record(forPath: newPath) == nil else { continue }
            library.pathChanged(from: record.path, to: newPath)
            bookmarks.set(record.id, url: found)
            changed = true
        }
        bookmarks.flush()
        if changed { save() }
    }

    // MARK: Search

    func searchChanged() {
        searchTask?.cancel()
        let text = search.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { searchResults = []; searching = false; return }
        searching = true
        // What the app knows by heart: names, tags, groups and notes.
        var known = Set(library.files.filter { !$0.removed }.map(\.path))
        for list in tagIndex.values { known.formUnion(list) }
        let mine = known.filter { p in
            Rules.matches(search: text, name: (p as NSString).lastPathComponent, tags: tags(of: p).map(\.name),
                          groups: library.groups(ofPath: p).map(\.name), note: library.record(forPath: p)?.note ?? "")
        }.sorted()
        searchResults = mine
        let root = self.root
        let demo = isDemo
        let aliases = self.aliases
        searchTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            if Task.isCancelled { return }
            let found: [String] = await Task.detached(priority: .userInitiated) {
                var out: [String] = []
                if demo {
                    let words = text.lowercased().split(separator: " ")
                    out = Shell.walk(root, limit: 5000).filter { p in
                        let n = (p as NSString).lastPathComponent.lowercased()
                        return words.allSatisfy { n.contains($0) }
                    }
                } else {
                    for place in [root] + aliases.map(\.target) {
                        for line in Shell.lines("/usr/bin/mdfind", ["-onlyin", place.path, "-name", text]).prefix(300) {
                            if let p = Rules.relativePath(of: URL(fileURLWithPath: line), root: root, aliases: aliases), !p.isEmpty { out.append(p) }
                        }
                    }
                }
                return out
            }.value
            if Task.isCancelled { return }
            guard let self else { return }
            let own = AppModel.ownFolder
            let have = Set(mine)
            self.searchResults = mine + found.filter { !have.contains($0) && $0 != own && !$0.hasPrefix(own + "/") }.sorted()
            self.searching = false
        }
    }
}

/// Small helpers that run outside the main thread.
enum Shell {
    static func lines(_ tool: String, _ arguments: [String]) -> [String] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = arguments
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        do { try p.run() } catch { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
    }

    /// Every file and folder under a folder, as paths inside it (used for the small demo folder only).
    static func walk(_ root: URL, limit: Int) -> [String] {
        var out: [String] = []
        guard let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { return [] }
        for case let u as URL in e {
            if let p = Rules.relativePath(of: u, root: root), !p.isEmpty { out.append(p) }
            if out.count >= limit { break }
        }
        return out
    }
}

/// The Mac's own pointers to files (they follow a file when it is renamed or moved in Finder).
/// Kept on this Mac only; the other devices make their own.
final class BookmarkStore {
    private let file: URL
    private var data: [String: Data] = [:]
    private var dirty = false

    init(file: URL) {
        self.file = file
        if let d = try? Data(contentsOf: file),
           let dict = try? PropertyListSerialization.propertyList(from: d, format: nil) as? [String: Data] {
            data = dict
        }
    }

    func has(_ id: UUID) -> Bool { data[id.uuidString] != nil }

    func set(_ id: UUID, url: URL) {
        guard let b = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) else { return }
        data[id.uuidString] = b
        dirty = true
    }

    func resolve(_ id: UUID) -> URL? {
        guard let b = data[id.uuidString] else { return nil }
        var stale = false
        return try? URL(resolvingBookmarkData: b, options: [.withoutUI, .withoutMounting], relativeTo: nil, bookmarkDataIsStale: &stale)
    }

    func flush() {
        guard dirty else { return }
        if let d = try? PropertyListSerialization.data(fromPropertyList: data, format: .binary, options: 0) {
            try? d.write(to: file, options: .atomic)
            dirty = false
        }
    }
}
