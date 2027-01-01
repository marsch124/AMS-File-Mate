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
    let initialLinks: [FileLink]
    @Published var tags: [String]
    @Published var groups: Set<UUID>
    @Published var links: [FileLink]
    @Published var note: String
    @Published var message: String?
    /// 0.3: the due date of one file.
    @Published var due: Date?
    /// 0.4: whether the due date comes back.
    @Published var repeats: Repeat = .never
    /// 0.5: a reminder this many days before the due date too.
    @Published var remindDays = 0
    let initialNote: String
    /// 0.8: what the file's record held when Details opened; Save writes only what differs from it.
    var start: DetailsFields
    /// Why the last Save wrote nothing at all; nil when it wrote.
    var notSaved: String?
    /// Groups made in this window; they go again on Cancel. 0.8: the groups themselves, so they survive the library arriving.
    var createdGroups: [FileGroup] = []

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
        initialLinks = record?.links ?? []
        links = initialLinks
        note = record?.note ?? ""
        initialNote = record?.note ?? ""
        start = DetailsFields(record)
        due = record?.due
        repeats = record?.repeats ?? .never
        remindDays = record?.remindDaysBefore ?? 0
    }

    /// Cancel: a group made here and not saved goes again.
    func cancel(in model: AppModel) {
        model.library.groups.removeAll { g in createdGroups.contains { $0.id == g.id } }
        createdGroups = []
    }

    /// Writes everything. Says false when a tag could not be set (the reason is shown by the app).
    func save(to model: AppModel) -> Bool {
        // 0.8: first what came meanwhile (another Mac, or the library itself when it was not here yet). A group made here stays.
        model.pickUpLibrary()
        for g in createdGroups where !model.library.groups.contains(where: { $0.id == g.id }) { model.library.groups.append(g) }
        // The library cannot be written: nothing is (no tags and no Finder comment either), and Details stays open with what he typed.
        notSaved = !model.store.readOnly ? nil
            : model.libraryTooNew ? "Not saved: update File Mate on this Mac."
            : "Not saved yet: your groups and notes are still coming from iCloud. Press Save again in a moment."
        if notSaved != nil { return false }
        model.keepUndo(model.startUndo(single ? "Details" : "Details of \(paths.count) files", tagPaths: paths))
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
            model.library.saveDetails(from: start, to: DetailsFields(note: note, links: links, due: due, repeats: repeats, remindDays: remindDays), path: paths[0])
            let written = model.library.record(forPath: paths[0])?.note ?? ""
            model.writeFinderComment(paths[0], note: written, oldNote: start.note)
        }
        for p in paths {
            model.library.touch(path: p)
            model.remember(p)
        }
        // The latest used, for the one-click chips.
        model.logDetails05(self, added: added, removed: removed)
        Recents.shared.used(tags: added, groups: Array(groups.subtracting(initialGroups)),
                            links: links.filter { l in !initialLinks.contains { $0.kind == l.kind && $0.target == l.target } }.reversed())
        Tags05.logDetails(model, paths: paths, added: added, removed: removed)
        model.save()
        model.tick += 1
        Reminders.shared.planAll(model)
        return ok
    }
}

/// Tags, groups, links and note of the chosen files, with Cancel and Save.
/// Shown as a sheet in the main window and in the small panel the Finder key opens.
struct DetailsView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var draft: DetailsDraft
    @ObservedObject private var recents = Recents.shared
    let close: () -> Void

    @State private var pickingTag = false
    @State private var pickingGroup = false
    @State private var pickingTemplate = false
    @State private var addingLink = false
    @State private var linkAddress = ""
    @State private var linkName = ""
    @State private var justAdded: UUID?
    @FocusState private var focus: Field?
    enum Field { case link, note }
    /// + Tag, + Group or Template is open: Cancel and Save wait, esc closes the list.
    private var listOpen: Bool { pickingTag || pickingGroup || pickingTemplate }
    private func closeLists() { pickingTag = false; pickingGroup = false; pickingTemplate = false }

    var body: some View {
        let maxParts = max(200, ((NSScreen.main?.visibleFrame.height ?? 800) - 2 * PanelFrame<EmptyView>.margin - 16) - 150)
        VStack(alignment: .leading, spacing: 10) {
            header
            // The parts scroll when the screen is too short; the header and the buttons always stay in sight.
            ScrollView(.vertical) {
                parts
                    .fixedSize(horizontal: false, vertical: true)
                    .background(GeometryReader { g in Color.clear.preference(key: PartsHeight.self, value: g.size.height) })
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: partsHeight == 0 ? nil : min(partsHeight, maxParts))
            .onPreferenceChange(PartsHeight.self) { h in if abs(h - partsHeight) > 0.5 { partsHeight = h } }
            if let message = draft.message {
                Text(message).font(.callout).foregroundStyle(Palette.remove).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("detailsMessage")
            }
            HStack(spacing: 8) {
                Button(action: { if listOpen { closeLists() } else { draft.cancel(in: model); close() } }) {
                    HStack { Text("Cancel"); KeyHint(key: "esc") }.frame(maxWidth: .infinity)
                }
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("detailsCancel")
                Button(action: { if !listOpen { save() } }) {
                    HStack { Text("Save"); KeyHint(key: "⌘↩") }.frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(Palette.groups)
                .keyboardShortcut(.return, modifiers: .command)
                .accessibilityIdentifier("detailsSave")
            }
            .controlSize(.large)
        }
        .padding(14)
        .background(
            // ⌘N: write in the note.
            Button("") { if draft.single { focus = .note } }.keyboardShortcut("n", modifiers: .command).opacity(0).accessibilityHidden(true)
        )
        .accessibilityIdentifier("detailsView")
    }

    private func save() {
        if addingLink, !linkAddress.trimmingCharacters(in: .whitespaces).isEmpty, !addTypedLink() { return }
        let saved = draft.save(to: model)
        // Groups made here are kept once saved; when nothing was written, Cancel still takes them away.
        if draft.notSaved == nil { draft.createdGroups = [] }
        if saved { close() }
        else { draft.message = draft.notSaved ?? "Some tags could not be set. The rest is saved." }
    }

    // MARK: Parts

    @State private var partsHeight: CGFloat = 0

    private var parts: some View {
        VStack(alignment: .leading, spacing: 10) {
            row("tag.fill", Palette.tags, "Tags") { tagsPart }
            row("square.stack.3d.up.fill", Palette.groups, "Groups") { groupsPart }
            let sets = model.library.liveTagSets
            if !sets.isEmpty {
                row("tag.circle.fill", Palette.tagSets, "Tag sets") {
                    Flow(spacing: 4) {
                        ForEach(sets) { set in
                            let on = set.tags.allSatisfy { t in draft.tags.contains { $0.lowercased() == t.lowercased() } }
                                && (set.group.map { draft.groups.contains($0) } ?? true)
                            TagSetChip(set: set, on: on) {
                                for t in set.tags where !draft.tags.contains(where: { $0.lowercased() == t.lowercased() }) {
                                    draft.tags.append(model.allTags.first { $0.name.lowercased() == t.lowercased() }?.name ?? t)
                                }
                                if let g = set.group, model.library.activeGroups.contains(where: { $0.id == g }) { draft.groups.insert(g) }
                            }
                        }
                    }
                }
            }
            if draft.single {
                row("link", Palette.links, "Links") { linksPart }
                row("note.text", Palette.notes, "Note", key: "⌘N") { notePart }
                row("calendar.badge.clock", Palette.due, "Due") {
                    VStack(alignment: .leading, spacing: 4) {
                        DueRow(due: $draft.due)
                        if draft.due != nil {
                            HStack(spacing: 6) {
                                RepeatPicker(repeats: $draft.repeats)
                                EarlyReminderPicker05(days: $draft.remindDays)
                                if model.library.record(forPath: draft.paths[0])?.due != nil {
                                    DoneButton(repeats: model.library.record(forPath: draft.paths[0])?.repeats ?? .never) {
                                        model.markDone(path: draft.paths[0])
                                        let r = model.library.record(forPath: draft.paths[0])
                                        draft.due = r?.due; draft.repeats = r?.repeats ?? .never; draft.remindDays = r?.remindDaysBefore ?? 0
                                        let now = DetailsFields(r)
                                        draft.start.due = now.due; draft.start.repeats = now.repeats; draft.start.remindDays = now.remindDays
                                    }
                                }
                            }
                        }
                    }
                }
                row("square.and.arrow.up", Palette.paragon, "Send") {
                    HStack(spacing: 6) {
                        Button { model.paragonTask(draft.paths[0]) } label: { chip("PARAGON task", "text.badge.plus", Palette.paragon, key: "⇧⌘P") }
                            .buttonStyle(.plain).focusable(false)
                            .keyboardShortcut("p", modifiers: [.command, .shift])
                            .help("Puts a task in PARAGON's Inbox with a link back to this file.")
                            .accessibilityIdentifier("paragonTask")
                        Button { model.copyLink(draft.paths[0]) } label: { chip("Copy link", "link", Palette.links, key: "⇧⌘C") }
                            .buttonStyle(.plain).focusable(false)
                            .keyboardShortcut("c", modifiers: [.command, .shift])
                            .help("A link that opens this file in File Mate. Paste it anywhere.")
                    }
                }
            } else {
                Text("A tag or group you add goes on all \(draft.paths.count) files. Links and notes are for one file at a time.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            if draft.single {
                Thumb(entry: model.entry(draft.paths[0]), size: 48)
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

    private func row<Content: View>(_ symbol: String, _ colour: Color, _ title: String, key: String? = nil,
                                    @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: 8) {
            ColourSquare(symbol: symbol, colour: colour, size: 26)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(colour)
                    if let key { KeyHint(key: key).foregroundStyle(.secondary) }
                }
                content()
            }
            Spacer(minLength: 0)
        }
    }

    /// A small capsule button with a symbol, words and its key in grey.
    private func chip(_ title: String, _ symbol: String, _ colour: Color, key: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: symbol)
            Text(title)
            KeyHint(key: key).foregroundStyle(.secondary)
        }
        .font(.callout)
        .foregroundStyle(colour)
        .padding(.horizontal, 7).padding(.vertical, 2)
        .background(Capsule().fill(colour.opacity(0.12)))
        .contentShape(Capsule())
    }

    /// "+ Tag ⌘T": a small button in the part's colour with its key in grey.
    private func addButton(_ title: String, _ colour: Color, key: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: "plus").fontWeight(.semibold)
            Text(title)
            KeyHint(key: key).foregroundStyle(.secondary)
        }
        .font(.callout)
        .foregroundStyle(colour)
        .padding(.horizontal, 7).padding(.vertical, 2)
        .background(Capsule().stroke(colour.opacity(0.5)))
        .contentShape(Capsule())
    }

    /// The latest used, as one-click chips: "Last used" and up to five, each with its key.
    private func lastUsed<Item>(_ items: [Item], modifiers: EventModifiers, keyWords: String,
                                name: @escaping (Item) -> String, colour: @escaping (Item) -> Color, hollow: @escaping (Item) -> Bool,
                                isOn: @escaping (Item) -> Bool, toggle: @escaping (Item) -> Void, id: String) -> some View {
        Flow(spacing: 4) {
            Text("Last used").font(.caption).foregroundStyle(.secondary).padding(.vertical, 3)
            ForEach(Array(items.prefix(Recents.limit).enumerated()), id: \.offset) { i, item in
                let on = isOn(item)
                let c = colour(item)
                Button { toggle(item) } label: {
                    HStack(spacing: 4) {
                        Image(systemName: on ? "checkmark" : "plus").font(.system(size: 9, weight: .bold))
                        Text(name(item)).font(.caption).lineLimit(1)
                        KeyHint(key: keyWords + "\(i + 1)").foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .foregroundStyle(on ? Color.primary : c)
                    .background(Capsule().fill(c.opacity(on ? 0.28 : 0.0)))
                    .overlay(Capsule().stroke(c.opacity(on ? 0.0 : 0.6), style: StrokeStyle(lineWidth: 1, dash: hollow(item) ? [3, 2] : [])))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .focusable(false)
                .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: modifiers)
                .help(on ? "On this file. Click to take it off." : "Click to add it.")
                .accessibilityIdentifier("\(id)-\(i + 1)")
            }
        }
    }

    private var tagsPart: some View {
        VStack(alignment: .leading, spacing: 4) {
            Flow(spacing: 4) {
                ForEach(draft.tags, id: \.self) { name in
                    Pill.tag(name, model.tagColours[name] ?? .none) {
                        draft.tags.removeAll { $0 == name }
                    }
                }
                Button { pickingTag = true } label: { addButton("Tag", Palette.tags, key: "⌘T") }
                    .buttonStyle(.plain).focusable(false)
                    .keyboardShortcut("t", modifiers: .command)
                    .accessibilityIdentifier("addTag")
                    .popover(isPresented: $pickingTag, arrowEdge: .bottom) {
                        PickList(title: "Tags", colour: Palette.tags, prompt: "Find or make a tag",
                                 items: model.offeredTags.map { PickList.Item(id: $0.name, name: $0.name, colour: Palette.tag(name: $0.name, colour: $0.colour), hollow: $0.colour == .none) },
                                 isOn: { id in draft.tags.contains { $0.lowercased() == id.lowercased() } },
                                 toggle: toggleTag,
                                 make: makeTag,
                                 makeWords: "New tag")
                        .environmentObject(model)
                    }
            }
            if draft.single {
                let folder = Rules.parent(of: draft.paths[0])
                let inFolder = model.tagIndex.reduce(into: [String: Int]()) { out, item in
                    let n = item.value.filter { $0 != draft.paths[0] && Rules.parent(of: $0) == folder }.count
                    if n > 0 { out[item.key] = n }
                }
                let ideas = TagWork.suggestions(forPath: draft.paths[0], known: model.allTags.map(\.name), tagsInFolder: inFolder, has: draft.tags)
                if !ideas.isEmpty {
                    Flow(spacing: 4) {
                        Text("Suggested").font(.caption).foregroundStyle(.secondary).padding(.vertical, 3)
                        ForEach(ideas, id: \.self) { name in
                            let c = Palette.tag(name: name, colour: model.tagColours[name] ?? .none)
                            Button { toggleTag(name) } label: {
                                HStack(spacing: 3) { Image(systemName: "plus").font(.system(size: 9, weight: .bold)); Text(name).font(.caption) }
                                    .padding(.horizontal, 7).padding(.vertical, 3).foregroundStyle(c)
                                    .overlay(Capsule().stroke(c.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [2, 2])))
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain).focusable(false)
                            .help("Suggested from the file's name and folder. Click to add it.")
                            .accessibilityIdentifier("suggestTag-\(name)")
                        }
                    }
                }
            }
            Tags05DetailsChips(tags: $draft.tags)
            let recent = recents.tags
            if !recent.isEmpty {
                lastUsed(recent, modifiers: [.command, .option], keyWords: "⌥⌘",
                         name: { $0 },
                         colour: { Palette.tag(name: $0, colour: model.tagColours[$0] ?? .none) },
                         hollow: { (model.tagColours[$0] ?? TagColour.none) == .none },
                         isOn: { t in draft.tags.contains { $0.lowercased() == t.lowercased() } },
                         toggle: toggleTag, id: "recentTag")
            }
        }
    }

    private func toggleTag(_ name: String) {
        if let i = draft.tags.firstIndex(where: { $0.lowercased() == name.lowercased() }) { draft.tags.remove(at: i) } else { draft.tags.append(name) }
    }

    /// A typed tag: an existing one with that name, else a new one. Says why not, or nil.
    private func makeTag(_ typed: String) -> String? {
        let name = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if let problem = FileTags.nameProblem(name) { return problem }
        let known = model.offeredTags.first { $0.name.lowercased() == name.lowercased() }?.name
        if !draft.tags.contains(where: { $0.lowercased() == name.lowercased() }) { draft.tags.append(known ?? name) }
        draft.message = nil
        return nil
    }

    private var groupsPart: some View {
        VStack(alignment: .leading, spacing: 4) {
            Flow(spacing: 4) {
                ForEach(model.library.liveGroups.filter { draft.groups.contains($0.id) }) { group in
                    Pill(text: group.name, colour: Palette.colour(named: group.colour), dot: false) {
                        draft.groups.remove(group.id)
                    }
                }
                Button { pickingGroup = true } label: { addButton("Group", Palette.groups, key: "⌘G") }
                    .buttonStyle(.plain).focusable(false)
                    .keyboardShortcut("g", modifiers: .command)
                    .accessibilityIdentifier("addGroup")
                    .popover(isPresented: $pickingGroup, arrowEdge: .bottom) {
                        PickList(title: "Groups", colour: Palette.groups, prompt: "Find or make a group",
                                 items: model.library.activeGroups.map { PickList.Item(id: $0.id.uuidString, name: model.library.trail(of: $0.id).map(\.name).joined(separator: " › "), colour: Palette.colour(named: $0.colour), hollow: false, symbol: $0.symbol) },
                                 isOn: { id in UUID(uuidString: id).map(draft.groups.contains) ?? false },
                                 toggle: { id in if let u = UUID(uuidString: id) { toggleGroup(u) } },
                                 make: makeGroup,
                                 makeWords: "New group")
                        .environmentObject(model)
                    }
            }
            let recent = recents.groups.compactMap { id in model.library.liveGroups.first { $0.id == id } }
            if !recent.isEmpty {
                lastUsed(recent, modifiers: [.command, .control], keyWords: "⌃⌘",
                         name: { $0.name }, colour: { Palette.colour(named: $0.colour) }, hollow: { _ in false },
                         isOn: { draft.groups.contains($0.id) }, toggle: { toggleGroup($0.id) }, id: "recentGroup")
            }
        }
    }

    private func toggleGroup(_ id: UUID) {
        if draft.groups.contains(id) { draft.groups.remove(id) } else { draft.groups.insert(id) }
    }

    private func makeGroup(_ typed: String) -> String? {
        let name = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { return "Type a name for the group." }
        if let existing = model.library.liveGroups.first(where: { $0.name.lowercased() == name.lowercased() }) {
            draft.groups.insert(existing.id)
        } else {
            let colour = Palette.groupColours[model.library.liveGroups.count % Palette.groupColours.count]
            let group = model.library.addGroup(name: name, colour: colour, symbol: "square.stack.3d.up")
            draft.groups.insert(group.id)
            draft.createdGroups.append(group)
        }
        return nil
    }

    private var linksPart: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !addingLink {
                HStack(spacing: 6) {
                    Button { addingLink = true; focus = .link } label: { addButton("Link", Palette.links, key: "⌘L") }
                        .buttonStyle(.plain).focusable(false)
                        .keyboardShortcut("l", modifiers: .command)
                        .accessibilityIdentifier("addLink")
                    PersonLinkButton05 { addLink($0) }   // 0.5: a person from Contacts
                }
            } else {
                linkForm
            }
            let recent = recents.links.filter { !($0.kind == .file && $0.target == draft.paths[0]) }
            if !recent.isEmpty {
                lastUsed(recent, modifiers: [.command, .control, .option], keyWords: "⌃⌥⌘",
                         name: { $0.title }, colour: { _ in Palette.links }, hollow: { _ in false },
                         isOn: { l in draft.links.contains { $0.kind == l.kind && $0.target == l.target } },
                         toggle: { l in
                             if let i = draft.links.firstIndex(where: { $0.kind == l.kind && $0.target == l.target }) {
                                 draft.links.remove(at: i)
                             } else {
                                 let copy = FileLink(kind: l.kind, target: l.target, title: l.title)
                                 draft.links.insert(copy, at: 0)
                                 flash(copy.id)
                             }
                         }, id: "recentLink")
            }
            ForEach(Array(draft.links.enumerated()), id: \.element.id) { i, link in
                HStack(spacing: 6) {
                    Image(systemName: LinkLook.symbol(link.kind)).foregroundStyle(Palette.links).frame(width: 16)
                    Text(link.title).lineLimit(1)
                    if (link.kind == .file || link.kind == .folder) && !model.entry(link.target).exists {
                        Text("Not found").font(.caption).foregroundStyle(Palette.remove)
                    }
                    Spacer(minLength: 4)
                    Button { openLink(link) } label: {
                        HStack(spacing: 3) { Image(systemName: "arrow.up.forward"); Text("Open"); if i < 5 { KeyHint(key: "⇧⌥⌘\(i + 1)") } }
                    }
                    .buttonStyle(.borderedProminent).tint(Palette.open).controlSize(.small).focusEffectDisabled()
                    .keyboardShortcut(i < 5 ? KeyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: [.command, .shift, .option]) : nil)
                    .accessibilityIdentifier("linkOpen")
                    Button { draft.links.removeAll { $0.id == link.id } } label: {
                        HStack(spacing: 3) { Text("Remove"); if i < 5 { KeyHint(key: "⌃⇧⌥⌘\(i + 1)") } }
                    }
                    .controlSize(.small).foregroundStyle(Palette.remove)
                    .keyboardShortcut(i < 5 ? KeyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: [.command, .shift, .option, .control]) : nil)
                    .accessibilityIdentifier("linkRemove")
                }
                .padding(.horizontal, 4).padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 6).fill(Palette.links.opacity(justAdded == link.id ? 0.18 : 0)))
            }
            let from = model.library.linkedFrom(draft.paths[0])
            if !from.isEmpty {
                Text("Linked from").font(.caption.weight(.semibold)).foregroundStyle(Palette.links).padding(.top, 2)
                ForEach(from) { other in
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.uturn.left").foregroundStyle(Palette.links).frame(width: 16)
                            .help("This file links here").accessibilityLabel("Links here")
                        Text(other.name).lineLimit(1)
                        Spacer(minLength: 4)
                        Button {
                            if let problem = LinkLook.open(FileLink(kind: .file, target: other.path, title: other.name), model: model) { draft.message = problem }
                        } label: { Label("Open", systemImage: "arrow.up.forward").labelStyle(.titleAndIcon) }
                        .buttonStyle(.borderedProminent).tint(Palette.open).controlSize(.small).focusEffectDisabled()
                    }
                    .padding(.horizontal, 4)
                    .accessibilityIdentifier("linkedFrom-\(other.name)")
                }
            }
        }
    }

    /// The boxes for a new link, right below where "+ Link" was. The new link shows just below them.
    private var linkForm: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("New link").font(.caption.weight(.semibold)).foregroundStyle(Palette.links)
            HStack(spacing: 6) {
                Text("Address").font(.callout).frame(width: 62, alignment: .trailing)
                TextField("example.com, or paste a PARAGON link", text: $linkAddress).textFieldStyle(.seen)
                    .focused($focus, equals: .link).onSubmit { _ = addTypedLink() }
                    .accessibilityIdentifier("linkAddress")
            }
            HStack(spacing: 6) {
                Text("Name").font(.callout).frame(width: 62, alignment: .trailing)
                TextField("Optional, such as Maker's page", text: $linkName).textFieldStyle(.seen)
                    .onSubmit { _ = addTypedLink() }
                    .accessibilityIdentifier("linkName")
            }
            HStack(spacing: 6) {
                Text("Or").font(.callout).foregroundStyle(.secondary).frame(width: 62, alignment: .trailing)
                Button { pickLink(folder: false) } label: { Label("A file…", systemImage: "doc") }.controlSize(.small)
                Button { pickLink(folder: true) } label: { Label("A folder…", systemImage: "folder") }.controlSize(.small)
                Button { fromSafari() } label: { KeyLabel(title: "Safari page", symbol: "safari", key: "⌥⌘S") }.controlSize(.small)
                    .keyboardShortcut("s", modifiers: [.command, .option]).accessibilityIdentifier("linkSafari")
                Button { fromMail() } label: { Label("A mail", systemImage: "envelope") }.controlSize(.small)
                    .help("Adds a mail link you copied (from Mail Companion or Mail).").accessibilityIdentifier("linkMail")
                Spacer(minLength: 4)
                Button("Cancel") { addingLink = false; linkAddress = ""; linkName = "" }.controlSize(.small)
                Button { _ = addTypedLink() } label: { HStack(spacing: 3) { Text("Add"); KeyHint(key: "↩") } }
                    .buttonStyle(.borderedProminent).tint(Palette.links).controlSize(.small)
                    .disabled(linkAddress.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("linkAdd")
            }
            Text("Safari page: the page open in Safari, in one click. In PARAGON, copy the link of a note or task and paste it as the address.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(7)
        .background(RoundedRectangle(cornerRadius: 8).fill(Palette.links.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Palette.links.opacity(0.35)))
    }

    private func fromSafari() {
        let got = model.safariLink()
        guard let link = got.link else { draft.message = got.problem; return }
        addLink(link)
    }

    private func fromMail() {
        guard let text = NSPasteboard.general.string(forType: .string), let link = AppLinks.mailLink(from: text) else {
            draft.message = "First copy a mail's link: in PARAGON, right-click \"Open the mail\" on a task from Mail Companion and choose Copy Link. Then press A mail again."
            return
        }
        addLink(link)
    }

    private func addLink(_ link: FileLink) {
        if draft.links.contains(where: { $0.kind == link.kind && $0.target == link.target }) { draft.message = "This link is already there."; return }
        draft.links.insert(link, at: 0)
        linkAddress = ""; linkName = ""; addingLink = false
        draft.message = nil
        flash(link.id)
    }

    private func flash(_ id: UUID) {
        withAnimation { justAdded = id }
        Task { try? await Task.sleep(nanoseconds: 2_000_000_000); withAnimation { if justAdded == id { justAdded = nil } } }
    }

    private func addTypedLink() -> Bool {
        guard let link = Rules.link(fromTyped: linkAddress, title: linkName) else {
            draft.message = "That is not an address. Type something like example.com, or paste a link."
            return false
        }
        draft.links.insert(link, at: 0)
        linkAddress = ""; linkName = ""; addingLink = false
        draft.message = nil
        flash(link.id)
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
        let link = FileLink(kind: folder ? .folder : .file, target: path, title: (path as NSString).lastPathComponent)
        draft.links.insert(link, at: 0)
        addingLink = false; linkAddress = ""; linkName = ""
        draft.message = nil
        flash(link.id)
    }

    private func openLink(_ link: FileLink) {
        if let problem = LinkLook.open(link, model: model) { draft.message = problem } else { draft.message = nil }
    }

    private var notePart: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextEditor(text: $draft.note)
                .font(.body)
                .focused($focus, equals: .note)
                .frame(height: 72)
                .scrollContentBackground(.hidden)
                .padding(4)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
                .accessibilityIdentifier("noteField")
            ChecklistView(note: draft.note, colour: Palette.notes) { line in draft.note = Checklist.toggled(draft.note, line: line) }
            HStack(spacing: 6) {
                Button { draft.note = Checklist.adding(to: draft.note); focus = .note } label: { KeyLabel(title: "Tick box", symbol: "checkmark.square", key: "⌘K") }
                    .keyboardShortcut("k", modifiers: .command).accessibilityIdentifier("addTick")
                Button { dictate() } label: { KeyLabel(title: "Dictate", symbol: "mic.fill", key: "⇧⌘D") }
                    .keyboardShortcut("d", modifiers: [.command, .shift]).accessibilityIdentifier("dictate")
                // 0.4: a ready text (Settings › General › Note templates).
                Button { pickingTemplate = true } label: { Label("Template", systemImage: "doc.text") }
                .fixedSize().accessibilityIdentifier("noteTemplate")
                .searchPick(isPresented: $pickingTemplate, items: model.library.liveTemplates.map { PickItem(id: $0.id, name: $0.name) },
                            tint: Palette.notes, words: PickWords(empty: "No note templates yet."), key: "noteTemplate") { id in
                    if let t = model.library.liveTemplates.first(where: { $0.id == id }) { draft.note = NoteTemplate.inserted(t.text, into: draft.note); focus = .note }
                }
                Spacer(minLength: 0)
            }
            .controlSize(.small)
            Text("↩ new line · ⌘↩ saves · esc cancels." + (UserDefaults.standard.object(forKey: "noteInFinder") as? Bool ?? true ? " The note also goes into Finder's comment (Get Info)." : ""))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Writes in the note by voice: the Mac's own dictation, started in the note box.
    private func dictate() {
        focus = .note
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            NSApp.sendAction(Selector(("startDictation:")), to: nil, from: nil)
        }
    }
}

/// The small window "+ Tag" and "+ Group" open: a box to find by typing, and the list to click.
/// ↩ takes the first one found, or makes a new one with the typed name.
struct PickList: View {
    struct Item: Identifiable { let id: String; let name: String; let colour: Color; let hollow: Bool; var symbol: String? = nil }
    let title: String
    let colour: Color
    let prompt: String
    let items: [Item]
    let isOn: (String) -> Bool
    let toggle: (String) -> Void
    /// Makes (or finds) one by the typed name; returns why it could not, or nil.
    let make: (String) -> String?
    let makeWords: String
    @State private var typed = ""
    @State private var problem: String?
    @State private var refresh = 0
    @FocusState private var focused: Bool

    private var shown: [Item] {
        let names = Picks.filter(items.map(\.name), by: typed)
        return items.filter { names.contains($0.name) }
    }

    var body: some View {
        let list = shown
        let clean = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        let exact = items.contains { $0.name.lowercased() == clean.lowercased() }
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(colour)
                TextField(prompt, text: $typed).textFieldStyle(.plain).focused($focused)
                    .onSubmit(takeTyped)
                    .accessibilityIdentifier("pickSearch")
            }
            .padding(.horizontal, 7).padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.1)))
            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    if !clean.isEmpty && !exact {
                        Button(action: makeTyped) {
                            HStack(spacing: 6) {
                                Image(systemName: "plus").foregroundStyle(colour).frame(width: 14)
                                Text("\(makeWords) \"\(clean)\"")
                                Spacer(minLength: 4)
                                if list.isEmpty { KeyHint(key: "↩").foregroundStyle(.secondary) }
                            }
                            .padding(.horizontal, 6).padding(.vertical, 3).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, item in
                        let on = isOn(item.id)
                        Button { toggle(item.id); refresh += 1 } label: {
                            HStack(spacing: 6) {
                                if let symbol = item.symbol {
                                    Image(systemName: symbol).foregroundStyle(item.colour).frame(width: 14)
                                } else {
                                    TagDot(colour: item.colour, hollow: item.hollow).frame(width: 14)
                                }
                                Text(item.name).lineLimit(1)
                                Spacer(minLength: 4)
                                if i == 0 && !clean.isEmpty { KeyHint(key: "↩").foregroundStyle(.secondary) }
                                if on { Image(systemName: "checkmark").foregroundStyle(colour).fontWeight(.semibold) }
                            }
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 5).fill(on ? colour.opacity(0.14) : .clear))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .id(refresh)
            }
            .frame(height: min(240, CGFloat(max(list.count + (clean.isEmpty || exact ? 0 : 1), 1)) * 24))
            if let problem { Text(problem).font(.caption).foregroundStyle(Palette.remove) }
            Text("Click to put on or take off. ↩ takes the first one, or makes a new one. esc closes.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(width: 280)
        .onAppear { focused = true }
        .accessibilityIdentifier("pickList-\(title)")
    }

    private func takeTyped() {
        let clean = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        if let hit = items.first(where: { $0.name.lowercased() == clean.lowercased() }) ?? shown.first {
            if !isOn(hit.id) { toggle(hit.id) }
            typed = ""; problem = nil; refresh += 1
            return
        }
        makeTyped()
    }

    /// The "New …" line: always the typed name, never one that only has it inside.
    private func makeTyped() {
        let clean = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        if let why = make(clean) { problem = why } else { typed = ""; problem = nil; refresh += 1 }
    }
}

/// The dot of a tag: filled = the tag's colour in Finder; a ring = no colour in Finder, the app picked one by its name.
struct TagDot: View {
    let colour: Color
    let hollow: Bool
    var size: CGFloat = 7
    var body: some View {
        if hollow {
            Circle().strokeBorder(colour, lineWidth: 1.6).frame(width: size + 1, height: size + 1)
        } else {
            Circle().fill(colour).frame(width: size, height: size)
        }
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
        case .person: return "person.crop.circle"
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
        case .person:
            // 0.5: the person's card in Contacts.
            guard let url = URL(string: "addressbook://" + (link.target.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "")) else {
                return "This card cannot be opened."
            }
            return NSWorkspace.shared.open(url) ? nil : "Contacts could not open \(link.title)."
        }
    }
}

/// A small rounded label: a tag (with the dot of its Finder colour) or a group. With `remove`, a small cross takes it off.
struct Pill: View {
    let text: String
    let colour: Color
    let dot: Bool
    var hollow = false
    var remove: (() -> Void)? = nil

    /// A tag's pill: the same colour and dot everywhere in the app.
    static func tag(_ name: String, _ colour: TagColour, remove: (() -> Void)? = nil) -> Pill {
        Pill(text: name, colour: Palette.tag(name: name, colour: colour), dot: true, hollow: colour == .none, remove: remove)
    }

    var body: some View {
        HStack(spacing: 4) {
            if dot { TagDot(colour: colour, hollow: hollow) }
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

struct PartsHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
