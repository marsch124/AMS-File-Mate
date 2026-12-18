import SwiftUI
import AppKit
import FileMateCore

// What 0.4 adds to the app's work (his 19 picks of 16 Dec 2026): due days done and repeating, tagging a whole
// folder, joining look-alike tags, tags no file uses, the Inbox's suggested folder, screenshots named and tagged,
// opening and copying a group's files, favourite folders, and putting back files removed in the app.
// The screens are in Views04.swift.

/// A file removed in the app: where it was, and where it is in the Trash (kept on this Mac, the last 100).
struct RemovedFile: Codable, Identifiable, Hashable {
    var id: String { trash }
    let path: String
    let trash: String
    let when: Date
}

enum RemovedLog {
    private static func key(_ demo: Bool) -> String { demo ? "demoRemovedLog" : "removedLog" }

    static func all(demo: Bool) -> [RemovedFile] {
        guard let d = UserDefaults.standard.data(forKey: key(demo)), let list = try? JSONDecoder().decode([RemovedFile].self, from: d) else { return [] }
        return list
    }

    static func save(_ list: [RemovedFile], demo: Bool) {
        if let d = try? JSONEncoder().encode(Array(list.suffix(100))) { UserDefaults.standard.set(d, forKey: key(demo)) }
    }

    static func add(path: String, trash: URL, demo: Bool) {
        var list = all(demo: demo)
        list.append(RemovedFile(path: path, trash: trash.path, when: Date()))
        save(list, demo: demo)
    }

    static func forget(_ item: RemovedFile, demo: Bool) {
        save(all(demo: demo).filter { $0 != item }, demo: demo)
    }
}

extension AppModel {
    // MARK: Due days done (and repeating)

    /// A file's due day is done: a repeating one moves on to its next date, a single one loses its date.
    func markDone(path: String) {
        keepUndo(startUndo("Done"))
        let next = library.fileDone(path: path)
        save(); tick += 1
        Reminders.shared.planAll(self)
        say(next.map { "Done. Next due " + $0.formatted(.dateTime.day().month(.abbreviated).year()) } ?? "Done. The due date is gone.", undo: true)
    }

    func markDone(group id: UUID) {
        keepUndo(startUndo("Done"))
        let next = library.groupDone(id)
        save(); tick += 1
        Reminders.shared.planAll(self)
        say(next.map { "Done. Next due " + $0.formatted(.dateTime.day().month(.abbreviated).year()) + "; the tick boxes start again." } ?? "Done. The due date is gone.", undo: true)
    }

    /// A tick box of a group's note was clicked. A repeating group whose boxes are now all ticked moves on.
    func tickGroup(_ id: UUID, line: Int) {
        guard let g = library.liveGroups.first(where: { $0.id == id }) else { return }
        let step = startUndo("Done")
        library.setGroupNote(Checklist.toggled(g.note, line: line), group: id)
        if let next = library.rollIfAllTicked(id) {
            keepUndo(step)
            say("All ticked. Next due " + next.formatted(.dateTime.day().month(.abbreviated).year()) + "; the tick boxes start again.")
        }
        save(); tick += 1
        if g.due != nil { Reminders.shared.planAll(self) }
    }

    // MARK: Tag everything inside a folder

    /// Puts a tag on every file inside a folder and the folders in it (at most 3,000), in the background.
    /// Finds the files, writes the tag and reads it back all off the main thread, so the window never pauses;
    /// the window line counts along. One Undo step at the end.
    func tagEverything(inside folder: String, tag: String) {
        let base = url(folder)
        let root = self.root
        let colours = tagColours
        let place = folder.isEmpty ? "iCloud Drive" : (folder as NSString).lastPathComponent
        // One run at a time: a second one would write the same files and keep a useless Undo.
        guard !tagging else { say("Still tagging the files of another folder. Try again when it is done.", error: true); return }
        tagging = true
        say("Looking for the files in \(place)…")
        Task.detached(priority: .userInitiated) {
            // The window line clears itself after 3 seconds, so it is said again about every second.
            var lastSaid = Date()
            var missing: [(rel: String, url: URL, before: [String])] = []
            var capped = false
            if let e = FileManager.default.enumerator(at: base, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
                                                      options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
                var seen = 0
                while let u = e.nextObject() as? URL {
                    let v = try? u.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
                    if v?.isDirectory == true && v?.isPackage != true { continue }
                    seen += 1; if seen > 3000 { capped = true; break }
                    guard let rel = Rules.relativePath(of: u, root: root), !rel.isEmpty, !rel.hasPrefix(AppModel.ownFolder + "/") else { continue }
                    let now = FileTags.read(u).map(\.name)
                    if !now.contains(where: { $0.lowercased() == tag.lowercased() }) { missing.append((rel, u, now)) }
                    if Date().timeIntervalSince(lastSaid) > 1 {
                        lastSaid = Date()
                        let n = seen
                        await MainActor.run { self.say("Looking for the files in \(place)… \(n.formatted()) so far") }
                    }
                }
            }
            // The writes: here, not on the main thread.
            var done: [(rel: String, before: [String], after: [FinderTag])] = []
            var failed = 0
            let total = missing.count
            for (i, file) in missing.enumerated() {
                if Date().timeIntervalSince(lastSaid) > 1 && i + 1 < total {
                    lastSaid = Date()
                    let n = i + 1
                    await MainActor.run { self.say("Tagging the files in \(place)… \(n.formatted()) of \(total.formatted())") }
                }
                // Read again right before writing: a tag put on in the meantime (here or in Finder) stays, and Undo knows it.
                let before = FileTags.read(file.url).map(\.name)
                if before.contains(where: { $0.lowercased() == tag.lowercased() }) { continue }
                do {
                    try FileTags.write(before + [tag], to: file.url, colours: colours)
                    done.append((file.rel, before, FileTags.read(file.url)))
                } catch { failed += 1 }
            }
            let written = done
            let cut = capped
            let bad = failed
            await MainActor.run {
                self.tagging = false
                if !written.isEmpty {
                    let step = self.startUndo("Tag everything")
                    for f in written {
                        step.tags[f.rel] = f.before
                        self.tagCache[f.rel] = nil   // read fresh next time: a change made in the app meanwhile wins
                        for t in f.after {
                            if self.tagIndex[t.name]?.contains(f.rel) != true { self.tagIndex[t.name, default: []].append(f.rel) }
                            if t.colour != .none || self.tagColours[t.name] == nil { self.tagColours[t.name] = t.colour }
                        }
                    }
                    self.log(.tagged, "Tagged \(tag) (\(written.count.formatted()) \(written.count == 1 ? "file" : "files") in \(place))", written.map(\.rel))
                    self.keepUndo(step); self.save()
                }
                Recents.shared.used(tags: [tag])
                self.tick += 1
                let n = written.count
                if n == 0 && bad == 0 {
                    self.say("Nothing to tag: every file in \(place) has the tag \(tag) already" + (cut ? " (only the first 3,000 files were looked at)." : "."))
                    return
                }
                var words = "\(n.formatted()) \(n == 1 ? "file" : "files") in \(place) now \(n == 1 ? "has" : "have") the tag \(tag)"
                if n == 0 { words = "Could not tag the \(bad.formatted()) files in \(place)" }
                else if bad > 0 { words += ". \(bad.formatted()) could not be changed" }
                if cut { words += ". Only the first 3,000 files were looked at" }
                self.say(words + ".", error: bad > 0 && n == 0, undo: n > 0)
            }
        }
    }

    // MARK: Tags that look the same, tags no file uses

    /// Joins several tags into one: every file that carries one of `others` gets `target` instead. One Undo.
    func joinTags(_ others: [String], into target: String) {
        let paths = Array(Set(others.flatMap { tagIndex[$0] ?? [] }))
        let colour = tagColours[target] ?? .none
        let step = startUndo("Join tags", tagPaths: paths)
        var failed = 0
        for p in paths {
            var names = tags(of: p).map(\.name)
            for old in others { names = TagWork.renamed(names, from: old, to: target) }
            if !setTags(names, on: p, colourOverride: [target: colour]) { failed += 1 }
        }
        for old in others {
            library.tagRenamed(from: old, to: target)
            Recents.shared.tagRenamed(from: old, to: target)
            if tagIndex[old]?.isEmpty ?? true { tagIndex[old] = nil }
        }
        keepUndo(step)
        save(); tick += 1
        if failed > 0 { say("\(failed) of \(paths.count) files could not be changed. The rest are.", error: true); return }
        say("Joined into \(target) on \(paths.count) files", undo: true)
    }

    /// Look-alike groups he said are not the same (this Mac only).
    var notSameTags: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: isDemo ? "demoNotSameTags" : "notSameTags") ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: isDemo ? "demoNotSameTags" : "notSameTags"); tick += 1 }
    }

    static func sameKey(_ names: [String]) -> String { names.map { $0.lowercased() }.sorted().joined(separator: "|") }

    /// Look-alike tags not set aside.
    var lookAlikeTags: [[String]] {
        let uses = tagIndex.mapValues(\.count)
        let skip = notSameTags
        return TagWork.lookAlikes(Array(tagIndex.keys), uses: uses).filter { !skip.contains(Self.sameKey($0)) }
    }

    var unusedTags: [String] { library.unusedTags(onFiles: Set(tagIndex.keys).union(library.webLinkTags)) }

    func forgetTags(_ names: [String]) {
        keepUndo(startUndo(names.count == 1 ? "Remove tag name" : "Remove tag names"))
        for n in names { library.forgetTag(n) }
        save(); tick += 1
        say(names.count == 1 ? "\(names[0]) is gone from automatic tags, kept searches and tag sets." : "\(names.count) tag names are gone from automatic tags, kept searches and tag sets.", undo: true)
    }

    // MARK: Tag sets

    /// Puts a set's tags (and its group) on files at once.
    func apply(set: TagSet, to paths: [String]) {
        keepUndo(startUndo("Tag set \(set.name)", tagPaths: paths))
        for p in paths {
            var names = tags(of: p).map(\.name)
            for t in set.tags where !names.contains(where: { $0.lowercased() == t.lowercased() }) { names.append(t) }
            _ = setTags(names, on: p)
            if let g = set.group { library.setMember(path: p, of: g, member: true) }
            library.touch(path: p); remember(p)
        }
        log(.tagged, "Tag set \(set.name): " + set.tags.joined(separator: ", "), paths)
        save(); tick += 1
    }

    // MARK: Inbox suggestion

    private var memoryKey: String { isDemo ? "demoInboxMemory" : "inboxMemory" }

    func loadInboxMemory() {
        if isDemo { UserDefaults.standard.removeObject(forKey: memoryKey) }
        if let d = UserDefaults.standard.data(forKey: memoryKey), let m = try? JSONDecoder().decode(InboxMemory.self, from: d) { inboxMemory = m }
    }

    func saveInboxMemory() {
        if let d = try? JSONEncoder().encode(inboxMemory) { UserDefaults.standard.set(d, forKey: memoryKey) }
    }

    /// The folder files like this one went to before, when that folder is still there.
    func suggestedFolder(for item: InboxItem) -> String? {
        inboxMemory.suggest(for: item.name) { [self] f in
            var dir: ObjCBool = false
            return FileManager.default.fileExists(atPath: url(f).path, isDirectory: &dir) && dir.boolValue
        }
    }

    // MARK: Screenshots

    static var screenshotsOn: Bool {
        get { UserDefaults.standard.object(forKey: "screenshotsOn") as? Bool ?? false }
        set {
            UserDefaults.standard.set(newValue, forKey: "screenshotsOn")
            if newValue { UserDefaults.standard.set(Date(), forKey: "screenshotsSince") }
        }
    }

    /// Where the Mac keeps new screenshots (Screenshot app › Options › Save to); the Desktop unless changed.
    var screenshotFolder: URL {
        if isDemo { return desktopFolder }
        if let place = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location"), !place.isEmpty {
            return URL(fileURLWithPath: (place as NSString).expandingTildeInPath)
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
    }

    /// The screenshot folder as a place in iCloud Drive, or nil when it is outside (then nothing is done).
    var screenshotPlace: String? { path(of: screenshotFolder) }

    /// New screenshots (since the switch was turned on) get "2026-12-16 Screenshot 17.30.12.png" and the tag Screenshot.
    func runScreenshots() {
        guard Self.screenshotsOn, !screenshotsRunning, let place = screenshotPlace else { return }
        let since = UserDefaults.standard.object(forKey: "screenshotsSince") as? Date ?? Date()
        let items = (try? FileManager.default.contentsOfDirectory(at: screenshotFolder, includingPropertiesForKeys: [.addedToDirectoryDateKey, .creationDateKey],
                                                                  options: [.skipsHiddenFiles])) ?? []
        var done = 0
        screenshotsRunning = true
        defer { screenshotsRunning = false }
        // Each screenshot is renamed once only (known by the moment it was made): a name he gives it later is kept.
        let seenKey = isDemo ? "demoScreenshotsSeen" : "screenshotsSeen"
        var seen = UserDefaults.standard.stringArray(forKey: seenKey) ?? []
        for u in items {
            let v = try? u.resourceValues(forKeys: [.addedToDirectoryDateKey, .creationDateKey])
            guard let made = v?.creationDate, (v?.addedToDirectoryDate ?? made) >= since else { continue }
            let stamp = String(format: "%.3f", made.timeIntervalSinceReferenceDate)
            guard !seen.contains(stamp) else { continue }
            let name0 = u.lastPathComponent
            // The Mac's own name, or the Mac's own mark for a screenshot on a picture that still has the Mac's
            // date-and-time name (another language); a picture he named himself is left alone.
            let macStamp = name0.range(of: "\\d{4}-\\d{2}-\\d{2}.*\\d{1,2}[.:]\\d{2}[.:]\\d{2}", options: .regularExpression) != nil
            guard Screenshots.looksLikeScreenshot(name0)
                    || (FileKind.of(name: name0) == .photo && !name0.hasPrefix("20") && macStamp && isScreenCapture(u)) else { continue }
            var name = Screenshots.newName(made: made, ending: u.pathExtension)
            var n = 2
            while FileManager.default.fileExists(atPath: u.deletingLastPathComponent().appendingPathComponent(name).path) {
                let base = Screenshots.newName(made: made, ending: "")
                name = "\(base) \(n)" + (u.pathExtension.isEmpty ? "" : "." + u.pathExtension.lowercased()); n += 1
            }
            let target = u.deletingLastPathComponent().appendingPathComponent(name)
            guard (try? FileManager.default.moveItem(at: u, to: target)) != nil else { continue }
            seen.append(stamp)
            UserDefaults.standard.set(Array(seen.suffix(500)), forKey: seenKey)
            let p = Rules.join(place, name)
            var names = tags(of: p).map(\.name)
            if !names.contains("Screenshot") { names.append("Screenshot") }
            _ = setTags(names, on: p)
            done += 1
        }
        if done > 0 {
            tick += 1
            readInbox()
            say(done == 1 ? "1 new screenshot named with its date and tagged Screenshot." : "\(done) new screenshots named with their date and tagged Screenshot.")
        }
    }

    private func isScreenCapture(_ u: URL) -> Bool {
        guard let item = MDItemCreateWithURL(nil, u as CFURL),
              let value = MDItemCopyAttribute(item, "kMDItemIsScreenCapture" as CFString) as? Bool else { return false }
        return value
    }

    // MARK: Groups: open all, copy all

    /// Opens every file of a group (folders are left out).
    func openAll(_ id: UUID) {
        let urls = groupURLs(id)
        if urls.isEmpty { say("This group has no files to open.", error: true); return }
        var failed = 0
        for u in urls { if !NSWorkspace.shared.open(u) { failed += 1 } else if let p = path(of: u) { library.touch(path: p) } }
        save(keepsUndo: true)
        say(failed == 0 ? "Opened \(urls.count) files." : "Opened \(urls.count - failed). \(failed) could not be opened.", error: failed > 0)
    }

    /// Copies every file of a group into a folder you choose (any folder, a USB stick too). Nothing is overwritten:
    /// a name that is there gets " 2". A file only in iCloud is downloaded first.
    func copyGroup(_ id: UUID) {
        guard let g = library.liveGroups.first(where: { $0.id == id }) else { return }
        let urls = groupURLs(id)
        if urls.isEmpty { say("This group has no files to copy.", error: true); return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false; panel.canChooseDirectories = true; panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Copy here"
        panel.message = "Choose where the \(urls.count) files of \(g.name) go: any folder, also a USB stick. The files in the group stay where they are."
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        copyProgress = "Copying 0 of \(urls.count)…"
        Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            var done = 0
            var problems: [String] = []
            for (i, u) in urls.enumerated() {
                let ext = u.pathExtension
                var target = folder.appendingPathComponent(u.lastPathComponent)
                var n = 2
                while fm.fileExists(atPath: target.path) {
                    target = folder.appendingPathComponent(u.deletingPathExtension().lastPathComponent + " \(n)" + (ext.isEmpty ? "" : "." + ext)); n += 1
                }
                // Reading through the Mac's coordinator brings a file that is only in iCloud down first.
                var coordError: NSError?
                var copyError: Error?
                NSFileCoordinator().coordinate(readingItemAt: u, options: [], error: &coordError) { real in
                    do { try fm.copyItem(at: real, to: target) } catch { copyError = error }
                }
                if let e = coordError ?? (copyError as NSError?) { problems.append("\(u.lastPathComponent): \(e.localizedDescription)") } else { done += 1 }
                let line = "Copying \(i + 1) of \(urls.count)…"
                await MainActor.run { self.copyProgress = line }
            }
            let failed = problems
            let copied = done
            await MainActor.run {
                self.copyProgress = nil
                if failed.isEmpty {
                    self.say("Copied \(copied) files to \(folder.lastPathComponent).")
                    NSWorkspace.shared.activateFileViewerSelecting([folder])
                } else {
                    self.say("Copied \(copied). Not copied — " + failed.joined(separator: " "), error: true)
                }
            }
        }
    }

    // MARK: Favourite folders

    func isFavourite(_ folder: String) -> Bool { library.favouriteFolders.contains(folder) }

    func setFavourite(_ on: Bool, _ folder: String) {
        keepUndo(startUndo(on ? "Favourite folder" : "Not a favourite"))
        library.setFavourite(on, folder: folder)
        save(); tick += 1
        say(on ? "Kept at the top of the Folders page." : "No longer a favourite folder.", undo: true)
    }

    // MARK: Put back from the Trash

    /// Files removed in the app that may still be in the Trash; ones that went back already are forgotten.
    func removedFiles() -> [RemovedFile] {
        let fm = FileManager.default
        var list = RemovedLog.all(demo: isDemo)
        let before = list.count
        list.removeAll { !fm.fileExists(atPath: $0.trash) && fm.fileExists(atPath: url($0.path).path) }
        if list.count != before { RemovedLog.save(list, demo: isDemo) }
        return list.sorted { $0.when > $1.when }
    }

    /// Moves a removed file from the Trash back to where it was (its folder is made again when it is gone).
    func putBack(_ item: RemovedFile) {
        let fm = FileManager.default
        let from = URL(fileURLWithPath: item.trash)
        let to = url(item.path)
        let name = (item.path as NSString).lastPathComponent
        guard fm.fileExists(atPath: from.path) else {
            say("\(name) is no longer in the Trash (the Trash was emptied).", error: true); return
        }
        if fm.fileExists(atPath: to.path) { say("There is something called \(name) in its old place again. Nothing was moved.", error: true); return }
        do {
            try fm.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.moveItem(at: from, to: to)
        } catch {
            say("Could not put back \(name): \(error.localizedDescription)", error: true); return
        }
        RemovedLog.forget(item, demo: isDemo)
        library.touch(path: item.path); remember(item.path)
        save(); tick += 1
        readAllTags()
        say("\(name) is back in \(placeWords(Rules.parent(of: item.path))).")
    }

    // MARK: Empty folders

    /// Folders inside a folder with nothing in them (only the Mac's hidden .DS_Store counts as nothing).
    /// The top links (Desktop, Documents) and the app's own folder are never offered. At most 20,000 looked at.
    nonisolated static func emptyFolders(under base: URL, root: URL) -> [String] {
        let fm = FileManager.default
        var out: [String] = []
        guard let e = fm.enumerator(at: base, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey, .isSymbolicLinkKey],
                                    options: [.skipsPackageDescendants]) else { return [] }
        var seen = 0
        while let u = e.nextObject() as? URL {
            seen += 1; if seen > 20000 { break }
            let name = u.lastPathComponent
            if name.hasPrefix(".") { e.skipDescendants(); continue }
            let v = try? u.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .isSymbolicLinkKey])
            guard v?.isDirectory == true, v?.isPackage != true, v?.isSymbolicLink != true else { continue }
            guard let rel = Rules.relativePath(of: u, root: root), !rel.isEmpty, rel != AppModel.ownFolder, !rel.hasPrefix(AppModel.ownFolder + "/") else {
                e.skipDescendants(); continue
            }
            // Desktop and Documents at the top belong to the Mac, also where they are real folders in iCloud Drive.
            if rel == "Desktop" || rel == "Documents" { continue }
            if isEmptyFolder(u) { out.append(rel) }
        }
        return out.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// Truly empty: nothing inside but the Mac's own .DS_Store. A hidden file, an iCloud placeholder or a folder's
    /// own icon counts as something; a folder that cannot be read is never empty.
    nonisolated static func isEmptyFolder(_ u: URL) -> Bool {
        let v = try? u.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .isSymbolicLinkKey])
        guard v?.isDirectory == true, v?.isPackage != true, v?.isSymbolicLink != true,
              let inside = try? FileManager.default.contentsOfDirectory(atPath: u.path) else { return false }
        return inside.allSatisfy { $0 == ".DS_Store" }
    }
}
