import SwiftUI
import AppKit
import FileMateCore

// 0.6 — web links: copy a link anywhere, press ⌘V in the main window, pick groups and tags, Save.
// A saved link shows in its groups and under its tags, next to the files. It lives in library.json only.

extension Palette {
    /// 0.6: saved web links.
    static let webLinks = colour(named: "forest")
}

/// The mark of a saved web link (its own symbol and colour: the plain magenta link means "this file has links").
struct WebLinkMark: View {
    var size: CGFloat = 16
    var body: some View {
        Image(systemName: "link.circle.fill").font(.system(size: size, weight: .medium)).foregroundStyle(Palette.webLinks)
            .accessibilityLabel("Web link")
    }
}

/// The link being added or changed (the sheet).
struct WebLinkEdit: Identifiable {
    let id = UUID()
    var link: WebLink
    var isNew: Bool
    /// Look up the page's title when the sheet opens.
    var lookUp = false
    /// The pasted address was saved before: the sheet shows that link and says so.
    var known = false
}

@MainActor
final class Links06State: ObservableObject {
    static let shared = Links06State()
    @Published var edit: WebLinkEdit?
}

/// The web link sheet on the main window.
struct Links06Sheets: ViewModifier {
    @ObservedObject private var state = Links06State.shared

    func body(content: Content) -> some View {
        content.sheet(item: $state.edit) { edit in WebLinkSheet06(edit: edit) }
    }
}

// MARK: - What the app does with links

extension AppModel {
    /// The main window, when it is open.
    var mainWindow06: NSWindow? {
        NSApp.windows.first { $0.identifier?.rawValue.contains("main") == true && $0.isVisible }
            ?? NSApp.windows.first { $0.canBecomeMain && $0.isVisible && !($0 is NSPanel) }
    }

    /// True when the main window is open with no sheet on it (a link sheet can open).
    var canOpenLinkSheet06: Bool {
        guard let w = mainWindow06 else { return false }
        return w.attachedSheet == nil && Links06State.shared.edit == nil
    }

    /// What was copied, as text (the picture run puts an invented text here, so it never touches the real clipboard).
    static var clipboardText06: () -> String? = {
        let board = NSPasteboard.general
        return board.string(forType: .string) ?? board.string(forType: .URL)
    }

    /// The web link on the clipboard, if what was copied is one.
    static func copiedWebLink06() -> URL? {
        clipboardText06().flatMap { WebLinks.url(from: $0) }
    }

    /// ⌘V in the main window, and Edit › Paste Link: the copied web link opens in the sheet, ready to save.
    /// Something else on the clipboard: a plain line says so. Never silent.
    func pasteLink() {
        let reopened = mainWindow06 == nil
        if reopened { NSApp.activate(ignoringOtherApps: true); WindowOpener.open?() }
        else if !canOpenLinkSheet06 {
            NSSound.beep()
            say("Close the open sheet first, then paste the link.", error: true)
            return
        }
        let text = Self.clipboardText06() ?? ""
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            say("Nothing to paste: there is no text on the clipboard. Copy a web link first, then press ⌘V.", error: true)
            return
        }
        guard let url = Self.copiedWebLink06() else {
            say("What you copied is not a web link, so nothing was added. Copy a link that starts with https:// and press ⌘V again.", error: true)
            return
        }
        if reopened {
            // The window is just opening: the sheet goes on once it is there.
            Task { @MainActor in try? await Task.sleep(nanoseconds: 500_000_000); if Links06State.shared.edit == nil { self.startLink06(url) } }
        } else {
            startLink06(url)
        }
    }

    /// The + Add link button: with a copied web link the sheet starts with it; otherwise it starts empty.
    func addLink() {
        guard canOpenLinkSheet06 else { return }
        startLink06(Self.copiedWebLink06())
    }

    private func startLink06(_ url: URL?) {
        if store.readOnly {
            say("Nothing can be saved right now (see the red line at the top of the window), so the link was not added.", error: true)
            return
        }
        guard let url else {
            Links06State.shared.edit = WebLinkEdit(link: placed06(WebLink(url: "", title: "")), isNew: true)
            return
        }
        let address = url.absoluteString
        if let have = library.webLink(forURL: address) {
            Links06State.shared.edit = WebLinkEdit(link: have, isNew: false, known: true)
            return
        }
        Links06State.shared.edit = WebLinkEdit(link: placed06(WebLink(url: address, title: WebLinks.siteName(address))), isNew: true, lookUp: true)
    }

    /// A new link starts in the group or under the tag whose page is open.
    private func placed06(_ link: WebLink) -> WebLink {
        var l = link
        guard search.trimmingCharacters(in: .whitespaces).isEmpty else { return l }
        switch page {
        case .group(let id): if library.activeGroups.contains(where: { $0.id == id }) { l.groups = [id] }
        case .tag(let name): l.tags = [name]
        default: break
        }
        return l
    }

    /// Opens a saved link in the Mac's own browser. Only real web addresses are ever opened.
    func openWeb(_ link: WebLink) {
        guard let url = WebLinks.url(from: link.url) else {
            say("\"\(link.shownTitle)\" has no proper web address. Open its Details and correct it.", error: true)
            return
        }
        if !NSWorkspace.shared.open(url) { say("The Mac could not open \(link.shownTitle) in a browser.", error: true) }
    }

    /// Saves a new or changed link. Says false when it could not be written (the sheet stays open then).
    @discardableResult
    func saveWebLink(_ link: WebLink, isNew: Bool) -> Bool {
        if store.readOnly {
            say("Not saved: nothing can be saved right now (see the red line at the top of the window).", error: true)
            return false
        }
        let before = library
        keepUndo(startUndo(isNew ? "Add web link" : "Change web link"))
        library.saveWebLink(link)
        let written = save()
        tick += 1
        if !written {
            // Not written: nothing is kept in the app either, so the screen never shows what the file does not hold.
            // (The save itself said why, in the red line at the top or at the bottom.)
            library = before; undoStep = nil
            return false
        }
        Recents.shared.used(tags: link.tags, groups: link.groups, links: [])
        var places: [String] = library.groups(of: link).map(\.name)
        places += link.tags
        say((isNew ? "Web link added" : "Web link saved") + (places.isEmpty ? "" : ": " + places.prefix(4).joined(separator: ", ")), undo: true)
        return true
    }

    func removeWebLink(_ link: WebLink) {
        if store.readOnly {
            say("Not removed: nothing can be saved right now (see the red line at the top of the window).", error: true)
            return
        }
        let before = library
        keepUndo(startUndo("Remove web link"))
        library.removeWebLink(id: link.id)
        let written = save()
        tick += 1
        if !written { library = before; undoStep = nil; return }
        say("Web link removed. The page itself is not touched.", undo: true)
    }

    func copyWebLink(_ link: WebLink) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(link.url, forType: .string)
        say("Address copied")
    }

    /// How many saved links carry a tag (shown with the files' count on tag tiles).
    func linkCount06(tag: String) -> Int { library.webLinkCount(tagged: tag) }

    /// The saved links that fit the search box.
    func foundWebLinks06() -> [WebLink] {
        let text = search.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return [] }
        return library.liveWebLinks.filter { WebLinks.matches($0, search: text, groupNames: library.groups(of: $0).map(\.name)) }
    }
}

extension EditKeys {
    /// ⌘V. In a sheet or the Finder panel, and with anything but a web link copied: the usual paste into the text box.
    /// In the main window itself with a web link copied: the link sheet (also while the search box has the cursor —
    /// it has it from the start, and an address is never a search).
    @MainActor static func paste(_ model: AppModel) {
        let key = NSApp.keyWindow
        let inMain = key != nil && !(key is NSPanel) && key?.sheetParent == nil && key?.attachedSheet == nil
            && (key?.identifier?.rawValue.contains("main") == true || key?.canBecomeMain == true)
        let typing = (key?.firstResponder as? NSTextView)?.isEditable == true
        if key == nil || (inMain && Links06State.shared.edit == nil && (AppModel.copiedWebLink06() != nil || !typing)) {
            // No window in front at all (the main window was closed): Paste Link opens it again.
            model.pasteLink()
        } else if !NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: nil) {
            NSSound.beep()
        }
    }
}

/// Edit menu: Cut, Copy, Paste (⌘V also takes a copied web link), Paste Link, Select All.
struct PasteCommands06: Commands {
    @ObservedObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        // 0.8: known from the start, also when the app starts without its window.
        let _ = { if WindowOpener.open == nil { let open = openWindow; WindowOpener.open = { open(id: "main") } } }()
        CommandGroup(replacing: .pasteboard) {
            Button("Cut") { NSApp.sendAction(#selector(NSText.cut(_:)), to: nil, from: nil) }.keyboardShortcut("x", modifiers: .command)
            Button("Copy") { NSApp.sendAction(#selector(NSText.copy(_:)), to: nil, from: nil) }.keyboardShortcut("c", modifiers: .command)
            Button("Paste") { EditKeys.paste(model) }.keyboardShortcut("v", modifiers: .command)
            Button("Paste Link") { model.pasteLink() }
            Button("Delete") { NSApp.sendAction(#selector(NSText.delete(_:)), to: nil, from: nil) }
            Divider()
            Button("Select All") { NSApp.sendAction(#selector(NSResponder.selectAll(_:)), to: nil, from: nil) }.keyboardShortcut("a", modifiers: .command)
        }
    }
}

// MARK: - The page's title, from the web

enum WebTitle06 {
    /// Reads the start of the page and returns its title; nil when the page cannot be reached, is not a web page,
    /// or gives no title of its own. Waits at most 8 seconds; keeps no cookies; reads at most 256 KB.
    static func fetch(_ url: URL) async -> String? {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.urlCache = nil
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 10
        config.waitsForConnectivity = false
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: url)
        request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")
        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
            if let mime = http.mimeType?.lowercased(), !mime.contains("html") { return nil }
            var data = Data()
            data.reserveCapacity(32 * 1024)
            let end = Data("</title".utf8)
            let endUpper = Data("</TITLE".utf8)
            for try await byte in bytes {
                data.append(byte)
                if data.count % 2048 == 0, data.range(of: end) != nil || data.range(of: endUpper) != nil { break }
                if data.count >= 256 * 1024 { break }
            }
            return WebLinks.title(fromHTML: String(decoding: data, as: UTF8.self))
        } catch {
            return nil
        }
    }
}

// MARK: - The sheet

struct WebLinkSheet06: View {
    @EnvironmentObject var model: AppModel
    let edit: WebLinkEdit
    @State private var link: WebLink
    @State private var typedTag = ""
    @State private var problem: String?
    @State private var looking = false
    @State private var lookWords: String?
    /// The title the app filled in by itself; a title typed by hand is never replaced.
    @State private var autoTitle: String
    @State private var askRemove = false
    @FocusState private var focus: Field?
    private enum Field { case title, address, tag }

    init(edit: WebLinkEdit) {
        self.edit = edit
        _link = State(initialValue: edit.link)
        _autoTitle = State(initialValue: edit.isNew ? edit.link.title : "\u{0}")
    }

    private var colour: Color { Palette.webLinks }
    /// One flag for each list; while either is open Cancel and Save wait.
    @State private var pickingGroup = false
    @State private var pickingTag = false
    private var picking: Bool { pickingGroup || pickingTag }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SheetTitle(symbol: "link", colour: colour, title: edit.isNew ? "New web link" : "Web link")
            Text(edit.known ? "You saved this link before. Change it here, or press Cancel."
                            : "A page on the web, kept in your groups and under your tags, next to your files.")
                .font(.callout).foregroundStyle(edit.known ? colour : .secondary).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("linkIntro")
            LabeledContent("Title") {
                VStack(alignment: .leading, spacing: 3) {
                    TextField("What the page is", text: $link.title).textFieldStyle(.seen).focused($focus, equals: .title)
                        .accessibilityIdentifier("linkTitle")
                    if looking {
                        HStack(spacing: 5) { ProgressView().controlSize(.small); Text("Looking up the page's title…") }
                            .font(.caption).foregroundStyle(.secondary).accessibilityIdentifier("linkLooking")
                    } else if let lookWords {
                        Text(lookWords).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("linkLookWords")
                    }
                }
            }
            LabeledContent("Address") {
                HStack(spacing: 6) {
                    TextField("https://…", text: $link.url).textFieldStyle(.seen).focused($focus, equals: .address)
                        .accessibilityIdentifier("linkAddress")
                    Button { lookUp(force: true) } label: { Label("Get title", systemImage: "arrow.clockwise") }
                        .controlSize(.small).disabled(looking || WebLinks.url(from: link.url) == nil || model.isDemo)
                        .help("Reads the page's title from the web and puts it in the Title box")
                        .accessibilityIdentifier("linkGetTitle")
                }
            }
            LabeledContent("Groups") {
                VStack(alignment: .leading, spacing: 6) {
                    let mine = model.library.liveGroups.filter { link.groups.contains($0.id) }
                    Flow(spacing: 4) {
                        ForEach(mine) { g in
                            Pill(text: g.name, colour: Palette.colour(named: g.colour), dot: false) { link.groups.removeAll { $0 == g.id } }
                        }
                        if mine.isEmpty { Text("In no group yet").font(.callout).foregroundStyle(.secondary) }
                    }
                    let free = model.library.activeGroups.filter { !link.groups.contains($0.id) }
                    SearchPickButton(items: free.map { PickItem(id: $0.id, name: model.library.trail(of: $0.id).map(\.name).joined(separator: " › "), symbol: $0.symbol) },
                                     chosen: [], label: "Pick a group", tint: Palette.webLinks,
                                     words: PickWords(empty: model.library.activeGroups.isEmpty ? "No groups yet. Make one with ⌘N first." : "It is in every group."),
                                     key: "linkPickGroup", isOpen: $pickingGroup) { link.groups.append($0) }
                    .fixedSize()
                }
            }
            LabeledContent("Tags") {
                VStack(alignment: .leading, spacing: 6) {
                    Flow(spacing: 4) {
                        ForEach(link.tags, id: \.self) { t in
                            Pill.tag(t, model.tagColours[t] ?? .none) { link.tags.removeAll { $0 == t } }
                        }
                        if link.tags.isEmpty { Text("No tags yet").font(.callout).foregroundStyle(.secondary) }
                    }
                    HStack(spacing: 6) {
                        TextField("Type a new tag, then ↩", text: $typedTag).textFieldStyle(.seen).focused($focus, equals: .tag)
                            .onSubmit(addTypedTag).accessibilityIdentifier("linkTagField")
                        SearchPickButton(items: model.tagItems09.filter { t in !link.tags.contains { $0.lowercased() == t.id.lowercased() } },
                                         chosen: [], label: "Pick a tag", tint: Palette.tags, words: PickWords(empty: "No other tags."),
                                         key: "linkPickTag", isOpen: $pickingTag) { link.tags.append($0) }
                        .fixedSize()
                    }
                    Text("The same tag names as your files. A web page cannot carry a Finder tag, so these are kept in the app.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            LabeledContent("Note") {
                TextEditor(text: $link.note).font(.body).frame(height: 54)
                    .scrollContentBackground(.hidden).modifier(SeenBox())
                    .accessibilityIdentifier("linkNote")
            }
            if let problem { Text(problem).font(.callout).foregroundStyle(Palette.remove).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("linkProblem") }
            if !edit.isNew {
                HStack(spacing: 10) {
                    Button { if let l = model.library.webLink(id: link.id) { model.openWeb(l) } } label: { Label("Open in the browser", systemImage: "arrow.up.forward") }
                        .controlSize(.small).accessibilityIdentifier("linkOpen")
                    Spacer()
                    Button { askRemove = true } label: { Label("Remove this link", systemImage: "trash") }
                        .buttonStyle(.link).foregroundStyle(Palette.remove).accessibilityIdentifier("linkRemove")
                }
            }
            HStack(spacing: 8) {
                Button { if picking { pickingGroup = false; pickingTag = false } else { close() } } label: { HStack { Text("Cancel"); KeyHint(key: "esc") }.frame(maxWidth: .infinity) }
                    .keyboardShortcut(.cancelAction).accessibilityIdentifier("linkCancel")
                Button { if !picking { save() } } label: { HStack { Text("Save"); KeyHint(key: "⌘↩") }.frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).tint(colour).keyboardShortcut(.return, modifiers: .command)
                    .accessibilityIdentifier("linkSave")
            }
            .controlSize(.large)
        }
        .padding(14)
        .frame(width: 480)
        .screenID("webLinkSheet")
        .onAppear {
            focus = link.url.isEmpty ? .address : .title
            if edit.lookUp {
                // An address with a question-mark part may be a one-time link (sign-in, confirm): the app never
                // opens such a page by itself. Get title does it when he asks.
                if URLComponents(string: link.url)?.query?.isEmpty ?? true { lookUp(force: false) }
                else if !model.isDemo { lookWords = "The site's name is used as the title. Get title reads the title from the page, if you want it." }
            }
        }
        .confirmationDialog("Remove \"\(link.shownTitle)\"?", isPresented: $askRemove) {
            Button("Remove", role: .destructive) {
                if let l = model.library.webLink(id: link.id) { model.removeWebLink(l) }
                close()
            }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Only the saved link goes, out of its groups and tags. The page on the web is not touched. ⌘Z takes it back.") }
    }

    private func close() { Links06State.shared.edit = nil }

    private func addTypedTag() {
        let clean = typedTag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        if let why = FileTags.nameProblem(clean) { problem = why; return }
        let known = model.allTags.first { $0.name.lowercased() == clean.lowercased() }?.name ?? clean
        if !link.tags.contains(where: { $0.lowercased() == known.lowercased() }) { link.tags.append(known) }
        typedTag = ""; problem = nil
    }

    /// Reads the title from the web, in the background. A title typed by hand stays (unless Get title was pressed).
    private func lookUp(force: Bool) {
        guard !model.isDemo, !looking, let url = WebLinks.url(from: link.url) else { return }
        looking = true; lookWords = nil
        let asked = link.url
        Task { @MainActor in
            let found = await WebTitle06.fetch(url)
            looking = false
            guard link.url == asked else { return }
            let untouched = link.title == autoTitle || link.title.trimmingCharacters(in: .whitespaces).isEmpty
            if let found {
                if force || untouched { link.title = found; autoTitle = found }
                lookWords = force || untouched ? "Title read from the page. Change it as you like." : nil
            } else {
                if untouched { link.title = WebLinks.siteName(url.absoluteString); autoTitle = link.title }
                lookWords = "The page gave no title (it may need a sign-in, or there is no internet), so the site's name is used. Change it as you like."
            }
        }
    }

    private func save() {
        addTypedTag()
        if problem != nil && !typedTag.isEmpty { return }
        guard let url = WebLinks.url(from: link.url) else {
            problem = link.url.trimmingCharacters(in: .whitespaces).isEmpty ? "Paste or type the web address, such as https://example.com/page."
                                                                            : "That is not a web address. It must look like https://example.com/page."
            focus = .address
            return
        }
        var out = link
        out.url = url.absoluteString
        if WebLinks.url(from: out.url) == nil {
            problem = "This address is too long to keep (more than \(WebLinks.longestURL) characters)."
            return
        }
        if out.note.count > WebLinks.longestNote {
            problem = "The note is too long (\(out.note.count) characters; \(WebLinks.longestNote) at most). Shorten it, then Save."
            return
        }
        // Only a new link, or one whose address was changed, is checked against the others (two Macs may each
        // have saved the same address; both must stay changeable).
        let addressChanged = edit.isNew || WebLinks.key(edit.link.url) != WebLinks.key(out.url)
        if addressChanged, let other = model.library.webLink(forURL: out.url), other.id != out.id {
            problem = "You already have this address, saved as \"\(other.shownTitle)\". Press Cancel and open that one instead."
            return
        }
        if out.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { out.title = WebLinks.siteName(out.url) }
        // Changing a link that another Mac removed meanwhile brings it back, with these values.
        if model.saveWebLink(out, isNew: edit.isNew) { close() } else { problem = "Not saved. The red line in the window says why. Your words stay here; try Save again in a moment." }
    }
}

// MARK: - Rows

/// One saved web link in a list: mark, title, tags, note mark, groups, the site, Open and Details.
struct WebLinkRow06: View {
    @EnvironmentObject var model: AppModel
    let link: WebLink
    /// The group whose page shows the row (its own pill is left out there).
    var inGroup: UUID? = nil

    var body: some View {
        HStack(spacing: 6) {
            WebLinkMark(size: 15).frame(width: 18)
            Text(link.shownTitle).lineLimit(1)
            ForEach(link.tags.prefix(3), id: \.self) { t in Pill.tag(t, model.tagColours[t] ?? .none) }
            if link.hasNote {
                Image(systemName: "note.text").foregroundStyle(Palette.notes).help(String(link.note.prefix(300))).accessibilityLabel("Has a note")
            }
            Spacer(minLength: 6)
            ForEach(model.library.groups(of: link).filter { $0.id != inGroup }.prefix(2)) { g in
                Pill(text: g.name, colour: Palette.colour(named: g.colour), dot: false)
            }
            Text(WebLinks.siteName(link.url)).font(.caption).foregroundStyle(.secondary).lineLimit(1).frame(maxWidth: 130, alignment: .trailing)
            Button { model.openWeb(link) } label: { Label("Open", systemImage: "arrow.up.forward") }
                .controlSize(.small).help("Opens the page in your browser (a double-click on the row does the same)")
                .accessibilityIdentifier("linkOpen-\(link.shownTitle)")
            Button { Links06State.shared.edit = WebLinkEdit(link: link, isNew: false) } label: { Text("Details") }
                .controlSize(.small).help("Title, address, groups, tags, note; Remove")
                .accessibilityIdentifier("linkDetails-\(link.shownTitle)")
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { model.openWeb(link) }
        .help(link.url)
        .contextMenu {
            Button("Open in the browser") { model.openWeb(link) }
            Button("Details…") { Links06State.shared.edit = WebLinkEdit(link: link, isNew: false) }
            Button("Copy the address") { model.copyWebLink(link) }
            if let inGroup, let g = model.library.liveGroups.first(where: { $0.id == inGroup }) {
                Button("Take out of \(g.name)") {
                    var l = link; l.groups.removeAll { $0 == inGroup }
                    model.saveWebLink(l, isNew: false)
                }
            }
            Divider()
            Button("Remove") { model.removeWebLink(link) }
        }
        .accessibilityIdentifier("webLink-\(link.shownTitle)")
    }
}

/// The saved links of a group, a tag or a search, shown above its files.
struct WebLinksBlock06: View {
    @EnvironmentObject var model: AppModel
    let links: [WebLink]
    var inGroup: UUID? = nil
    /// The filter above the list is on: it is about files, so the links wait behind a line that says so.
    var filtered = false
    /// Many links: the first 4 show, the rest behind "Show all" (in a box that scrolls), so the files keep their room.
    @State private var showAll = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                WebLinkMark(size: 13)
                Text(links.count == 1 ? "1 web link" : "\(links.count) web links").font(.caption.weight(.semibold)).foregroundStyle(Palette.webLinks)
                Text(filtered ? "— not shown while the filter is on (the filter is about files)."
                              : "— double-click one, or Open, to see the page in your browser.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if !filtered && links.count > 4 {
                    Button(showAll ? "Show only 4" : "Show all \(links.count)") { showAll.toggle() }
                        .buttonStyle(.link).font(.caption).accessibilityIdentifier("blockAllLinks")
                }
            }
            .padding(.vertical, 3)
            if !filtered {
                if showAll && links.count > 4 {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(links) { link in Divider(); WebLinkRow06(link: link, inGroup: inGroup) }
                        }
                    }
                    .frame(height: min(CGFloat(links.count) * 32, 190))
                } else {
                    ForEach(links.prefix(4)) { link in
                        Divider()
                        WebLinkRow06(link: link, inGroup: inGroup)
                    }
                }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 3)
        .background(Palette.webLinks.opacity(0.06))
        .screenID("webLinksBlock")
    }
}

/// The start page's part: the newest saved links, and the + Add link button.
struct WebLinksStart06: View {
    @EnvironmentObject var model: AppModel
    @State private var showAll = false

    var body: some View {
        let all = model.library.liveWebLinks
        PageHeading(title: "Web links", symbol: "link", colour: Palette.webLinks,
                    subtitle: "Pages on the web, kept next to your files. Copy a link anywhere, then press ⌘V in this window.") {
            Button { model.addLink() } label: { KeyLabel(title: "Add link", symbol: "plus", key: "⌘V") }
                .buttonStyle(.borderedProminent).tint(Palette.webLinks)
                .help("Opens the sheet with the web link you copied; with nothing copied you can type the address")
                .accessibilityIdentifier("addLink")
        }
        .padding(.top, 6)
        .screenID("webLinksStart")
        if all.isEmpty {
            Text("No web links yet. Copy a link (in the Claude app: Copy link), come here and press ⌘V.").foregroundStyle(.secondary).font(.callout)
        } else {
            LazyVStack(spacing: 0) {
                ForEach(showAll ? all : Array(all.prefix(5))) { link in
                    Divider()
                    WebLinkRow06(link: link)
                }
            }
            if all.count > 5 {
                Button(showAll ? "Show only the newest 5" : "Show all \(all.count) web links") { showAll.toggle() }
                    .buttonStyle(.link).font(.callout).accessibilityIdentifier("allLinks")
            }
        }
    }
}

// MARK: - Demo and pictures

extension Demo {
    /// Invented web links for the pictures (never real ones).
    @MainActor static func fill06(_ model: AppModel) {
        let now = Date()
        func group(_ name: String) -> [UUID] { model.library.liveGroups.filter { $0.name == name }.map(\.id) }
        model.library.saveWebLink(WebLink(url: "https://example.com/tyres/winter-sizes", title: "Winter tyre sizes", note: "Front and back are the same.",
                                          tags: ["Insurance"], groups: group("Car"), added: now.addingTimeInterval(-3 * 86400)), now: now.addingTimeInterval(-3 * 86400))
        model.library.saveWebLink(WebLink(url: "https://example.org/tax/deductions-2026", title: "Deductions 2026: what counts",
                                          tags: ["Important"], groups: group("Taxes 2026") + group("Car"), added: now.addingTimeInterval(-86400)), now: now.addingTimeInterval(-86400))
        model.library.saveWebLink(WebLink(url: "https://example.net/bread/starter", title: "Feeding a sourdough starter",
                                          tags: ["Kitchen", "Baking"], added: now.addingTimeInterval(-7200)), now: now.addingTimeInterval(-7200))
        model.save()
    }
}

extension Pictures {
    /// 0.6: the pictures and screen checks of the web links.
    @MainActor static func shots06(_ shot: Shot, main: NSWindow?) async {
        let model = AppModel.shared
        model.search = ""
        if let g = model.library.liveGroups.first(where: { $0.name == "Car" }) { model.page = .group(g.id) }
        await shot("check-links-group", main)
        Pictures.expect("webLinksBlock", in: main)
        model.page = .tag("Baking")
        await shot("check-links-tag", main)
        model.page = .start
        // The paste path itself: an invented link as "what was copied" (the real clipboard is not touched),
        // then the same call as ⌘V, on a group's page.
        let real = AppModel.clipboardText06
        AppModel.clipboardText06 = { "https://example.com/boiler/spare-parts" }
        let house = model.library.liveGroups.first { $0.name == "Summer house" }
        if let house { model.page = .group(house.id) }
        try? await Task.sleep(nanoseconds: 300_000_000)
        model.pasteLink()
        try? await Task.sleep(nanoseconds: 700_000_000)
        let pasted = Links06State.shared.edit
        let pasteOK = pasted?.isNew == true && pasted?.link.url == "https://example.com/boiler/spare-parts" && pasted?.link.groups == house.map { [$0.id] }
        print(pasteOK ? "SCREEN OK pasteOpensSheet" : "SCREEN MISSING pasteOpensSheet")
        if !pasteOK { Pictures.missing.append("pasteOpensSheet") }
        Pictures.expect("webLinkSheet", in: main?.attachedSheet)
        Links06State.shared.edit = nil
        try? await Task.sleep(nanoseconds: 600_000_000)
        // The guide picture: the same sheet, filled in.
        if var l = pasted?.link {
            l.title = "Boiler spare parts"; l.tags = ["Manual"]; l.note = "Part numbers are on page 2."
            Links06State.shared.edit = WebLinkEdit(link: l, isNew: true)
        }
        try? await Task.sleep(nanoseconds: 700_000_000)
        await shot("guide-link", main?.attachedSheet)
        Links06State.shared.edit = nil
        try? await Task.sleep(nanoseconds: 600_000_000)
        // Something that is not a link: no sheet, and the line at the bottom says so.
        AppModel.clipboardText06 = { "Tyre receipt" }
        model.pasteLink()
        try? await Task.sleep(nanoseconds: 300_000_000)
        let saidSo = Links06State.shared.edit == nil && model.notice?.isError == true
        print(saidSo ? "SCREEN OK notALinkLine" : "SCREEN MISSING notALinkLine")
        if !saidSo { Pictures.missing.append("notALinkLine") }
        await shot("check-links-not-a-link", main)
        model.notice = nil
        AppModel.clipboardText06 = real
        model.page = .start
    }
}
