import SwiftUI
import AppKit
import SystemConfiguration
import UniformTypeIdentifiers
import FileMateCore

// 0.5 — More picks (14 people, 15 export, 16 follow Finder, 17 history, 19 folder look, 20 other Macs).
// Hooks the shared files already call (each helper owns its own file). The pages and sheets are in More05*.swift.

extension Palette {
    /// 0.5: the History page.
    static let history = colour(named: "raspberry")
    /// 0.5: people from Contacts.
    static let people = colour(named: "rose")
    /// 0.5: saving everything as one readable page.
    static let export = colour(named: "moss")
    /// 0.5: the Finder panel's "Follow Finder" pin.
    static let follow = colour(named: "purple")
}

/// 0.5: what the More picks' sheets show (the main window's own sheets).
@MainActor
final class More05State: ObservableObject {
    static let shared = More05State()
    /// The folder whose colour and symbol are being chosen.
    @Published var lookFolder: String?
}

/// 0.5: the More picks' sheets on the main window.
struct More05Sheets: ViewModifier {
    @ObservedObject private var state = More05State.shared

    func body(content: Content) -> some View {
        content.sheet(item: Binding(get: { state.lookFolder.map { RenameRequest(path: $0) } }, set: { if $0 == nil { state.lookFolder = nil } })) { r in
            FolderLookSheet(folder: r.path)
        }
    }
}

/// Its part in Settings › General: save everything as a readable page, and when the other Macs last saved.
struct MoreSettings05: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            part("doc.richtext.fill", Palette.export, "Everything in one page") {
                Text("All your groups, tags, notes and links as one page that any browser opens. Good to keep or to print. The files themselves stay where they are.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button { saveEverything() } label: { Label("Save everything as a readable page…", systemImage: "square.and.arrow.down") }
                    .buttonStyle(.borderedProminent).tint(Palette.export)
                    .accessibilityIdentifier("exportEverything")
            }
            part("desktopcomputer", Palette.folders, "Your other Macs") {
                let others = model.library.otherMacs(than: ThisMac05.id(demo: model.isDemo))
                if others.isEmpty {
                    Text("No other Mac has saved yet.").accessibilityIdentifier("otherMacsNone")
                } else {
                    ForEach(others) { mac in
                        Text("\(mac.name) last saved \(ThisMac05.when(mac.changed))")
                    }
                }
                Text("This Mac is \(ThisMac05.name). Each Mac notes when it last saved your groups, notes and links, so you see when one is behind.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .screenID("otherMacs")
        }
    }

    private func part<Content: View>(_ symbol: String, _ colour: Color, _ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: 8) {
            ColourSquare(symbol: symbol, colour: colour, size: 26)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline).foregroundStyle(colour)
                content()
            }
        }
    }

    /// Pick 15: one readable page with everything, saved where he chooses, then shown in Finder.
    private func saveEverything() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = Export.fileName()
        panel.allowedContentTypes = [.html]
        panel.canCreateDirectories = true
        panel.message = "Where should the page with everything go?"
        panel.prompt = "Save"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        var byPath: [String: [String]] = [:]
        for (tag, paths) in model.tagIndex { for p in paths { byPath[p, default: []].append(tag) } }
        let html = Export.html(model.library, tags: byPath)
        do {
            try html.write(to: url, atomically: true, encoding: .utf8)
            NSWorkspace.shared.activateFileViewerSelecting([url])
            model.say("Saved everything as \(url.lastPathComponent)")
        } catch {
            model.say("Could not save the page: \(error.localizedDescription)", error: true)
        }
    }
}

/// Pick 20: this Mac's own id (made once, kept on this Mac) and its name.
enum ThisMac05 {
    static func id(demo: Bool) -> UUID {
        let key = demo ? "demoThisMacID05" : "thisMacID05"
        if let s = UserDefaults.standard.string(forKey: key), let u = UUID(uuidString: s) { return u }
        let u = UUID()
        UserDefaults.standard.set(u.uuidString, forKey: key)
        return u
    }

    /// The Mac's name from System Settings › General › Sharing (quick; never asks the network).
    static let name: String = {
        if let n = SCDynamicStoreCopyComputerName(nil, nil) as String?, !n.isEmpty { return n }
        return "This Mac"
    }()

    /// "today at 14:20", "yesterday at 9:05", "on 3 Dec at 18:00".
    static func when(_ date: Date, now: Date = Date()) -> String {
        let cal = Calendar.current
        let time = DateFormatter(); time.timeStyle = .short; time.dateStyle = .none
        let t = time.string(from: date)
        if cal.isDate(date, inSameDayAs: now) { return "today at \(t)" }
        if let y = cal.date(byAdding: .day, value: -1, to: now), cal.isDate(date, inSameDayAs: y) { return "yesterday at \(t)" }
        let day = DateFormatter()
        day.setLocalizedDateFormatFromTemplate(cal.isDate(date, equalTo: now, toGranularity: .year) ? "dMMM" : "dMMMyyyy")
        return "on \(day.string(from: date)) at \(t)"
    }
}

extension Demo {
    /// Invented demo data for these picks (never real files).
    @MainActor static func fill05More(_ model: AppModel) {
        let now = Date()
        // 14: two invented people linked to files.
        let anna = FileLink(kind: .person, target: "demo-anna", title: "Anna Berg")
        let jonas = FileLink(kind: .person, target: "demo-jonas", title: "Jonas Lind")
        for (path, who) in [("Summer house/Roof invoice 4417.pdf", anna), ("Summer house/Garden plan.jpg", anna), ("Car/Service book.pdf", jonas)] {
            let r = model.library.record(forPath: path)
            model.library.setNote(r?.note ?? "", links: (r?.links ?? []) + [who], forPath: path)
        }
        // 19: folders with their own colour and symbol.
        model.library.setLook(colour: "green", symbol: "leaf.fill", folder: "Summer house")
        model.library.setLook(colour: "red", symbol: "car.fill", folder: "Car")
        // 20: the other Mac.
        model.library.stampSave(mac: UUID(uuidString: "00000000-0000-0000-0000-0000000000A1")!, name: "MacBook Air",
                                now: now.addingTimeInterval(-2 * 3600))
        // 17: some history.
        let steps: [(HistoryEntry.Kind, String, [String], Double)] = [
            (.tagged, "Tagged Insurance", ["Car/Tyre receipt.jpg"], 0.2),
            (.grouped, "Added to group Summer house", ["Summer house/Boiler manual.pdf", "Summer house/Garden plan.jpg"], 1),
            (.noted, "Changed the note", ["Summer house/Roof invoice 4417.pdf"], 3),
            (.putAway, "Put away in Travel", ["Travel/Ferry tickets.pdf"], 26),
            (.renamed, "Renamed from Scan 3.pdf", ["Taxes 2026/Income statement.pdf"], 28),
            (.moved, "Moved to Recipes", ["Recipes/Sourdough.txt"], 54),
        ]
        for s in steps {
            History.shared.add(HistoryEntry(when: now.addingTimeInterval(-s.3 * 3600), kind: s.0, words: s.1, paths: s.2))
        }
        model.save()
    }
}

extension Pictures {
    /// Pictures and screen checks of these picks' screens. Use `shot(name, window)` and `Pictures.expect(id, in: window)`.
    @MainActor static func shots05More(_ shot: Shot, main: NSWindow?, panel: FinderPanel) async {
        let model = AppModel.shared
        model.search = ""
        model.page = .history
        await shot("check-history", main)
        Pictures.expect("historyPage", in: main)
        model.page = .people
        await shot("check-people", main)
        Pictures.expect("peoplePage", in: main)
        model.page = .person("demo-anna")
        await shot("check-person", main)
        Pictures.expect("personPage", in: main)
        model.folderPath = ""
        model.page = .folders
        await shot("check-folder-looks", main)
        More05State.shared.lookFolder = "Summer house"
        try? await Task.sleep(nanoseconds: 600_000_000)
        await shot("check-folder-look", main?.attachedSheet)
        Pictures.expect("folderLookSheet", in: main?.attachedSheet)
        More05State.shared.lookFolder = nil
        try? await Task.sleep(nanoseconds: 500_000_000)
        UserDefaults.standard.set("general", forKey: "settingsTab")
        model.page = .settings
        await shot("check-settings-more", main)
        Pictures.expect("otherMacs", in: main)
        let was = FollowFinder05.shared.on
        FollowFinder05.shared.on = true
        panel.show(.details(DetailsDraft(model: model, paths: ["Summer house/Roof invoice 4417.pdf"])))
        await shot("check-follow-finder", panel.panelWindow)
        Pictures.expect("followFinder", in: panel.panelWindow)
        panel.close()
        FollowFinder05.shared.on = was
        model.page = .start
    }
}

extension AppModel {
    /// Before every save: notes this Mac's name and time in the library (pick 20).
    func stampThisMac05() {
        library.stampSave(mac: ThisMac05.id(demo: isDemo), name: ThisMac05.name)
    }

    /// Pick 17: the History lines of a Details save; pick 16: the panel stays open after it while it follows Finder.
    func logDetails05(_ d: DetailsDraft, added: [String], removed: [String]) {
        if !added.isEmpty { log(.tagged, "Tagged " + added.joined(separator: ", "), d.paths) }
        if !removed.isEmpty { log(.untagged, (removed.count == 1 ? "Took off the tag " : "Took off the tags ") + removed.joined(separator: ", "), d.paths) }
        let name = { (id: UUID) in self.library.groups.first { $0.id == id }?.name ?? "a group" }
        let into = d.groups.subtracting(d.initialGroups).map(name).sorted()
        let out = d.initialGroups.subtracting(d.groups).map(name).sorted()
        if !into.isEmpty { log(.grouped, "Added to " + (into.count == 1 ? "group " : "groups ") + into.joined(separator: ", "), d.paths) }
        if !out.isEmpty { log(.grouped, "Taken out of " + (out.count == 1 ? "group " : "groups ") + out.joined(separator: ", "), d.paths) }
        if d.single {
            let noteChanged = d.note.trimmingCharacters(in: .whitespacesAndNewlines) != d.initialNote.trimmingCharacters(in: .whitespacesAndNewlines)
            let linksChanged = d.links != d.initialLinks
            if noteChanged || linksChanged {
                log(.noted, noteChanged && linksChanged ? "Changed the note and links" : noteChanged ? "Changed the note" : "Changed the links", d.paths)
            }
        }
        FollowFinder05.shared.saved(d)
    }

    /// Pick 17: the History line of a group change (Groups menu, drop, Add files).
    func logMember05(_ paths: [String], of group: UUID, member: Bool) {
        let name = library.groups.first { $0.id == group }?.name ?? "a group"
        log(.grouped, (member ? "Added to group " : "Taken out of group ") + name, paths)
    }
}
