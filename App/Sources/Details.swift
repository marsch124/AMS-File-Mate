import SwiftUI
import AppKit
import FileMateCore

/// What is being changed in the details of one file, or of several files at once.
/// Nothing touches the files until Save.
@MainActor
final class DetailsDraft: ObservableObject, Identifiable {
    let id = UUID()
    let paths: [String]
    let initialTags: [String]
    let initialGroups: Set<UUID>
    @Published var tags: [String]
    @Published var groups: Set<UUID>
    @Published var links: [FileLink]
    @Published var note: String
    @Published var message: String?
    /// Groups made in this window; they go again on Cancel.
    var createdGroups: [UUID] = []

    var single: Bool { paths.count == 1 }

    init(model: AppModel, paths: [String]) {
        self.paths = paths
        // With several files: the tags and groups they all share.
        var commonTags: [String]? = nil
        var commonGroups: Set<UUID>? = nil
        for p in paths {
            let t = model.tags(of: p).map(\.name)
            commonTags = commonTags.map { $0.filter(t.contains) } ?? t
            let g = Set(model.library.groups(ofPath: p).map(\.id))
            commonGroups = commonGroups.map { $0.intersection(g) } ?? g
        }
        initialTags = commonTags ?? []
        initialGroups = commonGroups ?? []
        tags = initialTags
        groups = initialGroups
        let record = paths.count == 1 ? model.library.record(forPath: paths[0]) : nil
        links = record?.links ?? []
        note = record?.note ?? ""
    }

    /// Cancel: a group made here and not saved goes again.
    func cancel(in model: AppModel) {
        model.library.groups.removeAll { createdGroups.contains($0.id) }
        createdGroups = []
    }

    /// Writes everything. Says false when a tag could not be set (the reason is shown by the app).
    func save(to model: AppModel) -> Bool {
        let added = tags.filter { !initialTags.contains($0) }
        let removed = initialTags.filter { !tags.contains($0) }
        var ok = true
        for p in paths {
            let now = model.tags(of: p).map(\.name)
            var next = now.filter { !removed.contains($0) }
            for t in added where !next.contains(where: { $0.lowercased() == t.lowercased() }) { next.append(t) }
            if next != now, !model.setTags(next, on: p) { ok = false }
        }
        for g in groups.subtracting(initialGroups) { for p in paths { model.library.setMember(path: p, of: g, member: true) } }
        for g in initialGroups.subtracting(groups) { for p in paths { model.library.setMember(path: p, of: g, member: false) } }
        if single {
            let record = model.library.record(forPath: paths[0])
            let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
            if record != nil || !cleanNote.isEmpty || !links.isEmpty {
                model.library.setNote(cleanNote, links: links, forPath: paths[0])
            }
        }
        for p in paths {
            model.library.touch(path: p)
            model.remember(p)
        }
        model.save()
        model.tick += 1
        return ok
    }
}

/// Tags, groups, links and note of the chosen files, with Cancel and Save.
/// Shown as a sheet in the main window and in the small panel the Finder key opens.
struct DetailsView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var draft: DetailsDraft
    let close: () -> Void

    @State private var newTag = ""
    @State private var addingTag = false
    @State private var newGroup = ""
    @State private var addingGroup = false
    @State private var addingLink = false
    @State private var linkAddress = ""
    @State private var linkName = ""
    @FocusState private var focus: Field?
    enum Field { case tag, group, link, note }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            row("tag.fill", Palette.tags, "Tags") { tagsPart }
            row("square.stack.3d.up.fill", Palette.groups, "Groups") { groupsPart }
            if draft.single {
                row("link", Palette.links, "Links") { linksPart }
                row("note.text", Palette.notes, "Note") { notePart }
            } else {
                Text("A tag or group you add goes on all \(draft.paths.count) files. Links and notes are for one file at a time.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if let message = draft.message {
                Text(message).font(.callout).foregroundStyle(Palette.remove).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("detailsMessage")
            }
            HStack(spacing: 8) {
                Button(action: { draft.cancel(in: model); close() }) {
                    HStack { Text("Cancel"); KeyHint(key: "esc") }.frame(maxWidth: .infinity)
                }
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("detailsCancel")
                Button(action: save) {
                    HStack { Text("Save"); KeyHint(key: "⌘↩") }.frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(Palette.groups)
                .keyboardShortcut(.return, modifiers: .command)
                .accessibilityIdentifier("detailsSave")
            }
            .controlSize(.large)
        }
        .padding(14)
        .accessibilityIdentifier("detailsView")
    }

    private func save() {
        if !commitTypedTag() { return }
        commitTypedGroup()
        if addingLink, !linkAddress.trimmingCharacters(in: .whitespaces).isEmpty, !addTypedLink() { return }
        draft.createdGroups = []
        if draft.save(to: model) { close() } else { draft.message = "Some tags could not be set. The rest is saved." }
    }

    // MARK: Parts

    private var header: some View {
        HStack(spacing: 10) {
            if draft.single {
                Image(nsImage: Icons.icon(for: model.entry(draft.paths[0]), model: model)).resizable().frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text((draft.paths[0] as NSString).lastPathComponent).font(.headline).lineLimit(2)
                    Text(placeWords(Rules.parent(of: draft.paths[0]))).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            } else {
                ColourSquare(symbol: "doc.on.doc.fill", colour: Palette.folders, size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(draft.paths.count) files").font(.headline)
                    Text(draft.paths.prefix(3).map { ($0 as NSString).lastPathComponent }.joined(separator: ", ") + (draft.paths.count > 3 ? " …" : ""))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func row<Content: View>(_ symbol: String, _ colour: Color, _ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: 8) {
            ColourSquare(symbol: symbol, colour: colour, size: 26)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(colour)
                content()
            }
            Spacer(minLength: 0)
        }
    }

    private var tagsPart: some View {
        VStack(alignment: .leading, spacing: 4) {
            Flow(spacing: 4) {
                ForEach(draft.tags, id: \.self) { name in
                    Pill(text: name, colour: Palette.tag(model.tagColours[name] ?? .none), dot: true) {
                        draft.tags.removeAll { $0 == name }
                    }
                }
                Menu {
                    let free = model.offeredTags.filter { t in !draft.tags.contains(where: { $0.lowercased() == t.name.lowercased() }) }
                    ForEach(free, id: \.name) { tag in
                        Button(tag.name) { draft.tags.append(tag.name) }
                    }
                    if !free.isEmpty { Divider() }
                    Button("New tag…") { addingTag = true; focus = .tag }
                } label: {
                    Label("Tag", systemImage: "plus")
                }
                .menuStyle(.borderlessButton).fixedSize().focusEffectDisabled()
                .foregroundStyle(Palette.tags)
                .accessibilityIdentifier("addTag")
            }
            if addingTag {
                HStack(spacing: 6) {
                    TextField("New tag name", text: $newTag).textFieldStyle(.roundedBorder).focused($focus, equals: .tag)
                        .onSubmit { commitTypedTag() }
                        .accessibilityIdentifier("newTagField")
                    Button("Add") { commitTypedTag() }.buttonStyle(.borderedProminent).tint(Palette.tags)
                }
                Text("A new tag has no colour yet. Give it one in Finder; it then shows here too.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    @discardableResult
    private func commitTypedTag() -> Bool {
        let name = newTag.trimmingCharacters(in: .whitespacesAndNewlines)
        guard addingTag, !name.isEmpty else { return true }
        if let problem = FileTags.nameProblem(name) { draft.message = problem; return false }
        if !draft.tags.contains(where: { $0.lowercased() == name.lowercased() }) {
            // Use the spelling of a tag that is already there.
            let known = model.offeredTags.first { $0.name.lowercased() == name.lowercased() }?.name
            draft.tags.append(known ?? name)
        }
        newTag = ""
        addingTag = false
        draft.message = nil
        return true
    }

    private var groupsPart: some View {
        VStack(alignment: .leading, spacing: 4) {
            Flow(spacing: 4) {
                ForEach(model.library.liveGroups.filter { draft.groups.contains($0.id) }) { group in
                    Pill(text: group.name, colour: Palette.colour(named: group.colour), dot: false) {
                        draft.groups.remove(group.id)
                    }
                }
                Menu {
                    let free = model.library.liveGroups.filter { !draft.groups.contains($0.id) }
                    ForEach(free) { group in
                        Button(group.name) { draft.groups.insert(group.id) }
                    }
                    if !free.isEmpty { Divider() }
                    Button("New group…") { addingGroup = true; focus = .group }
                } label: {
                    Label("Group", systemImage: "plus")
                }
                .menuStyle(.borderlessButton).fixedSize().focusEffectDisabled()
                .foregroundStyle(Palette.groups)
                .accessibilityIdentifier("addGroup")
            }
            if addingGroup {
                HStack(spacing: 6) {
                    TextField("New group name", text: $newGroup).textFieldStyle(.roundedBorder).focused($focus, equals: .group)
                        .onSubmit { commitTypedGroup() }
                    Button("Add") { commitTypedGroup() }.buttonStyle(.borderedProminent).tint(Palette.groups)
                }
            }
        }
    }

    private func commitTypedGroup() {
        let name = newGroup.trimmingCharacters(in: .whitespacesAndNewlines)
        guard addingGroup, !name.isEmpty else { return }
        if let existing = model.library.liveGroups.first(where: { $0.name.lowercased() == name.lowercased() }) {
            draft.groups.insert(existing.id)
        } else {
            let colour = Palette.groupColours[model.library.liveGroups.count % Palette.groupColours.count]
            let group = model.library.addGroup(name: name, colour: colour, symbol: "square.stack.3d.up")
            draft.groups.insert(group.id)
            draft.createdGroups.append(group.id)
        }
        newGroup = ""
        addingGroup = false
    }

    private var linksPart: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(draft.links) { link in
                HStack(spacing: 6) {
                    Image(systemName: LinkLook.symbol(link.kind)).foregroundStyle(Palette.links).frame(width: 16)
                    Text(link.title).lineLimit(1)
                    if (link.kind == .file || link.kind == .folder) && !model.entry(link.target).exists {
                        Text("Not found").font(.caption).foregroundStyle(Palette.remove)
                    }
                    Spacer(minLength: 4)
                    Button("Open") { openLink(link) }.controlSize(.small)
                    Button("Remove") { draft.links.removeAll { $0.id == link.id } }.controlSize(.small).foregroundStyle(Palette.remove)
                }
            }
            Menu {
                Button("A file…") { pickLink(folder: false) }
                Button("A folder…") { pickLink(folder: true) }
                Button("A web page or app link…") { addingLink = true; focus = .link }
            } label: {
                Label("Link", systemImage: "plus")
            }
            .menuStyle(.borderlessButton).fixedSize().focusEffectDisabled()
            .foregroundStyle(Palette.links)
            .accessibilityIdentifier("addLink")
            if addingLink {
                TextField("Address, such as example.com or a PARAGON link", text: $linkAddress).textFieldStyle(.roundedBorder)
                    .focused($focus, equals: .link).accessibilityIdentifier("linkAddress")
                HStack(spacing: 6) {
                    TextField("Name (optional)", text: $linkName).textFieldStyle(.roundedBorder).onSubmit { _ = addTypedLink() }
                    Button("Add") { _ = addTypedLink() }.buttonStyle(.borderedProminent).tint(Palette.links)
                }
                Text("In PARAGON, copy the link of a note or task and paste it here.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func addTypedLink() -> Bool {
        guard let link = Rules.link(fromTyped: linkAddress, title: linkName) else {
            draft.message = "That is not an address. Type something like example.com, or paste a link."
            return false
        }
        draft.links.append(link)
        linkAddress = ""; linkName = ""; addingLink = false
        draft.message = nil
        return true
    }

    private func pickLink(folder: Bool) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = !folder
        panel.canChooseDirectories = folder
        panel.allowsMultipleSelection = false
        panel.directoryURL = model.url(Rules.parent(of: draft.paths[0]))
        panel.prompt = "Link"
        panel.message = folder ? "Choose a folder in iCloud Drive to link to." : "Choose a file in iCloud Drive to link to."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let path = model.path(of: url), !path.isEmpty else {
            draft.message = "That is not in iCloud Drive, so it cannot be linked."
            return
        }
        if path == draft.paths[0] { draft.message = "A file cannot link to itself."; return }
        if draft.links.contains(where: { $0.kind != .web && $0.kind != .app && $0.target == path }) { return }
        draft.links.append(FileLink(kind: folder ? .folder : .file, target: path, title: (path as NSString).lastPathComponent))
        draft.message = nil
    }

    private func openLink(_ link: FileLink) {
        if let problem = LinkLook.open(link, model: model) { draft.message = problem } else { draft.message = nil }
    }

    private var notePart: some View {
        TextEditor(text: $draft.note)
            .font(.body)
            .focused($focus, equals: .note)
            .frame(minHeight: 54, maxHeight: 120)
            .scrollContentBackground(.hidden)
            .padding(4)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .textBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
            .accessibilityIdentifier("noteField")
    }
}

func placeWords(_ folder: String) -> String {
    folder.isEmpty ? "iCloud Drive" : "iCloud Drive › " + folder.replacingOccurrences(of: "/", with: " › ")
}

enum LinkLook {
    static func symbol(_ kind: FileLink.Kind) -> String {
        switch kind {
        case .file: return "doc"
        case .folder: return "folder"
        case .web: return "globe"
        case .app: return "arrow.up.forward.app"
        }
    }

    /// Opens what a link points to. Returns why it could not, or nil.
    @MainActor
    static func open(_ link: FileLink, model: AppModel) -> String? {
        switch link.kind {
        case .file, .folder:
            let url = model.url(link.target)
            guard FileManager.default.fileExists(atPath: url.path) else {
                return "\(link.title) was not found. It may have been moved or removed outside the app."
            }
            if link.kind == .folder { NSWorkspace.shared.activateFileViewerSelecting([url]); return nil }
            return NSWorkspace.shared.open(url) ? nil : "The Mac could not open \(link.title)."
        case .web, .app:
            guard let url = URL(string: link.target) else { return "This address cannot be opened." }
            if link.kind == .app, NSWorkspace.shared.urlForApplication(toOpen: url) == nil {
                return "No app on this Mac opens this kind of link."
            }
            return NSWorkspace.shared.open(url) ? nil : "The Mac could not open this link."
        }
    }
}

/// A small rounded label: a tag (with the dot of its Finder colour) or a group. With `remove`, a small cross takes it off.
struct Pill: View {
    let text: String
    let colour: Color
    let dot: Bool
    var remove: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 4) {
            if dot { Circle().fill(colour).frame(width: 7, height: 7) }
            Text(text).font(.caption).lineLimit(1)
            if let remove {
                Button(action: remove) {
                    Image(systemName: "xmark").font(.system(size: 8, weight: .bold))
                }
                .buttonStyle(.plain)
                .focusable(false)
                .help("Take off")
                .accessibilityLabel("Take off \(text)")
            }
        }
        .padding(.horizontal, 7).padding(.vertical, 2)
        .foregroundStyle(dot ? Color.primary : colour)
        .background(Capsule().fill(colour.opacity(dot ? 0.16 : 0.15)))
    }
}

/// Lays its children out in rows, like words in a line.
struct Flow: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 400
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, width), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// File icons, kept so a long list stays quick.
@MainActor
enum Icons {
    private static var byType: [String: NSImage] = [:]

    static func icon(for entry: Entry, model: AppModel) -> NSImage {
        let key = entry.isFolder ? "/folder" : (entry.path as NSString).pathExtension.lowercased()
        if let image = byType[key] { return image }
        let image: NSImage
        if entry.exists {
            image = NSWorkspace.shared.icon(forFile: model.url(entry.path).path)
        } else {
            image = NSWorkspace.shared.icon(for: .data)
        }
        if entry.exists { byType[key] = image }
        return image
    }
}
