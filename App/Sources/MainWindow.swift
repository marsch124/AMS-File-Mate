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
    /// 0.3: the group it sits inside, its note, its cover picture.
    var parent: UUID?
    var note = ""
    var cover: UUID?
    /// 0.3.1: the group's due date; 0.4: whether it comes back.
    var due: Date?
    var repeats: Repeat = .never
    /// 0.5: a reminder this many days before the due date too (0 = only on the day).
    var remindDays = 0

    init(groupID: UUID? = nil, name: String = "", colour: String = "violet", symbol: String = "square.stack.3d.up",
         addPaths: [String] = [], parent: UUID? = nil) {
        self.groupID = groupID; self.name = name; self.colour = colour; self.symbol = symbol; self.addPaths = addPaths; self.parent = parent
    }

    /// The editor for a group as it is.
    init(_ g: FileGroup) {
        self.init(groupID: g.id, name: g.name, colour: g.colour, symbol: g.symbol, parent: g.parent)
        note = g.note; cover = g.cover; due = g.due; repeats = g.repeats; remindDays = g.remindDaysBefore
    }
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
                if let line = model.copyProgress {
                    HStack(spacing: 8) { ProgressView().controlSize(.small); Text(line); Spacer(minLength: 0) }
                        .font(.callout).foregroundStyle(Palette.folders)
                        .padding(.horizontal, 12).padding(.vertical, 6).background(Palette.folders.opacity(0.1))
                        .accessibilityIdentifier("copyLine")
                }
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
        .sheet(item: Binding(get: { model.renamingMany.map { DetailsRequest(paths: $0) } }, set: { if $0 == nil { model.renamingMany = nil } })) { request in
            BatchRenameSheet(paths: request.paths)
        }
        .sheet(item: Binding(get: { model.tagEdit.map { RenameRequest(path: $0) } }, set: { if $0 == nil { model.tagEdit = nil } })) { request in
            TagEditSheet(tag: request.path)
        }
        .sheet(item: Binding(get: { model.ruleFolder.map { RenameRequest(path: $0) } }, set: { if $0 == nil { model.ruleFolder = nil } })) { request in
            RuleSheet(folder: request.path)
        }
        .sheet(isPresented: $model.savingSearch) { SaveSearchSheet() }
        .modifier(Tags05Sheets())
        .sheet(isPresented: $model.jumping) { JumpBox() }
        .sheet(isPresented: $model.removedOpen) { RemovedSheet() }
        .sheet(item: Binding(get: { model.tagInsideFolder.map { RenameRequest(path: $0) } }, set: { if $0 == nil { model.tagInsideFolder = nil } })) { request in
            FolderTagSheet(folder: request.path)
        }
        .sheet(item: Binding(get: { model.emptyFoldersIn.map { RenameRequest(path: $0) } }, set: { if $0 == nil { model.emptyFoldersIn = nil } })) { request in
            EmptyFoldersSheet(folder: request.path)
        }
        .sheet(item: $model.tagSetEdit) { set in TagSetSheet(set: set) }
        .sheet(item: $model.templateEdit) { t in TemplateSheet(template: t) }
        .modifier(More05Sheets())
        .groups05Sheets()
        .onChange(of: model.page) { _, _ in model.filter = ListFilter() }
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
        // 0.4: ⌘K opens the jump box (in the window itself; inside a sheet ⌘K is the sheet's own tick box).
        .background(
            Button("") { model.jumping = true }.keyboardShortcut("k", modifiers: .command).opacity(0).accessibilityHidden(true)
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
            if notice.undo, let step = model.undoStep {
                Button { model.undo() } label: { KeyLabel(title: "Undo \(step.words)", symbol: "arrow.uturn.backward", key: "⌘Z") }
                    .controlSize(.small).accessibilityIdentifier("noticeUndo")
            }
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
        HStack(spacing: 8) {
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
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 6).fill(Palette.search.opacity(0.08)))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Palette.search.opacity(0.35)))
            if model.search.isEmpty {
                Button { model.jumping = true } label: { KeyLabel(title: "Go to", symbol: "arrow.right.circle", key: "⌘K") }
                    .buttonStyle(.plain).foregroundStyle(Palette.jump).font(.callout)
                    .help("Jump to a group, tag, folder or page by typing its name")
                    .accessibilityIdentifier("jumpButton")
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 4)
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
            case .inbox: InboxPage()
            case .calendar: CalendarPage()
            case .settings: SettingsPage()
            case .history: HistoryPage()
            case .people: PeoplePage()
            case .person(let id): PersonPage(id: id)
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
         Item(page: .inbox, name: "Inbox", symbol: "tray.and.arrow.down.fill", colour: Palette.inbox, key: "6"),
         Item(page: .calendar, name: "Calendar", symbol: "calendar", colour: Palette.calendar, key: "7"),
         Item(page: .settings, name: "Settings", symbol: "gearshape.fill", colour: Palette.settings, key: "8"),
         Item(page: .history, name: "History", symbol: "clock.arrow.circlepath", colour: Palette.history, key: "9")]
    }

    private func isOn(_ page: Page) -> Bool {
        guard model.search.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        switch (page, model.page) {
        case (.tags, .tag), (.groups, .group), (.start, .people), (.start, .person): return true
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
                        if item.page == .inbox && !model.inbox.isEmpty {
                            Text("\(model.inbox.count)").font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(.white)
                                .padding(.horizontal, 5).background(Capsule().fill(Palette.inbox))
                                .help("New files in Downloads").accessibilityLabel("\(model.inbox.count) new files")
                        }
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

/// 0.3.1: a group under Due soon: its picture and name, "2 of 5 done", and its due day. A click opens the group.
struct DueGroupRow: View {
    @EnvironmentObject var model: AppModel
    let group: FileGroup

    var body: some View {
        let colour = Palette.colour(named: group.colour)
        VStack(spacing: 0) {
            Divider()
            Button { model.search = ""; model.page = .group(group.id) } label: {
                HStack(spacing: 8) {
                    Image(systemName: group.symbol).font(.system(size: 16, weight: .medium)).foregroundStyle(colour).frame(width: 26)
                    Text(group.name).fontWeight(.medium).foregroundStyle(colour).lineLimit(1)
                    Text("Group").font(.caption).foregroundStyle(.secondary)
                    if let done = Checklist.summary(group.note) {
                        Label(done, systemImage: "checkmark.square").font(.caption).foregroundStyle(Palette.notes)
                    }
                    Spacer(minLength: 4)
                    if group.repeats != .never { RepeatMark() }
                    if let due = group.due { DueMark(due: due) }
                    DoneButton(repeats: group.repeats) { model.markDone(group: group.id) }
                }
                .padding(.vertical, 5).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Open the group")
            .contextMenu { Button("Edit group…") { model.groupEdit = GroupEdit(group) } }
            .accessibilityIdentifier("dueGroup-\(group.name)")
        }
    }
}

struct GroupTile: View {
    @EnvironmentObject var model: AppModel
    let group: FileGroup
    @State private var over = false

    var body: some View {
        let colour = Palette.colour(named: group.colour)
        let inside = model.library.children(of: group.id).count
        Button { model.search = ""; model.page = .group(group.id) } label: {
            HStack(spacing: 8) {
                if let cover = group.cover.flatMap({ model.library.record(id: $0) }) {
                    Thumb(entry: model.entry(cover.path), size: 26)
                } else {
                    Image(systemName: group.symbol).font(.system(size: 20, weight: .medium)).frame(width: 26)
                }
                let paths = model.library.paths(of: group)
                VStack(alignment: .leading, spacing: 1) {
                    Text(group.name).fontWeight(.medium).lineLimit(1)
                    if inside > 0 { Text(inside == 1 ? "+ 1 group inside" : "+ \(inside) groups inside").font(.caption2).opacity(0.85) }
                    // 0.4: small pictures of its first three files, and its due day.
                    if !paths.isEmpty || group.due != nil {
                        HStack(spacing: 3) {
                            ForEach(paths.prefix(3), id: \.self) { p in Thumb(entry: model.entry(p), size: 14) }
                            if let due = group.due {
                                HStack(spacing: 1) {
                                    Image(systemName: group.repeats == .never ? "calendar.badge.clock" : "repeat")
                                    Text(due < Calendar.current.startOfDay(for: Date()) ? "Overdue" : due.formatted(.dateTime.day().month(.abbreviated)))
                                }
                                .font(.caption2).foregroundStyle(Palette.due).lineLimit(1).fixedSize()
                                .help(group.repeats == .never ? "Due on this day" : "Due on this day, and again \(group.repeats.word.lowercased())")
                                .accessibilityIdentifier("tileDue-\(group.name)")
                            }
                        }
                    }
                }
                Spacer(minLength: 4)
                if group.archived { Image(systemName: "archivebox").help("Archived") }
                // 0.5: the count always shows (a tile with pictures and a due day pushed it out before).
                // 0.6: its saved web links count too.
                Text("\(paths.count + model.library.webLinkCount(inGroup: group.id))").font(.callout).monospacedDigit().fixedSize().layoutPriority(1)
            }
            .foregroundStyle(colour)
            .padding(.horizontal, 10).padding(.vertical, 8)
            .overlay(alignment: .bottom) { ChecklistBar05(group: group, colour: colour) }
            .background(RoundedRectangle(cornerRadius: 9).fill(colour.opacity(over ? 0.32 : 0.15)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .dropDestination(for: URL.self) { urls, _ in
            model.add(urls: urls, to: group.id)
            return true
        } isTargeted: { over = $0 }
        .contextMenu {
            Button("Edit group…") { model.groupEdit = GroupEdit(group) }
            Button("Open all its files") { askOpenAll(group, model: model) }
            Button(group.archived ? "Bring back from the archive" : "Archive this group") {
                model.keepUndo(model.startUndo(group.archived ? "Bring back" : "Archive"))
                model.library.setArchived(!group.archived, group: group.id); model.save(); model.tick += 1; Reminders.shared.planAll(model)
            }
            ParagonGroupButton08(group: group)
            GroupMenu05(group: group)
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
        Button { model.search = ""; model.page = .tag(tag.name) } label: {
            HStack(spacing: 8) {
                Image(systemName: tag.colour == .none ? "tag" : "tag.fill").font(.system(size: 18, weight: .medium)).frame(width: 24)
                Text(tag.name).fontWeight(.medium).lineLimit(1)
                Spacer(minLength: 4)
                Text("\((model.tagIndex[tag.name]?.count ?? 0) + model.linkCount06(tag: tag.name))").font(.callout).monospacedDigit()
            }
            .foregroundStyle(colour)
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 9).fill(colour.opacity(0.15)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { Button("Name and colour…") { model.tagEdit = tag.name }; Tags05TagMenu(tag: tag.name) }
        .accessibilityIdentifier("tag-\(tag.name)")
    }
}

/// One file in a list: icon, name, its tags, marks for a note and links, its groups, and where it is.
/// 0.3.1: the grip at the front of a row in a group. Drag it up or down to put the file in another place.
/// The text it carries is marked, so a drag from elsewhere (Finder, other apps) is never taken for a sort.
/// What a grip carries: the file's path, in the app's own drag type, so a drag from Finder or another app
/// (files, plain text) never counts as a sort.
struct SortItem: Codable, Transferable {
    let path: String
    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .fileMateSort)
    }
}

extension UTType {
    static let fileMateSort = UTType(exportedAs: "com.schabbauer.amsfilemate.sort")
}

struct SortGrip: View {
    let path: String

    var body: some View {
        Image(systemName: "line.3.horizontal")
            .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            .frame(width: 14, height: 18).contentShape(Rectangle())
            .draggable(SortItem(path: path)) {
                Label((path as NSString).lastPathComponent, systemImage: "line.3.horizontal").padding(4)
            }
            .help("Drag up or down to put this file in another place")
            .accessibilityLabel("Drag to sort")
    }
}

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
            if record?.pinned != nil {
                Image(systemName: "pin.fill").foregroundStyle(Palette.pinned).help("Pinned on the start page").accessibilityLabel("Pinned")
            }
            if let due = record?.due { DueMark(due: due); if record?.repeats != .never { RepeatMark() } }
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
            Button("Quick Look") { QuickLook.shared.show(paths.map(model.url)) }
            Button("Show in Finder") { model.reveal(paths) }
            if paths.contains(where: { model.entry($0).exists && !model.entry($0).downloaded }) {
                Button("Download from iCloud") { model.download(paths) }
            }
            Divider()
            let pinned = paths.allSatisfy(model.isPinned)
            Button(pinned ? "Unpin from the start page" : "Pin to the start page") { model.setPinned(!pinned, paths) }
            if paths.count == 1, model.entry(paths[0]).isFolder {
                let fav = model.isFavourite(paths[0])
                Button(fav ? "Remove from favourite folders" : "Add to favourite folders") { model.setFavourite(!fav, paths[0]) }
                Button("Tag everything inside…") { model.tagInsideFolder = paths[0] }
                Button("Take a tag off everything inside…") { Tags05State.shared.sheet = .untag(paths[0]) }
                Button("Colour and symbol…") { More05State.shared.lookFolder = paths[0] }
                Button("Make a group of everything inside") { model.makeGroup(fromFolder: paths[0], deep: true) }
            }
            if paths.count == 1, let r = model.library.record(forPath: paths[0]), r.due != nil {
                Button(r.repeats == .never ? "Done (the due date goes)" : "Done (on to the next date)") { model.markDone(path: paths[0]) }
            }
            if paths.count == 1 {
                Button("Copy File Mate link") { model.copyLink(paths[0]) }
                Button("Make a PARAGON task") { model.paragonTask(paths[0]) }
            }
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
                Divider()
                Tags05FileMenu(paths: paths)
            }
            Menu("Groups") {
                ForEach(model.library.activeGroups) { g in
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
                if paths.count == 1, let id = model.library.record(forPath: paths[0])?.id {
                    Button("Use as the group's cover picture") {
                        if let g = model.library.liveGroups.first(where: { $0.id == group }) {
                            model.keepUndo(model.startUndo("Cover picture"))
                            model.library.updateGroup(id: g.id, name: g.name, colour: g.colour, symbol: g.symbol, parent: g.parent, note: g.note, cover: id)
                            model.save(); model.tick += 1
                        }
                    }
                }
            }
            Divider()
            if paths.count == 1 { Button("Rename…") { model.renaming = paths[0] } } else { Button("Rename \(paths.count) files…") { model.renamingMany = paths } }
            Menu("Move to") { MoveToMenu(paths: paths) }
            Button("Remove…") { model.removing = paths }
        }
    }
}

@MainActor
enum FileActions {
    static func toggle(tag: String, on paths: [String], off: Bool, model: AppModel) {
        model.keepUndo(model.startUndo(off ? "Take off tag" : "Add tag", tagPaths: paths))
        for p in paths {
            var names = model.tags(of: p).map(\.name)
            if off { names.removeAll { $0 == tag } } else if !names.contains(tag) { names.append(tag) }
            if model.setTags(names, on: p) { model.library.touch(path: p); model.remember(p) }
        }
        model.log(off ? .untagged : .tagged, off ? "Took off the tag \(tag)" : "Tagged \(tag)", paths)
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
                let pinned = model.library.pinnedFiles
                if !pinned.isEmpty {
                    PageHeading(title: "Pinned", symbol: "pin.fill", colour: Palette.pinned, subtitle: "Your favourite files. Right-click one to unpin it.")
                    fileRows(pinned.map(\.path))
                }
                let soon = Date().addingTimeInterval(14 * 86400)
                let due = model.library.dueFiles.filter { $0.due! < soon }
                let dueGroups = model.library.dueGroups.filter { $0.due! < soon }
                if !due.isEmpty || !dueGroups.isEmpty {
                    PageHeading(title: "Due soon", symbol: "calendar.badge.clock", colour: Palette.due,
                                subtitle: "Files and groups with a due date in the next two weeks, or past it. A group leaves once every tick box is ticked.")
                        .padding(.top, pinned.isEmpty ? 0 : 6)
                    VStack(spacing: 0) {
                        ForEach(dueGroups) { DueGroupRow(group: $0) }
                    }
                    fileRows(due.map(\.path), done: true)
                }
                PageHeading(title: "Groups", symbol: "square.stack.3d.up.fill", colour: Palette.groups,
                            subtitle: "Lists of files from any folders. Nothing is moved.") {
                    if model.library.activeGroups.count > 1 {
                        FilterField(text: $groupFilter, prompt: "Find a group", colour: Palette.groups).accessibilityIdentifier("groupFilter")
                    }
                    Button { model.groupEdit = GroupEdit() } label: { KeyLabel(title: "New group", symbol: "plus", key: "⌘N") }
                        .buttonStyle(.borderedProminent).tint(Palette.groups).accessibilityIdentifier("newGroup")
                }
                .padding(.top, pinned.isEmpty && due.isEmpty && dueGroups.isEmpty ? 0 : 6)
                // The top groups; typing finds among all of them, the ones inside others too.
                let groups = groupFilter.trimmingCharacters(in: .whitespaces).isEmpty ? model.library.children(of: nil)
                                                                                     : filteredGroups(model.library.activeGroups, groupFilter)
                if model.library.activeGroups.isEmpty {
                    Text("No groups yet. Make one, then drag files onto it from Finder.").foregroundStyle(.secondary).font(.callout)
                } else if groups.isEmpty {
                    Text("No group has that name.").foregroundStyle(.secondary).font(.callout)
                } else {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                        ForEach(groups) { GroupTile(group: $0) }
                    }
                }
                let searches = model.library.liveSearches
                if !searches.isEmpty {
                    PageHeading(title: "Kept searches", symbol: "magnifyingglass", colour: Palette.search,
                                subtitle: "Click one to search again. Right-click to remove it.")
                        .padding(.top, 6)
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                        ForEach(searches) { SearchTile(search: $0) }
                    }
                }
                PeopleStart05()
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
                WebLinksStart06()
                PageHeading(title: "Recent files", symbol: "clock.fill", colour: Palette.recent,
                            subtitle: "Click a file for its details. Right-click for more.")
                    .padding(.top, 6)
                let recent = model.library.recent(limit: 8)
                if recent.isEmpty {
                    Text("Files you open, tag or note in the app show here.").foregroundStyle(.secondary).font(.callout)
                } else {
                    fileRows(recent.map(\.path))
                }
            }
            .padding(12)
            .id(model.tick)
        }
        .accessibilityIdentifier("startPage")
    }

    private func fileRows(_ paths: [String], done: Bool = false) -> some View {
        VStack(spacing: 0) {
            ForEach(paths, id: \.self) { path in
                Divider()
                HStack(spacing: 6) {
                    Button { model.detailsPaths = [path] } label: {
                        FileRow(entry: model.entry(path)).padding(.vertical, 3).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu { FileMenu(paths: [path]) }
                    if done, let r = model.library.record(forPath: path) {
                        DoneButton(repeats: r.repeats) { model.markDone(path: path) }
                    }
                }
            }
        }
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
                            subtitle: model.readingTags ? "Reading the tags of iCloud Drive…" : "Apple's own tags, the same as in Finder. The number is how many files and web links carry the tag. Right-click a tag for its name and colour.") {
                    FilterField(text: $filter, prompt: "Find a tag", colour: Palette.tags, key: true).accessibilityIdentifier("tagFilter")
                    Button { model.readAllTags() } label: { KeyLabel(title: "Read tags again", symbol: "arrow.clockwise", key: "⌘R") }
                        .keyboardShortcut("r", modifiers: .command)
                        .disabled(model.readingTags)
                }
                LookAlikeBand()
                let tags = filteredTags(model.allTags, filter)
                if model.allTags.isEmpty {
                    Text(model.readingTags ? "One moment…" : "No file in iCloud Drive has a tag yet.").foregroundStyle(.secondary).font(.callout)
                } else if tags.isEmpty {
                    Text("No tag has that name.").foregroundStyle(.secondary).font(.callout)
                }
                Tags05TagList(tags: tags, filter: filter)
                PageHeading(title: "Automatic tags", symbol: "wand.and.stars", colour: Palette.rules,
                            subtitle: "New files in these folders get the tag by themselves. Make one on a folder's page: Automatic tag.")
                    .padding(.top, 8)
                if model.library.liveRules.isEmpty {
                    Text("None yet.").foregroundStyle(.secondary).font(.callout)
                }
                ForEach(model.library.liveRules) { rule in
                    HStack(spacing: 6) {
                        Image(systemName: "folder.fill").foregroundStyle(Palette.folders)
                        Text(rule.folder.replacingOccurrences(of: "/", with: " › "))
                        Image(systemName: "arrow.right").font(.caption).foregroundStyle(.secondary)
                        Pill.tag(rule.tag, model.tagColours[rule.tag] ?? .none)
                        Text("since \(rule.since.formatted(date: .abbreviated, time: .omitted))").font(.caption).foregroundStyle(.secondary)
                        Spacer(minLength: 4)
                        Button("Remove") { model.keepUndo(model.startUndo("Remove automatic tag")); model.library.removeRule(id: rule.id); model.save(); model.tick += 1 }
                            .controlSize(.small).foregroundStyle(Palette.remove)
                    }
                    .accessibilityIdentifier("rule-\(rule.tag)")
                }
                TagSetsPart()
                Tags05NameRulesPart()
                UnusedTagsPart()
            }
            .padding(12)
            .id(model.tick)
        }
        .accessibilityIdentifier("tagsPage")
    }
}

struct GroupsPage: View {
    @EnvironmentObject var model: AppModel
    @State private var filter = ""
    @State private var showArchived = false
    private let columns = [GridItem(.adaptive(minimum: 170), spacing: 6)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                PageHeading(title: "Groups", symbol: "square.stack.3d.up.fill", colour: Palette.groups,
                            subtitle: "Click a group to see its files and the groups inside it. Drag files onto a group from Finder to add them.") {
                    FilterField(text: $filter, prompt: "Find a group", colour: Palette.groups, key: true).accessibilityIdentifier("groupFilter")
                    Button { model.groupEdit = GroupEdit() } label: { KeyLabel(title: "New group", symbol: "plus", key: "⌘N") }
                        .buttonStyle(.borderedProminent).tint(Palette.groups)
                }
                let typed = !filter.trimmingCharacters(in: .whitespaces).isEmpty
                let groups = typed ? filteredGroups(model.library.activeGroups, filter) : model.library.children(of: nil)
                if model.library.activeGroups.isEmpty {
                    Text("No groups yet.").foregroundStyle(.secondary).font(.callout)
                } else if groups.isEmpty {
                    Text("No group has that name.").foregroundStyle(.secondary).font(.callout)
                }
                LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                    ForEach(groups) { GroupTile(group: $0) }
                }
                let archived = model.library.liveGroups.filter(\.archived)
                if !archived.isEmpty {
                    Button { showArchived.toggle() } label: {
                        HStack(spacing: 6) {
                            Image(systemName: showArchived ? "chevron.down" : "chevron.right").font(.caption)
                            Image(systemName: "archivebox.fill")
                            Text("Archived groups (\(archived.count))").fontWeight(.medium)
                            KeyHint(key: "⌥⌘A").foregroundStyle(.secondary)
                        }
                        .foregroundStyle(.secondary).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut("a", modifiers: [.command, .option])
                    .padding(.top, 8)
                    .accessibilityIdentifier("archivedToggle")
                    if showArchived {
                        Text("Finished groups, kept with their files. Right-click one to bring it back.").font(.caption).foregroundStyle(.secondary)
                        LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                            ForEach(archived) { GroupTile(group: $0) }
                        }
                    }
                }
            }
            .padding(12)
            .id(model.tick)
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
    @ObservedObject private var recents = Recents.shared
    let kind: Kind
    @State private var selection = Set<String>()
    @State private var dropOver = false
    @State private var askDeep = false
    @AppStorage("viewMode") private var modeName = ViewMode.list.rawValue
    private var mode: ViewMode { ViewMode(rawValue: modeName) ?? .list }

    private var allEntries: [Entry] {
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

    /// What the filter lets through.
    private var entries: [Entry] {
        let all = allEntries
        guard !model.filter.isEmpty else { return all }
        return all.filter { model.filter.passes(name: $0.name, isFolder: $0.isFolder, modified: $0.modified, tags: model.tags(of: $0.path).map(\.name)) }
    }

    /// 0.6: the saved web links of this group, tag or search (shown above the files).
    private var webLinks: [WebLink] {
        _ = model.tick
        switch kind {
        case .tag(let name): return model.library.webLinks(tagged: name)
        case .group(let id): return model.library.webLinks(inGroup: id)
        case .search: return model.foundWebLinks06()
        case .folder, .recent: return []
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
        let all = allEntries
        let list = entries
        let chosen = list.map(\.path).filter(selection.contains)
        let links = webLinks
        VStack(alignment: .leading, spacing: 0) {
            heading(count: list.count, of: all.count, links: links.count).padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 6)
            if let id = groupID { groupExtras(id).padding(.horizontal, 12).padding(.bottom, 6) }
            HStack(spacing: 8) {
                FilterBar()
                Spacer(minLength: 6)
                ViewModePicker()
            }
            .padding(.horizontal, 12).padding(.bottom, 6)
            actionBar(chosen).padding(.horizontal, 12).padding(.bottom, 6)
            Divider()
            if !links.isEmpty {
                WebLinksBlock06(links: links, inGroup: groupID, filtered: !model.filter.isEmpty)
                Divider()
            }
            if list.isEmpty {
                Text(all.isEmpty ? (links.isEmpty ? emptyWords : emptyWordsWithLinks) : "No file here fits the filter. Show all (⌥⌘0) brings them back.").foregroundStyle(.secondary).font(.callout).padding(12)
                Spacer(minLength: 0)
            } else if mode == .grid {
                FileGrid(entries: list, selection: $selection, group: groupID)
            } else {
                List(selection: $selection) {
                    if mode == .months {
                        ForEach(byMonth(list), id: \.title) { month in
                            Section(month.title) {
                                ForEach(month.entries) { entry in FileRow(entry: entry, showPlace: kind != .folder).tag(entry.path) }
                            }
                        }
                    } else if let id = groupID, model.filter.isEmpty {
                        // In a group, the files can be put in their own order: drag the grip at the front of a row
                        // onto another row (0.3.1 — a plain row drag only draws a selection box on the Mac).
                        ForEach(list) { entry in
                            HStack(spacing: 4) {
                                SortGrip(path: entry.path)
                                FileRow(entry: entry, showPlace: true)
                            }
                            .tag(entry.path)
                        }
                        // The list's own drop between rows: the line shows where the file will go.
                        .dropDestination(for: SortItem.self) { items, index in
                            sortDrop(items, at: index, list: list.map(\.path), group: id)
                        }
                    } else {
                        ForEach(list) { entry in FileRow(entry: entry, showPlace: kind != .folder).tag(entry.path) }
                    }
                }
                .listStyle(.inset)
                .environment(\.defaultMinListRowHeight, 22)
                .contextMenu(forSelectionType: String.self) { paths in
                    FileMenu(paths: list.map(\.path).filter(paths.contains), group: groupID)
                } primaryAction: { paths in
                    model.open(list.map(\.path).filter(paths.contains))
                }
                .onKeyPress(.space) {
                    QuickLook.shared.toggle(chosen.map(model.url))
                    return .handled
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

    /// No files, but web links (shown above): say only what is missing.
    private var emptyWordsWithLinks: String {
        switch kind {
        case .group: return "No files in this group yet, only web links. Drag files here from Finder, or press Add files."
        case .tag: return "No file carries this tag, only web links."
        case .search: return model.searching ? "Searching for files…" : "No file found, only web links."
        case .folder, .recent: return emptyWords
        }
    }

    /// " and 2 web links" after the count of files.
    private func linkWords(_ n: Int) -> String { n == 0 ? "" : (n == 1 ? " and 1 web link" : " and \(n) web links") }

    @ViewBuilder
    private func heading(count: Int, of all: Int, links: Int) -> some View {
        switch kind {
        case .folder:
            VStack(alignment: .leading, spacing: 4) {
                PageHeading(title: model.folderPath.isEmpty ? "iCloud Drive" : (model.folderPath as NSString).lastPathComponent,
                            symbol: "folder.fill", colour: Palette.folders, subtitle: countWords(count, all)) {
                    if !model.folderPath.isEmpty {
                        Button { model.folderPath = Rules.parent(of: model.folderPath) } label: { KeyLabel(title: "Up", symbol: "arrow.up", key: "⌘↑") }
                            .typingSafeKey(.upArrow, modifiers: .command, whileTyping: #selector(NSResponder.moveToBeginningOfDocument(_:))) {
                                model.folderPath = Rules.parent(of: model.folderPath)
                            }
                            .accessibilityIdentifier("folderUp")
                        Button { makeGroupAsk() } label: { KeyLabel(title: "Make a group", symbol: "square.stack.3d.up", key: "⌥⌘G") }
                            .keyboardShortcut("g", modifiers: [.command, .option])
                            .help("A new group with the files of this folder. They stay where they are.")
                            .accessibilityIdentifier("groupFromFolder")
                        Button { model.ruleFolder = model.folderPath } label: { KeyLabel(title: "Automatic tag", symbol: "wand.and.stars", key: "⌥⌘T") }
                            .keyboardShortcut("t", modifiers: [.command, .option])
                            .help("New files that arrive in this folder get a tag by themselves.")
                            .accessibilityIdentifier("autoTag")
                    }
                    Button { model.reveal([model.folderPath]) } label: { KeyLabel(title: "Show in Finder", symbol: "arrow.up.forward.square", key: "⌥⌘R") }
                        .keyboardShortcut("r", modifiers: [.command, .option])
                }
                HStack(spacing: 8) {
                    crumbs
                    Spacer(minLength: 4)
                    if !model.folderPath.isEmpty {
                        let fav = model.isFavourite(model.folderPath)
                        Button { model.setFavourite(!fav, model.folderPath) } label: {
                            KeyLabel(title: fav ? "Favourite" : "Add to favourites", symbol: fav ? "star.fill" : "star", key: "⇧⌘S")
                        }
                        .keyboardShortcut("s", modifiers: [.command, .shift])
                        .foregroundStyle(Palette.favourite).controlSize(.small)
                        .help(fav ? "This folder is kept at the top of the Folders page. Click to take it off." : "Keep this folder at the top of the Folders page")
                        .accessibilityIdentifier("favouriteFolder")
                    }
                    Button { model.emptyFoldersIn = model.folderPath } label: { KeyLabel(title: "Empty folders", symbol: "folder.badge.minus", key: "⇧⌘E") }
                        .keyboardShortcut("e", modifiers: [.command, .shift]).controlSize(.small)
                        .help("Find folders here with nothing in them, and remove them")
                        .accessibilityIdentifier("emptyFolders")
                }
                FavouriteFoldersBar()
            }
            .confirmationDialog("Make a group of \((model.folderPath as NSString).lastPathComponent)", isPresented: $askDeep) {
                Button("Only the files in this folder") { model.makeGroup(fromFolder: model.folderPath) }
                Button("Also the files in the folders inside it") { model.makeGroup(fromFolder: model.folderPath, deep: true) }
                Button("Cancel", role: .cancel) {}
            } message: { Text("The files stay where they are; the group only lists them.") }
        case .tag(let name):
            PageHeading(title: name, symbol: (model.tagColours[name] ?? TagColour.none) == .none ? "tag" : "tag.fill",
                        colour: Palette.tag(name: name, colour: model.tagColours[name] ?? .none), subtitle: countWords(count, all) + linkWords(links) + " with this tag") {
                Button { model.tagEdit = name } label: { KeyLabel(title: "Name and colour", symbol: "paintpalette", key: "⌥⌘E") }
                    .keyboardShortcut("e", modifiers: [.command, .option])
                    .accessibilityIdentifier("editTag")
                Button { model.page = .tags } label: { KeyLabel(title: "All tags", symbol: "chevron.left", key: "⌘[") }
                    .keyboardShortcut("[", modifiers: .command)
            }
        case .group(let id):
            if let g = model.library.liveGroups.first(where: { $0.id == id }) {
                PageHeading(title: g.name, symbol: g.symbol, colour: Palette.colour(named: g.colour),
                            subtitle: (g.archived ? "Archived. " : "") + dueWords(g) + countWords(count, all) + linkWords(links) + ".") {
                    Button { model.page = g.parent.map { Page.group($0) } ?? .groups } label: {
                        KeyLabel(title: g.parent.flatMap { p in model.library.liveGroups.first { $0.id == p }?.name } ?? "All groups", symbol: "chevron.left", key: "⌘[")
                    }
                    .keyboardShortcut("[", modifiers: .command)
                    Button { model.groupEdit = GroupEdit(g) } label: { KeyLabel(title: "Edit group", symbol: "pencil", key: "⌥⌘E") }
                        .keyboardShortcut("e", modifiers: [.command, .option])
                        .accessibilityIdentifier("editGroup")
                    Menu {
                        Button { model.combinePDFs(id) } label: { Label("Make one PDF of its PDFs…", systemImage: "doc.on.doc") }
                            .keyboardShortcut("p", modifiers: [.command, .control, .option])
                        Button { model.emailGroup(id) } label: { Label("Send its files by mail…", systemImage: "envelope") }
                            .keyboardShortcut("e", modifiers: [.command, .control, .option])
                        Button { model.zipGroup(id) } label: { Label("Make a zip file…", systemImage: "doc.zipper") }
                            .keyboardShortcut("z", modifiers: [.command, .control, .option])
                        Button { askOpenAll(g, model: model) } label: { Label("Open all its files", systemImage: "arrow.up.forward.app") }
                            .keyboardShortcut("o", modifiers: [.command, .option])
                        Button { model.copyGroup(id) } label: { Label("Copy all its files to…", systemImage: "doc.on.doc.fill") }
                            .keyboardShortcut("c", modifiers: [.command, .control, .option])
                        ParagonGroupButton08(group: g)
                        Divider()
                        Button { model.groupEdit = GroupEdit(parent: id) } label: { Label("New group inside", systemImage: "plus") }
                        Button {
                            model.keepUndo(model.startUndo(g.archived ? "Bring back" : "Archive"))
                            model.library.setArchived(!g.archived, group: id); model.save(); model.tick += 1; Reminders.shared.planAll(model)
                            model.say(g.archived ? "Brought back from the archive" : "Archived. Find it on the Groups page, under Archived groups.", undo: true)
                        } label: { Label(g.archived ? "Bring back from the archive" : "Archive this group", systemImage: "archivebox") }
                        GroupMenu05(group: g)
                    } label: { Label("Share and more", systemImage: "square.and.arrow.up") }
                    .fixedSize()
                    .accessibilityIdentifier("groupMore")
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
            PageHeading(title: "Recent files", symbol: "clock.fill", colour: Palette.recent, subtitle: "What you last opened, tagged or noted in the app, newest first.") {
                Button { model.removedOpen = true } label: { KeyLabel(title: "Removed in the app", symbol: "arrow.uturn.backward.circle", key: "⇧⌘T") }
                    .keyboardShortcut("t", modifiers: [.command, .shift])
                    .help("Files you removed here that are still in the Trash: put them back")
                    .accessibilityIdentifier("removedButton")
            }
        case .search:
            PageHeading(title: "Search", symbol: "magnifyingglass", colour: Palette.search,
                        subtitle: model.searching ? "Searching iCloud Drive…" : countWords(count, all) + linkWords(links) + " found by name, tag, group or note") {
                Button { model.savingSearch = true } label: { KeyLabel(title: "Keep as a tile", symbol: "plus.square.on.square", key: "⌘S") }
                    .keyboardShortcut("s", modifiers: .command)
                    .accessibilityIdentifier("keepSearch")
            }
        }
    }

    /// In a group: the way down from the top, the groups inside it, and its note with tick boxes.
    @ViewBuilder
    private func groupExtras(_ id: UUID) -> some View {
        if let g = model.library.liveGroups.first(where: { $0.id == id }) {
            let trail = model.library.trail(of: id)
            let inside = model.library.children(of: id)
            VStack(alignment: .leading, spacing: 6) {
                if g.due != nil {
                    HStack(spacing: 6) {
                        if g.repeats != .never { RepeatMark(); Text(g.repeats.word).font(.caption).foregroundStyle(Palette.due) }
                        DoneButton(repeats: g.repeats) { model.markDone(group: id) }
                        Spacer(minLength: 0)
                    }
                }
                if trail.count > 1 {
                    HStack(spacing: 3) {
                        ForEach(Array(trail.enumerated()), id: \.offset) { i, step in
                            if i > 0 { Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary) }
                            Button(step.name) { model.page = .group(step.id) }.buttonStyle(.link).disabled(step.id == id)
                        }
                    }
                    .font(.callout)
                }
                if !inside.isEmpty {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 6)], alignment: .leading, spacing: 6) {
                        ForEach(inside) { GroupTile(group: $0) }
                    }
                }
                if !g.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "note.text").foregroundStyle(Palette.notes)
                        VStack(alignment: .leading, spacing: 3) {
                            let plain = g.note.components(separatedBy: "\n").filter { l in
                                let t = l.trimmingCharacters(in: .whitespaces); return !t.hasPrefix(Checklist.open) && !t.hasPrefix(Checklist.done)
                            }.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                            if !plain.isEmpty { Text(plain).fixedSize(horizontal: false, vertical: true) }
                            ChecklistView(note: g.note, colour: Palette.notes) { line in model.tickGroup(id, line: line) }
                        }
                        Spacer(minLength: 0)
                    }
                    .font(.callout)
                    .padding(7)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Palette.notes.opacity(0.08)))
                    .accessibilityIdentifier("groupNote")
                }
            }
        }
    }

    /// "Due 23 Dec · 2 of 5 done. " for a group with a due date.
    private func dueWords(_ g: FileGroup) -> String {
        guard let due = g.due else { return "" }
        let day = due < Calendar.current.startOfDay(for: Date()) ? "Overdue (" + due.formatted(.dateTime.day().month(.abbreviated)) + ")"
                                                                  : "Due " + due.formatted(.dateTime.day().month(.abbreviated))
        return day + (Checklist.summary(g.note).map { " · " + $0 } ?? "") + ". "
    }

    private func countWords(_ n: Int, _ all: Int) -> String {
        let words = n == 1 ? "1 item" : "\(n) items"
        return n == all ? words : "\(words) of \(all) (filtered)"
    }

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

    /// Make a group: a folder with folders inside asks whether their files go in too.
    private func makeGroupAsk() {
        if model.contents(of: model.folderPath).contains(where: \.isFolder) { askDeep = true } else { model.makeGroup(fromFolder: model.folderPath) }
    }

    /// A grip was dropped between rows: the dragged file goes to that place.
    private func sortDrop(_ items: [SortItem], at index: Int, list: [String], group id: UUID) {
        let moving = items.map(\.path).filter { list.contains($0) }
        guard !moving.isEmpty else { return }
        let before = list[index...].first { !moving.contains($0) }
        model.keepUndo(model.startUndo("Sort"))
        model.library.moveFiles(in: id, paths: moving, before: before)
        model.save(); model.tick += 1
    }

    @ViewBuilder
    private func actionBar(_ chosen: [String]) -> some View {
        if chosen.isEmpty {
            Text("Select a file for its buttons. ⌘-click or ⇧-click selects several, ⌘A all. Space shows it big; double-click opens it."
                 + (groupID != nil ? " Drag files here from Finder to add them; drag a row by its grip ≡ to sort." : "")
                 + (groupID != nil ? " ⌘V adds a copied web link to this group." : { if case .tag = kind { return " ⌘V adds a copied web link with this tag." }; return "" }()))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).frame(minHeight: 24)
        } else {
            Flow(spacing: 6) {
                Button { model.detailsPaths = chosen } label: {
                    KeyLabel(title: chosen.count == 1 ? "Details" : "Tag \(chosen.count) files", symbol: "tag.fill", key: "⌘I")
                }
                .buttonStyle(.borderedProminent).tint(colour).accessibilityIdentifier("actDetails")
                Button { model.open(chosen) } label: { KeyLabel(title: "Open", symbol: "arrow.up.forward", key: "↩") }
                    .accessibilityIdentifier("actOpen")
                Button { QuickLook.shared.toggle(chosen.map(model.url)) } label: { KeyLabel(title: "Quick Look", symbol: "eye", key: "space") }
                    .accessibilityIdentifier("actQuickLook")
                Button { model.reveal(chosen) } label: { KeyLabel(title: "Show in Finder", symbol: "arrow.up.forward.square", key: "⇧⌘R") }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                if chosen.contains(where: { model.entry($0).exists && !model.entry($0).downloaded }) {
                    Button { model.download(chosen) } label: { KeyLabel(title: "Download", symbol: "icloud.and.arrow.down", key: "⌃⌘D") }
                        .keyboardShortcut("d", modifiers: [.command, .control])
                        .accessibilityIdentifier("actDownload")
                }
                let pinned = chosen.allSatisfy(model.isPinned)
                Button { model.setPinned(!pinned, chosen) } label: { KeyLabel(title: pinned ? "Unpin" : "Pin", symbol: pinned ? "pin.slash" : "pin", key: "⌘P") }
                    .keyboardShortcut("p", modifiers: .command)
                    .accessibilityIdentifier("actPin")
                if chosen.count == 1 {
                    Button { model.renaming = chosen[0] } label: { KeyLabel(title: "Rename", symbol: "pencil", key: "⌘E") }
                        .typingSafeKey("e", modifiers: .command) { model.renaming = chosen[0] }
                        .accessibilityIdentifier("actRename")
                } else {
                    Button { model.renamingMany = chosen } label: { KeyLabel(title: "Rename \(chosen.count)", symbol: "pencil", key: "⌘E") }
                        .typingSafeKey("e", modifiers: .command) { model.renamingMany = chosen }
                        .accessibilityIdentifier("actRenameMany")
                }
                Button { FileActions.chooseFolderAndMove(chosen, model: model) } label: { KeyLabel(title: "Move", symbol: "folder", key: "⇧⌘M") }
                    .keyboardShortcut("m", modifiers: [.command, .shift])
                if !recents.folders.isEmpty {
                    Menu { MoveToMenu(paths: chosen) } label: { Label("Move to", systemImage: "clock.arrow.circlepath") }
                        .fixedSize().accessibilityIdentifier("actMoveTo")
                }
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
            TextField("Name", text: $name).textFieldStyle(.seen).focused($focused).onSubmit(save)
                .accessibilityIdentifier("renameField")
            HStack(spacing: 6) {
                Text("Date in front:").font(.callout).foregroundStyle(.secondary)
                Button { name = Renamer.apply(.dateInFront(model.madeDate(path)), to: name, isFolder: model.entry(path).isFolder) } label: {
                    KeyLabel(title: "The file's date", symbol: "calendar", key: "⌘D")
                }
                .keyboardShortcut("d", modifiers: .command).accessibilityIdentifier("renameFileDate")
                Button { name = Renamer.apply(.dateInFront(Date()), to: name, isFolder: model.entry(path).isFolder) } label: {
                    KeyLabel(title: "Today", key: "⇧⌘D")
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])
            }
            .controlSize(.small)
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
                if edit.groupID == nil { Spacer(minLength: 4); GroupTemplateMenu05(edit: $edit) }
            }
            HStack(alignment: .top, spacing: 8) {
                ColourSquare(symbol: "textformat", colour: Palette.groups, size: 26)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Name").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.groups)
                    TextField("Such as Summer house", text: $edit.name).textFieldStyle(.seen).focused($focused).onSubmit(save)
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
                ColourSquare(symbol: "photo.fill", colour: Palette.guide, size: 26)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Picture").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.guide)
                    SymbolPicker(symbol: $edit.symbol, colour: colour)
                    if let id = edit.groupID, let g = model.library.liveGroups.first(where: { $0.id == id }) {
                        let files = model.library.paths(of: g).filter { [.photo, .pdf].contains(FileKind.of(name: $0)) }
                        if !files.isEmpty {
                            Picker("Cover", selection: $edit.cover) {
                                Text("The picture above").tag(UUID?.none)
                                ForEach(files, id: \.self) { p in
                                    if let r = model.library.record(forPath: p) { Text((p as NSString).lastPathComponent).tag(Optional(r.id)) }
                                }
                            }
                            .fixedSize()
                            .accessibilityIdentifier("groupCover")
                        }
                    }
                }
            }
            HStack(alignment: .top, spacing: 8) {
                ColourSquare(symbol: "square.stack.3d.up.fill", colour: Palette.groups, size: 26)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Inside").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.groups)
                    Picker("", selection: $edit.parent) {
                        Text("No group: at the top").tag(UUID?.none)
                        ForEach(model.library.activeGroups.filter { g in edit.groupID.map { model.library.canNest($0, under: g.id) } ?? true }) { g in
                            Text(model.library.trail(of: g.id).map(\.name).joined(separator: " › ")).tag(Optional(g.id))
                        }
                    }
                    .labelsHidden().fixedSize()
                    .accessibilityIdentifier("groupParent")
                }
            }
            HStack(alignment: .top, spacing: 8) {
                ColourSquare(symbol: "note.text", colour: Palette.notes, size: 26)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("Note").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.notes)
                        Spacer(minLength: 4)
                        Button { edit.note = Checklist.adding(to: edit.note) } label: { KeyLabel(title: "Tick box", symbol: "checkmark.square", key: "⌘K") }
                            .keyboardShortcut("k", modifiers: .command).controlSize(.small)
                    }
                    TextEditor(text: $edit.note)
                        .frame(height: 54).scrollContentBackground(.hidden).padding(3)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .textBackgroundColor)))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
                        .accessibilityIdentifier("groupNoteField")
                    Text("↩ new line · ⌘↩ saves · esc cancels. A line that starts with ☐ is a tick box.").font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack(alignment: .top, spacing: 8) {
                ColourSquare(symbol: "calendar.badge.clock", colour: Palette.due, size: 26)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Due date").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.due)
                    DueRow(due: $edit.due)
                    if edit.due != nil {
                        HStack(spacing: 6) {
                            RepeatPicker(repeats: $edit.repeats)
                            Text(edit.repeats == .never ? "Shows under Due soon until every tick box is ticked."
                                 : "When every tick box is ticked (or you press Done), it moves on to the next date and the boxes start again.")
                                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        EarlyReminderPicker05(days: $edit.remindDays)
                    }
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
                // ⌘↩, not ↩: ↩ in the note box is a new line and must never save.
                Button(action: save) { HStack { Text("Save"); KeyHint(key: "⌘↩") }.frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).tint(colour).keyboardShortcut(.return, modifiers: .command)
                    .accessibilityIdentifier("groupSave")
            }
            .controlSize(.large)
            if edit.groupID != nil {
                Button { askRemove = true } label: { KeyLabel(title: "Remove this group", symbol: "trash", key: "⌘⌫") }
                    .buttonStyle(.link).foregroundStyle(Palette.remove)
                    .typingSafeKey(.delete, modifiers: .command, whileTyping: #selector(NSResponder.deleteToBeginningOfLine(_:))) { askRemove = true }
                    .confirmationDialog("Remove the group \"\(edit.name)\"?", isPresented: $askRemove) {
                        Button("Remove group", role: .destructive) {
                            if let id = edit.groupID {
                                model.keepUndo(model.startUndo("Remove group"))
                                model.library.removeGroup(id: id); model.library.liftChildren(of: id); model.save(); Reminders.shared.planAll(model)
                                model.say("Group removed. Its files stay where they are.", undo: true)
                            }
                            if case .group = model.page { model.page = .groups }
                            model.groupEdit = nil
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Only the list goes. Its files stay where they are; groups inside it move up one step.")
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
        model.keepUndo(model.startUndo(edit.groupID == nil ? "New group" : "Edit group"))
        if let id = edit.groupID {
            model.library.updateGroup(id: id, name: name, colour: edit.colour, symbol: edit.symbol, parent: edit.parent, note: edit.note, cover: edit.cover)
            model.library.setGroupDue(edit.due, group: id)
            model.library.setGroupRepeat(edit.due == nil ? .never : edit.repeats, group: id)
            model.library.setGroupRemindDays(edit.due == nil ? 0 : edit.remindDays, group: id)
        } else {
            let group = model.library.addGroup(name: name, colour: edit.colour, symbol: edit.symbol)
            model.library.updateGroup(id: group.id, name: name, colour: edit.colour, symbol: edit.symbol, parent: edit.parent, note: edit.note, cover: nil)
            model.library.setGroupDue(edit.due, group: group.id)
            model.library.setGroupRepeat(edit.due == nil ? .never : edit.repeats, group: group.id)
            model.library.setGroupRemindDays(edit.due == nil ? 0 : edit.remindDays, group: group.id)
            for p in edit.addPaths { model.library.setMember(path: p, of: group.id, member: true); model.remember(p) }
        }
        model.save()
        model.tick += 1
        Reminders.shared.planAll(model)
        model.groupEdit = nil
    }
}

/// Opens every file of a group; with more than 10, asks first.
@MainActor
func askOpenAll(_ g: FileGroup, model: AppModel) {
    let n = model.groupURLs(g.id).count
    if n > 10 {
        let alert = NSAlert()
        alert.messageText = "Open all \(n) files of \(g.name)?"
        alert.informativeText = "Each opens in its own app."
        alert.addButton(withTitle: "Open \(n) files")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
    }
    model.openAll(g.id)
}
