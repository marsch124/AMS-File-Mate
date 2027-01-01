import SwiftUI
import AppKit
import FileMateCore

// The screens added in 0.3: the filter above every list, the grid and months views, the Inbox page,
// and the sheets for renaming many files, a tag's name and colour, an automatic tag, and a kept search.

// MARK: - How a list is shown

enum ViewMode: String, CaseIterable {
    case list, grid, months
    var word: String { self == .list ? "List" : self == .grid ? "Pictures" : "Months" }
    var symbol: String { self == .list ? "list.bullet" : self == .grid ? "square.grid.2x2" : "calendar" }
    var key: Character { self == .list ? "1" : self == .grid ? "2" : "3" }
}

/// List, Pictures (big previews) or Months (by the month a file was last changed). ⌥⌘1–3.
struct ViewModePicker: View {
    @AppStorage("viewMode") private var mode = ViewMode.list.rawValue

    var body: some View {
        HStack(spacing: 2) {
            ForEach(ViewMode.allCases, id: \.rawValue) { m in
                let on = mode == m.rawValue
                Button { mode = m.rawValue } label: {
                    HStack(spacing: 3) {
                        Image(systemName: m.symbol)
                        Text(m.word)
                        KeyHint(key: "⌥⌘\(m.key)")
                    }
                    .font(.caption)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .foregroundStyle(on ? Color.white : Palette.view)
                    .background(RoundedRectangle(cornerRadius: 5).fill(on ? Palette.view : Palette.view.opacity(0.1)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).focusable(false)
                .keyboardShortcut(KeyEquivalent(m.key), modifiers: [.command, .option])
                .accessibilityIdentifier("view-\(m.rawValue)")
            }
        }
    }
}

// MARK: - The filter

/// Kind, date and tags above a list. Two tags = files with both. "Without a tag" = files with none.
struct FilterBar: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "line.3.horizontal.decrease.circle.fill").foregroundStyle(Palette.filter)
                .help("Filter: show only the files that fit").accessibilityLabel("Filter")
            Menu {
                ForEach(FileKind.allCases, id: \.rawValue) { k in
                    Button { model.filter.kind = k } label: { if model.filter.kind == k { Label(k.word, systemImage: "checkmark") } else { Text(k.word) } }
                }
            } label: { Text(model.filter.kind.word) }
            .fixedSize().accessibilityIdentifier("filterKind")
            Menu {
                ForEach(DateRange.allCases, id: \.rawValue) { d in
                    Button { model.filter.date = d } label: { if model.filter.date == d { Label(d.word, systemImage: "checkmark") } else { Text(d.word) } }
                }
            } label: { Text(model.filter.date.word) }
            .fixedSize().accessibilityIdentifier("filterDate")
            SearchPickButton(items: [PickItem(id: "", name: "Without a tag", pinned: true)] + model.tagItems09,
                             chosen: model.filter.noTag ? [""] : Set(model.filter.tags), several: true,
                             label: model.filter.noTag ? "Without a tag" : (model.filter.tags.isEmpty ? "Any tag" : model.filter.tags.joined(separator: " + ")),
                             words: PickWords(empty: "No tags yet."), key: "filterTags") { name in
                if name.isEmpty { model.filter.noTag.toggle(); if model.filter.noTag { model.filter.tags = [] } }
                else if model.filter.tags.contains(name) { model.filter.tags.removeAll { $0 == name } }
                else { model.filter.tags.append(name); model.filter.noTag = false }
            }
            .fixedSize()
            if !model.filter.isEmpty {
                Button { model.filter = ListFilter() } label: { KeyLabel(title: "Show all", symbol: "xmark.circle", key: "⌥⌘0") }
                    .controlSize(.small)
                    .keyboardShortcut("0", modifiers: [.command, .option])
                    .accessibilityIdentifier("filterClear")
            }
            if model.filter.tags.count == 1 {
                Text("Pick a second tag for files with both.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .controlSize(.small)
        .font(.callout)
    }
}

// MARK: - Pictures (grid) and Months

/// Big pictures of the files. Click selects, ⌘-click adds, double-click opens, space shows Quick Look.
struct FileGrid: View {
    @EnvironmentObject var model: AppModel
    let entries: [Entry]
    @Binding var selection: Set<String>
    var group: UUID?
    private let columns = [GridItem(.adaptive(minimum: 132), spacing: 10)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 10) {
                ForEach(entries) { entry in
                    let on = selection.contains(entry.path)
                    VStack(spacing: 4) {
                        Thumb(entry: entry, size: 112)
                        Text(entry.name).font(.caption).lineLimit(2).multilineTextAlignment(.center)
                            .foregroundStyle(entry.exists ? Color.primary : Color.secondary)
                        HStack(spacing: 3) {
                            ForEach(model.tags(of: entry.path).prefix(3), id: \.name) { t in
                                TagDot(colour: Palette.tag(name: t.name, colour: t.colour), hollow: t.colour == .none)
                            }
                            if !entry.downloaded && entry.exists { CloudMark() }
                        }
                        .frame(height: 12)
                    }
                    .padding(6)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 8).fill(on ? Color.accentColor.opacity(0.22) : Color.clear))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(on ? Color.accentColor : Color.clear, lineWidth: 1.5))
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { model.open([entry.path]) }
                    .onTapGesture {
                        if NSEvent.modifierFlags.contains(.command) || NSEvent.modifierFlags.contains(.shift) {
                            if on { selection.remove(entry.path) } else { selection.insert(entry.path) }
                        } else {
                            selection = [entry.path]
                        }
                    }
                    .contextMenu { FileMenu(paths: on ? entries.map(\.path).filter(selection.contains) : [entry.path], group: group) }
                    .accessibilityIdentifier("cell-\(entry.name)")
                }
            }
            .padding(10)
        }
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(.space) {
            QuickLook.shared.toggle(entries.map(\.path).filter(selection.contains).map(model.url))
            return .handled
        }
        .accessibilityIdentifier("fileGrid")
    }
}

/// Files by the month they were last changed, newest month first.
func byMonth(_ entries: [Entry]) -> [(title: String, entries: [Entry])] {
    let f = DateFormatter(); f.dateFormat = "LLLL yyyy"
    let cal = Calendar.current
    var buckets: [Date: [Entry]] = [:]
    var none: [Entry] = []
    for e in entries {
        guard let d = e.modified, let start = cal.dateInterval(of: .month, for: d)?.start else { none.append(e); continue }
        buckets[start, default: []].append(e)
    }
    var out = buckets.keys.sorted(by: >).map { (title: f.string(from: $0), entries: buckets[$0]!.sorted { ($0.modified ?? .distantPast) > ($1.modified ?? .distantPast) }) }
    if !none.isEmpty { out.append((title: "No date", entries: none)) }
    return out
}

// MARK: - Inbox

struct InboxPage: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var recents = Recents.shared
    @State private var selection = Set<String>()
    @ObservedObject private var ui05 = Inbox05UI.shared

    var body: some View {
        let items = model.inbox
        let chosen = items.filter { selection.contains($0.id) }
        VStack(alignment: .leading, spacing: 0) {
            PageHeading(title: "Inbox", symbol: "tray.and.arrow.down.fill", colour: Palette.inbox,
                        subtitle: items.isEmpty ? "Nothing new in \(places). All tidy." : "\(items.count) new in \(places) in the last 30 days. Put each away in a folder of iCloud Drive, then tag it.") {
                Button { model.readInbox() } label: { KeyLabel(title: "Look again", symbol: "arrow.clockwise", key: "⌘R") }
                    .keyboardShortcut("r", modifiers: .command)
                PutAwayRulesButton05()
            }
            .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 6)
            Group {
                if chosen.isEmpty {
                    Text("Select a file for its buttons. Space shows it big. Double-click opens it.")
                        .font(.caption).foregroundStyle(.secondary).frame(height: 24)
                } else {
                    Flow(spacing: 6) {
                        Button { choose(chosen) } label: { KeyLabel(title: "Put away", symbol: "folder.fill", key: "⇧⌘M") }
                            .buttonStyle(.borderedProminent).tint(Palette.inbox)
                            .keyboardShortcut("m", modifiers: [.command, .shift])
                            .accessibilityIdentifier("inboxPutAway")
                        if !recents.folders.isEmpty {
                            Menu {
                                ForEach(recents.folders, id: \.self) { f in
                                    Button(f.isEmpty ? "iCloud Drive" : f.replacingOccurrences(of: "/", with: " › ")) { model.putAway(chosen, toFolder: f) }
                                }
                            } label: { Label("Put away in a recent folder", systemImage: "clock.arrow.circlepath") }
                            .fixedSize()
                        }
                        Button { QuickLook.shared.toggle(chosen.map(\.url)) } label: { KeyLabel(title: "Quick Look", symbol: "eye", key: "space") }
                        Button { for c in chosen { NSWorkspace.shared.open(c.url) } } label: { KeyLabel(title: "Open", symbol: "arrow.up.forward", key: "↩") }
                        Button { model.keepInDownloads(chosen); selection = [] } label: { KeyLabel(title: hasDesktop ? "Keep where it is" : "Keep in Downloads", symbol: "checkmark", key: "⌥⌘K") }
                            .keyboardShortcut("k", modifiers: [.command, .option])
                    }
                    .controlSize(.small)
                }
            }
            .padding(.horizontal, 12).padding(.bottom, 6)
            Divider()
            if items.isEmpty {
                Text(hasDesktop ? "New files that land in Downloads or on the Desktop show here, so you can put them away in iCloud Drive."
                                : "New files that land in Downloads show here, so you can put them away in iCloud Drive.").foregroundStyle(.secondary).font(.callout).padding(12)
                Spacer(minLength: 0)
            } else {
                List(selection: $selection) {
                    ForEach(items) { item in
                        HStack(spacing: 6) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path)).resizable().frame(width: 18, height: 18)
                            Text(item.name).lineLimit(1)
                            Spacer(minLength: 6)
                            // 0.4: where files like this one went before: one click puts it there.
                            if let folder = model.suggestedFolder(for: item) {
                                Button { selection = []; model.putAway([item], toFolder: folder) } label: {
                                    HStack(spacing: 3) {
                                        Image(systemName: "arrow.turn.down.right")
                                        Text("Put in \(folder.isEmpty ? "iCloud Drive" : (folder as NSString).lastPathComponent)").lineLimit(1)
                                    }
                                    .font(.caption).foregroundStyle(Palette.inbox)
                                    .padding(.horizontal, 6).padding(.vertical, 1)
                                    .overlay(Capsule().strokeBorder(Palette.inbox.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
                                    .contentShape(Capsule())
                                }
                                .buttonStyle(.plain).focusable(false)
                                .help("Files like this one went to " + (folder.isEmpty ? "iCloud Drive" : folder.replacingOccurrences(of: "/", with: " › ")) + ". Click to put it there.")
                                .accessibilityIdentifier("suggest-\(item.name)")
                            }
                            if hasDesktop {
                                Text(item.place).font(.caption).foregroundStyle(Palette.inbox)
                                    .padding(.horizontal, 5).background(Capsule().fill(Palette.inbox.opacity(0.12)))
                            }
                            Text(item.added.formatted(.relative(presentation: .named))).font(.caption).foregroundStyle(.secondary)
                        }
                        .tag(item.id)
                        .accessibilityIdentifier("inbox-\(item.name)")
                    }
                }
                .listStyle(.inset)
                .environment(\.defaultMinListRowHeight, 22)
                .contextMenu(forSelectionType: String.self) { ids in
                    let picked = items.filter { ids.contains($0.id) }
                    Button("Put away…") { choose(picked) }
                    Button("Quick Look") { QuickLook.shared.show(picked.map(\.url)) }
                    Inbox05Menu(picked: picked)
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(picked.map(\.url)) }
                    Button(hasDesktop ? "Keep where it is" : "Keep in Downloads") { model.keepInDownloads(picked) }
                } primaryAction: { ids in
                    for i in items where ids.contains(i.id) { NSWorkspace.shared.open(i.url) }
                }
                .onKeyPress(.space) { QuickLook.shared.toggle(chosen.map(\.url)); return .handled }
                .accessibilityIdentifier("inboxList")
            }
        }
        .onAppear {
            model.readInbox()
            // The guide picture shows the buttons of a chosen file.
            if model.isDemo, selection.isEmpty, let first = model.inbox.first { selection = [first.id] }
        }
        .accessibilityIdentifier("inboxPage")
        .inbox05Sheets()
    }

    private var hasDesktop: Bool { AppModel.inboxDesktop || model.isDemo || !AppModel.inboxExtras05.isEmpty }
    private var places: String { hasDesktop ? "Downloads and on the Desktop" : "Downloads" }

    private func choose(_ items: [InboxItem]) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false; panel.canChooseDirectories = true; panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = model.root
        panel.prompt = "Put away here"
        panel.message = items.count == 1 ? "Choose the folder in iCloud Drive for \"\(items[0].name)\"." : "Choose the folder in iCloud Drive for the \(items.count) files."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let folder = model.path(of: url) else { model.say("That folder is not in iCloud Drive. Nothing was moved.", error: true); return }
        selection = []
        model.putAway(items, toFolder: folder)
    }
}

// MARK: - Sheets

/// A sheet's heading and its Cancel and Save buttons, the same in every sheet.
struct SheetButtons: View {
    let colour: Color
    var saveWords = "Save"
    var saveDisabled = false
    /// A pick list is open on the page: esc closes the list and ↩ picks there, before they reach the page.
    var picking: Binding<Bool>? = nil
    let cancel: () -> Void
    let save: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button { if picking?.wrappedValue == true { picking?.wrappedValue = false } else { cancel() } } label: { HStack { Text("Cancel"); KeyHint(key: "esc") }.frame(maxWidth: .infinity) }
                .keyboardShortcut(.cancelAction)
            Button { if picking?.wrappedValue != true { save() } } label: { HStack { Text(saveWords); KeyHint(key: "↩") }.frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).tint(colour).keyboardShortcut(.defaultAction)
                .disabled(saveDisabled)
                .accessibilityIdentifier("sheetSave")
        }
        .controlSize(.large)
    }
}

struct SheetTitle: View {
    let symbol: String
    let colour: Color
    let title: String
    var body: some View {
        HStack(spacing: 8) {
            ColourSquare(symbol: symbol, colour: colour, size: 26)
            Text(title).font(.headline).foregroundStyle(colour)
        }
    }
}

/// Several files renamed in one go: date in front, replace words, add words, or number them. A preview shows every new name.
struct BatchRenameSheet: View {
    enum Way: String, CaseIterable { case date, replace, before, after, number
        var word: String {
            switch self { case .date: return "Date in front"; case .replace: return "Replace words"; case .before: return "Add in front"
            case .after: return "Add at the end"; case .number: return "Number them" }
        }
    }
    @EnvironmentObject var model: AppModel
    let paths: [String]
    @State private var way = Way.date
    @State private var fileDate = true
    @State private var first = ""
    @State private var second = ""
    @State private var problem: String?

    private var step: Renamer.Step {
        switch way {
        case .date: return .dateInFront(Date())
        case .replace: return .replace(first, with: second)
        case .before: return .addBefore(first)
        case .after: return .addAfter(first)
        case .number: return .number(base: first)
        }
    }

    private var plan: (names: [String], problem: String?) {
        if way == .date {
            let names = paths.map { Renamer.apply(.dateInFront(fileDate ? model.madeDate($0) : Date()), to: ($0 as NSString).lastPathComponent, isFolder: model.entry($0).isFolder) }
            return (names, Renamer.clash(names, parents: parents))
        }
        return Renamer.plan(step, names: paths.map { ($0 as NSString).lastPathComponent }, folders: paths.map { model.entry($0).isFolder }, parents: parents)
    }

    private var parents: [String] { paths.map { Rules.parent(of: $0) }
    }

    var body: some View {
        let p = plan
        VStack(alignment: .leading, spacing: 10) {
            SheetTitle(symbol: "pencil", colour: Palette.folders, title: "Rename \(paths.count) files")
            Picker("", selection: $way) { ForEach(Way.allCases, id: \.rawValue) { Text($0.word).tag($0) } }
                .pickerStyle(.segmented).labelsHidden().accessibilityIdentifier("renameWay")
            switch way {
            case .date:
                Picker("Which date", selection: $fileDate) {
                    Text("The day each file was made").tag(true)
                    Text("Today").tag(false)
                }
                .pickerStyle(.radioGroup)
            case .replace:
                LabeledContent("Find") { TextField("Such as IMG_", text: $first).textFieldStyle(.seen) }
                LabeledContent("Put instead") { TextField("Such as Summer house", text: $second).textFieldStyle(.seen) }
            case .before, .after:
                LabeledContent("Words") { TextField(way == .before ? "Such as Car – " : "Such as  (old)", text: $first).textFieldStyle(.seen) }
            case .number:
                LabeledContent("Name") { TextField("Such as Jetty", text: $first).textFieldStyle(.seen) }
                Text("The files get the name and a number, in the order shown below.").font(.caption).foregroundStyle(.secondary)
            }
            Text("The ending (such as .pdf) always stays.").font(.caption).foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(zip(paths, p.names).enumerated()), id: \.offset) { _, pair in
                        HStack(spacing: 6) {
                            Text((pair.0 as NSString).lastPathComponent).foregroundStyle(.secondary).lineLimit(1)
                            Image(systemName: "arrow.right").font(.caption).foregroundStyle(Palette.folders)
                            Text(pair.1).lineLimit(1)
                        }
                        .font(.callout)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: min(200, CGFloat(paths.count) * 20 + 6))
            .accessibilityIdentifier("renamePreview")
            if let why = p.problem ?? problem { Text(why).font(.callout).foregroundStyle(Palette.remove) }
            SheetButtons(colour: Palette.folders, saveWords: "Rename", saveDisabled: p.problem != nil,
                         cancel: { model.renamingMany = nil },
                         save: {
                             if let why = model.renameMany(paths, to: p.names) { problem = why } else { model.renamingMany = nil }
                         })
        }
        .padding(14)
        .frame(width: 520)
        .accessibilityIdentifier("batchRename")
    }
}

/// A tag's name and colour. A new name renames it on every file; the name of another tag joins the two.
struct TagEditSheet: View {
    @EnvironmentObject var model: AppModel
    let tag: String
    @State private var name = ""
    @State private var colour = TagColour.none
    @State private var nest05 = ""
    @State private var problem: String?
    @FocusState private var focused: Bool
    /// A list is open: Escape and Enter are its own.
    @State private var picking = false

    var body: some View {
        let count = model.tagIndex[tag]?.count ?? 0
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let joins = model.tagIndex.keys.first { $0.lowercased() == clean.lowercased() && $0 != tag }
        VStack(alignment: .leading, spacing: 10) {
            SheetTitle(symbol: "tag.fill", colour: Palette.tag(name: clean.isEmpty ? tag : clean, colour: colour), title: "Tag \(tag)")
            LabeledContent("Name") {
                TextField("Tag name", text: $name).textFieldStyle(.seen).focused($focused)
                    .accessibilityIdentifier("tagEditName")
            }
            LabeledContent("Colour") {
                HStack(spacing: 6) {
                    ForEach(TagColour.allCases, id: \.rawValue) { c in
                        Button { colour = c } label: {
                            Group {
                                if c == .none {
                                    Circle().strokeBorder(Color.secondary, lineWidth: 1.5)
                                } else {
                                    Circle().fill(Palette.tag(c))
                                }
                            }
                            .frame(width: 20, height: 20)
                            .overlay(Circle().stroke(Color.primary, lineWidth: colour == c ? 2 : 0).padding(-3))
                        }
                        .buttonStyle(.plain).help(c.word).accessibilityLabel(c.word)
                    }
                    Text(colour.word).font(.caption).foregroundStyle(.secondary)
                }
            }
            Tags05NestRow(tag: tag, parent: $nest05, picking: $picking)
            Group {
                if let joins {
                    Text("There is already a tag called \(joins). Save joins the two: the \(count) files get \(joins).")
                } else {
                    Text("Save changes the tag on all \(count) files, in Finder too.")
                }
            }
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text("Finder's side list may still show the old name until you remove it there.").font(.caption).foregroundStyle(.secondary)
            if let problem { Text(problem).font(.callout).foregroundStyle(Palette.remove) }
            SheetButtons(colour: Palette.tags, saveWords: joins == nil ? "Save" : "Join", picking: $picking, cancel: { model.tagEdit = nil }) {
                if let why = Tags05.saveEdit(model, tag: tag, name: name, colour: colour, parent: nest05) { problem = why } else { model.tagEdit = nil }
            }
        }
        .padding(14)
        .frame(width: 420)
        .onAppear { name = tag; colour = model.tagColours[tag] ?? .none; nest05 = model.library.parentTag(of: tag) ?? ""; focused = true }
        .accessibilityIdentifier("tagEdit")
    }
}

/// A folder's automatic tag: files that arrive in it get the tag.
struct RuleSheet: View {
    @EnvironmentObject var model: AppModel
    let folder: String
    @State private var tag = ""
    @State private var alsoNow = false
    @State private var problem: String?
    /// A list is open: Escape and Enter are its own.
    @State private var picking = false

    var body: some View {
        let place = folder.isEmpty ? "iCloud Drive" : (folder as NSString).lastPathComponent
        let count = model.contents(of: folder).filter { !$0.isFolder }.count
        VStack(alignment: .leading, spacing: 10) {
            SheetTitle(symbol: "wand.and.stars", colour: Palette.rules, title: "Automatic tag for \(place)")
            Text("Every new file that arrives in \(place), or in a folder inside it, gets this tag by itself.")
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                TextField("Tag, such as To file", text: $tag).textFieldStyle(.seen).accessibilityIdentifier("ruleTag")
                SearchPickButton(items: model.tagItems09, chosen: [tag], label: "Pick a tag", tint: Palette.rules, words: PickWords(empty: "No tags yet."),
                                 key: "rulePickTag", isOpen: $picking) { tag = $0 }
                .fixedSize()
            }
            Toggle("Also tag what is in it now (\(count) files here, more in its folders)", isOn: $alsoNow)
            Text("It happens when the app comes to the front, and every hour. Remove it on the Tags page.").font(.caption).foregroundStyle(.secondary)
            if let problem { Text(problem).font(.callout).foregroundStyle(Palette.remove) }
            SheetButtons(colour: Palette.rules, picking: $picking, cancel: { model.ruleFolder = nil }) {
                let clean = tag.trimmingCharacters(in: .whitespacesAndNewlines)
                if let why = FileTags.nameProblem(clean) { problem = why; return }
                let known = model.allTags.first { $0.name.lowercased() == clean.lowercased() }?.name ?? clean
                model.ruleFolder = nil
                model.addRule(folder: folder, tag: known, alsoNow: alsoNow)
            }
        }
        .padding(14)
        .frame(width: 440)
        .accessibilityIdentifier("ruleSheet")
    }
}

/// Keeps the search (and its filter) as a tile on the start page.
struct SaveSearchSheet: View {
    @EnvironmentObject var model: AppModel
    @State private var name = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SheetTitle(symbol: "magnifyingglass", colour: Palette.search, title: "Keep this search as a tile")
            LabeledContent("Name") {
                TextField("Such as Car papers", text: $name).textFieldStyle(.seen).focused($focused).accessibilityIdentifier("searchName")
            }
            Text("Finds: \"\(model.search)\"" + (model.filter.isEmpty ? "" : " · " + model.filter.words))
                .font(.callout).foregroundStyle(.secondary)
            SheetButtons(colour: Palette.search, saveDisabled: name.trimmingCharacters(in: .whitespaces).isEmpty, cancel: { model.savingSearch = false }) {
                _ = model.library.saveSearch(name: name.trimmingCharacters(in: .whitespaces), text: model.search, filter: model.filter)
                model.save()
                model.savingSearch = false
                model.say("Kept as a tile on the start page.")
            }
        }
        .padding(14)
        .frame(width: 400)
        .onAppear { name = model.search; focused = true }
        .accessibilityIdentifier("saveSearch")
    }
}

// MARK: - Small parts

/// The tick boxes of a note: click to tick or untick.
struct ChecklistView: View {
    let note: String
    let colour: Color
    let toggle: (Int) -> Void

    var body: some View {
        let items = Checklist.items(in: note)
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(items, id: \.line) { item in
                    Button { toggle(item.line) } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Image(systemName: item.done ? "checkmark.square.fill" : "square").foregroundStyle(colour)
                            Text(item.text.isEmpty ? "(empty)" : item.text).strikethrough(item.done).foregroundStyle(item.done ? .secondary : .primary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusable(false)
                    .accessibilityIdentifier("tick-\(item.line)")
                }
                if let summary = Checklist.summary(note) { Text(summary).font(.caption).foregroundStyle(.secondary) }
            }
        }
    }
}

/// A kept search on the start page.
struct SearchTile: View {
    @EnvironmentObject var model: AppModel
    let search: SavedSearch

    var body: some View {
        Button {
            model.filter = search.filter
            model.search = search.text
            model.searchChanged()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.system(size: 18, weight: .medium)).frame(width: 24)
                VStack(alignment: .leading, spacing: 0) {
                    Text(search.name).fontWeight(.medium).lineLimit(1)
                    Text("\"\(search.text)\"" + (search.filter.isEmpty ? "" : " · " + search.filter.words)).font(.caption).lineLimit(1).opacity(0.8)
                }
                Spacer(minLength: 4)
            }
            .foregroundStyle(Palette.search)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 9).fill(Palette.search.opacity(0.15)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Remove this tile") { model.library.removeSearch(id: search.id); model.save(); model.tick += 1 }
        }
        .help("Runs the search again. Right-click to remove the tile.")
        .accessibilityIdentifier("search-\(search.name)")
    }
}

/// "Move to": the folders last moved to, one click each, and Choose a folder.
struct MoveToMenu: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var recents = Recents.shared
    let paths: [String]

    var body: some View {
        ForEach(recents.folders, id: \.self) { f in
            Button(f.isEmpty ? "iCloud Drive" : f.replacingOccurrences(of: "/", with: " › ")) { model.move(paths, toFolder: f) }
        }
        if !recents.folders.isEmpty { Divider() }
        Button("Choose a folder…") { FileActions.chooseFolderAndMove(paths, model: model) }
    }
}

/// The due date of one file in Details: a date, or none.
struct DueRow: View {
    @Binding var due: Date?
    var body: some View {
        HStack(spacing: 6) {
            if let day = due {
                DatePicker("", selection: Binding(get: { day }, set: { due = $0 }), displayedComponents: .date)
                    .labelsHidden().datePickerStyle(.field).fixedSize()
                    .accessibilityIdentifier("dueDate")
                Text("A reminder comes at 9 that morning.").font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Button("No due date") { due = nil }.controlSize(.small)
            } else {
                Button { due = Calendar.current.date(byAdding: .day, value: 7, to: Calendar.current.startOfDay(for: Date())) } label: {
                    HStack(spacing: 3) { Image(systemName: "plus").fontWeight(.semibold); Text("Due date"); KeyHint(key: "⇧⌘U").foregroundStyle(.secondary) }
                        .font(.callout).foregroundStyle(Palette.due)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().stroke(Palette.due.opacity(0.5)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain).focusable(false)
                .keyboardShortcut("u", modifiers: [.command, .shift])
                .accessibilityIdentifier("addDue")
            }
        }
    }
}

/// "Due 23 Dec" or "Overdue" beside a file.
struct DueMark: View {
    let due: Date
    var body: some View {
        let late = due < Calendar.current.startOfDay(for: Date())
        HStack(spacing: 2) {
            Image(systemName: "calendar.badge.clock")
            Text(late ? "Overdue" : due.formatted(.dateTime.day().month(.abbreviated))).font(.caption).fontWeight(late ? .bold : .regular)
        }
        .foregroundStyle(Palette.due)
        .help(late ? "The due date has passed." : "Due on this day.")
        .accessibilityElement(children: .combine)
    }
}
