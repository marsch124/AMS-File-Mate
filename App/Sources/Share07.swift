import SwiftUI
import AppKit
import FileMateCore

// 0.7 — links sent from Safari's Share menu (the Share sheet is App/Share, its own small program).
// The sheet writes each link as one small file into the waiting folder of the shared group folder; here the app
// takes the waiting links into the library and writes the list of groups and tags the sheet offers.

extension AppModel {
    /// Takes the links waiting from the Share menu into the library: at the start, when the app comes to the
    /// front, and at once when the Share sheet signals. A waiting file goes only after the library was written;
    /// when it cannot be written the links stay waiting and a red line says so.
    func takeInShared07() {
        guard !isDemo, let inbox = SharePlaces.inbox else { return }
        let found = inbox.waiting()
        if found.links.isEmpty && found.unreadable == 0 { Share07State.saidWaiting = 0; Share07State.saidUnreadable = 0 }
        if found.unreadable > 0 && found.unreadable != Share07State.saidUnreadable && found.links.isEmpty {
            Share07State.saidUnreadable = found.unreadable
            say(Self.unreadableWords07(found.unreadable), error: true)
        }
        guard !found.links.isEmpty else { return }
        let count = found.links.count
        let links = count == 1 ? "1 link" : "\(count) links"
        // A link's sheet is open in the app: taking in now could be written over by its Save. The links wait a moment.
        if Links06State.shared.edit != nil {
            if !Share07State.retrying {
                Share07State.retrying = true
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 15_000_000_000)
                    Share07State.retrying = false
                    self.takeInShared07()
                }
            }
            return
        }
        // The file may have become readable again (it was still coming from iCloud at the start).
        if store.readOnly { loadLibrary() }
        // iCloud Drive is not there (a new Mac, or signed out): writing now would start a second, empty library.
        rootMissing = !FileManager.default.fileExists(atPath: root.path)
        if rootMissing {
            if Share07State.saidWaiting != count {
                Share07State.saidWaiting = count
                say("\(links) from the Share menu \(count == 1 ? "waits" : "wait"): iCloud Drive is not there on this Mac right now. \(count == 1 ? "It is" : "They are") kept safe and added once iCloud Drive is back.", error: true)
            }
            return
        }
        // What another Mac saved meanwhile comes in first, so an address saved there is joined, not saved twice.
        if !store.readOnly, store.changedOnDisk(), case .ok(let theirs) = store.load() {
            library.merge(theirs)
            hasRead = true; startedEmpty = false; storeProblem = nil
            undoStep = nil
        }
        if store.readOnly {
            if Share07State.saidWaiting != count {
                Share07State.saidWaiting = count
                say("\(links) from the Share menu \(count == 1 ? "waits" : "wait"): nothing can be saved right now (see the red line at the top of the window). \(count == 1 ? "It is" : "They are") kept safe and added as soon as saving works.", error: true)
            }
            return
        }
        let before = library
        var taken: [ShareInbox.Waiting] = []
        var refused = 0
        var added: [String] = []
        var joined: [String] = []
        var notesLeft = 0
        var aside: [ShareInbox.Waiting] = []
        for w in found.links {
            switch library.takeIn(w.link) {
            case .added: taken.append(w); added.append(library.webLink(id: w.link.id)?.shownTitle ?? w.link.title)
            case .joined: taken.append(w); joined.append(library.webLink(forURL: w.link.url)?.shownTitle ?? w.link.title)
            case .joinedWithoutNote:
                aside.append(w); joined.append(library.webLink(forURL: w.link.url)?.shownTitle ?? w.link.title); notesLeft += 1
            case .already: taken.append(w)
            case .notALink: refused += 1
            }
        }
        if library != before {
            // An older Undo step would take the new links away again (it puts the whole library back), so it ends here.
            guard save() else {
                library = before
                if Share07State.saidWaiting != count {
                    Share07State.saidWaiting = count
                    say("\(links) from the Share menu could not be saved yet and \(count == 1 ? "waits" : "wait") safely. The red line in the window says why.", error: true)
                }
                return
            }
            tick += 1
        }
        // Written (or nothing new in them): only now the waiting files go.
        for w in taken { inbox.done(w) }
        // A note that did not fit is kept: its file is put aside, not removed.
        for w in aside { inbox.aside(w) }
        Share07State.saidWaiting = 0
        var words: [String] = []
        if added.count == 1 { words.append("Web link added from the Share menu: \(added[0])") }
        if added.count > 1 { words.append("\(added.count) web links added from the Share menu") }
        if joined.count == 1 { words.append("\"\(joined[0])\" was saved before: its groups, tags and note were added to it") }
        if joined.count > 1 { words.append("\(joined.count) links were saved before: their groups, tags and notes were added") }
        if notesLeft > 0 {
            say(words.joined(separator: ". ") + ". The shared note was NOT added: the saved note would be longer than \(WebLinks.longestNote) characters. The note is kept in the waiting folder under \"Notes not added\" (Settings › General › Safari Share menu).", error: true)
            return
        }
        let bad = refused + found.unreadable
        if bad > 0 && bad != Share07State.saidUnreadable {
            Share07State.saidUnreadable = bad
            say((words.isEmpty ? "" : words.joined(separator: ". ") + ". ") + Self.unreadableWords07(bad), error: true)
        } else if !words.isEmpty {
            say(words.joined(separator: ". ") + ".")
        }
    }

    private static func unreadableWords07(_ n: Int) -> String {
        "\(n == 1 ? "1 link" : "\(n) links") from the Share menu could not be read and \(n == 1 ? "was" : "were") not added. \(n == 1 ? "It stays" : "They stay") in the waiting folder (Settings › General › Safari Share menu shows it)."
    }

    /// The groups and tags the Share sheet offers, written into the shared group folder. Only written when it changed.
    func writeShareChoices07() {
        guard !isDemo, let file = SharePlaces.choicesFile else { return }
        let groups = library.activeGroups.map { g -> ShareChoices.Group in
            let c = Palette.colour(named: g.colour)
            return ShareChoices.Group(id: g.id, name: g.name, symbol: g.symbol, day: Self.hex07(c, night: false), night: Self.hex07(c, night: true))
        }
        let choices = ShareChoices(groups: groups, tags: allTags.map(\.name), canSave: !store.readOnly)
        if Share07State.lastChoices == nil { Share07State.lastChoices = ShareChoices.read(file) }
        guard Share07State.lastChoices != choices else { return }
        // Not written: the sheet keeps its last list; nothing else depends on this file.
        if (try? choices.write(to: file)) != nil { Share07State.lastChoices = choices }
    }

    private static func hex07(_ colour: Color, night: Bool) -> String {
        var out = "808080"
        NSAppearance(named: night ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance {
            if let c = NSColor(colour).usingColorSpace(.sRGB) {
                out = String(format: "%02X%02X%02X", Int((c.redComponent * 255).rounded()), Int((c.greenComponent * 255).rounded()),
                             Int((c.blueComponent * 255).rounded()))
            }
        }
        return out
    }

    /// How many links wait from the Share menu right now (Settings shows it).
    var sharedWaiting07: Int {
        guard !isDemo, let inbox = SharePlaces.inbox else { return 0 }
        let w = inbox.waiting()
        return w.links.count + w.unreadable
    }
}

@MainActor
enum Share07State {
    /// What was last said, so the same red line does not come back every time the app comes to the front.
    static var saidWaiting = 0
    static var saidUnreadable = 0
    static var lastChoices: ShareChoices?
    static var retrying = false
    private static var listening = false

    /// Listens for the Share sheet's signal: a link was just put into the waiting folder.
    static func listen() {
        guard !listening else { return }
        listening = true
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), nil, { _, _, _, _, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { AppModel.shared.takeInShared07() } }
        }, SharePlaces.signal as CFString, nil, .deliverImmediately)
    }
}

/// Settings › General: how the Safari Share menu item is switched on, and what waits.
struct ShareSettings07: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let waiting = model.sharedWaiting07
        VStack(alignment: .leading, spacing: 4) {
            Text("In Safari: Share › AMS File Mate keeps the open page as a web link, with groups, tags and a note.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text("Not in the Share menu? Switch it on once: System Settings › General › Login Items & Extensions › Sharing › AMS File Mate.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button { Self.openExtensions() } label: { Label("Open System Settings", systemImage: "gearshape") }
                    .accessibilityIdentifier("shareOpenSettings")
                if waiting == 0, let f = SharePlaces.inbox?.folder, FileManager.default.fileExists(atPath: f.appendingPathComponent("Notes not added").path) {
                    Button { NSWorkspace.shared.activateFileViewerSelecting([f.appendingPathComponent("Notes not added")]) } label: {
                        Label("Show notes not added", systemImage: "arrow.up.forward.square")
                    }
                }
                if waiting > 0 {
                    Text(waiting == 1 ? "1 shared link waits" : "\(waiting) shared links wait").font(.callout).foregroundStyle(Palette.remove)
                    Button { if let f = SharePlaces.inbox?.folder { NSWorkspace.shared.activateFileViewerSelecting([f]) } } label: {
                        Label("Show the waiting folder", systemImage: "arrow.up.forward.square")
                    }
                    .accessibilityIdentifier("shareShowWaiting")
                }
            }
        }
        .accessibilityIdentifier("shareSettings")
    }

    static func openExtensions() {
        for address in ["x-apple.systempreferences:com.apple.ExtensionsPreferences?extensionPointIdentifier=com.apple.share-services",
                        "x-apple.systempreferences:com.apple.LoginItems-Settings.extension"] {
            if let url = URL(string: address), NSWorkspace.shared.open(url) { return }
        }
    }
}
