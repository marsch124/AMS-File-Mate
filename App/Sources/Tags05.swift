import SwiftUI
import AppKit
import FileMateCore

// 0.5 — Tags picks (6 name-word rules, 7 take a tag off a folder, 8 tags inside tags, 9 copy and paste tags).
// Hooks the shared files already call (each helper owns its own file).

// MARK: - Shared state

/// Which of this area's sheets is open, and the copied tags (kept in memory, for the whole app).
enum Tags05Sheet: Identifiable, Equatable {
    case nameRule
    case pickTags([String])
    case pickGroups([String])
    case joinPick(UUID)
    case untag(String)
    case putInside(String)
    var id: String {
        switch self {
        case .nameRule: return "nameRule"
        case .pickTags(let p): return "tags-\(p.joined(separator: "|"))"
        case .pickGroups(let p): return "groups-\(p.joined(separator: "|"))"
        case .joinPick(let g): return "join-\(g.uuidString)"
        case .untag(let f): return "untag-\(f)"
        case .putInside(let t): return "inside-\(t)"
        }
    }
}

@MainActor
final class Tags05State: ObservableObject {
    static let shared = Tags05State()
    @Published var sheet: Tags05Sheet?
    /// What a pick list opens next (a question, the group editor): it runs once the sheet is gone.
    var afterSheet: (() -> Void)?
    /// The tags copied with "Copy tags" (this run of the app only).
    @Published var copied: [String] = []
    /// The name rules are being looked through (one run at a time).
    var nameRulesRunning = false
    var lastNameRun: Date?
}

/// One hook in the main window: the sheets of this area.
struct Tags05Sheets: ViewModifier {
    @ObservedObject private var state = Tags05State.shared
    func body(content: Content) -> some View {
        content.sheet(item: $state.sheet, onDismiss: { let next = state.afterSheet; state.afterSheet = nil; next?() }) { sheet in
            switch sheet {
            case .nameRule: NameRuleSheet05()
            case .pickTags(let paths): FilePickSheet09(what: .tags(paths))
            case .pickGroups(let paths): FilePickSheet09(what: .groups(paths))
            case .joinPick(let group): JoinPickSheet09(from: group)
            case .untag(let folder): UntagFolderSheet05(folder: folder)
            case .putInside(let tag): PutInsideSheet05(tag: tag)
            }
        }
    }
}

// MARK: - Work (pick 6, 7, 9)

extension AppModel {
    /// One run of tag changes over the files in a folder, in the background (one at a time, with `tagging`).
    /// The files are found and written off the main thread; the tags are read again right before each write;
    /// the window line counts along; one Undo step and one History line at the end.
    /// `change` gives a file's new tag list, or nil when the file needs nothing.
    func tagJob05(base: URL, place: String, undoWords: String, kind: HistoryEntry.Kind,
                  scanLimit: Int = 3000, onlyNamed: (@Sendable (String) -> Bool)? = nil,
                  change: @escaping @Sendable (String, [String]) -> [String]?,
                  doneWords: @escaping @Sendable (_ done: Int, _ failed: Int, _ cut: Bool) -> String,
                  logWords: @escaping @Sendable (_ done: Int) -> String) {
        guard !tagging else { say("Still tagging the files of another folder. Try again when it is done.", error: true); return }
        tagging = true
        let root = self.root
        let colours = tagColours
        say("Looking for the files in \(place)…")
        Task.detached(priority: .userInitiated) {
            var lastSaid = Date()
            var todo: [(rel: String, url: URL)] = []
            var capped = false
            if let e = FileManager.default.enumerator(at: base, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
                                                      options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
                var seen = 0
                while let u = e.nextObject() as? URL {
                    let v = try? u.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
                    if v?.isDirectory == true && v?.isPackage != true { continue }
                    seen += 1; if seen > scanLimit { capped = true; break }
                    guard let rel = Rules.relativePath(of: u, root: root), !rel.isEmpty, rel != AppModel.ownFolder,
                          !rel.hasPrefix(AppModel.ownFolder + "/") else { continue }
                    if let onlyNamed, !onlyNamed(u.lastPathComponent) { continue }
                    if change(rel, FileTags.read(u).map(\.name)) != nil {
                        todo.append((rel, u))
                        if todo.count >= 3000 { capped = true; break }
                    }
                    if Date().timeIntervalSince(lastSaid) > 1 {
                        lastSaid = Date()
                        let n = seen
                        await MainActor.run { self.say("Looking for the files in \(place)… \(n.formatted()) so far") }
                    }
                }
            }
            var done: [(rel: String, before: [String], after: [FinderTag])] = []
            var failed = 0
            let total = todo.count
            for (i, file) in todo.enumerated() {
                if Date().timeIntervalSince(lastSaid) > 1 && i + 1 < total {
                    lastSaid = Date()
                    let n = i + 1
                    await MainActor.run { self.say("Changing the tags in \(place)… \(n.formatted()) of \(total.formatted())") }
                }
                // Read again right before writing: a change made in the meantime (here or in Finder) stays, and Undo knows it.
                let before = FileTags.read(file.url).map(\.name)
                guard let next = change(file.rel, before) else { continue }
                do {
                    try FileTags.write(next, to: file.url, colours: colours)
                    done.append((file.rel, before, FileTags.read(file.url)))
                } catch { failed += 1 }
            }
            let written = done, cut = capped, bad = failed
            await MainActor.run {
                self.tagging = false
                if !written.isEmpty {
                    let step = self.startUndo(undoWords)
                    for f in written {
                        step.tags[f.rel] = f.before
                        self.tagCache[f.rel] = nil
                        for name in f.before where !f.after.contains(where: { $0.name == name }) {
                            self.tagIndex[name]?.removeAll { $0 == f.rel }
                            if self.tagIndex[name]?.isEmpty == true { self.tagIndex[name] = nil }
                        }
                        for t in f.after {
                            if self.tagIndex[t.name]?.contains(f.rel) != true { self.tagIndex[t.name, default: []].append(f.rel) }
                            if t.colour != .none || self.tagColours[t.name] == nil { self.tagColours[t.name] = t.colour }
                        }
                    }
                    self.keepUndo(step); self.save()
                    self.log(kind, logWords(written.count), Array(written.prefix(200).map(\.rel)))
                }
                self.tick += 1
                self.say(doneWords(written.count, bad, cut), error: bad > 0 && written.isEmpty, undo: !written.isEmpty)
            }
        }
    }

    // MARK: Pick 6 — name-word rules

    /// Makes a rule: files whose name has the word get the tag. With `alsoNow`, the files that have it now too.
    func addNameRule05(word: String, tag: String, alsoNow: Bool) {
        keepUndo(startUndo("Tag by file name"))
        let rule = library.addNameRule(word: word, tag: tag)
        save(); tick += 1
        let said = "Files with “\(rule.word)” in their name get the tag \(tag)."
        guard alsoNow else { say(said); return }
        tagJob05(base: root, place: "iCloud Drive", undoWords: "Tag by file name", kind: .tagged, scanLimit: 50_000,
                 onlyNamed: { rule.matches(name: $0) },
                 change: { rel, tags in
                     guard rule.matches(name: (rel as NSString).lastPathComponent) else { return nil }
                     return TagWork.pasting([rule.tag], onto: tags)
                 },
                 doneWords: { n, bad, cut in
                     said + " \(n.formatted()) files have it now" + (bad > 0 ? ". \(bad.formatted()) could not be changed" : "")
                         + (cut ? ". Not every file was looked at" : "") + "."
                 },
                 logWords: { "Tagged \($0.formatted()) files “\(rule.word)” → \(rule.tag)" })
    }

    func removeNameRule05(_ id: UUID) {
        keepUndo(startUndo("Remove name rule"))
        library.removeNameRule(id: id)
        save(); tick += 1
    }

    /// Called first in `runRules`: files that arrived since the last look and have a rule's word in their name get its tag.
    func runNameRules05() {
        let state = Tags05State.shared
        guard !library.liveNameRules.isEmpty, !store.readOnly, !state.nameRulesRunning else { return }
        // A walk through all of iCloud Drive: at most once in 10 minutes (the app comes to the front often).
        if let last = state.lastNameRun, Date().timeIntervalSince(last) < 600 { return }
        state.lastNameRun = Date()
        let key = isDemo ? "demoNameRuleChecked" : "nameRuleChecked"
        let checked = UserDefaults.standard.dictionary(forKey: key) as? [String: Date] ?? [:]
        let rules = library.liveNameRules.map { rule -> NameRule in
            var r = rule
            if let last = checked[rule.id.uuidString], last > r.since { r.since = last }
            return r
        }
        let started = Date()
        state.nameRulesRunning = true
        let root = self.root
        let colours = tagColours
        Task.detached(priority: .utility) {
            // Per file, the tags its rules add (two rules can hit one file).
            var hits: [(rel: String, url: URL, tags: [String])] = []
            var walkFinished = true
            if let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
                                                      options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
                var seen = 0
                while let u = e.nextObject() as? URL {
                    seen += 1; if seen > 50_000 { walkFinished = false; break }
                    let name = u.lastPathComponent
                    let matching = rules.filter { $0.matches(name: name) }
                    if matching.isEmpty { continue }
                    let v = try? u.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .addedToDirectoryDateKey])
                    if v?.isDirectory == true && v?.isPackage != true { continue }
                    guard let rel = Rules.relativePath(of: u, root: root), !rel.isEmpty, !rel.hasPrefix(AppModel.ownFolder + "/") else { continue }
                    let have = FileTags.read(u).map { $0.name.lowercased() }
                    var add: [String] = []
                    for r in matching where r.applies(toName: name, added: v?.addedToDirectoryDate)
                        && !have.contains(r.tag.lowercased()) && !add.contains(where: { $0.lowercased() == r.tag.lowercased() }) {
                        add.append(r.tag)
                    }
                    if !add.isEmpty { hits.append((rel, u, add)) }
                }
            }
            // At most 300 files a run, written here (not on the main thread); the rest the next run.
            let most = 300
            // The marks move on when every hit was written (a walk cut at 50,000 names counts as done: else tags taken
            // off by hand would come back every run).
            let allDone = hits.count <= most
            _ = walkFinished
            var done: [(rel: String, before: [String], after: [FinderTag], added: [String])] = []
            for hit in hits.prefix(most) {
                // Read again right before writing: a tag put on in the meantime (here or in Finder) stays, and Undo knows it.
                let before = FileTags.read(hit.url).map(\.name)
                let add = hit.tags.filter { t in !before.contains { $0.lowercased() == t.lowercased() } }
                if add.isEmpty { continue }
                do {
                    try FileTags.write(before + add, to: hit.url, colours: colours)
                    done.append((hit.rel, before, FileTags.read(hit.url), add))
                } catch { continue }
            }
            let written = done
            await MainActor.run {
                state.nameRulesRunning = false
                // The marks move on only when every file was looked at and every hit written; else the next run looks again.
                if allDone {
                    var marks = UserDefaults.standard.dictionary(forKey: key) as? [String: Date] ?? [:]
                    for r in rules { marks[r.id.uuidString] = started }
                    UserDefaults.standard.set(marks, forKey: key)
                }
                guard !written.isEmpty else { return }
                let step = self.startUndo("Tag by name")
                var tagsUsed: [String] = []
                for f in written {
                    step.tags[f.rel] = f.before
                    self.tagCache[f.rel] = nil
                    for t in f.after {
                        if self.tagIndex[t.name]?.contains(f.rel) != true { self.tagIndex[t.name, default: []].append(f.rel) }
                        if t.colour != .none || self.tagColours[t.name] == nil { self.tagColours[t.name] = t.colour }
                    }
                    for t in f.added where !tagsUsed.contains(t) { tagsUsed.append(t) }
                }
                // An automatic run never takes the place of the user's own last Undo step.
                let undoable = self.undoStep == nil
                if undoable { self.keepUndo(step) }
                self.save()
                let n = written.count
                self.log(.tagged, "Tagged \(n.formatted()) \(n == 1 ? "file" : "files") \(tagsUsed.sorted().joined(separator: ", ")) by the word in the name",
                         written.map(\.rel))
                self.tick += 1
                self.say(n == 1 ? "Tag by name: 1 new file tagged" : "Tags by name: \(n.formatted()) new files tagged", undo: undoable)
            }
        }
    }

    // MARK: Pick 7 — take a tag off a whole folder

    func untagEverything05(inside folder: String, tag: String) {
        let place = folder.isEmpty ? "iCloud Drive" : (folder as NSString).lastPathComponent
        tagJob05(base: url(folder), place: place, undoWords: "Take a tag off everything", kind: .untagged,
                 change: { _, tags in TagWork.removing(tag, from: tags) },
                 doneWords: { n, bad, cut in
                     if n == 0 && bad == 0 { return "Nothing to change: no file in \(place) has the tag \(tag)." }
                     var w = n == 0 ? "Could not change the \(bad.formatted()) files in \(place)"
                                    : "The tag \(tag) is off \(n.formatted()) \(n == 1 ? "file" : "files") in \(place)"
                     if n > 0 && bad > 0 { w += ". \(bad.formatted()) could not be changed" }
                     if cut { w += ". Only the first 3,000 files were looked at" }
                     return w + "."
                 },
                 logWords: { "Took the tag \(tag) off \($0.formatted()) \($0 == 1 ? "file" : "files") in \(place)" })
    }

    // MARK: Pick 9 — copy and paste tags

    func copyTags05(_ paths: [String]) {
        var names: [String] = []
        for p in paths { for t in tags(of: p).map(\.name) where !names.contains(where: { $0.lowercased() == t.lowercased() }) { names.append(t) } }
        guard !names.isEmpty else { say(paths.count == 1 ? "That file has no tags to copy." : "Those files have no tags to copy.", error: true); return }
        Tags05State.shared.copied = names
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(names.joined(separator: ", "), forType: .string)
        say("Copied \(names.count == 1 ? "1 tag" : "\(names.count) tags"): \(names.joined(separator: ", "))")
    }

    func pasteTags05(onto paths: [String]) {
        let copied = Tags05State.shared.copied
        guard !copied.isEmpty else { say("No tags copied yet. Choose a file, then Copy tags.", error: true); return }
        let names = copied.map { c in allTags.first { $0.name.lowercased() == c.lowercased() }?.name ?? c }
        let step = startUndo("Paste tags", tagPaths: paths)
        var changed: [String] = []
        var failed = 0
        for p in paths {
            guard let next = TagWork.pasting(names, onto: tags(of: p).map(\.name)) else { continue }
            if setTags(next, on: p) { changed.append(p); library.touch(path: p); remember(p) } else { failed += 1 }
        }
        guard !changed.isEmpty else {
            say(failed > 0 ? "The tags could not be pasted." : "Nothing to paste: \(paths.count == 1 ? "the file has" : "the files have") these tags already.", error: failed > 0)
            return
        }
        keepUndo(step); save(); tick += 1
        Recents.shared.used(tags: names)
        let words = "Pasted \(names.joined(separator: ", ")) on \(changed.count) \(changed.count == 1 ? "file" : "files")"
        log(.tagged, words, changed)
        say(words + (failed > 0 ? ". \(failed) could not be changed" : ""), undo: true)
    }
}

// MARK: - Pick 8 — tags inside tags

enum Tags05 {
    /// The tags that show their insides open, per Mac (not synced).
    static var openTags: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: "tags05Open") ?? []) }
        set { UserDefaults.standard.set(Array(newValue).sorted(), forKey: "tags05Open") }
    }

    static let cycleWords = "A tag cannot go inside itself, or inside a tag that is inside it."

    @MainActor static func nestProblem(_ model: AppModel, _ tag: String, parent: String) -> String? {
        parent.isEmpty || model.library.canNestTag(tag, under: parent) ? nil : cycleWords
    }

    /// Saves the tag's name and colour (as before) and where it sits, as one Undo step.
    @MainActor static func saveEdit(_ model: AppModel, tag: String, name: String, colour: TagColour, parent: String) -> String? {
        if let why = nestProblem(model, tag, parent: parent) { return why }
        let before = model.library
        if let why = model.renameTag(tag, to: name, colour: colour) { return why }
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let now = model.tagIndex.keys.first { $0.lowercased() == clean.lowercased() } ?? clean
        let wanted = parent.isEmpty ? nil : parent
        if model.library.parentTag(of: now)?.lowercased() != wanted?.lowercased() {
            if !model.library.setParentTag(wanted, of: now) { return cycleWords }
            // One Undo for the rename and the move together.
            let old = model.undoStep
            let step = UndoStep(words: old?.words ?? "Tag", library: before)
            step.tags = old?.tags ?? [:]; step.moves = old?.moves ?? []
            model.keepUndo(step)
            model.save(); model.tick += 1
        }
        return nil
    }

    /// Details Save: what it tagged and untagged goes in the History.
    @MainActor static func logDetails(_ model: AppModel, paths: [String], added: [String], removed: [String]) {
        let n = paths.count == 1 ? "1 file" : "\(paths.count) files"
        if !added.isEmpty { model.log(.tagged, "Tagged \(added.joined(separator: ", ")) on \(n)", paths) }
        if !removed.isEmpty { model.log(.untagged, "Took \(removed.joined(separator: ", ")) off \(n)", paths) }
    }
}

// MARK: - Hook views

/// Tags page: the tags, folded by what sits inside what (a plain grid while nothing sits inside anything).
struct Tags05TagList: View {
    @EnvironmentObject var model: AppModel
    let tags: [FinderTag]
    let filter: String
    @State private var open = Tags05.openTags
    private let columns = [GridItem(.adaptive(minimum: 170), spacing: 6)]

    var body: some View {
        let typed = !filter.trimmingCharacters(in: .whitespaces).isEmpty
        let nested = model.library.tagNests.contains { !$0.removed }
        if typed || !nested {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                ForEach(tags, id: \.name) { TagTile(tag: $0) }
            }
        } else {
            let byName = Dictionary(tags.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
            VStack(alignment: .leading, spacing: 5) {
                ForEach(model.library.tagTree(tags.map(\.name), open: open)) { node in
                    if let tag = byName[node.name] {
                        HStack(spacing: 4) {
                            Spacer().frame(width: CGFloat(node.depth) * 22)
                            if node.hasChildren {
                                let isOpen = open.contains { $0.lowercased() == node.name.lowercased() }
                                Button {
                                    if isOpen { open = open.filter { $0.lowercased() != node.name.lowercased() } } else { open.insert(node.name) }
                                    Tags05.openTags = open
                                } label: {
                                    Image(systemName: isOpen ? "chevron.down" : "chevron.right").font(.caption.weight(.semibold))
                                        .frame(width: 16, height: 16).contentShape(Rectangle())
                                }
                                .buttonStyle(.plain).foregroundStyle(Palette.tags)
                                .help(isOpen ? "Fold: hide the tags inside \(node.name)" : "Unfold: show the tags inside \(node.name)")
                                .accessibilityLabel(isOpen ? "Fold \(node.name)" : "Unfold \(node.name)")
                                .accessibilityIdentifier("tagFold-\(node.name)")
                            } else {
                                Spacer().frame(width: 16)
                            }
                            TagTile(tag: tag).frame(width: 260)
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
            .screenID("tagTree")
        }
    }
}

/// In a tag's right-click menu.
struct Tags05TagMenu: View {
    @EnvironmentObject var model: AppModel
    let tag: String
    var body: some View {
        Button("Put inside another tag…") { Tags05State.shared.sheet = .putInside(tag) }
        if model.library.parentTag(of: tag) != nil {
            Button("Take out of the tag it is inside") {
                model.keepUndo(model.startUndo("Take tag out"))
                model.library.setParentTag(nil, of: tag)
                model.save(); model.tick += 1
            }
        }
    }
}

/// In the tag editor: where the tag sits. Applies with the editor's Save.
struct Tags05NestRow: View {
    @EnvironmentObject var model: AppModel
    let tag: String
    @Binding var parent: String
    @Binding var picking: Bool

    var body: some View {
        let others = model.allTags.map(\.name).filter { $0.lowercased() != tag.lowercased() }
        VStack(alignment: .leading, spacing: 2) {
            LabeledContent("Inside") {
                SearchPickButton(items: model.parentTagItems09(others, current: parent), chosen: [parent], tint: Palette.tags,
                                 key: "tagEditInside", isOpen: $picking) { parent = $0 }
                .fixedSize()
            }
            if let why = Tags05.nestProblem(model, tag, parent: parent) {
                Text(why).font(.caption).foregroundStyle(Palette.remove)
            } else {
                Text("Only the Tags page folds tags. In Finder they stay flat.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// In a file's right-click menu (inside Tags): Copy tags, Paste tags.
struct Tags05FileMenu: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var state = Tags05State.shared
    let paths: [String]
    var body: some View {
        Button("Copy tags") { model.copyTags05(paths) }
            .keyboardShortcut("c", modifiers: [.command, .option])
        Button("Paste tags") { model.pasteTags05(onto: paths) }
            .keyboardShortcut("v", modifiers: [.command, .option])
            .disabled(state.copied.isEmpty)
    }
}

/// In Details, under the tags: Copy tags, Paste tags (the paste goes into the tags shown; Save writes them).
struct Tags05DetailsChips: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var state = Tags05State.shared
    @Binding var tags: [String]

    var body: some View {
        HStack(spacing: 4) {
            chip("Copy tags", "doc.on.doc", "⌥⌘C") {
                guard !tags.isEmpty else { model.say("There are no tags to copy.", error: true); return }
                state.copied = tags
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(tags.joined(separator: ", "), forType: .string)
                model.say("Copied \(tags.count == 1 ? "1 tag" : "\(tags.count) tags"): \(tags.joined(separator: ", "))")
            }
            .keyboardShortcut("c", modifiers: [.command, .option])
            .help("Copies the tags shown here, to paste on other files.")
            .accessibilityIdentifier("copyTags")
            chip("Paste tags", "doc.on.clipboard", "⌥⌘V") {
                for c in state.copied where !tags.contains(where: { $0.lowercased() == c.lowercased() }) {
                    tags.append(model.allTags.first { $0.name.lowercased() == c.lowercased() }?.name ?? c)
                }
            }
            .keyboardShortcut("v", modifiers: [.command, .option])
            .disabled(state.copied.isEmpty)
            .help("Adds the copied tags to these. It never takes one off. Save writes them.")
            .accessibilityIdentifier("pasteTags")
        }
    }

    private func chip(_ title: String, _ symbol: String, _ key: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: symbol).font(.caption)
                Text(title)
                KeyHint(key: key).foregroundStyle(.secondary)
            }
            .font(.callout).foregroundStyle(Palette.tags)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().stroke(Palette.tags.opacity(0.5)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain).focusable(false)
    }
}

// MARK: - Pick 6 — the list of name rules (Tags page and Settings)

struct Tags05NameRulesPart: View {
    @EnvironmentObject var model: AppModel
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if compact {
                Button { Tags05State.shared.sheet = .nameRule } label: { Label("New word rule", systemImage: "plus") }
                    .controlSize(.small).accessibilityIdentifier("newNameRuleSettings")
            } else {
                PageHeading(title: "Tags by file name", symbol: "textformat.abc", colour: Palette.rules,
                            subtitle: "A file whose name has the word gets the tag by itself, wherever it is in iCloud Drive.") {
                    Button { Tags05State.shared.sheet = .nameRule } label: { Label("New word rule", systemImage: "plus") }
                        .buttonStyle(.borderedProminent).tint(Palette.rules).controlSize(.small).accessibilityIdentifier("newNameRule")
                }
            }
            let rules = model.library.liveNameRules
            if rules.isEmpty { Text("None yet.").font(.callout).foregroundStyle(.secondary) }
            ForEach(rules) { rule in
                HStack(spacing: 6) {
                    Image(systemName: "textformat.abc").foregroundStyle(Palette.rules)
                    Text("“\(rule.word)”").lineLimit(1)
                    Image(systemName: "arrow.right").font(.caption).foregroundStyle(.secondary)
                    Pill.tag(rule.tag, model.tagColours[rule.tag] ?? .none)
                    Text("since \(rule.since.formatted(date: .abbreviated, time: .omitted))").font(.caption).foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    Button("Remove") { model.removeNameRule05(rule.id) }
                        .controlSize(.small).foregroundStyle(Palette.remove)
                }
                .accessibilityIdentifier("nameRule-\(rule.word)")
            }
        }
        .padding(.top, compact ? 0 : 8)
    }
}

/// Its part in Settings › General.
struct TagsSettings05: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ColourSquare(symbol: "textformat.abc", colour: Palette.rules, size: 26)
            VStack(alignment: .leading, spacing: 4) {
                Text("Tags by file name").font(.headline).foregroundStyle(Palette.rules)
                Text("A file whose name has a word gets a tag by itself, such as Rechnung → Invoice. It happens when the app comes to the front.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Tags05NameRulesPart(compact: true)
            }
        }
        .accessibilityIdentifier("tagsSettings05")
    }
}

// MARK: - Sheets

struct NameRuleSheet05: View {
    @EnvironmentObject var model: AppModel
    @State private var word = ""
    @State private var tag = ""
    @State private var alsoNow = false
    @State private var problem: String?
    /// A list is open: Escape and Enter are its own.
    @State private var picking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SheetTitle(symbol: "textformat.abc", colour: Palette.rules, title: "Tag by a word in the name")
            Text("When a file's name has the word, give it the tag. Capitals do not matter; the ending (.pdf) is not looked at.")
                .fixedSize(horizontal: false, vertical: true)
            LabeledContent("The word") {
                TextField("Such as Rechnung", text: $word).textFieldStyle(.seen).accessibilityIdentifier("nameRuleWord")
            }
            LabeledContent("The tag") {
                HStack(spacing: 6) {
                    TextField("Such as Invoice", text: $tag).textFieldStyle(.seen).accessibilityIdentifier("nameRuleTag")
                    SearchPickButton(items: model.tagItems09, chosen: [tag], label: "Pick a tag", tint: Palette.rules, words: PickWords(empty: "No tags yet."),
                                     key: "nameRulePickTag", isOpen: $picking) { tag = $0 }.fixedSize()
                }
            }
            Toggle("Also tag the files that have it now", isOn: $alsoNow).accessibilityIdentifier("nameRuleAlsoNow")
            Text("Without it, only files that arrive from now on. ⌘Z takes it back.").font(.caption).foregroundStyle(.secondary)
            if let problem { Text(problem).font(.callout).foregroundStyle(Palette.remove) }
            SheetButtons(colour: Palette.rules, picking: $picking, cancel: { Tags05State.shared.sheet = nil }) {
                let w = word.trimmingCharacters(in: .whitespacesAndNewlines)
                let clean = tag.trimmingCharacters(in: .whitespacesAndNewlines)
                if w.count < 2 { problem = "The word needs at least two letters."; return }
                if let why = FileTags.nameProblem(clean) { problem = why; return }
                let known = model.allTags.first { $0.name.lowercased() == clean.lowercased() }?.name ?? clean
                if model.library.liveNameRules.contains(where: { $0.word.lowercased() == w.lowercased() && $0.tag.lowercased() == known.lowercased() }) {
                    problem = "That rule is there already."; return
                }
                Tags05State.shared.sheet = nil
                model.addNameRule05(word: w, tag: known, alsoNow: alsoNow)
            }
        }
        .padding(14)
        .frame(width: 440)
        .screenID("nameRuleSheet")
    }
}

struct UntagFolderSheet05: View {
    @EnvironmentObject var model: AppModel
    let folder: String
    @State private var counts: [(tag: String, files: Int)] = []
    @State private var scanning = true
    @State private var capped = false
    @State private var chosen: String?

    var body: some View {
        let place = folder.isEmpty ? "iCloud Drive" : (folder as NSString).lastPathComponent
        VStack(alignment: .leading, spacing: 10) {
            SheetTitle(symbol: "tag.fill", colour: Palette.tags, title: "Take a tag off everything in \(place)")
            Text("Pick one of the tags found in \(place) and the folders inside it. It goes off every file that has it.")
                .fixedSize(horizontal: false, vertical: true)
            if scanning {
                HStack(spacing: 6) { ProgressView().controlSize(.small); Text("Looking at the tags…").foregroundStyle(.secondary) }
            } else if counts.isEmpty {
                Text("No file in \(place) has a tag.").foregroundStyle(.secondary)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(counts, id: \.tag) { item in
                            Button { chosen = item.tag } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: chosen == item.tag ? "largecircle.fill.circle" : "circle").foregroundStyle(Palette.tags)
                                    Pill.tag(item.tag, model.tagColours[item.tag] ?? .none)
                                    Spacer()
                                    Text("\(item.files.formatted()) \(item.files == 1 ? "file" : "files")").font(.callout).monospacedDigit().foregroundStyle(.secondary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("untagPick-\(item.tag)")
                        }
                    }
                }
                .frame(maxHeight: 220)
            }
            Text("At most 3,000 files" + (capped ? " (only the first were looked at)" : "") + ". ⌘Z takes it back.").font(.caption).foregroundStyle(.secondary)
            SheetButtons(colour: Palette.tags, saveWords: "Take it off", saveDisabled: chosen == nil, cancel: { Tags05State.shared.sheet = nil }) {
                guard let chosen else { return }
                Tags05State.shared.sheet = nil
                model.untagEverything05(inside: folder, tag: chosen)
            }
        }
        .padding(14)
        .frame(width: 440)
        .task { await scan() }
        .screenID("untagFolderSheet")
    }

    private func scan() async {
        let base = model.url(folder), root = model.root
        let result = await Self.look(base: base, root: root)
        counts = result.counts; capped = result.capped; scanning = false
    }

    /// Reads the tags of the files inside, off the main thread (it stops when the sheet closes).
    private nonisolated static func look(base: URL, root: URL) async -> (counts: [(tag: String, files: Int)], capped: Bool) {
        var tally: [String: Int] = [:]
        var capped = false
        if let e = FileManager.default.enumerator(at: base, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
                                                  options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
            var seen = 0
            while let u = e.nextObject() as? URL {
                if Task.isCancelled { break }
                let v = try? u.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
                if v?.isDirectory == true && v?.isPackage != true { continue }
                seen += 1; if seen > 3000 { capped = true; break }
                guard let rel = Rules.relativePath(of: u, root: root), !rel.isEmpty, !rel.hasPrefix(AppModel.ownFolder + "/") else { continue }
                for t in FileTags.read(u) { tally[t.name, default: 0] += 1 }
            }
        }
        var list: [(tag: String, files: Int)] = []
        for (tag, files) in tally { list.append((tag: tag, files: files)) }
        list.sort { (a: (tag: String, files: Int), b: (tag: String, files: Int)) -> Bool in
            if a.files != b.files { return a.files > b.files }
            return a.tag.localizedCaseInsensitiveCompare(b.tag) == .orderedAscending
        }
        return (list, capped)
    }
}

struct PutInsideSheet05: View {
    @EnvironmentObject var model: AppModel
    let tag: String
    @State private var parent = ""
    /// A list is open: Escape and Enter are its own.
    @State private var picking = false

    var body: some View {
        let others = model.allTags.map(\.name).filter { $0.lowercased() != tag.lowercased() }
        let problem = Tags05.nestProblem(model, tag, parent: parent)
        VStack(alignment: .leading, spacing: 10) {
            SheetTitle(symbol: "tag.fill", colour: Palette.tag(name: tag, colour: model.tagColours[tag] ?? .none), title: "Put \(tag) inside another tag")
            Text("The Tags page shows \(tag) folded under that tag. The files and Finder are not changed.")
                .fixedSize(horizontal: false, vertical: true)
            LabeledContent("Inside") {
                SearchPickButton(items: model.parentTagItems09(others, current: parent), chosen: [parent], tint: Palette.tags,
                                 key: "putInsidePicker", isOpen: $picking) { parent = $0 }
                .fixedSize()
            }
            if let problem { Text(problem).font(.callout).foregroundStyle(Palette.remove) }
            SheetButtons(colour: Palette.tags, saveDisabled: problem != nil, picking: $picking, cancel: { Tags05State.shared.sheet = nil }) {
                model.keepUndo(model.startUndo("Put tag inside"))
                if model.library.setParentTag(parent.isEmpty ? nil : parent, of: tag) {
                    model.save(); model.tick += 1
                    model.say(parent.isEmpty ? "\(tag) is at the top." : "\(tag) is inside \(parent).", undo: true)
                }
                Tags05State.shared.sheet = nil
            }
        }
        .padding(14)
        .frame(width: 420)
        .onAppear { parent = model.library.parentTag(of: tag) ?? "" }
        .screenID("putInsideSheet")
    }
}

// MARK: - Demo and pictures

extension Demo {
    /// Invented demo data for these picks (never real files).
    @MainActor static func fill05Tags(_ model: AppModel) {
        model.library.addNameRule(word: "Receipt", tag: "To pay", since: Date().addingTimeInterval(86400 * 30))
        _ = model.library.setParentTag("Important", of: "Insurance")
        Tags05.openTags = ["Important"]
    }
}

extension Pictures {
    /// Pictures and screen checks of these picks' screens. Use `shot(name, window)` and `Pictures.expect(id, in: window)`.
    @MainActor static func shots05Tags(_ shot: Shot, main: NSWindow?, panel: FinderPanel) async {
        let model = AppModel.shared
        let state = Tags05State.shared
        func pause() async { try? await Task.sleep(nanoseconds: 600_000_000) }
        model.page = .tags
        await pause()
        await shot("check-tags-folded", main)
        Pictures.expect("tagTree", in: main)
        state.sheet = .nameRule; await pause()
        await shot("check-name-rule", main?.attachedSheet)
        Pictures.expect("nameRuleSheet", in: main)
        state.sheet = nil; await pause()
        state.sheet = .untag("Car"); await pause(); await pause()
        await shot("check-untag-folder", main?.attachedSheet)
        Pictures.expect("untagFolderSheet", in: main)
        state.sheet = nil; await pause()
        state.sheet = .putInside("Kitchen"); await pause()
        await shot("check-put-inside", main?.attachedSheet)
        Pictures.expect("putInsideSheet", in: main)
        state.sheet = nil; await pause()
    }
}
