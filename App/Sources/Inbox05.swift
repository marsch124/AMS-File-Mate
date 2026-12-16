import SwiftUI
import AppKit
import FileMateCore

// 0.5 — Inbox picks: 10 put-away rules, 11 any folder as an Inbox, 12 naming a scanned paper.

// MARK: - Shared state of the sheets (the Inbox page shows them)

struct RuleDraft05: Identifiable {
    let id = UUID()
    /// nil = a new rule.
    var ruleID: UUID?
    var word: String
    var folder: String
}

@MainActor
final class Inbox05UI: ObservableObject {
    static let shared = Inbox05UI()
    @Published var rulesOpen = false
    @Published var editingRule: RuleDraft05?
    @Published var naming: InboxItem?
}

// MARK: - 11 Any folder as an Inbox (per Mac)

extension AppModel {
    private static var extrasKey: String { "inboxExtraFolders" }

    /// Folders (full paths) that are also an Inbox on this Mac.
    static var inboxExtras05: [String] {
        get { UserDefaults.standard.stringArray(forKey: extrasKey) ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: extrasKey) }
    }

    /// For readInbox: the extra folders that exist, with the name shown on each row.
    func inboxExtraPlaces05() -> [(URL, String)] {
        if isDemo { return [] }
        return Self.inboxExtras05.compactMap { p in
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: p, isDirectory: &isDir), isDir.boolValue else { return nil }
            return (URL(fileURLWithPath: p), (p as NSString).lastPathComponent)
        }
    }

    /// Returns why the folder cannot be an Inbox, or nil.
    func addInboxFolder05(_ url: URL) -> String? {
        let p = url.standardizedFileURL.path
        if path(of: url) != nil { return "That folder is in iCloud Drive. The Inbox is for files that are not there yet." }
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
        if p == home { return "Choose a folder inside your home folder, not the home folder itself." }
        if p == downloadsFolder.standardizedFileURL.path { return "Downloads is an Inbox already." }
        if p == desktopFolder.standardizedFileURL.path { return "Use the Desktop switch above for the Desktop." }
        if Self.inboxExtras05.contains(p) { return "That folder is in the list already." }
        Self.inboxExtras05 += [p]
        readInbox()
        return nil
    }

    func removeInboxFolder05(_ path: String) {
        Self.inboxExtras05.removeAll { $0 == path }
        readInbox()
    }
}

// MARK: - 10 Put-away rules

extension AppModel {
    /// When this Mac first saw each rule (a rule made on another Mac only acts on files that arrive here after that).
    private static var seenKey: String { "putAwayRuleSeen" }
    private static var seen05: [String: Double] {
        get { UserDefaults.standard.dictionary(forKey: seenKey) as? [String: Double] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: seenKey) }
    }
    static func markRuleSeen05(_ id: UUID) { var s = seen05; s[id.uuidString] = Date().timeIntervalSince1970; seen05 = s }

    /// Only files that arrived after this date are put away by the rule.
    func ruleSince05(_ r: PutAwayRule) -> Date {
        var s = Self.seen05
        if s[r.id.uuidString] == nil { s[r.id.uuidString] = Date().timeIntervalSince1970; Self.seen05 = s }
        return max(r.changed, Date(timeIntervalSince1970: s[r.id.uuidString] ?? 0))
    }

    func ruleFolderExists05(_ r: PutAwayRule) -> Bool {
        var isDir: ObjCBool = false
        return Rules.isSafePath(r.folder) && FileManager.default.fileExists(atPath: url(r.folder).path, isDirectory: &isDir) && isDir.boolValue
    }

    /// Saves a new or changed rule. Returns why not, or nil.
    func saveRule05(_ d: RuleDraft05) -> String? {
        let word = d.word.trimmingCharacters(in: .whitespaces)
        if word.isEmpty { return "Type the words the file name has." }
        if !Rules.isSafePath(d.folder) { return "Choose a folder in iCloud Drive." }
        if let id = d.ruleID, let i = library.putAwayRules.firstIndex(where: { $0.id == id }) {
            library.putAwayRules[i].word = word; library.putAwayRules[i].folder = d.folder; library.putAwayRules[i].changed = Date()
            Self.markRuleSeen05(id)
        } else {
            let r = library.addPutAwayRule(word: word, folder: d.folder)
            Self.markRuleSeen05(r.id)
        }
        save()
        return nil
    }

    func removeRule05(_ id: UUID) { library.removePutAwayRule(id: id); save() }

    /// Called at the end of readInbox: puts new files that match a rule away by themselves. Never overwrites.
    func applyPutAwayRules05() {
        if isDemo || Inbox05Run.busy || library.livePutAwayRules.isEmpty || inbox.isEmpty { return }
        // A step was just kept (put away, rename, ...): never replace it. The rules run again next round.
        if undoArmed { return }
        Inbox05Run.busy = true
        defer { Inbox05Run.busy = false }
        let fm = FileManager.default
        let rules = library.livePutAwayRules
        let since = Dictionary(uniqueKeysWithValues: rules.map { ($0.id, ruleSince05($0)) })
        let step = startUndo("Put away by rules")
        var moved: [String] = []
        var words: [String] = []
        var handled = Self.ruleHandled05
        let week = Date().addingTimeInterval(-7 * 86_400)
        for item in inbox {
            // A file of this name a rule moved in the last 7 days and that is back (Undo, dragged back) stays;
            // the same name next month (a new statement) goes again.
            if (handled[item.name] ?? .distantPast) > week || Inbox05Run.named.contains(item.url.path) { continue }
            // Not in a folder that lives in iCloud Drive (both Macs would move the same file).
            if path(of: item.url.deletingLastPathComponent()) != nil { continue }
            if Self.stillWriting05(item.url) { continue }
            // The longest matching word wins, as in putAwayFolder; it must be older than the file.
            let hit = rules.filter { $0.matches(name: item.name) }
                .sorted { ($0.word.count, $1.word) > ($1.word.count, $0.word) }.first
            guard let rule = hit, item.added >= (since[rule.id] ?? .distantFuture), ruleFolderExists05(rule) else { continue }
            let target = Rules.join(rule.folder, item.name)
            if fm.fileExists(atPath: url(target).path) { continue }   // a clash stays in the Inbox
            do {
                try fm.moveItem(at: item.url, to: url(target))
                step.moves.append((now: url(target), back: item.url))
                moved.append(target)
                handled[item.name] = Date()
                if !words.contains(rule.word) { words.append(rule.word) }
            } catch { continue }
        }
        guard !moved.isEmpty else { return }
        Self.ruleHandled05 = handled
        // An automatic run never takes the place of the user's own last Undo step.
        let undoable = undoStep == nil
        if undoable { keepUndo(step) }
        for p in moved { library.touch(path: p); remember(p) }
        log(.putAway, "Put away by your rules (\(words.joined(separator: ", ")))", moved)
        save(); tick += 1
        readInbox()   // undoArmed is set, so no second rule run happens inside
        say(moved.count == 1 ? "Put away 1 file by your rules." : "Put away \(moved.count) files by your rules.", undo: undoable)
    }
}

@MainActor enum Inbox05Run {
    static var busy = false
    /// Files the user just named with Name this paper: rules leave them alone until the next app start.
    static var named: Set<String> = []
}

extension AppModel {
    /// Names a rule has moved once (per Mac). A file of such a name that comes back (Undo, dragged back) is never moved by a rule again.
    static var ruleHandled05: [String: Date] {
        get { UserDefaults.standard.dictionary(forKey: "putAwayRuleMoved") as? [String: Date] ?? [:] }
        set {
            let week = Date().addingTimeInterval(-7 * 86_400)
            UserDefaults.standard.set(newValue.filter { $0.value > week }, forKey: "putAwayRuleMoved")
        }
    }

    /// True while a file may still be written to (browser download, scanner, unzip): tried again next round.
    static func stillWriting05(_ u: URL) -> Bool {
        let ext = u.pathExtension.lowercased()
        if ["part", "crdownload", "download", "tmp"].contains(ext) { return true }
        let fm = FileManager.default
        for e in ["part", "crdownload"] where fm.fileExists(atPath: u.path + "." + e) { return true }
        let v = try? u.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .isDirectoryKey])
        if v?.isDirectory != true, (v?.fileSize ?? 0) == 0 { return true }
        if let m = v?.contentModificationDate, Date().timeIntervalSince(m) < 30 { return true }
        return false
    }
}

/// The words of a file name to start a rule with: the name without its ending, digits and dates left out.
func ruleWord05(from name: String) -> String {
    let stem = Renamer.split(name).stem
    let words = stem.components(separatedBy: CharacterSet.letters.inverted).filter { $0.count > 2 }
    return words.first ?? stem
}

struct PutAwayRulesList05: View {
    @EnvironmentObject var model: AppModel
    var onEdit: (RuleDraft05) -> Void

    var body: some View {
        let rules = model.library.livePutAwayRules
        VStack(alignment: .leading, spacing: 4) {
            if rules.isEmpty {
                Text("No rules yet.").font(.callout).foregroundStyle(.secondary)
            }
            ForEach(rules) { r in
                HStack(spacing: 6) {
                    Text("named like").font(.caption).foregroundStyle(.secondary)
                    Text("\u{201C}\(r.word)\u{201D}").font(.callout.weight(.medium))
                    Image(systemName: "arrow.right").font(.caption).foregroundStyle(.secondary)
                    Text(r.folder.replacingOccurrences(of: "/", with: " › ")).font(.callout).lineLimit(1)
                    if !model.ruleFolderExists05(r) {
                        Label("folder not found", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption).foregroundStyle(Palette.remove)
                    }
                    Spacer(minLength: 6)
                    Button("Change") { onEdit(RuleDraft05(ruleID: r.id, word: r.word, folder: r.folder)) }
                        .controlSize(.small)
                    Button("Remove") { model.removeRule05(r.id) }.controlSize(.small)
                }
                .accessibilityIdentifier("putAwayRule-\(r.word)")
            }
            Button { onEdit(RuleDraft05(ruleID: nil, word: "", folder: "")) } label: { Label("Add a rule", systemImage: "plus") }
                .controlSize(.small).accessibilityIdentifier("putAwayRuleAdd")
        }
    }
}

struct PutAwayRuleEditor05: View {
    @EnvironmentObject var model: AppModel
    @State var draft: RuleDraft05
    let done: () -> Void
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SheetTitle(symbol: "arrow.turn.down.right", colour: Palette.inbox, title: draft.ruleID == nil ? "New put-away rule" : "Change put-away rule")
            Text("New files in the Inbox with these words in their name go to the folder by themselves. Files already there stay.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            TextField("Words in the name, such as Telekom", text: $draft.word).textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("putAwayRuleWord")
            HStack {
                Text(draft.folder.isEmpty ? "No folder chosen" : draft.folder.replacingOccurrences(of: "/", with: " › "))
                    .foregroundStyle(draft.folder.isEmpty ? .secondary : .primary).lineLimit(1)
                Spacer()
                Button("Choose folder…") { choose() }
            }
            if let problem { Text(problem).font(.caption).foregroundStyle(Palette.remove) }
            SheetButtons(colour: Palette.inbox, cancel: done) {
                if let why = model.saveRule05(draft) { problem = why } else { done() }
            }
        }
        .padding(16).frame(width: 440)
        .screenID("putAwayRuleSheet")
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false; panel.canChooseDirectories = true; panel.canCreateDirectories = true
        panel.directoryURL = model.root
        panel.prompt = "Choose"
        panel.message = "Choose the folder in iCloud Drive for these files."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let f = model.path(of: url), !f.isEmpty else { problem = "Choose a folder inside iCloud Drive, not iCloud Drive itself."; return }
        draft.folder = f; problem = nil
    }
}

/// The Inbox page's "Put-away rules" button and its sheet (list; a rule changes in the same sheet).
struct PutAwayRulesButton05: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var ui = Inbox05UI.shared
    var body: some View {
        Button { ui.rulesOpen = true } label: {
            Label("Put-away rules" + (model.library.livePutAwayRules.isEmpty ? "" : " (\(model.library.livePutAwayRules.count))"), systemImage: "arrow.turn.down.right")
        }
        .accessibilityIdentifier("putAwayRules")
    }
}

struct PutAwayRulesSheet05: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var ui = Inbox05UI.shared
    var body: some View {
        Group {
            if let d = ui.editingRule {
                PutAwayRuleEditor05(draft: d) { ui.editingRule = nil }.id(d.id)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    SheetTitle(symbol: "arrow.turn.down.right", colour: Palette.inbox, title: "Put-away rules")
                    Text("Files named like this go to a folder by themselves when they land in the Inbox. Only files that arrive after a rule is made.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    PutAwayRulesList05 { ui.editingRule = $0 }
                    HStack { Spacer(); Button("Done") { ui.rulesOpen = false }.keyboardShortcut(.cancelAction).keyboardShortcut(.defaultAction).controlSize(.large) }
                }
                .padding(16).frame(width: 480)
                .screenID("putAwayRulesSheet")
            }
        }
    }
}

/// The right-click item of an Inbox row.
struct Inbox05Menu: View {
    let picked: [InboxItem]
    var body: some View {
        if picked.count == 1, let item = picked.first {
            Button("Name this paper…") { Inbox05UI.shared.naming = item }
            Button("Make a rule from this file…") {
                Inbox05UI.shared.editingRule = RuleDraft05(ruleID: nil, word: ruleWord05(from: item.name), folder: "")
                Inbox05UI.shared.rulesOpen = true
            }
        }
    }
}

extension View {
    /// The sheets of these picks, on the Inbox page.
    func inbox05Sheets() -> some View { modifier(Inbox05Sheets()) }
}

private struct Inbox05Sheets: ViewModifier {
    @ObservedObject private var ui = Inbox05UI.shared
    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $ui.rulesOpen) { PutAwayRulesSheet05() }
            .sheet(item: $ui.naming) { item in NamePaperSheet05(item: item) }
    }
}

// MARK: - 12 Naming a scanned paper

extension AppModel {
    private static var fromKey: String { "scanFromWords" }
    static var scanFroms05: [String] {
        get { UserDefaults.standard.stringArray(forKey: fromKey) ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: fromKey) }
    }
    static func rememberFrom05(_ s: String) {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        scanFroms05 = Array(([t] + scanFroms05.filter { $0.caseInsensitiveCompare(t) != .orderedSame }).prefix(30))
    }

    /// Renames a file in the Inbox where it lies (it stays in the Inbox). Returns why not, or nil.
    func renameInboxFile05(_ item: InboxItem, to newName: String) -> String? {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        if let problem = Rules.nameProblem(name) { return problem }
        if name == item.name { return nil }
        let target = item.url.deletingLastPathComponent().appendingPathComponent(name)
        let fm = FileManager.default
        if fm.fileExists(atPath: target.path) && target.path.lowercased() != item.url.path.lowercased() {
            return "There is already a file called \"\(name)\" in \(item.place)."
        }
        let step = startUndo("Rename")
        do { try fm.moveItem(at: item.url, to: target) } catch { return "Could not rename: \(error.localizedDescription)" }
        step.moves.append((now: target, back: item.url))
        keepUndo(step)
        Inbox05Run.named.insert(target.path)
        log(.renamed, "Named a paper: \(item.name) is now \(name)", [target.path])
        readInbox()
        say("Named \(name). It is still in the Inbox.", undo: true)
        return nil
    }
}

struct NamePaperSheet05: View {
    @EnvironmentObject var model: AppModel
    let item: InboxItem
    @State private var date = Date()
    @State private var from = ""
    @State private var what = ""
    @State private var problem: String?

    private var ending: String { item.url.pathExtension }
    private var preview: String { ScanName.make(date: date, from: from, what: what, ending: ending) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SheetTitle(symbol: "doc.text.viewfinder", colour: Palette.inbox, title: "Name this paper")
            Text("Now: \(item.name)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            DatePicker("Date", selection: $date, displayedComponents: .date)
            TextField("From whom, such as Telekom", text: $from).textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("namePaperFrom")
            let suggestions = AppModel.scanFroms05.filter { from.isEmpty || ($0.localizedCaseInsensitiveContains(from) && $0.caseInsensitiveCompare(from) != .orderedSame) }.prefix(6)
            if !suggestions.isEmpty {
                Flow(spacing: 4) {
                    ForEach(Array(suggestions), id: \.self) { s in
                        Button(s) { from = s }.controlSize(.small)
                    }
                }
            }
            TextField("What it is, such as Invoice", text: $what).textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("namePaperWhat")
            HStack(spacing: 4) {
                Text("New name:").font(.caption).foregroundStyle(.secondary)
                Text(preview).font(.callout.weight(.medium)).foregroundStyle(Palette.inbox).lineLimit(2)
                    .accessibilityIdentifier("namePaperPreview")
            }
            if let problem { Text(problem).font(.caption).foregroundStyle(Palette.remove) }
            SheetButtons(colour: Palette.inbox, saveDisabled: from.trimmingCharacters(in: .whitespaces).isEmpty && what.trimmingCharacters(in: .whitespaces).isEmpty,
                         cancel: { Inbox05UI.shared.naming = nil }) {
                if let why = model.renameInboxFile05(item, to: preview) { problem = why }
                else { AppModel.rememberFrom05(from); Inbox05UI.shared.naming = nil }
            }
        }
        .padding(16).frame(width: 420)
        .screenID("namePaperSheet")
        .onAppear {
            let v = try? item.url.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
            date = v?.creationDate ?? v?.contentModificationDate ?? item.added
        }
    }
}

// MARK: - Settings

/// Its part in Settings › General: put-away rules and the other Inbox folders.
struct InboxSettings05: View {
    @EnvironmentObject var model: AppModel
    @State private var edit: RuleDraft05?
    @State private var extras = AppModel.inboxExtras05
    @State private var problem: String?

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ColourSquare(symbol: "arrow.turn.down.right", colour: Palette.inbox, size: 26)
            VStack(alignment: .leading, spacing: 6) {
                Text("Inbox rules and folders").font(.headline).foregroundStyle(Palette.inbox)
                Text("Put-away rules").font(.subheadline.weight(.semibold))
                Text("Files named like the words go to the folder by themselves, when they land in the Inbox after the rule was made. Undo is offered each time.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                PutAwayRulesList05 { edit = $0 }
                Divider()
                Text("Also an Inbox").font(.subheadline.weight(.semibold))
                Text("Any folder on this Mac, such as the folder a scanner saves to. Its new files show in the Inbox with the folder's name.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                ForEach(extras, id: \.self) { p in
                    HStack(spacing: 6) {
                        Image(systemName: "folder.fill").foregroundStyle(Palette.inbox)
                        Text(p.replacingOccurrences(of: NSHomeDirectory(), with: "~")).lineLimit(1).truncationMode(.middle)
                        if !FileManager.default.fileExists(atPath: p) {
                            Label("folder not found", systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(Palette.remove)
                        }
                        Spacer(minLength: 6)
                        Button("Remove") { model.removeInboxFolder05(p); extras = AppModel.inboxExtras05 }.controlSize(.small)
                    }
                }
                Button { addFolder() } label: { Label("Add folder", systemImage: "plus") }
                    .controlSize(.small).accessibilityIdentifier("inboxAddFolder")
                if let problem { Text(problem).font(.caption).foregroundStyle(Palette.remove) }
            }
        }
        .sheet(item: $edit) { d in PutAwayRuleEditor05(draft: d) { edit = nil }.environmentObject(model) }
        .screenID("inboxSettings05")
    }

    private func addFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false; panel.canChooseDirectories = true; panel.canCreateDirectories = false
        panel.prompt = "Add folder"
        panel.message = "Choose a folder whose new files should show in the Inbox."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        problem = model.addInboxFolder05(url)
        extras = AppModel.inboxExtras05
    }
}

// MARK: - Demo and pictures

extension Demo {
    /// Invented demo data for these picks (never real files).
    @MainActor static func fill05Inbox(_ model: AppModel) {
        var lib = model.library
        let a = lib.addPutAwayRule(word: "Invoice", folder: "Taxes 2026", now: Date().addingTimeInterval(-86400))
        let b = lib.addPutAwayRule(word: "Manual", folder: "Old stuff", now: Date().addingTimeInterval(-86000))
        _ = (a, b)
        model.library = lib
        AppModel.rememberFrom05("Telekom"); AppModel.rememberFrom05("City Council")
    }
}

extension Pictures {
    /// Pictures and screen checks of these picks' screens. Use `shot(name, window)` and `Pictures.expect(id, in: window)`.
    @MainActor static func shots05Inbox(_ shot: Shot, main: NSWindow?, panel: FinderPanel) async {
        let model = AppModel.shared, ui = Inbox05UI.shared
        model.page = .inbox
        ui.rulesOpen = true
        await shot("check-putaway-rules", main)
        Pictures.expect("putAwayRulesSheet", in: main)
        ui.editingRule = RuleDraft05(ruleID: nil, word: "Garden", folder: "Summer house")
        await shot("check-putaway-rule-edit", main)
        Pictures.expect("putAwayRuleSheet", in: main)
        ui.editingRule = nil; ui.rulesOpen = false
        if let item = model.inbox.first {
            ui.naming = item
            await shot("check-name-paper", main)
            Pictures.expect("namePaperSheet", in: main)
            ui.naming = nil
        }
        model.page = .settings
        await shot("check-inbox-settings", main)
        Pictures.expect("inboxSettings05", in: main)
    }
}
