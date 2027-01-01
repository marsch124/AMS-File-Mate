import SwiftUI
import FileMateCore

// 0.8.1 — every long list is picked from with search on top: File Mate's own PickList where several are put on,
// SearchPick where one thing is chosen.

/// The two lists a file's right-click opens, and "Join into…" of a group.
struct FilePickSheet09: View {
    enum What { case tags([String]), groups([String]) }
    @EnvironmentObject var model: AppModel
    let what: What
    @State private var ticked = 0

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            switch what {
            case .tags(let paths): tags(paths)
            case .groups(let paths): groups(paths)
            }
            Button { Tags05State.shared.sheet = nil } label: { HStack { Text("Done"); KeyHint(key: "esc") } }
                .keyboardShortcut(.cancelAction).buttonStyle(.borderedProminent).tint(colour)
                .accessibilityIdentifier("pickDone").padding([.horizontal, .bottom], 10)
        }
        .frame(width: 280)
    }

    private var colour: Color { if case .tags = what { return Palette.tags }; return Palette.groups }

    private func tags(_ paths: [String]) -> some View {
        let all: (String) -> Bool = { name in paths.allSatisfy { p in model.tags(of: p).contains { $0.name == name } } }
        return PickList(title: "Tags", colour: Palette.tags, prompt: "Find or make a tag",
                        items: model.offeredTags.map { PickList.Item(id: $0.name, name: $0.name, colour: Palette.tag(name: $0.name, colour: $0.colour), hollow: $0.colour == .none) },
                        isOn: all,
                        toggle: { name in FileActions.toggle(tag: name, on: paths, off: all(name), model: model); ticked += 1 },
                        make: { typed in
                            let name = typed.trimmingCharacters(in: .whitespacesAndNewlines)
                            if let why = FileTags.nameProblem(name) { return why }
                            let known = model.offeredTags.first { $0.name.lowercased() == name.lowercased() }?.name ?? name
                            if !all(known) { FileActions.toggle(tag: known, on: paths, off: false, model: model); ticked += 1 }
                            return nil
                        },
                        makeWords: "New tag")
    }

    private func groups(_ paths: [String]) -> some View {
        let all: (UUID) -> Bool = { id in paths.allSatisfy { p in model.library.groups(ofPath: p).contains { $0.id == id } } }
        let flip: (UUID) -> Void = { id in model.setMember(paths, of: id, member: !all(id)); model.tick += 1; ticked += 1 }
        return PickList(title: "Groups", colour: Palette.groups, prompt: "Find a group",
                        items: model.library.activeGroups.map { PickList.Item(id: $0.id.uuidString, name: model.library.trail(of: $0.id).map(\.name).joined(separator: " › "), colour: Palette.colour(named: $0.colour), hollow: false, symbol: $0.symbol) },
                        isOn: { UUID(uuidString: $0).map(all) ?? false },
                        toggle: { if let id = UUID(uuidString: $0) { flip(id) } },
                        // A new group has a colour, a picture and more: it opens the group editor, as before.
                        make: { typed in
                            var edit = GroupEdit(addPaths: paths)
                            edit.name = typed.trimmingCharacters(in: .whitespacesAndNewlines)
                            Tags05State.shared.afterSheet = { model.groupEdit = edit }
                            Tags05State.shared.sheet = nil
                            return nil
                        },
                        makeWords: "New group")
    }
}

/// "Join into…": the other group is picked here; the question follows when this has closed.
struct JoinPickSheet09: View {
    @EnvironmentObject var model: AppModel
    let from: UUID

    var body: some View {
        let others = model.library.activeGroups.filter { g in g.id != from && !model.library.trail(of: g.id).contains { $0.id == from } }
        SearchPickList(items: others.map { PickItem(id: $0.id, name: model.library.trail(of: $0.id).map(\.name).joined(separator: " › "), symbol: $0.symbol) },
                       chosen: [], tint: Palette.groups, key: "joinPick",
                       pick: { into in
                           Tags05State.shared.afterSheet = { Groups05State.shared.join = JoinRequest05(from: from, into: into) }
                           Tags05State.shared.sheet = nil
                       },
                       close: { Tags05State.shared.sheet = nil })
    }
}

extension AppModel {
    /// Every Finder tag as a line of a list.
    var tagItems09: [PickItem<String>] { allTags.map { PickItem(id: $0.name, name: $0.name, symbol: "tag") } }

    /// "At the top" and the other tags, for "Inside".
    func parentTagItems09(_ others: [String], current: String) -> [PickItem<String>] {
        [PickItem(id: "", name: "At the top", pinned: true)] + Picks.keeping(current, in: others).map { PickItem(id: $0, name: $0, symbol: "tag") }
    }

    /// The groups for a single choice; the chosen one stays in the list when it is not an active one any more.
    func groupItems09(_ groups: [FileGroup], current: UUID?, none: String) -> [PickItem<UUID?>] {
        var shown = groups
        if let current, !shown.contains(where: { $0.id == current }), let g = library.liveGroups.first(where: { $0.id == current }) { shown.append(g) }
        return [PickItem(id: UUID?.none, name: none, pinned: true)]
            + shown.map { PickItem(id: UUID?.some($0.id), name: library.trail(of: $0.id).map(\.name).joined(separator: " › "), symbol: $0.symbol) }
    }
}
