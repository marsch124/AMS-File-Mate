import SwiftUI
import AppKit
import FileMateCore

// The screens added in 0.4: the Calendar page, the jump box (⌘K), and the sheets for tagging a whole folder,
// empty folders, files removed in the app, a tag set and a note template; plus small parts used on other pages.

// MARK: - Calendar

/// A month: every due file and group on its day. A repeating one shows on each day it comes back.
struct CalendarPage: View {
    @EnvironmentObject var model: AppModel
    private let cal = Calendar.current

    struct Item: Identifiable {
        let id: String
        let name: String
        let colour: Color
        let symbol: String
        let repeats: Bool
        /// The real due date (not a later return of a repeating one).
        let isNext: Bool
        let open: () -> Void
        /// 0.4.1: marks the due day done (only on the real due date, not on a later return).
        let done: () -> Void
    }

    var body: some View {
        let month = cal.dateInterval(of: .month, for: model.calendarMonth) ?? DateInterval(start: Date(), duration: 86400 * 30)
        let items = itemsByDay(in: month)
        VStack(alignment: .leading, spacing: 6) {
            PageHeading(title: "Calendar", symbol: "calendar", colour: Palette.calendar,
                        subtitle: "Every due file and group on its day. Click one to open it; click its tick to mark it done. A repeating one shows each time it comes back.") {
                Button { step(-1) } label: { KeyLabel(title: "Back", symbol: "chevron.left", key: "⌘[") }
                    .keyboardShortcut("[", modifiers: .command).accessibilityIdentifier("calBack")
                Button { model.calendarMonth = Date() } label: { KeyLabel(title: "Today", key: "⌘T") }
                    .keyboardShortcut("t", modifiers: .command).accessibilityIdentifier("calToday")
                Button { step(1) } label: { KeyLabel(title: "Next", symbol: "chevron.right", key: "⌘]") }
                    .keyboardShortcut("]", modifiers: .command).accessibilityIdentifier("calNext")
            }
            Text(month.start.formatted(.dateTime.month(.wide).year())).font(.title3.weight(.semibold)).foregroundStyle(Palette.calendar)
                .accessibilityIdentifier("calMonth")
            let first = (cal.component(.weekday, from: month.start) - cal.firstWeekday + 7) % 7
            let days = cal.range(of: .day, in: .month, for: month.start)?.count ?? 30
            let cells = first + days
            let rows = Int((Double(cells) / 7).rounded(.up))
            Grid(horizontalSpacing: 3, verticalSpacing: 3) {
                GridRow {
                    ForEach(0..<7, id: \.self) { i in
                        Text(cal.shortWeekdaySymbols[(i + cal.firstWeekday - 1) % 7]).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                    }
                }
                ForEach(0..<rows, id: \.self) { r in
                    GridRow {
                        ForEach(0..<7, id: \.self) { c in
                            let n = r * 7 + c - first + 1
                            if n >= 1 && n <= days, let date = cal.date(byAdding: .day, value: n - 1, to: month.start) {
                                dayCell(n, date: date, items: items[n] ?? [])
                            } else {
                                Color.clear.frame(maxWidth: .infinity, minHeight: 64)
                            }
                        }
                    }
                }
            }
            if items.isEmpty {
                Text("Nothing is due this month. Give a file or a group a due date in its details or the group editor.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .frame(maxHeight: .infinity, alignment: .top)
        .id(model.tick)
        .accessibilityIdentifier("calendarPage")
    }

    private func step(_ months: Int) {
        model.calendarMonth = cal.date(byAdding: .month, value: months, to: model.calendarMonth) ?? model.calendarMonth
    }

    private func dayCell(_ n: Int, date: Date, items: [Item]) -> some View {
        let today = cal.isDateInToday(date)
        return VStack(alignment: .leading, spacing: 2) {
            Text("\(n)").font(.caption.weight(today ? .bold : .regular)).monospacedDigit()
                .foregroundStyle(today ? Color.white : .secondary)
                .padding(.horizontal, 4)
                .background(Capsule().fill(today ? Palette.calendar : .clear))
            ForEach(items.prefix(3)) { item in
                HStack(spacing: 1) {
                    Button(action: item.open) {
                        HStack(spacing: 2) {
                            Image(systemName: item.symbol).font(.system(size: 9))
                            Text(item.name).lineLimit(1)
                            if item.repeats { Image(systemName: "repeat").font(.system(size: 8)) }
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(item.isNext ? "Due on this day. Click to open." : "Comes back on this day (repeating). Click to open.")
                    // 0.4.1: the tick marks the due day done (only on the real due date).
                    if item.isNext {
                        Button(action: item.done) {
                            Image(systemName: "checkmark.circle").font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.due)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).focusable(false)
                        .help(item.repeats ? "Done: the date moves on to the next one." : "Done: the due date goes.")
                        .accessibilityLabel("Done").accessibilityIdentifier("calDone-\(item.name)")
                    }
                }
                .font(.caption2)
                .foregroundStyle(item.colour)
                .opacity(item.isNext ? 1 : 0.65)
                .padding(.horizontal, 3).padding(.vertical, 1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 3).fill(item.colour.opacity(item.isNext ? 0.16 : 0.07)))
            }
            if items.count > 3 { Text("+ \(items.count - 3) more").font(.caption2).foregroundStyle(.secondary) }
            Spacer(minLength: 0)
        }
        .padding(3)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 6).fill(Palette.calendar.opacity(today ? 0.10 : 0.04)))
        .accessibilityIdentifier("calDay-\(n)")
    }

    private func itemsByDay(in month: DateInterval) -> [Int: [Item]] {
        var out: [Int: [Item]] = [:]
        for g in model.library.activeGroups {
            guard let due = g.due else { continue }
            for d in g.repeats.days(from: due, anchor: g.repeatFrom, in: month) {
                out[cal.component(.day, from: d), default: []].append(Item(
                    id: "g\(g.id)\(d)", name: g.name, colour: Palette.colour(named: g.colour), symbol: g.symbol,
                    repeats: g.repeats != .never, isNext: cal.isDate(d, inSameDayAs: due), open: { model.search = ""; model.page = .group(g.id) },
                    done: { model.markDone(group: g.id) }))
            }
        }
        for r in model.library.dueFiles {
            guard let due = r.due else { continue }
            for d in r.repeats.days(from: due, anchor: r.repeatFrom, in: month) {
                out[cal.component(.day, from: d), default: []].append(Item(
                    id: "f\(r.id)\(d)", name: r.name, colour: Palette.due, symbol: "doc",
                    repeats: r.repeats != .never, isNext: cal.isDate(d, inSameDayAs: due), open: { model.detailsPaths = [r.path] },
                    done: { model.markDone(path: r.path) }))
            }
        }
        return out
    }
}

// MARK: - Repeat and Done

/// Once / Every month / Every year, beside a due date.
struct RepeatPicker: View {
    @Binding var repeats: Repeat
    var body: some View {
        Picker("", selection: $repeats) {
            ForEach(Repeat.allCases, id: \.self) { r in Text(r.word).tag(r) }
        }
        .labelsHidden().fixedSize()
        .help("Every month or every year: when it is done, the date moves on to the next one.")
        .accessibilityIdentifier("repeatPicker")
    }
}

/// "Done" on a due file or group: a repeating one moves on to its next date, a single one loses its date.
struct DoneButton: View {
    let repeats: Repeat
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: "checkmark.circle")
                Text("Done")
            }
            .font(.caption).foregroundStyle(Palette.due)
            .padding(.horizontal, 6).padding(.vertical, 1)
            .background(Capsule().stroke(Palette.due.opacity(0.5)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain).focusable(false)
        .help(repeats == .never ? "Done: the due date goes." : "Done: the date moves on to the next one (\(repeats.word.lowercased())).")
        .accessibilityIdentifier("doneButton")
    }
}

/// The repeat mark after a due date.
struct RepeatMark: View {
    var body: some View {
        Image(systemName: "repeat").font(.caption).foregroundStyle(Palette.due)
            .help("Comes back every month or every year").accessibilityLabel("Repeats")
    }
}

// MARK: - Jump box (⌘K)

struct JumpBox: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var recents = Recents.shared
    @State private var typed = ""
    @State private var chosen = 0
    @FocusState private var focused: Bool

    struct Hit: Identifiable {
        let id: String
        let name: String
        let kind: String
        let symbol: String
        let colour: Color
        let go: () -> Void
    }

    private var all: [Hit] {
        var out: [Hit] = []
        let pages: [(String, String, Color, Page)] = [
            ("Start", "square.grid.2x2.fill", Palette.start, .start), ("Folders", "folder.fill", Palette.folders, .folders),
            ("Tags", "tag.fill", Palette.tags, .tags), ("Groups", "square.stack.3d.up.fill", Palette.groups, .groups),
            ("Recent", "clock.fill", Palette.recent, .recent), ("Inbox", "tray.and.arrow.down.fill", Palette.inbox, .inbox),
            ("Calendar", "calendar", Palette.calendar, .calendar), ("Settings", "gearshape.fill", Palette.settings, .settings),
            ("History", "clock.arrow.circlepath", Palette.history, .history), ("People", "person.2.fill", Palette.people, .people)]
        for (name, symbol, colour, page) in pages {
            out.append(Hit(id: "p" + name, name: name, kind: "Page", symbol: symbol, colour: colour) { model.page = page })
        }
        for g in model.library.liveGroups {
            out.append(Hit(id: "g\(g.id)", name: g.name, kind: g.archived ? "Group (archived)" : "Group", symbol: g.symbol,
                           colour: Palette.colour(named: g.colour)) { model.page = .group(g.id) })
        }
        for t in model.allTags {
            out.append(Hit(id: "t" + t.name, name: t.name, kind: "Tag", symbol: t.colour == .none ? "tag" : "tag.fill",
                           colour: Palette.tag(name: t.name, colour: t.colour)) { model.page = .tag(t.name) })
        }
        var folders: [String] = model.library.favouriteFolders + recents.folders
        for r in model.library.files where !r.removed { folders.append(Rules.parent(of: r.path)) }
        var seen = Set<String>()
        for f in folders where !f.isEmpty && seen.insert(f).inserted {
            out.append(Hit(id: "f" + f, name: (f as NSString).lastPathComponent, kind: f.replacingOccurrences(of: "/", with: " › "),
                           symbol: "folder.fill", colour: Palette.folders) { model.folderPath = f; model.page = .folders })
        }
        return out
    }

    private var hits: [Hit] {
        let list = all
        guard !typed.trimmingCharacters(in: .whitespaces).isEmpty else { return Array(list.prefix(8)) }
        let keep = Set(Picks.filter(list.map { $0.name + " " + $0.kind }, by: typed))
        // 0.7: saved web links too (by title, address or note), after the places; ↩ opens one in the browser.
        return Array(list.filter { keep.contains($0.name + " " + $0.kind) }.prefix(30)) + linkHits
    }

    private var linkHits: [Hit] {
        WebLinks.found(model.library.webLinks, typed: typed).map { link in
            Hit(id: "w\(link.id)", name: link.shownTitle, kind: "Web link · " + WebLinks.siteName(link.url) + " · opens in the browser",
                symbol: "link.circle.fill", colour: Palette.webLinks) { model.openWeb(link) }
        }
    }

    var body: some View {
        let list = hits
        VStack(alignment: .leading, spacing: 8) {
            SheetTitle(symbol: "arrow.right.circle.fill", colour: Palette.jump, title: "Go to")
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(Palette.jump)
                TextField("A group, tag, folder, page or web link", text: $typed).textFieldStyle(.plain).focused($focused)
                    .onSubmit { go(list) }
                    .onChange(of: typed) { _, _ in chosen = 0 }
                    .onKeyPress(.downArrow) { chosen = min(chosen + 1, max(list.count - 1, 0)); return .handled }
                    .onKeyPress(.upArrow) { chosen = max(chosen - 1, 0); return .handled }
                    .accessibilityIdentifier("jumpField")
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7).fill(Palette.jump.opacity(0.08)))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Palette.jump.opacity(0.35)))
            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    if list.isEmpty { Text("Nothing has that name.").font(.callout).foregroundStyle(.secondary).padding(6) }
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, hit in
                        Button { chosen = i; go(list) } label: {
                            HStack(spacing: 8) {
                                Image(systemName: hit.symbol).foregroundStyle(hit.colour).frame(width: 18)
                                Text(hit.name).lineLimit(1)
                                Text(hit.kind).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                Spacer(minLength: 4)
                                if i == chosen { KeyHint(key: "↩").foregroundStyle(.secondary) }
                            }
                            .padding(.horizontal, 6).padding(.vertical, 4)
                            .background(RoundedRectangle(cornerRadius: 5).fill(i == chosen ? Palette.jump.opacity(0.15) : .clear))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier(hit.id.hasPrefix("w") ? "jumpLink-\(hit.name)" : "jump-\(hit.name)")
                    }
                }
            }
            .frame(height: 260)
            Text("Type part of a name. ↑ ↓ choose, ↩ goes (a web link opens in your browser), esc closes.").font(.caption).foregroundStyle(.secondary)
            Button { model.jumping = false } label: { HStack { Text("Cancel"); KeyHint(key: "esc") }.frame(maxWidth: .infinity) }
                .keyboardShortcut(.cancelAction).controlSize(.large)
        }
        .padding(14)
        .frame(width: 420)
        .onAppear { focused = true }
        .accessibilityIdentifier("jumpBox")
    }

    private func go(_ list: [Hit]) {
        guard list.indices.contains(chosen) else { return }
        // A web link opens in the browser: the page and the search in the window stay as they are.
        if !list[chosen].id.hasPrefix("w") { model.search = "" }
        model.jumping = false
        list[chosen].go()
    }
}

// MARK: - Tag everything in a folder

struct FolderTagSheet: View {
    @EnvironmentObject var model: AppModel
    let folder: String
    @State private var tag = ""
    @State private var problem: String?
    /// A list is open: Escape and Enter are its own.
    @State private var picking = false

    var body: some View {
        let place = folder.isEmpty ? "iCloud Drive" : (folder as NSString).lastPathComponent
        VStack(alignment: .leading, spacing: 10) {
            SheetTitle(symbol: "tag.fill", colour: Palette.tags, title: "Tag everything in \(place)")
            Text("Every file in \(place) and in the folders inside it gets this tag. Files that have it already stay as they are.")
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                TextField("Tag, such as Taxes 2026", text: $tag).textFieldStyle(.seen).accessibilityIdentifier("folderTagField")
                SearchPickButton(items: model.tagItems09, chosen: [tag], label: "Pick a tag", tint: Palette.tags, words: PickWords(empty: "No tags yet."),
                                 key: "folderPickTag", isOpen: $picking) { tag = $0 }.fixedSize()
            }
            Text("At most 3,000 files. ⌘Z takes it back.").font(.caption).foregroundStyle(.secondary)
            if let problem { Text(problem).font(.callout).foregroundStyle(Palette.remove) }
            SheetButtons(colour: Palette.tags, saveWords: "Tag them", picking: $picking, cancel: { model.tagInsideFolder = nil }) {
                let clean = tag.trimmingCharacters(in: .whitespacesAndNewlines)
                if let why = FileTags.nameProblem(clean) { problem = why; return }
                let known = model.allTags.first { $0.name.lowercased() == clean.lowercased() }?.name ?? clean
                model.tagInsideFolder = nil
                model.tagEverything(inside: folder, tag: known)
            }
        }
        .padding(14)
        .frame(width: 440)
        .accessibilityIdentifier("folderTagSheet")
    }
}

// MARK: - Empty folders

struct EmptyFoldersSheet: View {
    @EnvironmentObject var model: AppModel
    let folder: String
    @State private var found: [String]?
    @State private var ticked = Set<String>()
    @State private var asking = false

    var body: some View {
        let place = folder.isEmpty ? "iCloud Drive" : (folder as NSString).lastPathComponent
        VStack(alignment: .leading, spacing: 10) {
            SheetTitle(symbol: "folder.badge.minus", colour: Palette.empty, title: "Empty folders in \(place)")
            if let found {
                if found.isEmpty {
                    Text("No empty folders here. All tidy.").foregroundStyle(.secondary)
                } else {
                    HStack {
                        Text("\(found.count) folders with nothing in them. Tick the ones to remove.").font(.callout)
                        Spacer(minLength: 4)
                        Button(ticked.count == found.count ? "Untick all" : "Tick all") { ticked = ticked.count == found.count ? [] : Set(found) }
                            .controlSize(.small)
                    }
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(found, id: \.self) { f in
                                Toggle(isOn: Binding(get: { ticked.contains(f) }, set: { if $0 { ticked.insert(f) } else { ticked.remove(f) } })) {
                                    HStack(spacing: 4) {
                                        Image(systemName: "folder").foregroundStyle(Palette.folders)
                                        Text(f.replacingOccurrences(of: "/", with: " › ")).lineLimit(1).truncationMode(.head)
                                    }
                                }
                                .toggleStyle(.checkbox)
                            }
                        }
                    }
                    .frame(height: min(260, CGFloat(found.count) * 22 + 6))
                    .accessibilityIdentifier("emptyList")
                }
            } else {
                HStack(spacing: 6) { ProgressView().controlSize(.small); Text("Looking through \(place)…").foregroundStyle(.secondary) }
            }
            Text("Removed folders go to the Mac's Trash, where you can take them back. A folder holding only empty folders shows once those are gone: look again.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            SheetButtons(colour: Palette.remove, saveWords: ticked.isEmpty ? "Remove" : "Remove \(ticked.count)", saveDisabled: ticked.isEmpty,
                         cancel: { model.emptyFoldersIn = nil }) { asking = true }
        }
        .padding(14)
        .frame(width: 460)
        .confirmationDialog(ticked.count == 1 ? "Remove 1 empty folder?" : "Remove \(ticked.count) empty folders?", isPresented: $asking) {
            Button("Remove", role: .destructive) {
                // Looked at again just before: a file that came in meanwhile (iCloud, another Mac) keeps its folder.
                let picked = found?.filter(ticked.contains) ?? []
                let list = picked.filter { !model.isFixed($0) && AppModel.isEmptyFolder(model.url($0)) }
                model.emptyFoldersIn = nil
                if list.isEmpty { model.say("Nothing removed: those folders are not empty any more.", error: true); return }
                model.remove(list)
                if list.count < picked.count { model.say("Removed \(list.count). \(picked.count - list.count) not removed: something is in them now.", undo: true) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { Text("They go to the Mac's Trash, where you can take them back.") }
        .task {
            let base = model.url(folder), root = model.root
            let list = await Task.detached(priority: .userInitiated) { AppModel.emptyFolders(under: base, root: root) }.value
            found = list.filter { !model.isFixed($0) }
        }
        .accessibilityIdentifier("emptyFoldersSheet")
    }
}

// MARK: - Removed in the app

struct RemovedSheet: View {
    @EnvironmentObject var model: AppModel
    @State private var list: [RemovedFile] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SheetTitle(symbol: "arrow.uturn.backward.circle.fill", colour: Palette.putBack, title: "Removed in the app")
            Text("Files you removed in AMS File Mate, newest first. Put back moves one from the Trash to where it was.")
                .font(.callout).fixedSize(horizontal: false, vertical: true)
            if list.isEmpty {
                Text("Nothing removed in the app is waiting in the Trash.").foregroundStyle(.secondary)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(list) { item in
                            let inTrash = FileManager.default.fileExists(atPath: item.trash)
                            Divider()
                            HStack(spacing: 6) {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: inTrash ? item.trash : "/")).resizable().frame(width: 18, height: 18)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text((item.path as NSString).lastPathComponent).lineLimit(1)
                                    Text("From \(placeWords(Rules.parent(of: item.path))) · " + item.when.formatted(.relative(presentation: .named)))
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer(minLength: 4)
                                if inTrash {
                                    Button { model.putBack(item); list = model.removedFiles() } label: { Label("Put back", systemImage: "arrow.uturn.backward") }
                                        .buttonStyle(.borderedProminent).tint(Palette.putBack).controlSize(.small)
                                        .accessibilityIdentifier("putBack-\((item.path as NSString).lastPathComponent)")
                                } else {
                                    Text("No longer in the Trash").font(.caption).foregroundStyle(Palette.remove)
                                    Button("Forget") { RemovedLog.forget(item, demo: model.isDemo); list = model.removedFiles() }.controlSize(.small)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
                .frame(height: min(300, CGFloat(list.count) * 40 + 4))
            }
            Button { model.removedOpen = false } label: { HStack { Text("Close"); KeyHint(key: "esc") }.frame(maxWidth: .infinity) }
                .keyboardShortcut(.cancelAction).controlSize(.large)
        }
        .padding(14)
        .frame(width: 480)
        .onAppear { list = model.removedFiles() }
        .accessibilityIdentifier("removedSheet")
    }
}

// MARK: - Tag sets

struct TagSetSheet: View {
    @EnvironmentObject var model: AppModel
    @State var set: TagSet
    @State private var typed = ""
    @State private var problem: String?
    /// One flag for each list; while either is open Cancel and Save wait.
    @State private var pickingTag = false
    @State private var pickingGroup = false
    private var picking: Bool { pickingTag || pickingGroup }

    var body: some View {
        let isNew = !model.library.tagSets.contains { $0.id == set.id }
        VStack(alignment: .leading, spacing: 10) {
            SheetTitle(symbol: "tag.circle.fill", colour: Palette.tagSets, title: isNew ? "New tag set" : "Edit tag set")
            Text("Several tags (and a group, if you like) that go on a file in one click, in Details.").font(.callout).foregroundStyle(.secondary)
            LabeledContent("Name") {
                TextField("Such as Tax 2026", text: $set.name).textFieldStyle(.seen).accessibilityIdentifier("setName")
            }
            LabeledContent("Tags") {
                VStack(alignment: .leading, spacing: 6) {
                    Flow(spacing: 4) {
                        ForEach(set.tags, id: \.self) { t in
                            Pill.tag(t, model.tagColours[t] ?? .none) { set.tags.removeAll { $0 == t } }
                        }
                        if set.tags.isEmpty { Text("None yet").font(.callout).foregroundStyle(.secondary) }
                    }
                    HStack(spacing: 6) {
                        TextField("Add a tag", text: $typed).textFieldStyle(.seen).onSubmit(addTyped).accessibilityIdentifier("setTagField")
                        SearchPickButton(items: model.tagItems09.filter { !set.tags.contains($0.id) }, chosen: [], label: "Pick", tint: Palette.tagSets,
                                         words: PickWords(empty: "No other tags."), key: "setPickTag", isOpen: $pickingTag) { set.tags.append($0) }
                        .fixedSize()
                    }
                }
            }
            LabeledContent("Group") {
                SearchPickButton(items: model.groupItems09(model.library.activeGroups, current: set.group, none: "No group"),
                                 chosen: [set.group], tint: Palette.tagSets, key: "setGroup", isOpen: $pickingGroup) { set.group = $0 }
                .fixedSize()
            }
            if let problem { Text(problem).font(.callout).foregroundStyle(Palette.remove) }
            HStack {
                if !isNew {
                    Button { model.keepUndo(model.startUndo("Remove tag set")); model.library.removeTagSet(id: set.id); model.save(); model.tagSetEdit = nil; model.tick += 1 } label: {
                        Label("Remove this set", systemImage: "trash")
                    }
                    .buttonStyle(.link).foregroundStyle(Palette.remove)
                }
                Spacer()
            }
            SheetButtons(colour: Palette.tagSets, picking: Binding(get: { picking }, set: { if !$0 { pickingTag = false; pickingGroup = false } }), cancel: { model.tagSetEdit = nil }) {
                addTyped()
                let name = set.name.trimmingCharacters(in: .whitespacesAndNewlines)
                if name.isEmpty { problem = "Type a name for the set."; return }
                if set.tags.isEmpty && set.group == nil { problem = "Add at least one tag or a group."; return }
                set.name = name
                model.keepUndo(model.startUndo(isNew ? "New tag set" : "Edit tag set"))
                model.library.saveTagSet(set)
                model.save(); model.tick += 1
                model.tagSetEdit = nil
            }
        }
        .padding(14)
        .frame(width: 440)
        .accessibilityIdentifier("tagSetSheet")
    }

    private func addTyped() {
        let clean = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        if let why = FileTags.nameProblem(clean) { problem = why; return }
        let known = model.allTags.first { $0.name.lowercased() == clean.lowercased() }?.name ?? clean
        if !set.tags.contains(where: { $0.lowercased() == known.lowercased() }) { set.tags.append(known) }
        typed = ""; problem = nil
    }
}

/// A tag set as a chip: one click puts its tags (and group) on.
struct TagSetChip: View {
    let set: TagSet
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: on ? "checkmark" : "tag.circle")
                Text(set.name)
                Text("\(set.tags.count + (set.group == nil ? 0 : 1))").font(.caption2).opacity(0.7)
            }
            .font(.callout)
            .foregroundStyle(Palette.tagSets)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().fill(Palette.tagSets.opacity(on ? 0.28 : 0.12)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain).focusable(false)
        .help(on ? "All of it is on already." : "Puts on: " + set.tags.joined(separator: ", "))
        .accessibilityIdentifier("tagSet-\(set.name)")
    }
}

// MARK: - Note templates

struct TemplateSheet: View {
    @EnvironmentObject var model: AppModel
    @State var template: NoteTemplate
    @State private var problem: String?

    var body: some View {
        let isNew = !model.library.liveTemplates.contains { $0.id == template.id }
        VStack(alignment: .leading, spacing: 10) {
            SheetTitle(symbol: "doc.text.fill", colour: Palette.templates, title: isNew ? "New note template" : "Edit note template")
            LabeledContent("Name") {
                TextField("Such as Invoice", text: $template.name).textFieldStyle(.seen).accessibilityIdentifier("templateName")
            }
            TextEditor(text: $template.text)
                .frame(height: 90).scrollContentBackground(.hidden).padding(3)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
                .accessibilityIdentifier("templateText")
            HStack(spacing: 6) {
                Button { template.text = Checklist.adding(to: template.text) } label: { KeyLabel(title: "Tick box", symbol: "checkmark.square", key: "⌘K") }
                    .keyboardShortcut("k", modifiers: .command).controlSize(.small)
                Text("↩ new line · ⌘↩ saves · esc cancels.").font(.caption).foregroundStyle(.secondary)
            }
            if let problem { Text(problem).font(.callout).foregroundStyle(Palette.remove) }
            if !isNew {
                Button { model.library.removeTemplate(id: template.id); model.save(); model.templateEdit = nil; model.tick += 1 } label: {
                    Label("Remove this template", systemImage: "trash")
                }
                .buttonStyle(.link).foregroundStyle(Palette.remove)
            }
            HStack(spacing: 8) {
                Button { model.templateEdit = nil } label: { HStack { Text("Cancel"); KeyHint(key: "esc") }.frame(maxWidth: .infinity) }
                    .keyboardShortcut(.cancelAction)
                Button(action: save) { HStack { Text("Save"); KeyHint(key: "⌘↩") }.frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).tint(Palette.templates).keyboardShortcut(.return, modifiers: .command)
                    .accessibilityIdentifier("templateSave")
            }
            .controlSize(.large)
        }
        .padding(14)
        .frame(width: 420)
        .accessibilityIdentifier("templateSheet")
    }

    private func save() {
        let name = template.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { problem = "Type a name for the template."; return }
        if template.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { problem = "Write the text the template puts in a note."; return }
        template.name = name
        model.library.saveTemplate(template)
        model.save(); model.tick += 1
        model.templateEdit = nil
    }
}

// MARK: - Tags page parts: look-alikes and names no file uses

struct LookAlikeBand: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let groups = model.lookAlikeTags
        if !groups.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                PageHeading(title: "Tags that look the same", symbol: "equal.circle.fill", colour: Palette.lookAlike,
                            subtitle: "Join them into the first one (the most used), or say they are not the same.")
                ForEach(groups, id: \.self) { names in
                    HStack(spacing: 6) {
                        ForEach(names, id: \.self) { n in
                            Pill.tag(n + " \(model.tagIndex[n]?.count ?? 0)", model.tagColours[n] ?? .none)
                        }
                        Image(systemName: "arrow.right").font(.caption).foregroundStyle(.secondary)
                        Button { model.joinTags(Array(names.dropFirst()), into: names[0]) } label: { Label("Join into \(names[0])", systemImage: "arrow.triangle.merge") }
                            .buttonStyle(.borderedProminent).tint(Palette.lookAlike).controlSize(.small)
                            .accessibilityIdentifier("join-\(names[0])")
                        Button("Not the same") { model.notSameTags.insert(AppModel.sameKey(names)) }.controlSize(.small)
                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 8).fill(Palette.lookAlike.opacity(0.07)))
            .accessibilityIdentifier("lookAlikeBand")
        }
    }
}

struct UnusedTagsPart: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let names = model.unusedTags
        if !names.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                PageHeading(title: "Tags no file uses", symbol: "tag.slash", colour: Palette.remove,
                            subtitle: "Names kept in automatic tags, kept searches or tag sets that no file carries any more.") {
                    Button { model.forgetTags(names) } label: { Label(names.count == 1 ? "Remove it" : "Remove all \(names.count)", systemImage: "trash") }
                        .controlSize(.small).foregroundStyle(Palette.remove).accessibilityIdentifier("removeUnusedTags")
                }
                Flow(spacing: 4) {
                    ForEach(names, id: \.self) { n in
                        Pill.tag(n, model.tagColours[n] ?? .none) { model.forgetTags([n]) }
                    }
                }
                Text("Removing takes the name out of the app's own lists (an automatic tag with it goes). Tags in Finder's own side list are removed in Finder (Settings › Tags).")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 8)
            .accessibilityIdentifier("unusedTags")
        }
    }
}

struct TagSetsPart: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            PageHeading(title: "Tag sets", symbol: "tag.circle.fill", colour: Palette.tagSets,
                        subtitle: "Several tags (and a group) at once. Click one in Details to put it all on a file. Click here to change it.") {
                Button { model.tagSetEdit = TagSet(name: "", tags: []) } label: { Label("New set", systemImage: "plus") }
                    .buttonStyle(.borderedProminent).tint(Palette.tagSets).controlSize(.small).accessibilityIdentifier("newTagSet")
            }
            let sets = model.library.liveTagSets
            if sets.isEmpty { Text("None yet.").font(.callout).foregroundStyle(.secondary) }
            Flow(spacing: 4) {
                ForEach(sets) { s in TagSetChip(set: s, on: false) { model.tagSetEdit = s } }
            }
        }
        .padding(.top, 8)
    }
}

// MARK: - Folders page: favourite folders

struct FavouriteFoldersBar: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let favs = model.library.favouriteFolders
        if !favs.isEmpty {
            Flow(spacing: 4) {
                Label("Favourites", systemImage: "star.fill").font(.caption).foregroundStyle(Palette.favourite).padding(.vertical, 3)
                ForEach(favs, id: \.self) { f in
                    let on = model.folderPath == f
                    Button { model.folderPath = f } label: {
                        HStack(spacing: 3) {
                            // 0.5: a folder's own symbol, in its own colour.
                            if let look = model.library.look(ofFolder: f), !on {
                                Image(systemName: look.symbol).foregroundStyle(Palette.colour(named: look.colour))
                            } else {
                                Image(systemName: model.library.look(ofFolder: f)?.symbol ?? "folder.fill")
                            }
                            Text((f as NSString).lastPathComponent).lineLimit(1)
                        }
                        .font(.callout)
                        .foregroundStyle(on ? Color(nsColor: .textBackgroundColor) : Palette.favourite)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(on ? Palette.favourite : Palette.favourite.opacity(0.12)))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain).focusable(false)
                    .help(f.replacingOccurrences(of: "/", with: " › ") + ". Right-click to take it off.")
                    .contextMenu { Button("Remove from favourite folders") { model.setFavourite(false, f) } }
                    .accessibilityIdentifier("fav-\((f as NSString).lastPathComponent)")
                }
            }
            .accessibilityIdentifier("favouriteFolders")
        }
    }
}
