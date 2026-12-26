import SwiftUI
import AppKit
import PDFKit
import Quartz
import UserNotifications
import FileMateCore

// What 0.3 adds to the app's work (his 41 picks): undo, pins, due dates and reminders, tag rename and colour,
// automatic tags, groups from a folder, the Inbox of new Downloads, Quick Look, and the group's files as one PDF,
// one zip or one mail. The screens are in Views03.swift.

/// The last thing done, so Undo (⌘Z) can take it back: the app's own list as it was, tags as they were,
/// and files to put back where they were (from a rename, a move, or the Trash).
@MainActor
final class UndoStep {
    let words: String
    let library: Library
    var tags: [String: [String]] = [:]
    var moves: [(now: URL, back: URL)] = []
    init(words: String, library: Library) { self.words = words; self.library = library }
}

/// A new file in Downloads, waiting to be put away.
struct InboxItem: Identifiable, Hashable {
    let url: URL
    let added: Date
    /// 0.4: "Downloads" or "Desktop".
    var place = "Downloads"
    var id: String { url.path }
    var name: String { url.lastPathComponent }
}

extension AppModel {
    // MARK: Undo

    func startUndo(_ words: String, tagPaths: [String] = []) -> UndoStep {
        let step = UndoStep(words: words, library: library)
        for p in tagPaths { step.tags[p] = tags(of: p).map(\.name) }
        return step
    }

    func keepUndo(_ step: UndoStep) {
        undoStep = step
        undoArmed = true
        // The work that made the step saves in this same turn; after it, a save means some other change.
        Task { @MainActor [weak self] in self?.undoArmed = false }
    }

    /// Takes back the last thing done. Files go back first, then tags, then the app's own list.
    func undo() {
        guard let step = undoStep else { say("There is nothing to undo.", error: true); return }
        undoStep = nil
        let fm = FileManager.default
        var problems: [String] = []
        var stayed: [(now: URL, back: URL)] = []
        // Two rounds through a passing name, so swapped names (a → b, b → a) go back too.
        var passing: [(via: URL, move: (now: URL, back: URL))] = []
        for move in step.moves.reversed() {
            guard fm.fileExists(atPath: move.now.path) else {
                problems.append("\(move.now.lastPathComponent) is no longer there."); stayed.append(move); continue
            }
            let via = move.now.deletingLastPathComponent().appendingPathComponent("\(move.now.deletingPathExtension().lastPathComponent) (undo \(UUID().uuidString.prefix(6)))" + (move.now.pathExtension.isEmpty ? "" : ".\(move.now.pathExtension)"))
            do { try fm.moveItem(at: move.now, to: via); passing.append((via, move)) }
            catch { problems.append("\(move.now.lastPathComponent): \(error.localizedDescription)"); stayed.append(move) }
        }
        for item in passing {
            if fm.fileExists(atPath: item.move.back.path) {
                problems.append("\(item.move.back.lastPathComponent): something with this name is there again.")
                if (try? fm.moveItem(at: item.via, to: item.move.now)) == nil { problems.append("It is kept as \(item.via.lastPathComponent).") }
                stayed.append(item.move); continue
            }
            do { try fm.moveItem(at: item.via, to: item.move.back) } catch {
                problems.append("\(item.move.back.lastPathComponent): \(error.localizedDescription)")
                if (try? fm.moveItem(at: item.via, to: item.move.now)) == nil { problems.append("It is kept as \(item.via.lastPathComponent).") }
                stayed.append(item.move)
            }
        }
        for (path, names) in step.tags { setTags(names, on: path) }
        library.restore(step.library)
        // A file that did not go back keeps its notes, groups, pin and due date where it is now.
        for move in stayed {
            if let was = path(of: move.back), let now = path(of: move.now), fm.fileExists(atPath: move.now.path) { library.pathChanged(from: was, to: now) }
        }
        tagCache = [:]
        if !step.moves.isEmpty { readAllTags(); readInbox() }
        save()
        heal()
        tick += 1
        Reminders.shared.planAll(self)
        if problems.isEmpty { say("Undone: \(step.words)") } else { say("Partly undone — " + problems.joined(separator: " "), error: true) }
    }

    // MARK: Pins and due dates

    func setPinned(_ on: Bool, _ paths: [String]) {
        keepUndo(startUndo(on ? "Pin" : "Unpin"))
        for p in paths { library.setPinned(on, path: p); remember(p) }
        save(); tick += 1
        say(on ? (paths.count == 1 ? "Pinned to the start page" : "Pinned \(paths.count) to the start page") : "No longer pinned", undo: true)
    }

    func isPinned(_ path: String) -> Bool { library.record(forPath: path)?.pinned != nil }

    // MARK: Tags: rename, join, colour

    /// Renames a tag on every file that carries it, or joins it into another; gives every file the colour.
    /// Returns why not, or nil.
    func renameTag(_ old: String, to typed: String, colour: TagColour) -> String? {
        let new = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if let problem = FileTags.nameProblem(new) { return problem }
        let paths = tagIndex[old] ?? []
        let target = tagIndex.keys.first { $0.lowercased() == new.lowercased() && $0 != old } ?? new
        let step = startUndo(old == target ? "Tag colour" : "Rename tag", tagPaths: paths)
        var failed = 0
        for p in paths {
            let names = TagWork.renamed(tags(of: p).map(\.name), from: old, to: target)
            if !setTags(names, on: p, colourOverride: [target: colour]) { failed += 1 }
        }
        if old != target {
            library.tagRenamed(from: old, to: target)
            Recents.shared.tagRenamed(from: old, to: target)
            if tagIndex[old]?.isEmpty ?? true { tagIndex[old] = nil }
        }
        tagColours[target] = colour
        keepUndo(step)
        save(); tick += 1
        if case .tag(let shown) = page, shown == old { page = .tag(target) }
        if failed > 0 { return "\(failed) of \(paths.count) files could not be changed. The rest are." }
        say(old == target ? "Colour changed on \(paths.count) files" : "\(old) is now \(target) on \(paths.count) files", undo: true)
        return nil
    }

    // MARK: Automatic tags

    /// Files that arrived in a rule's folder since the rule was made get its tag. Runs when the app comes to the front.
    func runRules() {
        runNameRules05()
        guard !library.liveRules.isEmpty, !store.readOnly, !rulesRunning else { return }
        // Each rule looks only at files added since its last look, so a tag taken off by hand does not come back.
        let checkedKey = isDemo ? "demoRuleChecked" : "ruleChecked"
        let checked = UserDefaults.standard.dictionary(forKey: checkedKey) as? [String: Date] ?? [:]
        let rules = library.liveRules.map { rule -> TagRule in
            var r = rule
            if let last = checked[rule.id.uuidString], last > r.since { r.since = last }
            return r
        }
        let started = Date()
        rulesRunning = true
        let root = self.root
        Task.detached(priority: .utility) {
            var hits: [(path: String, tag: String)] = []
            for rule in rules {
                let base = Rules.url(forPath: rule.folder, root: root)
                guard let e = FileManager.default.enumerator(at: base, includingPropertiesForKeys: [.addedToDirectoryDateKey, .isDirectoryKey],
                                                             options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
                var seen = 0
                while let u = e.nextObject() as? URL {
                    seen += 1; if seen > 3000 { break }
                    let v = try? u.resourceValues(forKeys: [.addedToDirectoryDateKey, .isDirectoryKey])
                    if v?.isDirectory == true { continue }
                    guard let rel = Rules.relativePath(of: u, root: root), rule.applies(toPath: rel, added: v?.addedToDirectoryDate) else { continue }
                    if !FileTags.read(u).contains(where: { $0.name.lowercased() == rule.tag.lowercased() }) { hits.append((rel, rule.tag)) }
                }
            }
            let found = hits
            await MainActor.run {
                self.rulesRunning = false
                var marks = UserDefaults.standard.dictionary(forKey: checkedKey) as? [String: Date] ?? [:]
                for r in rules { marks[r.id.uuidString] = started }
                UserDefaults.standard.set(marks, forKey: checkedKey)
                var done = 0
                for hit in found {
                    var names = self.tags(of: hit.path).map(\.name)
                    guard !names.contains(where: { $0.lowercased() == hit.tag.lowercased() }) else { continue }
                    names.append(hit.tag)
                    if self.setTags(names, on: hit.path) { done += 1 }
                }
                if done > 0 { self.tick += 1; self.say(done == 1 ? "Automatic tag: 1 new file tagged" : "Automatic tags: \(done) new files tagged") }
            }
        }
    }

    /// Makes a rule; with `alsoNow`, the files already in the folder get the tag too (looked at in the background).
    func addRule(folder: String, tag: String, alsoNow: Bool) {
        _ = library.addRule(folder: folder, tag: tag)
        save(); tick += 1
        let place = (folder as NSString).lastPathComponent
        guard alsoNow else { say("New files in \(place) get the tag \(tag)."); return }
        say("New files in \(place) get \(tag). Tagging the files there now…")
        let base = url(folder)
        let root = self.root
        Task.detached(priority: .userInitiated) {
            var missing: [String] = []
            if let e = FileManager.default.enumerator(at: base, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
                var seen = 0
                while let u = e.nextObject() as? URL {
                    if (try? u.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true { continue }
                    seen += 1; if seen > 3000 { break }
                    guard let rel = Rules.relativePath(of: u, root: root), !rel.isEmpty else { continue }
                    if !FileTags.read(u).contains(where: { $0.name.lowercased() == tag.lowercased() }) { missing.append(rel) }
                }
            }
            let found = missing
            await MainActor.run {
                let step = self.startUndo("Automatic tag", tagPaths: found)
                var done = 0
                for p in found {
                    var names = self.tags(of: p).map(\.name)
                    if !names.contains(where: { $0.lowercased() == tag.lowercased() }) { names.append(tag); if self.setTags(names, on: p) { done += 1 } }
                }
                if done > 0 { self.keepUndo(step); self.save() }
                self.tick += 1
                self.say("New files in \(place) get \(tag). \(done) files there now have it.", undo: done > 0)
            }
        }
    }


    // MARK: Groups

    /// A new group with the files of a folder, opened at once. With `deep` (0.4), also the files in the folders
    /// inside it (hidden files and the app's own folder left out; an app or other package counts as one file;
    /// at most 3,000).
    func makeGroup(fromFolder folder: String, deep: Bool = false) {
        guard deep else { finishGroup(fromFolder: folder, files: contents(of: folder).filter { !$0.isFolder }.map(\.path), deep: false, capped: false); return }
        // The folders inside are looked through in the background, so a big folder never stops the window.
        let base = url(folder), root = self.root, aliases = self.aliases
        say("Looking through \(folder.isEmpty ? "iCloud Drive" : (folder as NSString).lastPathComponent)…")
        Task.detached(priority: .userInitiated) {
            var files: [String] = []
            var capped = false
            if let e = FileManager.default.enumerator(at: base, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
                                                      options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
                while let u = e.nextObject() as? URL {
                    let v = try? u.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
                    if v?.isDirectory == true && v?.isPackage != true { continue }
                    guard let p = Rules.relativePath(of: u, root: root, aliases: aliases), !p.isEmpty,
                          p != AppModel.ownFolder, !p.hasPrefix(AppModel.ownFolder + "/") else { continue }
                    if files.count >= 3000 { capped = true; break }
                    files.append(p)
                }
            }
            files.sort { $0.localizedStandardCompare($1) == .orderedAscending }
            let found = files, cut = capped
            await MainActor.run { self.finishGroup(fromFolder: folder, files: found, deep: true, capped: cut) }
        }
    }

    private func finishGroup(fromFolder folder: String, files: [String], deep: Bool, capped: Bool) {
        var name = folder.isEmpty ? "iCloud Drive" : (folder as NSString).lastPathComponent
        let taken = Set(library.liveGroups.map { $0.name.lowercased() })
        if taken.contains(name.lowercased()) {
            var n = 2
            while taken.contains("\(name) \(n)".lowercased()) { n += 1 }
            name = "\(name) \(n)"
        }
        keepUndo(startUndo("Make group"))
        let colour = Palette.groupColours[Picks.stableIndex(of: name, count: Palette.groupColours.count)]
        let group = library.addGroup(name: name, colour: colour, symbol: "folder")
        for p in files { library.setMember(path: p, of: group.id, member: true); remember(p) }
        save()
        search = ""
        page = .group(group.id)
        tick += 1
        say("Made the group \(name) with \(files.count) files" + (deep ? ", also from the folders inside" : "")
            + (capped ? ". Only the first 3,000 were taken" : "") + ". They stay where they are.", undo: true)
    }

    /// The files of a group, as places on the Mac (only the ones that are there).
    func groupURLs(_ id: UUID) -> [URL] {
        guard let g = library.liveGroups.first(where: { $0.id == id }) else { return [] }
        return library.paths(of: g).map(url).filter { FileManager.default.fileExists(atPath: $0.path) && !isFolder(at: $0) }
    }

    private func isFolder(at u: URL) -> Bool {
        let v = try? u.resolvingSymlinksInPath().resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        return (v?.isDirectory ?? false) && !(v?.isPackage ?? false)
    }

    /// The PDFs of a group as one PDF, in the group's order. Asks where to keep it.
    func combinePDFs(_ id: UUID) {
        guard let g = library.liveGroups.first(where: { $0.id == id }) else { return }
        let pdfs = groupURLs(id).filter { $0.pathExtension.lowercased() == "pdf" }
        let here = pdfs.filter { entry(path(of: $0) ?? "").downloaded }
        if pdfs.isEmpty { say("This group has no PDF files.", error: true); return }
        if here.count < pdfs.count {
            for u in pdfs where !here.contains(u) { try? FileManager.default.startDownloadingUbiquitousItem(at: u) }
            say("\(pdfs.count - here.count) PDFs are only in iCloud. They are downloading now; try again in a moment.", error: true)
            return
        }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(g.name) together.pdf"
        panel.directoryURL = pdfs[0].deletingLastPathComponent()
        panel.allowedContentTypes = [.pdf]
        panel.message = "The \(pdfs.count) PDFs of \(g.name), one after the other, in one new PDF. The PDFs themselves stay as they are."
        panel.prompt = "Make PDF"
        guard panel.runModal() == .OK, let out = panel.url else { return }
        let doc = PDFDocument()
        var bad: [String] = []
        for u in pdfs {
            guard let part = PDFDocument(url: u) else { bad.append(u.lastPathComponent); continue }
            for i in 0..<part.pageCount { if let page = part.page(at: i) { doc.insert(page, at: doc.pageCount) } }
        }
        if doc.pageCount == 0 || !doc.write(to: out) { say("Could not make the PDF.", error: true); return }
        tick += 1
        say("Made \(out.lastPathComponent): \(doc.pageCount) pages" + (bad.isEmpty ? "." : ". Could not read: " + bad.joined(separator: ", ")), error: !bad.isEmpty)
    }

    /// The files of a group in one zip file. Asks where to keep it.
    func zipGroup(_ id: UUID) {
        guard let g = library.liveGroups.first(where: { $0.id == id }) else { return }
        let urls = groupURLs(id)
        if urls.isEmpty { say("This group has no files to put in a zip.", error: true); return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(g.name).zip"
        panel.directoryURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
        panel.allowedContentTypes = [.zip]
        panel.message = "A zip file with the \(urls.count) files of \(g.name). The files themselves stay where they are."
        panel.prompt = "Make zip"
        guard panel.runModal() == .OK, let out = panel.url else { return }
        say("Making the zip file…")
        let name = g.name.replacingOccurrences(of: "/", with: "-")
        Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            let work = fm.temporaryDirectory.appendingPathComponent("AMS File Mate zip " + UUID().uuidString)
            let folder = work.appendingPathComponent(name)
            var problem: String?
            do {
                try fm.createDirectory(at: folder, withIntermediateDirectories: true)
                var used = Set<String>()
                for u in urls {
                    var target = u.lastPathComponent
                    var n = 2
                    while used.contains(target.lowercased()) {
                        let ext = u.pathExtension
                        target = u.deletingPathExtension().lastPathComponent + " \(n)" + (ext.isEmpty ? "" : "." + ext); n += 1
                    }
                    used.insert(target.lowercased())
                    try fm.copyItem(at: u, to: folder.appendingPathComponent(target))
                }
                try? fm.removeItem(at: out)
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
                p.arguments = ["-c", "-k", "--keepParent", folder.path, out.path]
                try p.run(); p.waitUntilExit()
                if p.terminationStatus != 0 { problem = "The zip file could not be made." }
            } catch {
                problem = "The zip file could not be made: \(error.localizedDescription)"
            }
            try? fm.removeItem(at: work)
            let outcome = problem
            await MainActor.run {
                if let outcome { self.say(outcome, error: true) } else { self.say("Made \(out.lastPathComponent) with \(urls.count) files."); NSWorkspace.shared.activateFileViewerSelecting([out]) }
            }
        }
    }

    /// A new mail with the files of a group attached; you write and send it yourself.
    func emailGroup(_ id: UUID) {
        guard let g = library.liveGroups.first(where: { $0.id == id }) else { return }
        let urls = groupURLs(id)
        if urls.isEmpty { say("This group has no files to send.", error: true); return }
        guard let service = NSSharingService(named: .composeEmail) else { say("This Mac has no mail app that can take files.", error: true); return }
        service.subject = g.name
        var items: [Any] = []
        if !g.note.isEmpty { items.append(g.note) }
        items.append(contentsOf: urls)
        if service.canPerform(withItems: items) { service.perform(withItems: items) } else { say("The mail app could not take these files.", error: true) }
    }

    // MARK: Files

    /// Starts bringing files that are only in iCloud onto this Mac.
    func download(_ paths: [String]) {
        var n = 0
        for p in paths where !entry(p).downloaded {
            if isDemo { Demo.cloudOnly.remove(p); n += 1; continue }
            if (try? FileManager.default.startDownloadingUbiquitousItem(at: url(p))) != nil { n += 1 }
        }
        tick += 1
        say(n == 0 ? "These files are already on this Mac." : (n == 1 ? "Downloading 1 file from iCloud…" : "Downloading \(n) files from iCloud…"))
    }

    /// Several files renamed at once. Nothing is overwritten.
    func renameMany(_ paths: [String], to names: [String]) -> String? {
        guard paths.count == names.count else { return "Something went wrong; nothing was renamed." }
        let fm = FileManager.default
        if paths.contains(where: { p in paths.contains { $0 != p && p.hasPrefix($0 + "/") } }) {
            return "A folder and a file inside it are both chosen. Rename them one at a time. Nothing was renamed."
        }
        if let clash = Renamer.clash(names, parents: paths.map { Rules.parent(of: $0) }) { return clash + " Nothing was renamed." }
        for (p, n) in zip(paths, names) where n != (p as NSString).lastPathComponent {
            let target = Rules.join(Rules.parent(of: p), n)
            if fm.fileExists(atPath: url(target).path) && target.lowercased() != p.lowercased() && !paths.contains(target) {
                return "There is already a \"\(n)\" in its folder. Nothing was renamed."
            }
        }
        let step = startUndo("Rename \(paths.count) files")
        var done = 0
        var problems: [String] = []
        // Two rounds through a passing name, so names can be swapped (a → b, b → a).
        var passing: [(from: String, via: String, to: String)] = []
        for (p, n) in zip(paths, names) where n != (p as NSString).lastPathComponent {
            if isFixed(p) { problems.append("\((p as NSString).lastPathComponent): this folder belongs to the Mac."); continue }
            let base = ((p as NSString).lastPathComponent as NSString)
            let via = Rules.join(Rules.parent(of: p), "\(base.deletingPathExtension) (renaming \(UUID().uuidString.prefix(6)))" + (base.pathExtension.isEmpty ? "" : ".\(base.pathExtension)"))
            do { try fm.moveItem(at: url(p), to: url(via)); passing.append((p, via, Rules.join(Rules.parent(of: p), n))) }
            catch { problems.append("\((p as NSString).lastPathComponent): \(error.localizedDescription)") }
        }
        for item in passing {
            do {
                try fm.moveItem(at: url(item.via), to: url(item.to))
                step.moves.append((now: url(item.to), back: url(item.from)))
                library.pathChanged(from: item.from, to: item.to)
                done += 1
            } catch {
                try? fm.moveItem(at: url(item.via), to: url(item.from))
                problems.append("\((item.from as NSString).lastPathComponent): \(error.localizedDescription)")
            }
        }
        for record in library.files where !record.removed { if passing.contains(where: { $0.to == record.path }) { bookmarks.set(record.id, url: url(record.path)) } }
        tagCache = [:]
        readAllTags()
        keepUndo(step)
        save(); tick += 1
        if problems.isEmpty { say("Renamed \(done) files", undo: true); return nil }
        say("Renamed \(done). Not renamed — " + problems.joined(separator: " "), error: true)
        return nil
    }

    /// The day a file was made (for "the file's date" in Rename).
    func madeDate(_ path: String) -> Date {
        (try? url(path).resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? Date()
    }

    func copyLink(_ path: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(AppLinks.fileLink(path: path).absoluteString, forType: .string)
        say("Link copied. Paste it anywhere (PARAGON, a note, a mail): a click opens this file in File Mate.")
    }

    func paragonTask(_ path: String) {
        let link = AppLinks.paragonTask(path: path)
        if NSWorkspace.shared.urlForApplication(toOpen: link) == nil { say("PARAGON is not on this Mac.", error: true); return }
        NSWorkspace.shared.open(link)
        say("Sent to PARAGON's Inbox as a task, with a link back to the file.")
    }

    // MARK: Inbox (new files in Downloads)

    var downloadsFolder: URL {
        isDemo ? root.deletingLastPathComponent().appendingPathComponent("Downloads")
               : FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
    }

    /// 0.4: the Desktop as a second Inbox (Settings › Inbox; off at first).
    var desktopFolder: URL {
        isDemo ? root.deletingLastPathComponent().appendingPathComponent("Desktop")
               : FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
    }

    static var inboxDesktop: Bool {
        get { UserDefaults.standard.object(forKey: "inboxDesktop") as? Bool ?? false }
        set { UserDefaults.standard.set(newValue, forKey: "inboxDesktop") }
    }

    /// Files added to Downloads (and, when switched on, the Desktop) in the last 30 days that were not put away or kept.
    func readInbox() {
        let kept = Set(UserDefaults.standard.stringArray(forKey: isDemo ? "demoInboxKept" : "inboxKept") ?? [])
        let since = Date().addingTimeInterval(-30 * 86400)
        var places: [(URL, String)] = [(downloadsFolder, "Downloads")]
        if Self.inboxDesktop || isDemo { places.append((desktopFolder, "Desktop")) }
        places += inboxExtraPlaces05()
        var out: [InboxItem] = []
        for (folder, place) in places {
            let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.addedToDirectoryDateKey, .creationDateKey],
                                                                      options: [.skipsHiddenFiles])) ?? []
            out += items.compactMap { u in
                let v = try? u.resourceValues(forKeys: [.addedToDirectoryDateKey, .creationDateKey])
                let added = v?.addedToDirectoryDate ?? v?.creationDate ?? .distantPast
                guard added >= since, !kept.contains(u.lastPathComponent + "|" + String(Int(added.timeIntervalSince1970))) else { return nil }
                if u.pathExtension == "download" || u.pathExtension == "crdownload" { return nil }
                return InboxItem(url: u, added: added, place: place)
            }
        }
        inbox = out.sorted { $0.added > $1.added }
        applyPutAwayRules05()
        refreshWidgets05()
    }

    /// Leaves files in Downloads and takes them off the Inbox.
    func keepInDownloads(_ items: [InboxItem]) {
        let key = isDemo ? "demoInboxKept" : "inboxKept"
        var kept = UserDefaults.standard.stringArray(forKey: key) ?? []
        kept += items.map { $0.name + "|" + String(Int($0.added.timeIntervalSince1970)) }
        UserDefaults.standard.set(Array(kept.suffix(500)), forKey: key)
        readInbox()
        say(items.count == 1 ? "Kept where it is, off the Inbox." : "Kept \(items.count) where they are, off the Inbox.")
    }

    /// Moves new Downloads into a folder of iCloud Drive, then opens their details to tag them.
    func putAway(_ items: [InboxItem], toFolder folder: String) {
        let fm = FileManager.default
        let step = startUndo("Put away")
        var moved: [String] = []
        var problems: [String] = []
        for item in items {
            let target = Rules.join(folder, item.name)
            if fm.fileExists(atPath: url(target).path) { problems.append("\(item.name): the folder already has a file with this name."); continue }
            do {
                try fm.moveItem(at: item.url, to: url(target))
                step.moves.append((now: url(target), back: item.url))
                moved.append(target)
                inboxMemory.learn(name: item.name, folder: folder)
            } catch { problems.append("\(item.name): \(error.localizedDescription)") }
        }
        if !moved.isEmpty {
            saveInboxMemory()
            keepUndo(step)   // before readInbox, so a rule run cannot replace it
            Recents.shared.used(folders: [folder])
            for p in moved { library.touch(path: p); remember(p) }
            log(.putAway, "Put away in \(folder.isEmpty ? "iCloud Drive" : (folder as NSString).lastPathComponent)", moved)
            save(); tick += 1
            detailsPaths = moved
        }
        readInbox()
        let place = folder.isEmpty ? "iCloud Drive" : (folder as NSString).lastPathComponent
        if problems.isEmpty { say(moved.count == 1 ? "Put away in \(place). Add its tags now." : "Put \(moved.count) away in \(place). Add their tags now.", undo: true) }
        else { say("Put away \(moved.count). Not moved — " + problems.joined(separator: " "), error: true) }
    }

    // MARK: Safari and Finder

    /// The page open in Safari, as a link. Says why not.
    func safariLink() -> (link: FileLink?, problem: String?) {
        if isDemo { return (FileLink(kind: .web, target: "https://example.com/garden", title: "Garden ideas — Example"), nil) }
        guard NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Safari").first != nil else {
            return (nil, "Safari is not open. Open the page in Safari first.")
        }
        let source = """
        tell application "Safari"
            if (count of documents) is 0 then return ""
            return (URL of front document) & linefeed & (name of front document)
        end tell
        """
        var error: NSDictionary?
        let answer = NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let error {
            if (error[NSAppleScript.errorNumber] as? Int) == -1743 {
                return (nil, "AMS File Mate may not ask Safari. Allow it in System Settings › Privacy & Security › Automation › AMS File Mate › Safari.")
            }
            return (nil, "Safari did not answer.")
        }
        let parts = (answer?.stringValue ?? "").components(separatedBy: "\n")
        guard let address = parts.first, !address.isEmpty, let link = Rules.link(fromTyped: address, title: parts.count > 1 ? parts[1] : "") else {
            return (nil, "Safari has no page open.")
        }
        return (link, nil)
    }

    /// Finder's comment (Get Info › Comments) of a file, or nil when Finder does not answer.
    func finderComment(_ path: String) -> String? {
        runFinder("get comment of (POSIX file \(quoted(url(path).path)) as alias)")
    }

    /// Puts the note in Finder's comment too (Settings › General). An own comment written in Finder is never replaced.
    func writeFinderComment(_ path: String, note: String, oldNote: String) {
        guard !isDemo, UserDefaults.standard.object(forKey: "noteInFinder") as? Bool ?? true, note != oldNote else { return }
        guard let now = finderComment(path) else { return }
        guard now.isEmpty || now == oldNote else {
            say("Your note is saved. Finder's own comment on this file was left as it was, because you wrote it in Finder.")
            return
        }
        if runFinder("set comment of (POSIX file \(quoted(url(path).path)) as alias) to \(quoted(note))") == nil {
            say("Your note is saved, but Finder did not take it as the file's comment.", error: true)
        }
    }

    private func quoted(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    private func runFinder(_ line: String) -> String? {
        var error: NSDictionary?
        let answer = NSAppleScript(source: "tell application \"Finder\" to " + line)?.executeAndReturnError(&error)
        if error != nil { return nil }
        return answer?.stringValue ?? ""
    }
}

// MARK: - Quick Look (space bar)

/// The Mac's own Quick Look window for the selected files. The app delegate hands it over (see AppDelegate).
@MainActor
final class QuickLook: NSObject, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    static let shared = QuickLook()
    var urls: [URL] = []

    func show(_ urls: [URL]) {
        let present = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !present.isEmpty, let panel = QLPreviewPanel.shared() else { return }
        self.urls = present
        if panel.isVisible {
            panel.reloadData()
        } else {
            panel.makeKeyAndOrderFront(nil)
        }
    }

    func toggle(_ urls: [URL]) {
        if QLPreviewPanel.sharedPreviewPanelExists(), let panel = QLPreviewPanel.shared(), panel.isVisible { panel.orderOut(nil) } else { show(urls) }
    }

    nonisolated func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        MainActor.assumeIsolated { urls.count }
    }

    nonisolated func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
        MainActor.assumeIsolated { urls.indices.contains(index) ? urls[index] as NSURL : nil }
    }
}

// MARK: - Reminders: due dates and the weekly tidy

@MainActor
final class Reminders: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Reminders()
    /// Counts the plans, so an answer that comes late never brings back an older one.
    private var turn = 0
    private var timer: Timer?
    /// One change after the other, and never on the screen's thread: taking a waiting reminder away WAITS for the
    /// Mac's notification service.
    nonisolated private static let line = DispatchQueue(label: "com.schabbauer.AMSFileMate.reminders", qos: .utility)
    /// 0.4: new screenshots are looked at every minute (only while that switch is on: it returns at once otherwise).
    private var shotTimer: Timer?

    static var tidyOn: Bool {
        get { UserDefaults.standard.object(forKey: "tidyOn") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "tidyOn") }
    }
    /// 1 = Sunday … 7 = Saturday (the calendar's way).
    static var tidyDay: Int {
        get { UserDefaults.standard.object(forKey: "tidyDay") as? Int ?? 1 }
        set { UserDefaults.standard.set(newValue, forKey: "tidyDay") }
    }
    static var tidyHour: Int {
        get { UserDefaults.standard.object(forKey: "tidyHour") as? Int ?? 18 }
        set { UserDefaults.standard.set(newValue, forKey: "tidyHour") }
    }

    func start(_ model: AppModel) {
        guard !model.isDemo else { return }
        UNUserNotificationCenter.current().delegate = self
        planAll(model)
        // The app stays open: the tidy count is brought up to date every hour.
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { _ in
            MainActor.assumeIsolated { model.readInbox(); model.runRules(); Reminders.shared.planAll(model) }
        }
        shotTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
            MainActor.assumeIsolated { model.runScreenshots() }
        }
    }

    private func ask(_ model: AppModel, then: @escaping () -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated {
                let refused = "The Mac does not allow notifications from AMS File Mate, so no reminder can come. Allow them in System Settings, under Notifications."
                if !granted { model.reminderProblem = refused } else if model.reminderProblem == refused { model.reminderProblem = nil }
                if granted { then() }
            } }
        }
    }

    /// Makes the waiting reminders equal to `requests`. One that stays is only replaced (same id), never taken away
    /// first: an app closed half-way loses nothing.
    private func hand(_ requests: [UNNotificationRequest], _ model: AppModel, _ mine: Int) {
        Self.line.async {
            let centre = UNUserNotificationCenter.current()
            let answered = DispatchSemaphore(value: 0)
            var waiting: [String] = []
            centre.getPendingNotificationRequests { waiting = $0.map(\.identifier); answered.signal() }
            // No answer within 10 seconds: nothing is taken away this time, but the reminders are still set.
            if answered.wait(timeout: .now() + 10) == .success {
                let keep = Set(requests.map(\.identifier))
                let old = waiting.filter { !keep.contains($0) }
                if !old.isEmpty { centre.removePendingNotificationRequests(withIdentifiers: old) }
            }
            let all = DispatchGroup()
            var failure: String?
            for request in requests {
                all.enter()
                centre.add(request) { error in
                    let words = error?.localizedDescription
                    Self.line.async { if let words { failure = words }; all.leave() }
                }
            }
            all.notify(queue: Self.line) {
                let words = failure
                Task { @MainActor in
                    // Only the newest plan speaks; when the Mac took every reminder, an older line goes.
                    guard mine == self.turn else { return }
                    let start = "A reminder could not be set: "
                    if let words { model.reminderProblem = start + words }
                    else if model.reminderProblem?.hasPrefix(start) == true { model.reminderProblem = nil }
                }
            }
        }
    }

    /// Plans every reminder again: one at 9 in the morning of each due day still to come, and the weekly tidy.
    func planAll(_ model: AppModel) {
        guard !model.isDemo else { return }
        // His file could not be read, a newer app wrote it, or iCloud Drive is not there: what is here is not all of it,
        // so the reminders already waiting stay as they are.
        guard !model.store.readOnly, !model.startedEmpty, !model.rootMissing else { return }
        model.syncCalendar05()   // 0.5: also at start and every hour; returns at once when nothing changed
        let due = model.library.dueFiles
        let dueGroups = model.library.dueGroups
        let tidy = Self.tidyOn
        turn += 1
        let mine = turn
        guard !due.isEmpty || !dueGroups.isEmpty || tidy else { model.reminderProblem = nil; hand([], model, mine); return }
        let inbox = model.inbox.count
        let untagged = model.library.recent(limit: 60).filter { model.tags(of: $0.path).isEmpty && model.entry($0.path).exists }.count
        ask(model) {
            guard mine == self.turn else { return }
            // 0.5: each due date also gets its earlier reminder when one is chosen ("Due in 7 days: …").
            // macOS keeps only 64 waiting reminders: files and groups, early and on the day, go in one list by time,
            // and the soonest 60 are planned (room is left for the weekly tidy one).
            var planned: [(at: Date, request: UNNotificationRequest)] = []
            for record in due {
                guard let day = record.due else { continue }
                planned += Reminders.dueRequests05(id: "due-\(record.id.uuidString)", day: day, daysBefore: record.remindDaysBefore, name: record.name,
                                                   dayTitle: "Due today: \(record.name)" + (record.repeats == .never ? "" : " (\(record.repeats.word.lowercased()))"),
                                                   body: record.hasNote ? record.note.components(separatedBy: "\n").first ?? "" : "Click to see the file in AMS File Mate.",
                                                   userInfo: ["path": record.path])
            }
            for group in dueGroups {
                guard let day = group.due else { continue }
                planned += Reminders.dueRequests05(id: "due-group-\(group.id.uuidString)", day: day, daysBefore: group.remindDaysBefore, name: group.name,
                                                   dayTitle: "Due today: \(group.name)",
                                                   body: Checklist.summary(group.note).map { "\($0). Click to open the group." } ?? "Click to open the group in AMS File Mate.",
                                                   userInfo: ["group": group.id.uuidString])
            }
            var requests = planned.sorted(by: { $0.at < $1.at }).prefix(60).map(\.request)
            if tidy {
                let content = UNMutableNotificationContent()
                content.title = "Time to tidy your files"
                var parts: [String] = []
                if inbox > 0 { parts.append(inbox == 1 ? "1 new file in Downloads" : "\(inbox) new files in Downloads") }
                if untagged > 0 { parts.append(untagged == 1 ? "1 recent file without a tag" : "\(untagged) recent files without a tag") }
                // It repeats every week by itself, even when the app stays closed; the counts are from when the app last looked
                // (it plans again on every start and every hour while open), so the words say so.
                content.body = parts.isEmpty ? "See what is new in your Inbox and which recent files have no tag yet."
                    : "When AMS File Mate last looked: " + parts.joined(separator: " and ") + "."
                content.userInfo = ["page": "inbox"]
                var when = DateComponents()
                when.weekday = Self.tidyDay; when.hour = Self.tidyHour; when.minute = 0
                requests.append(UNNotificationRequest(identifier: "tidy", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true)))
            }
            self.hand(requests, model, mine)
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        let path = info["path"] as? String
        let page = info["page"] as? String
        let group = (info["group"] as? String).flatMap(UUID.init(uuidString:))
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                AppModel.shared.openFromReminder(path: path, page: page, group: group)
            }
            completionHandler()
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        DispatchQueue.main.async { completionHandler([.banner, .sound]) }
    }
}

extension AppModel {
    /// The main window, also when it is minimised or hidden with the app.
    private var reminderWindow: NSWindow? {
        mainWindow06 ?? NSApp.windows.first { $0.identifier?.rawValue.contains("main") == true }
            ?? NSApp.windows.first { $0.canBecomeMain && !($0 is NSPanel) && ($0.isMiniaturized || NSApp.isHidden) }
    }

    /// A click on a reminder. The window may be closed, minimised or hidden: it comes back. What the reminder is about
    /// may be gone: a line says so. A sheet may be open: everything waits until it is closed, so nothing typed there is lost.
    func openFromReminder(path: String?, page wanted: String?, group: UUID?) {
        let window = reminderWindow
        let ready = window?.isVisible == true
        NSApp.unhide(nil)
        NSApp.activate(ignoringOtherApps: true)
        if let window, window.isMiniaturized { window.deminiaturize(nil) }
        else if !ready { WindowOpener.open?() }
        if ready { showFromReminder(path: path, page: wanted, group: group); return }
        // The window is just coming: the rest goes on once it is there.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            MainActor.assumeIsolated { self?.showFromReminder(path: path, page: wanted, group: group) }
        }
    }

    private func showFromReminder(path: String?, page wanted: String?, group: UUID?) {
        let path = path.flatMap { Rules.isSafePath($0) ? $0 : nil }
        let name = path.map { ($0 as NSString).lastPathComponent }
        if let group, !library.activeGroups.contains(where: { $0.id == group }) { say("The group of that reminder is no longer among your groups.", error: true); return }
        if let path, let name, !entry(path).exists { say("\(name) was not found. It may have been moved or removed.", error: true); return }
        if let window = reminderWindow, window.attachedSheet != nil {
            say("\(name ?? (group == nil ? "The Inbox" : "The group")) opens as soon as you close the sheet that is open.", error: true)
            ReminderWait.shared.untilSheetCloses(on: window) { [weak self] in self?.openFromReminder(path: path, page: wanted, group: group) }
            return
        }
        if wanted == "inbox" { search = ""; page = .inbox }
        if let group { search = ""; page = .group(group) }
        if let path { search = ""; detailsPaths = [path] }
    }
}

/// Keeps the last clicked reminder until the open sheet is closed.
@MainActor
final class ReminderWait {
    static let shared = ReminderWait()
    private var watcher: NSObjectProtocol?

    func untilSheetCloses(on window: NSWindow, _ work: @escaping @MainActor () -> Void) {
        if let watcher { NotificationCenter.default.removeObserver(watcher) }
        watcher = NotificationCenter.default.addObserver(forName: NSWindow.didEndSheetNotification, object: window, queue: .main) { _ in
            MainActor.assumeIsolated {
                if let watcher = ReminderWait.shared.watcher { NotificationCenter.default.removeObserver(watcher) }
                ReminderWait.shared.watcher = nil
            }
            // A moment for the sheet to be gone.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { MainActor.assumeIsolated { work() } }
        }
    }
}
