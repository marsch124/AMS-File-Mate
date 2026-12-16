import SwiftUI
import AppKit
import UniformTypeIdentifiers
import FileMateCore

/// The group being made (id nil) or changed.
struct GroupEdit: Identifiable {
    let id = UUID()
    var groupID: UUID?
    var name = ""
    var colour = "violet"
    var symbol = "square.stack.3d.up"
    /// Files to put in the new group once it is saved.
    var addPaths: [String] = []
}

struct MainView: View {
    @EnvironmentObject var model: AppModel
    @FocusState private var searchFocused: Bool

    var body: some View {
        HStack(spacing: 0) {
            Sidebar()
            Divider()
            VStack(spacing: 0) {
                if let problem = model.storeProblem { band(problem) }
                if model.rootMissing { band("iCloud Drive was not found on this Mac. Switch on iCloud Drive in System Settings › your name › iCloud, then open the app again.") }
                searchBar
                Divider()
                content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                if let notice = model.notice { noticeBar(notice) }
            }
        }
        .frame(minWidth: 780, minHeight: 500)
        .sheet(item: Binding(get: { model.detailsPaths.map { DetailsRequest(paths: $0) } }, set: { if $0 == nil { model.detailsPaths = nil } })) { request in
            DetailsSheet(paths: request.paths)
        }
        .sheet(item: Binding(get: { model.renaming.map { RenameRequest(path: $0) } }, set: { if $0 == nil { model.renaming = nil } })) { request in
            RenameSheet(path: request.path)
        }
        .sheet(item: $model.groupEdit) { edit in
            GroupEditor(edit: edit)
        }
        .confirmationDialog(removeTitle, isPresented: Binding(get: { model.removing != nil }, set: { if !$0 { model.removing = nil } })) {
            Button("Remove", role: .destructive) {
                if let paths = model.removing { model.remove(paths) }
                model.removing = nil
            }
            Button("Cancel", role: .cancel) { model.removing = nil }
        } message: {
            Text("It goes to the Mac's Trash, where you can take it back.")
        }
        .background(
            Button("") { searchFocused = true }.keyboardShortcut("f", modifiers: .command).opacity(0).accessibilityHidden(true)
        )
    }

    private var removeTitle: String {
        guard let paths = model.removing else { return "" }
        return paths.count == 1 ? "Remove \"\((paths[0] as NSString).lastPathComponent)\"?" : "Remove \(paths.count) files?"
    }

    private func band(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
            Text(text).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .font(.callout).foregroundStyle(.white)
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(Palette.remove)
        .accessibilityIdentifier("problemBand")
    }

    private func noticeBar(_ notice: Notice) -> some View {
        HStack(spacing: 8) {
            Image(systemName: notice.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
            Text(notice.text).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if notice.isError {
                Button("Close") { model.notice = nil }.controlSize(.small)
            }
        }
        .font(.callout)
        .foregroundStyle(notice.isError ? Palette.remove : Palette.recent)
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background((notice.isError ? Palette.remove : Palette.recent).opacity(0.12))
        .accessibilityIdentifier("noticeBar")
    }

    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(Palette.search)
            TextField("Search name, tag, group or note", text: $model.search)
                .textFieldStyle(.plain)
                .focused($searchFocused)
                .onChange(of: model.search) { _, _ in model.searchChanged() }
                .onExitCommand { model.search = ""; searchFocused = false }
                .accessibilityIdentifier("searchField")
            if model.search.isEmpty {
                KeyHint(key: "⌘F").foregroundStyle(.secondary)
            } else {
                Button { model.search = "" } label: { KeyLabel(title: "Clear", symbol: "xmark.circle.fill", key: "esc") }
                    .buttonStyle(.plain).foregroundStyle(.secondary).font(.caption)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
    }

    @ViewBuilder
    private var content: some View {
        if !model.search.trimmingCharacters(in: .whitespaces).isEmpty {
            FileListPage(kind: .search)
        } else {
            switch model.page {
            case .start: StartPage()
            case .folders: FileListPage(kind: .folder)
            case .tags: TagsPage()
            case .tag(let name): FileListPage(kind: .tag(name))
            case .groups: GroupsPage()
            case .group(let id): FileListPage(kind: .group(id))
            case .recent: FileListPage(kind: .recent)
            case .settings: SettingsPage()
            }
        }
    }
}

struct DetailsRequest: Identifiable { let paths: [String]; var id: String { paths.joined(separator: "\n") } }
struct RenameRequest: Identifiable { let path: String; var id: String { path } }

struct DetailsSheet: View {
    @EnvironmentObject var model: AppModel
    @StateObject private var holder = DraftHolder()
    let paths: [String]

    var body: some View {
        Group {
            if let draft = holder.draft {
                DetailsView(draft: draft) { model.detailsPaths = nil }
            } else {
                Color.clear
            }
        }
        .frame(width: 440)
        .onAppear { if holder.draft == nil { holder.draft = DetailsDraft(model: model, paths: paths) } }
    }
}

@MainActor final class DraftHolder: ObservableObject { @Published var draft: DetailsDraft? }

// MARK: - Sidebar

struct Sidebar: View {
    @EnvironmentObject var model: AppModel

    private struct Item { let page: Page; let name: String; let symbol: String; let colour: Color; let key: Character }
    private var items: [Item] {
        [Item(page: .start, name: "Start", symbol: "square.grid.2x2.fill", colour: Palette.start, key: "1"),
         Item(page: .folders, name: "Folders", symbol: "folder.fill", colour: Palette.folders, key: "2"),
         Item(page: .tags, name: "Tags", symbol: "tag.fill", colour: Palette.tags, key: "3"),
         Item(page: .groups, name: "Groups", symbol: "square.stack.3d.up.fill", colour: Palette.groups, key: "4"),
         Item(page: .recent, name: "Recent", symbol: "clock.fill", colour: Palette.recent, key: "5"),
         Item(page: .settings, name: "Settings", symbol: "gearshape.fill", colour: Palette.settings, key: "6")]
    }

    private func isOn(_ page: Page) -> Bool {
        guard model.search.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        switch (page, model.page) {
        case (.tags, .tag), (.groups, .group): return true
        default: return page == model.page
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(items, id: \.name) { item in
                Button {
                    model.search = ""
                    model.page = item.page
                } label: {
                    HStack(spacing: 8) {
                        ColourSquare(symbol: item.symbol, colour: item.colour, size: 24)
                        Text(item.name).foregroundStyle(isOn(item.page) ? item.colour : .primary)
                            .fontWeight(isOn(item.page) ? .semibold : .regular)
                        Spacer(minLength: 0)
                        KeyHint(key: "⌘\(item.key)").foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 7).fill(isOn(item.page) ? item.colour.opacity(0.16) : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .keyboardShortcut(KeyEquivalent(item.key), modifiers: .command)
                .accessibilityIdentifier("side-\(item.name)")
            }
            Spacer()
            Text("AMS File Mate \(Guide.version) (\(Guide.build))").font(.caption).foregroundStyle(.secondary)
                .padding(.horizontal, 8).accessibilityIdentifier("versionLine")
        }
        .padding(8)
        .frame(width: 168)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

// MARK: - Shared pieces

struct PageHeading<Trailing: View>: View {
    let title: String
    let symbol: String
    let colour: Color
    var subtitle: String? = nil
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 8) {
            ColourSquare(symbol: symbol, colour: colour, size: 26)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.headline).foregroundStyle(colour)
                if let subtitle { Text(subtitle).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 8)
            trailing()
        }
    }
}

extension PageHeading where Trailing == EmptyView {
    init(title: String, symbol: String, colour: Color, subtitle: String? = nil) {
        self.init(title: title, symbol: symbol, colour: colour, subtitle: subtitle) { EmptyView() }
    }
}

struct GroupTile: View {
    @EnvironmentObject var model: AppModel
    let group: FileGroup
    @State private var over = false

    var body: some View {
        let colour = Palette.colour(named: group.colour)
        Button { model.page = .group(group.id) } label: {
            HStack(spacing: 8) {
                Image(systemName: group.symbol).font(.system(size: 20, weight: .medium)).frame(width: 26)
                Text(group.name).fontWeight(.medium).lineLimit(1)
                Spacer(minLength: 4)
                Text("\(model.library.paths(of: group).count)").font(.callout).monospacedDigit()
            }
            .foregroundStyle(colour)
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 9).fill(colour.opacity(over ? 0.32 : 0.15)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .dropDestination(for: URL.self) { urls, _ in
            model.add(urls: urls, to: group.id)
            return true
        } isTargeted: { over = $0 }
        .contextMenu {
            Button("Edit group…") { model.groupEdit = GroupEdit(groupID: group.id, name: group.name, colour: group.colour, symbol: group.symbol) }
        }
        .accessibilityIdentifier("group-\(group.name)")
    }
}

struct TagTile: View {
    @EnvironmentObject var model: AppModel
    let tag: FinderTag

    var body: some View {
        // Its Finder colour; a tag with no colour in Finder: a colour picked by its name, and a hollow tag mark.
        let colour = Palette.tag(name: tag.name, colour: tag.colour)
        Button { model.page = .tag(tag.name) } label: {
            HStack(spacing: 8) {
                Image(systemName: tag.colour == .none ? "tag" : "tag.fill").font(.system(size: 18, weight: .medium)).frame(width: 24)
                Text(tag.name).fontWeight(.medium).lineLimit(1)
                Spacer(minLength: 4)
                Text("\(model.tagIndex[tag.name]?.count ?? 0)").font(.callout).monospacedDigit()
            }
            .foregroundStyle(colour)
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 9).fill(colour.opacity(0.15)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("tag-\(tag.name)")
    }
}

/// One file in a list: icon, name, its tags, marks for a note and links, its groups, and where it is.
struct FileRow: View {
    @EnvironmentObject var model: AppModel
    let entry: Entry
    var showPlace = true

    var body: some View {
        let record = model.library.record(forPath: entry.path)
        HStack(spacing: 6) {
            Thumb(entry: entry, size: 18)
            Text(entry.name).lineLimit(1).foregroundStyle(entry.exists ? Color.primary : Color.secondary)
            if !entry.exists { Text("Not found").font(.caption).foregroundStyle(Palette.remove) }
            ForEach(model.tags(of: entry.path).prefix(3), id: \.name) { tag in
                Pill.tag(tag.name, tag.colour)
            }
            if record?.hasNote == true {
                Image(systemName: "note.text").foregroundStyle(Palette.notes).help("Has a note").accessibilityLabel("Has a note")
            }
            if let n = record?.links.count, n > 0 {
                Image(systemName: "link").foregroundStyle(Palette.links).help(n == 1 ? "Has a link" : "Has \(n) links").accessibilityLabel("Has links")
            }
            if entry.exists && !entry.downloaded {
                CloudMark()
            }
            Spacer(minLength: 6)
            ForEach(model.library.groups(ofPath: entry.path).prefix(2)) { group in
                Pill(text: group.name, colour: Palette.colour(named: group.colour), dot: false)
            }
            if showPlace {
                Text(Rules.parent(of: entry.path).isEmpty ? "iCloud Drive" : (Rules.parent(of: entry.path) as NSString).lastPathComponent)
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).frame(maxWidth: 130, alignment: .trailing)
            }
        }
        .padding(.vertical, 1)
        .accessibilityIdentifier("row-\(entry.name)")
    }
}

/// The menu of a file (right-click) — the same actions as the buttons above a list.
struct FileMenu: View {
    @EnvironmentObject var model: AppModel
    let paths: [String]
    var group: UUID? = nil

    var body: some View {
        if paths.isEmpty {
            EmptyView()
        } else {
            Button("Details…") { model.detailsPaths = paths }
            Button("Open") { model.open(paths) }
            Button("Show in Finder") { model.reveal(paths) }
            Divider()
            Menu("Tags") {
                ForEach(model.offeredTags, id: \.name) { tag in
                    let all = paths.allSatisfy { p in model.tags(of: p).contains { $0.name == tag.name } }
                    Button { FileActions.toggle(tag: tag.name, on: paths, off: all, model: model) } label: {
                        if all { Label(tag.name, systemImage: "checkmark") } else { Text(tag.name) }
                    }
                }
                Divider()
                Button("New tag…") { model.detailsPaths = paths }
            }
            Menu("Groups") {
                ForEach(model.library.liveGroups) { g in
                    let all = paths.allSatisfy { p in model.library.groups(ofPath: p).contains { $0.id == g.id } }
                    Button { model.setMember(paths, of: g.id, member: !all); model.tick += 1 } label: {
                        if all { Label(g.name, systemImage: "checkmark") } else { Text(g.name) }
                    }
                }
                Divider()
                Button("New group…") { model.groupEdit = GroupEdit(addPaths: paths) }
            }
            if let group {
                Button("Take out of this group") { model.setMember(paths, of: group, member: false); model.tick += 1 }
            }
            Divider()
            if paths.count == 1 { Button("Rename…") { model.renaming = paths[0] } }
            Button("Move…") { FileActions.chooseFolderAndMove(paths, model: model) }
            Button("Remove…") { model.removing = paths }
        }
    }
}

@MainActor
enum FileActions {
    static func toggle(tag: String, on paths: [String], off: Bool, model: AppModel) {
        for p in paths {
            var names = model.tags(of: p).map(\.name)
            if off { names.removeAll { $0 == tag } } else if !names.contains(tag) { names.append(tag) }
            if model.setTags(names, on: p) { model.library.touch(path: p); model.remember(p) }
        }
        model.save()
        model.tick += 1
    }

    static func chooseFolderAndMove(_ paths: [String], model: AppModel) {
        guard let first = paths.first else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = model.url(Rules.parent(of: first))
        panel.prompt = "Move here"
        panel.message = paths.count == 1 ? "Choose the folder in iCloud Drive to move \"\((first as NSString).lastPathComponent)\" to."
                                         : "Choose the folder in iCloud Drive to move the \(paths.count) files to."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let folder = model.path(of: url) else {
            model.say("That folder is not in iCloud Drive. Nothing was moved.", error: true)
            return
        }
        model.move(paths, toFolder: folder)
    }

    static func chooseFilesAndAdd(to group: UUID, model: AppModel) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.directoryURL = model.root
        panel.prompt = "Add to group"
        panel.message = "Choose files in iCloud Drive. They stay where they are."
        guard panel.runModal() == .OK else { return }
        model.add(urls: panel.urls, to: group)
        model.tick += 1
    }
}

// MARK: - Start

struct StartPage: View {
    @EnvironmentObject var model: AppModel
    @State private var groupFilter = ""
    @State private var tagFilter = ""
    private let columns = [GridItem(.adaptive(minimum: 170), spacing: 6)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                PageHeading(title: "Groups", symbol: "square.stack.3d.up.fill", colour: Palette.groups,
                            subtitle: "Lists of files from any folders. Nothing is moved.") {
                    if model.library.liveGroups.count > 1 {
                        FilterField(text: $groupFilter, prompt: "Find a group", colour: Palette.groups).accessibilityIdentifier("groupFilter")
                    }
                    Button { model.groupEdit = GroupEdit() } label: { KeyLabel(title: "New group", symbol: "plus", key: "⌘N") }
                        .buttonStyle(.borderedProminent).tint(Palette.groups).accessibilityIdentifier("newGroup")
                }
                let groups = filteredGroups(model.library.liveGroups, groupFilter)
                if model.library.liveGroups.isEmpty {
                    Text("No groups yet. Make one, then drag files onto it from Finder.").foregroundStyle(.secondary).font(.callout)
                } else if groups.isEmpty {
                    Text("No group has that name.").foregroundStyle(.secondary).font(.callout)
                } else {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                        ForEach(groups) { GroupTile(group: $0) }
                    }
                }
                PageHeading(title: "Tags", symbol: "tag.fill", colour: Palette.tags,
                            subtitle: model.readingTags ? "Reading the tags of iCloud Drive…" : "Apple's own tags, the same as in Finder.") {
                    if model.allTags.count > 1 {
                        FilterField(text: $tagFilter, prompt: "Find a tag", colour: Palette.tags).accessibilityIdentifier("tagFilter")
                    }
                    if model.allTags.count > 12 { Button { model.page = .tags } label: { KeyLabel(title: "All \(model.allTags.count) tags", key: "⌘3") } }
                }
                .padding(.top, 6)
                // Typing finds among all tags, not only the 12 most used.
                let tags = tagFilter.trimmingCharacters(in: .whitespaces).isEmpty ? topTags : filteredTags(model.allTags, tagFilter)
                if model.allTags.isEmpty {
                    Text(model.readingTags ? "One moment…" : "No file in iCloud Drive has a tag yet. Select a file, then Details, to add one.")
                        .foregroundStyle(.secondary).font(.callout)
                } else if tags.isEmpty {
                    Text("No tag has that name.").foregroundStyle(.secondary).font(.callout)
                } else {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                        ForEach(tags, id: \.name) { TagTile(tag: $0) }
                    }
                }
                PageHeading(title: "Recent files", symbol: "clock.fill", colour: Palette.recent,
                            subtitle: "Click a file for its details. Right-click for more.")
                    .padding(.top, 6)
                let recent = model.library.recent(limit: 8)
                if recent.isEmpty {
                    Text("Files you open, tag or note in the app show here.").foregroundStyle(.secondary).font(.callout)
                } else {
                    VStack(spacing: 0) {
                        ForEach(recent) { record in
                            Divider()
                            Button { model.detailsPaths = [record.path] } label: {
                                FileRow(entry: model.entry(record.path)).padding(.vertical, 3).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .contextMenu { FileMenu(paths: [record.path]) }
                        }
                    }
                }
            }
            .padding(12)
            .id(model.tick)
        }
        .accessibilityIdentifier("startPage")
    }

    private var topTags: [FinderTag] {
        Array(model.allTags.sorted { (model.tagIndex[$0.name]?.count ?? 0) > (model.tagIndex[$1.name]?.count ?? 0) }.prefix(12))
    }
}

// MARK: - Tags and groups

struct TagsPage: View {
    @EnvironmentObject var model: AppModel
    @State private var filter = ""
    private let columns = [GridItem(.adaptive(minimum: 170), spacing: 6)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                PageHeading(title: "Tags", symbol: "tag.fill", colour: Palette.tags,
                            subtitle: model.readingTags ? "Reading the tags of iCloud Drive…" : "Apple's own tags, the same as in Finder. The number is how many files carry the tag.") {
                    FilterField(text: $filter, prompt: "Find a tag", colour: Palette.tags, key: true).accessibilityIdentifier("tagFilter")
                    Button { model.readAllTags() } label: { KeyLabel(title: "Read tags again", symbol: "arrow.clockwise", key: "⌘R") }
                        .keyboardShortcut("r", modifiers: .command)
                        .disabled(model.readingTags)
                }
                let tags = filteredTags(model.allTags, filter)
                if model.allTags.isEmpty {
                    Text(model.readingTags ? "One moment…" : "No file in iCloud Drive has a tag yet.").foregroundStyle(.secondary).font(.callout)
                } else if tags.isEmpty {
                    Text("No tag has that name.").foregroundStyle(.secondary).font(.callout)
                }
                LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                    ForEach(tags, id: \.name) { TagTile(tag: $0) }
                }
            }
            .padding(12)
        }
        .accessibilityIdentifier("tagsPage")
    }
}

struct GroupsPage: View {
    @EnvironmentObject var model: AppModel
    @State private var filter = ""
    private let columns = [GridItem(.adaptive(minimum: 170), spacing: 6)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                PageHeading(title: "Groups", symbol: "square.stack.3d.up.fill", colour: Palette.groups,
                            subtitle: "Click a group to see its files. Drag files onto a group from Finder to add them.") {
                    FilterField(text: $filter, prompt: "Find a group", colour: Palette.groups, key: true).accessibilityIdentifier("groupFilter")
                    Button { model.groupEdit = GroupEdit() } label: { KeyLabel(title: "New group", symbol: "plus", key: "⌘N") }
                        .buttonStyle(.borderedProminent).tint(Palette.groups)
                }
                let groups = filteredGroups(model.library.liveGroups, filter)
                if model.library.liveGroups.isEmpty {
                    Text("No groups yet.").foregroundStyle(.secondary).font(.callout)
                } else if groups.isEmpty {
                    Text("No group has that name.").foregroundStyle(.secondary).font(.callout)
                }
                LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                    ForEach(groups) { GroupTile(group: $0) }
                }
            }
            .padding(12)
        }
        .accessibilityIdentifier("groupsPage")
    }
}

/// The groups and tags whose name has every word typed in a page's search box.
func filteredGroups(_ groups: [FileGroup], _ typed: String) -> [FileGroup] {
    let keep = Set(Picks.filter(groups.map(\.name), by: typed))
    return groups.filter { keep.contains($0.name) }
}

func filteredTags(_ tags: [FinderTag], _ typed: String) -> [FinderTag] {
    let keep = Set(Picks.filter(tags.map(\.name), by: typed))
    return tags.filter { keep.contains($0.name) }
}

/// A small search box on the Groups and Tags pages and parts: filters the tiles while typing. Esc empties it.
struct FilterField: View {
    @Binding var text: String
    let prompt: String
    let colour: Color
    /// ⌥⌘F jumps here (on the Groups and Tags pages, where there is one box).
    var key = false
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "magnifyingglass").foregroundStyle(colour)
            TextField(prompt, text: $text).textFieldStyle(.plain).focused($focused)
                .onExitCommand { text = ""; focused = false }
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).foregroundStyle(.secondary)
                    .help("Empty the box").accessibilityLabel("Empty the box")
            } else if key {
                KeyHint(key: "⌥⌘F").foregroundStyle(.secondary)
            }
        }
        .font(.callout)
        .padding(.horizontal, 7).padding(.vertical, 3)
        .frame(width: 170)
        .background(RoundedRectangle(cornerRadius: 6).fill(colour.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(colour.opacity(0.35)))
        .background(Group {
            if key { Button("") { focused = true }.keyboardShortcut("f", modifiers: [.command, .option]).opacity(0).accessibilityHidden(true) }
        })
    }
}

/// The cloud mark after a file's name: the file is only in iCloud, not downloaded to this Mac.
/// With room, the words "In iCloud" go with it; the hover text says it all.
struct CloudMark: View {
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 2) {
                Image(systemName: "icloud.and.arrow.down")
                Text("In iCloud").font(.caption)
            }
            Image(systemName: "icloud.and.arrow.down")
        }
        .foregroundStyle(.secondary)
        .fixedSize()
        .help("Only in iCloud, not downloaded to this Mac. Opening it downloads it.")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Only in iCloud, not downloaded to this Mac")
    }
}

// MARK: - A list of files

struct FileListPage: View {
    enum Kind: Hashable { case folder, tag(String), group(UUID), recent, search }
    @EnvironmentObject var model: AppModel
    let kind: Kind
    @State private var selection = Set<String>()
    @State private var dropOver = false

    private var entries: [Entry] {
        _ = model.tick
        switch kind {
        case .folder: return model.contents(of: model.folderPath)
        case .tag(let name): return (model.tagIndex[name] ?? []).sorted().map(model.entry)
        case .group(let id):
            guard let g = model.library.liveGroups.first(where: { $0.id == id }) else { return [] }
            return model.library.paths(of: g).map(model.entry)
        case .recent: return model.library.recent(limit: 60).map { model.entry($0.path) }
        case .search: return model.searchResults.map(model.entry)
        }
    }

    private var groupID: UUID? { if case .group(let id) = kind { return id }; return nil }
    private var colour: Color {
        switch kind {
        case .folder: return Palette.folders
        case .tag: return Palette.tags
        case .group(let id): return model.library.liveGroups.first { $0.id == id }.map { Palette.colour(named: $0.colour) } ?? Palette.groups
        case .recent: return Palette.recent
        case .search: return Palette.search
        }
    }

    var body: some View {
        let list = entries
        let chosen = list.map(\.path).filter(selection.contains)
        VStack(alignment: .leading, spacing: 0) {
            heading(count: list.count).padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 6)
            actionBar(chosen).padding(.horizontal, 12).padding(.bottom, 6)
            Divider()
            if list.isEmpty {
                Text(emptyWords).foregroundStyle(.secondary).font(.callout).padding(12)
                Spacer(minLength: 0)
            } else {
                List(selection: $selection) {
                    ForEach(list) { entry in
                        FileRow(entry: entry, showPlace: kind != .folder).tag(entry.path)
                    }
                }
                .listStyle(.inset)
                .environment(\.defaultMinListRowHeight, 22)
                .contextMenu(forSelectionType: String.self) { paths in
                    FileMenu(paths: list.map(\.path).filter(paths.contains), group: groupID)
                } primaryAction: { paths in
                    model.open(list.map(\.path).filter(paths.contains))
                }
                .accessibilityIdentifier("fileList")
            }
        }
        .background(dropOver ? colour.opacity(0.10) : Color.clear)
        .dropDestination(for: URL.self) { urls, _ in
            guard let id = groupID else { return false }
            model.add(urls: urls, to: id)
            model.tick += 1
            return true
        } isTargeted: { dropOver = $0 && groupID != nil }
        .onChange(of: model.folderPath) { _, _ in selection = [] }
        .background(
            Button("") { if !chosen.isEmpty { model.detailsPaths = chosen } }
                .keyboardShortcut("i", modifiers: .command).opacity(0).accessibilityHidden(true)
        )
    }

    private var emptyWords: String {
        switch kind {
        case .folder: return "This folder is empty."
        case .tag: return "No file carries this tag any more."
        case .group: return "No files in this group yet. Drag files here from Finder, or press Add files."
        case .recent: return "Files you open, tag or note in the app show here."
        case .search: return model.searching ? "Searching…" : "Nothing found."
        }
    }

    @ViewBuilder
    private func heading(count: Int) -> some View {
        switch kind {
        case .folder:
            VStack(alignment: .leading, spacing: 4) {
                PageHeading(title: model.folderPath.isEmpty ? "iCloud Drive" : (model.folderPath as NSString).lastPathComponent,
                            symbol: "folder.fill", colour: Palette.folders, subtitle: countWords(count)) {
                    if !model.folderPath.isEmpty {
                        Button { model.folderPath = Rules.parent(of: model.folderPath) } label: { KeyLabel(title: "Up", symbol: "arrow.up", key: "⌘↑") }
                            .typingSafeKey(.upArrow, modifiers: .command, whileTyping: #selector(NSResponder.moveToBeginningOfDocument(_:))) {
                                model.folderPath = Rules.parent(of: model.folderPath)
                            }
                            .accessibilityIdentifier("folderUp")
                    }
                    Button { model.reveal([model.folderPath]) } label: { KeyLabel(title: "Show folder in Finder", symbol: "arrow.up.forward.square", key: "⌥⌘R") }
                        .keyboardShortcut("r", modifiers: [.command, .option])
                }
                crumbs
            }
        case .tag(let name):
            PageHeading(title: name, symbol: (model.tagColours[name] ?? .none) == .none ? "tag" : "tag.fill",
                        colour: Palette.tag(name: name, colour: model.tagColours[name] ?? .none), subtitle: countWords(count) + " with this tag") {
                Button { model.page = .tags } label: { KeyLabel(title: "All tags", symbol: "chevron.left", key: "⌘[") }
                    .keyboardShortcut("[", modifiers: .command)
            }
        case .group(let id):
            if let g = model.library.liveGroups.first(where: { $0.id == id }) {
                PageHeading(title: g.name, symbol: g.symbol, colour: Palette.colour(named: g.colour),
                            subtitle: countWords(count) + ". Drag files here from Finder to add them.") {
                    Button { model.page = .groups } label: { KeyLabel(title: "All groups", symbol: "chevron.left", key: "⌘[") }
                        .keyboardShortcut("[", modifiers: .command)
                    Button { model.groupEdit = GroupEdit(groupID: g.id, name: g.name, colour: g.colour, symbol: g.symbol) } label: { KeyLabel(title: "Edit group", symbol: "pencil", key: "⌥⌘E") }
                        .keyboardShortcut("e", modifiers: [.command, .option])
                        .accessibilityIdentifier("editGroup")
                    Button { FileActions.chooseFilesAndAdd(to: g.id, model: model) } label: { KeyLabel(title: "Add files", symbol: "plus", key: "⇧⌘A") }
                        .keyboardShortcut("a", modifiers: [.command, .shift])
                        .buttonStyle(.borderedProminent).tint(Palette.colour(named: g.colour)).accessibilityIdentifier("addFiles")
                }
            } else {
                PageHeading(title: "This group is gone", symbol: "square.stack.3d.up.fill", colour: Palette.groups) {
                    Button { model.page = .groups } label: { KeyLabel(title: "All groups", symbol: "chevron.left", key: "⌘[") }
                        .keyboardShortcut("[", modifiers: .command)
                }
            }
        case .recent:
            PageHeading(title: "Recent files", symbol: "clock.fill", colour: Palette.recent, subtitle: "What you last opened, tagged or noted in the app, newest first.")
        case .search:
            PageHeading(title: "Search", symbol: "magnifyingglass", colour: Palette.search,
                        subtitle: model.searching ? "Searching iCloud Drive…" : countWords(count) + " found by name, tag, group or note")
        }
    }

    private func countWords(_ n: Int) -> String { n == 1 ? "1 item" : "\(n) items" }

    private var crumbs: some View {
        let parts = model.folderPath.split(separator: "/").map(String.init)
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 3) {
                Button("iCloud Drive") { model.folderPath = "" }.buttonStyle(.link).disabled(parts.isEmpty)
                ForEach(Array(parts.enumerated()), id: \.offset) { i, part in
                    Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
                    Button(part) { model.folderPath = parts[0...i].joined(separator: "/") }.buttonStyle(.link).disabled(i == parts.count - 1)
                }
            }
            .font(.callout)
        }
        .accessibilityIdentifier("crumbs")
    }

    @ViewBuilder
    private func actionBar(_ chosen: [String]) -> some View {
        if chosen.isEmpty {
            Text("Select a file for its buttons. Double-click opens it; right-click shows the same actions.")
                .font(.caption).foregroundStyle(.secondary).frame(height: 24)
        } else {
            Flow(spacing: 6) {
                Button { model.detailsPaths = chosen } label: { KeyLabel(title: "Details", symbol: "tag.fill", key: "⌘I") }
                    .buttonStyle(.borderedProminent).tint(colour).accessibilityIdentifier("actDetails")
                Button { model.open(chosen) } label: { KeyLabel(title: "Open", symbol: "arrow.up.forward", key: "↩") }
                    .accessibilityIdentifier("actOpen")
                Button { model.reveal(chosen) } label: { KeyLabel(title: "Show in Finder", symbol: "arrow.up.forward.square", key: "⇧⌘R") }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                if chosen.count == 1 {
                    Button { model.renaming = chosen[0] } label: { KeyLabel(title: "Rename", symbol: "pencil", key: "⌘E") }
                        .typingSafeKey("e", modifiers: .command) { model.renaming = chosen[0] }
                        .accessibilityIdentifier("actRename")
                }
                Button { FileActions.chooseFolderAndMove(chosen, model: model) } label: { KeyLabel(title: "Move", symbol: "folder", key: "⇧⌘M") }
                    .keyboardShortcut("m", modifiers: [.command, .shift])
                if let id = groupID {
                    Button { model.setMember(chosen, of: id, member: false); model.tick += 1 } label: { KeyLabel(title: "Take out of group", symbol: "minus.circle", key: "⌥⌘⌫") }
                        .typingSafeKey(.delete, modifiers: [.command, .option]) { model.setMember(chosen, of: id, member: false); model.tick += 1 }
                }
                Button { model.removing = chosen } label: { KeyLabel(title: "Remove", symbol: "trash", key: "⌘⌫") }
                    .typingSafeKey(.delete, modifiers: .command, whileTyping: #selector(NSResponder.deleteToBeginningOfLine(_:))) { model.removing = chosen }
                    .foregroundStyle(Palette.remove).accessibilityIdentifier("actRemove")
                if chosen.count > 1 { Text("\(chosen.count) selected").font(.caption).foregroundStyle(.secondary).padding(.vertical, 3) }
            }
            .controlSize(.small)
            .frame(minHeight: 24, alignment: .leading)
        }
    }
}

// MARK: - Sheets

struct RenameSheet: View {
    @EnvironmentObject var model: AppModel
    let path: String
    @State private var name = ""
    @State private var problem: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ColourSquare(symbol: "pencil", colour: Palette.folders, size: 26)
                Text("Rename").font(.headline).foregroundStyle(Palette.folders)
            }
            TextField("Name", text: $name).textFieldStyle(.roundedBorder).focused($focused).onSubmit(save)
                .accessibilityIdentifier("renameField")
            if let problem { Text(problem).font(.callout).foregroundStyle(Palette.remove).fixedSize(horizontal: false, vertical: true) }
            HStack(spacing: 8) {
                Button { model.renaming = nil } label: { HStack { Text("Cancel"); KeyHint(key: "esc") }.frame(maxWidth: .infinity) }
                    .keyboardShortcut(.cancelAction)
                Button(action: save) { HStack { Text("Save"); KeyHint(key: "↩") }.frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).tint(Palette.folders).keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("renameSave")
            }
            .controlSize(.large)
        }
        .padding(14)
        .frame(width: 380)
        .onAppear {
            name = (path as NSString).lastPathComponent
            focused = true
            // Select only the name, not the dot and the extension (as Finder does).
            let pick = Picks.renameSelection(for: name, isFolder: model.entry(path).isFolder)
            for wait in [0.05, 0.2, 0.45] {
                DispatchQueue.main.asyncAfter(deadline: .now() + wait) {
                    let editors = NSApp.windows.compactMap { $0.firstResponder as? NSTextView }
                    if let editor = editors.first(where: { $0.string == name }) {
                        editor.setSelectedRange(NSRange(location: pick.location, length: pick.length))
                    }
                }
            }
        }
    }

    private func save() {
        if let p = model.rename(path, to: name) { problem = p } else { model.renaming = nil }
    }
}

struct GroupEditor: View {
    @EnvironmentObject var model: AppModel
    @State var edit: GroupEdit
    @State private var problem: String?
    @State private var askRemove = false
    @FocusState private var focused: Bool

    var body: some View {
        let colour = Palette.colour(named: edit.colour)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ColourSquare(symbol: edit.symbol, colour: colour, size: 26)
                Text(edit.groupID == nil ? "New group" : "Edit group").font(.headline).foregroundStyle(colour)
            }
            HStack(alignment: .top, spacing: 8) {
                ColourSquare(symbol: "textformat", colour: Palette.groups, size: 26)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Name").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.groups)
                    TextField("Such as Summer house", text: $edit.name).textFieldStyle(.roundedBorder).focused($focused).onSubmit(save)
                        .accessibilityIdentifier("groupName")
                }
            }
            HStack(alignment: .top, spacing: 8) {
                ColourSquare(symbol: "paintpalette.fill", colour: Palette.news, size: 26)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Colour").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.news)
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(24), spacing: 6), count: 11), alignment: .leading, spacing: 6) {
                        ForEach(Palette.groupColours, id: \.self) { name in
                            Button { edit.colour = name } label: {
                                Circle().fill(Palette.colour(named: name)).frame(width: 22, height: 22)
                                    .overlay(Circle().stroke(Color.primary, lineWidth: edit.colour == name ? 2 : 0).padding(-3))
                            }
                            .buttonStyle(.plain).help(name.capitalized).accessibilityLabel(name)
                        }
                    }
                }
            }
            HStack(alignment: .top, spacing: 8) {
                ColourSquare(symbol: "star.fill", colour: Palette.guide, size: 26)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Picture").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.guide)
                    SymbolPicker(symbol: $edit.symbol, colour: colour)
                }
            }
            if !edit.addPaths.isEmpty {
                Text(edit.addPaths.count == 1 ? "The selected file goes into this group." : "The \(edit.addPaths.count) selected files go into this group.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            if let problem { Text(problem).font(.callout).foregroundStyle(Palette.remove) }
            HStack(spacing: 8) {
                Button { model.groupEdit = nil } label: { HStack { Text("Cancel"); KeyHint(key: "esc") }.frame(maxWidth: .infinity) }
                    .keyboardShortcut(.cancelAction)
                Button(action: save) { HStack { Text("Save"); KeyHint(key: "↩") }.frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).tint(colour).keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("groupSave")
            }
            .controlSize(.large)
            if edit.groupID != nil {
                Button { askRemove = true } label: { KeyLabel(title: "Remove this group", symbol: "trash", key: "⌘⌫") }
                    .buttonStyle(.link).foregroundStyle(Palette.remove)
                    .typingSafeKey(.delete, modifiers: .command, whileTyping: #selector(NSResponder.deleteToBeginningOfLine(_:))) { askRemove = true }
                    .confirmationDialog("Remove the group \"\(edit.name)\"?", isPresented: $askRemove) {
                        Button("Remove group", role: .destructive) {
                            if let id = edit.groupID { model.library.removeGroup(id: id); model.save() }
                            if case .group = model.page { model.page = .groups }
                            model.groupEdit = nil
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Only the list goes. Its files stay where they are.")
                    }
            }
        }
        .padding(14)
        .frame(width: 440)
        .onAppear { focused = true }
        .accessibilityIdentifier("groupEditor")
    }

    private func save() {
        let name = edit.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { problem = "Type a name for the group."; return }
        if model.library.liveGroups.contains(where: { $0.name.lowercased() == name.lowercased() && $0.id != edit.groupID }) {
            problem = "There is already a group with this name."
            return
        }
        if let id = edit.groupID {
            model.library.updateGroup(id: id, name: name, colour: edit.colour, symbol: edit.symbol)
        } else {
            let group = model.library.addGroup(name: name, colour: edit.colour, symbol: edit.symbol)
            for p in edit.addPaths { model.library.setMember(path: p, of: group.id, member: true); model.remember(p) }
        }
        model.save()
        model.tick += 1
        model.groupEdit = nil
    }
}
