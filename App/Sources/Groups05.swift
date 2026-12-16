import SwiftUI
import AppKit
import EventKit
import UserNotifications
import FileMateCore

// 0.5 — Groups picks: group templates (1), the checklist bar on group tiles (2), the earlier reminder (3),
// joining two groups (4) and due items in the Mac's Calendar app (5). Hooks the shared files already call.

// MARK: - Shared state of these picks (the sheets live on the main window)

struct JoinRequest05: Identifiable {
    let id = UUID()
    let from: UUID
    let into: UUID
}

@MainActor
final class Groups05State: ObservableObject {
    static let shared = Groups05State()
    /// The group template being made or changed (pick 1).
    @Published var templateEdit: GroupTemplate?
    /// Two groups about to be joined, waiting for Join (pick 4).
    @Published var join: JoinRequest05?
}

/// The sheets of these picks, on the main window.
struct Groups05Sheets: ViewModifier {
    @ObservedObject private var state = Groups05State.shared
    func body(content: Content) -> some View {
        content
            .sheet(item: $state.templateEdit) { t in GroupTemplateSheet05(template: t) }
            .sheet(item: $state.join) { r in JoinGroupsSheet05(request: r) }
    }
}

extension View {
    func groups05Sheets() -> some View { modifier(Groups05Sheets()) }
}

// MARK: - Settings part

/// Its part in Settings › General: group templates and the Calendar app.
struct GroupsSettings05: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var link = CalendarLink05.shared
    @State private var calendarOn = CalendarLink05.on
    @State private var askRemove = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            part("rectangle.stack.fill", Palette.groups, "Group templates") {
                Text("A new group can start from one: New group › Start from a template. Click one to change it.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Flow(spacing: 4) {
                    ForEach(model.library.liveGroupTemplates) { t in
                        let colour = Palette.colour(named: t.colour)
                        Button { Groups05State.shared.templateEdit = t } label: {
                            Label(t.name, systemImage: t.symbol).font(.callout).foregroundStyle(colour)
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .background(Capsule().fill(colour.opacity(0.12))).contentShape(Capsule())
                        }
                        .buttonStyle(.plain).accessibilityIdentifier("groupTemplate-\(t.name)")
                    }
                    Button { Groups05State.shared.templateEdit = GroupTemplate(name: "") } label: { Label("New template", systemImage: "plus") }
                        .controlSize(.small).accessibilityIdentifier("newGroupTemplate")
                }
            }
            .screenID("groupTemplatesPart")
            part("calendar", Palette.due, "Calendar app") {
                Toggle("Show due files and groups in the Calendar app", isOn: $calendarOn)
                    .onChange(of: calendarOn) { _, on in
                        if on { link.turnOn(model) } else { link.turnOff(); if !model.isDemo { askRemove = true } }
                    }
                    .accessibilityIdentifier("calendarSwitch")
                Text("They go into a calendar of their own, \"\(CalendarLink05.calendarName)\", as all-day items, and follow every change. Only on this Mac. Your other calendars are never touched.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if calendarOn, let why = link.refusal {
                    Text(why).font(.callout).foregroundStyle(Palette.remove).fixedSize(horizontal: false, vertical: true)
                    Button { CalendarLink05.openPrivacySettings() } label: { Label("Open System Settings", systemImage: "gearshape") }
                        .accessibilityIdentifier("calendarPrivacy")
                }
                if let problem = link.problem {
                    Text(problem).font(.callout).foregroundStyle(Palette.remove).fixedSize(horizontal: false, vertical: true)
                }
            }
            .screenID("calendarPart")
            .confirmationDialog("Remove the calendar \"\(CalendarLink05.calendarName)\" from the Calendar app?", isPresented: $askRemove) {
                Button("Remove calendar", role: .destructive) { link.removeCalendar() }
                Button("Keep it", role: .cancel) {}
            } message: {
                Text("Only that calendar and its due items go. Your other calendars stay as they are. Switching on again makes it anew.")
            }
        }
        .onAppear { link.refreshStatus() }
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
}

// MARK: - 1 Group templates

/// "Start from a template" in the editor of a new group: fills in colour, picture, checklist, due date and reminder.
struct GroupTemplateMenu05: View {
    @EnvironmentObject var model: AppModel
    @Binding var edit: GroupEdit

    var body: some View {
        Menu {
            ForEach(model.library.liveGroupTemplates) { t in
                Button { apply(t) } label: { Label(t.name, systemImage: t.symbol) }
            }
            Divider()
            Button("Change templates in Settings…") { model.groupEdit = nil; model.page = .settings }
        } label: { Label("Start from a template", systemImage: "rectangle.stack") }
        .fixedSize()
        .help("Fills in colour, picture, tick boxes, due date and reminder from a template")
        .screenID("groupTemplateMenu")
    }

    private func apply(_ t: GroupTemplate) {
        let due = t.nextDue()
        if edit.name.trimmingCharacters(in: .whitespaces).isEmpty {
            var name = t.name
            let taken = Set(model.library.liveGroups.map { $0.name.lowercased() })
            if taken.contains(name.lowercased()) {
                if let due { name += " \(Calendar.current.component(.year, from: due))" }
                let base = name
                var n = 2
                while taken.contains(name.lowercased()) { name = "\(base) \(n)"; n += 1 }
            }
            edit.name = name
        }
        edit.colour = t.colour
        edit.symbol = t.symbol
        let mine = edit.note.trimmingCharacters(in: .whitespacesAndNewlines)
        edit.note = mine.isEmpty ? t.note : mine + "\n" + t.note
        edit.due = due
        edit.repeats = due == nil ? .never : t.repeats
        edit.remindDays = due == nil ? 0 : t.remindDaysBefore
    }
}

/// A group template: name, colour, picture, tick boxes, due day of the year, repeat, early reminder. Cancel and Save.
struct GroupTemplateSheet05: View {
    @EnvironmentObject var model: AppModel
    @State var template: GroupTemplate
    @State private var problem: String?

    var body: some View {
        let isNew = !model.library.liveGroupTemplates.contains { $0.id == template.id }
        let colour = Palette.colour(named: template.colour)
        VStack(alignment: .leading, spacing: 10) {
            SheetTitle(symbol: "rectangle.stack.fill", colour: colour, title: isNew ? "New group template" : "Edit group template")
            LabeledContent("Name") {
                TextField("Such as Tax year", text: $template.name).textFieldStyle(.roundedBorder).accessibilityIdentifier("groupTemplateName")
            }
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(24), spacing: 6), count: 11), alignment: .leading, spacing: 6) {
                ForEach(Palette.groupColours, id: \.self) { name in
                    Button { template.colour = name } label: {
                        Circle().fill(Palette.colour(named: name)).frame(width: 22, height: 22)
                            .overlay(Circle().stroke(Color.primary, lineWidth: template.colour == name ? 2 : 0).padding(-3))
                    }
                    .buttonStyle(.plain).help(name.capitalized).accessibilityLabel(name)
                }
            }
            SymbolPicker(symbol: $template.symbol, colour: colour)
            HStack(spacing: 6) {
                Text("Tick boxes and note").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.notes)
                Spacer(minLength: 4)
                Button { template.note = Checklist.adding(to: template.note) } label: { KeyLabel(title: "Tick box", symbol: "checkmark.square", key: "⌘K") }
                    .keyboardShortcut("k", modifiers: .command).controlSize(.small)
            }
            TextEditor(text: $template.note)
                .frame(height: 80).scrollContentBackground(.hidden).padding(3)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
                .accessibilityIdentifier("groupTemplateNote")
            dueDay
            if let problem { Text(problem).font(.callout).foregroundStyle(Palette.remove) }
            if !isNew {
                Button {
                    model.library.removeGroupTemplate(id: template.id); model.save(); model.tick += 1
                    Groups05State.shared.templateEdit = nil
                } label: { Label("Remove this template", systemImage: "trash") }
                .buttonStyle(.link).foregroundStyle(Palette.remove)
                .help("Groups made from it stay as they are")
            }
            HStack(spacing: 8) {
                Button { Groups05State.shared.templateEdit = nil } label: { HStack { Text("Cancel"); KeyHint(key: "esc") }.frame(maxWidth: .infinity) }
                    .keyboardShortcut(.cancelAction)
                // ⌘↩, not ↩: ↩ in the note box is a new line.
                Button(action: save) { HStack { Text("Save"); KeyHint(key: "⌘↩") }.frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).tint(colour).keyboardShortcut(.return, modifiers: .command)
                    .accessibilityIdentifier("groupTemplateSave")
            }
            .controlSize(.large)
        }
        .padding(14)
        .frame(width: 440)
        .screenID("groupTemplateSheet")
    }

    @ViewBuilder private var dueDay: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Due day").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.due)
            if let month = template.dueMonth {
                HStack(spacing: 6) {
                    Picker("", selection: Binding(get: { template.dueDay ?? 1 }, set: { template.dueDay = $0 })) {
                        ForEach(1...31, id: \.self) { Text("\($0)").tag($0) }
                    }
                    .labelsHidden().fixedSize()
                    Picker("", selection: Binding(get: { month }, set: { template.dueMonth = $0 })) {
                        ForEach(1...12, id: \.self) { m in Text(Calendar.current.monthSymbols[m - 1]).tag(m) }
                    }
                    .labelsHidden().fixedSize()
                    Spacer(minLength: 4)
                    Button("No due day") { template.dueMonth = nil; template.dueDay = nil; template.repeats = .never; template.remindDaysBefore = 0 }
                        .controlSize(.small)
                }
                HStack(spacing: 6) {
                    RepeatPicker(repeats: $template.repeats)
                    EarlyReminderPicker05(days: $template.remindDaysBefore)
                }
                Text("A new group gets the next such day as its due date.").font(.caption).foregroundStyle(.secondary)
            } else {
                Button {
                    let now = Calendar.current.dateComponents([.month, .day], from: Date())
                    template.dueMonth = now.month; template.dueDay = now.day
                } label: { Label("Due day", systemImage: "plus") }
                .controlSize(.small)
                .accessibilityIdentifier("groupTemplateDue")
            }
        }
    }

    private func save() {
        let name = template.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { problem = "Type a name for the template."; return }
        if model.library.liveGroupTemplates.contains(where: { $0.name.lowercased() == name.lowercased() && $0.id != template.id }) {
            problem = "There is already a template with this name."; return
        }
        template.name = name
        if template.dueMonth == nil { template.dueDay = nil; template.repeats = .never; template.remindDaysBefore = 0 }
        model.library.saveGroupTemplate(template)
        model.save(); model.tick += 1
        Groups05State.shared.templateEdit = nil
        model.say("Template \(name) saved. New group › Start from a template uses it.")
    }
}

// MARK: - 2 Checklist bar on a group tile

/// A thin bar at the bottom of a group tile: how much of the group's tick boxes are ticked. Nothing without tick boxes.
struct ChecklistBar05: View {
    let group: FileGroup
    let colour: Color

    var body: some View {
        if let part = Checklist.progress(group.note) {
            let items = Checklist.items(in: group.note)
            let done = items.filter(\.done).count
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(colour.opacity(0.25))
                    Capsule().fill(colour).frame(width: max(part > 0 ? 3 : 0, geo.size.width * part))
                }
            }
            .frame(height: 3)
            .padding(.horizontal, 10).padding(.bottom, 3)
            .help("\(done) of \(items.count) ticked")
            .accessibilityElement()
            .accessibilityLabel("\(done) of \(items.count) ticked")
            .screenID("checklistBar-\(group.name)")
        }
    }
}

// MARK: - 3 Earlier reminder

/// "On the day only", "1 week before too", …: shown only when there is a due date.
struct EarlyReminderPicker05: View {
    @Binding var days: Int
    var body: some View {
        let choices = EarlyReminder.choices.contains(days) ? EarlyReminder.choices : (EarlyReminder.choices + [days]).sorted()
        Picker("", selection: $days) {
            ForEach(choices, id: \.self) { d in Text(EarlyReminder.word(d)).tag(d) }
        }
        .labelsHidden().fixedSize()
        .help("A reminder comes at 9 in the morning of the due day; with a choice here, also that many days before")
        .accessibilityIdentifier("earlyReminder")
    }
}

extension Reminders {
    /// The reminders of one due date: the one at 9 on the day (identifier `id`, as before 0.5), and the earlier
    /// one (`id-early`) when one is chosen and still to come. Each with the moment it comes, so the caller can keep
    /// the soonest ones (macOS keeps only 64 waiting reminders per app).
    static func dueRequests05(id: String, day: Date, daysBefore: Int, name: String,
                              dayTitle: String, body: String, userInfo: [String: String]) -> [(at: Date, request: UNNotificationRequest)] {
        let cal = Calendar.current
        guard let at9 = cal.date(bySettingHour: 9, minute: 0, second: 0, of: day) else { return [] }
        var out: [(at: Date, request: UNNotificationRequest)] = []
        if daysBefore > 0, let early = EarlyReminder.moments(due: day, daysBefore: daysBefore).first(where: { $0 < at9 }) {
            let content = UNMutableNotificationContent()
            content.title = daysBefore == 1 ? "Due tomorrow: \(name)" : "Due in \(daysBefore) days: \(name)"
            content.body = body
            content.userInfo = userInfo
            content.sound = .default
            let parts = cal.dateComponents([.year, .month, .day, .hour, .minute], from: early)
            out.append((early, UNNotificationRequest(identifier: id + "-early", content: content,
                                                     trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))))
        }
        guard at9 > Date().addingTimeInterval(-60) else { return out }
        let when = at9 < Date() ? Date().addingTimeInterval(5) : at9
        let content = UNMutableNotificationContent()
        content.title = dayTitle
        content.body = body
        content.userInfo = userInfo
        content.sound = .default
        let parts = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: when)
        out.append((when, UNNotificationRequest(identifier: id, content: content,
                                                trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))))
        return out
    }
}

// MARK: - 4 Join two groups; template from a group (the group's menus)

/// In a group's right-click menu and its "Share and more" menu: Join into…, Make a template from this group.
struct GroupMenu05: View {
    @EnvironmentObject var model: AppModel
    let group: FileGroup

    var body: some View {
        let others = model.library.activeGroups.filter { g in g.id != group.id && !model.library.trail(of: g.id).contains { $0.id == group.id } }
        if !others.isEmpty {
            Menu {
                ForEach(others) { o in
                    Button(model.library.trail(of: o.id).map(\.name).joined(separator: " › ")) {
                        Groups05State.shared.join = JoinRequest05(from: group.id, into: o.id)
                    }
                }
            } label: { Label("Join into…", systemImage: "arrow.triangle.merge") }
        }
        Button {
            if let t = model.library.template(from: group.id) { Groups05State.shared.templateEdit = t }
        } label: { Label("Make a template from this group", systemImage: "rectangle.stack") }
    }
}

/// "Join A into B?": what happens, then Cancel or Join.
struct JoinGroupsSheet05: View {
    @EnvironmentObject var model: AppModel
    let request: JoinRequest05

    var body: some View {
        let a = model.library.liveGroups.first { $0.id == request.from }
        let b = model.library.liveGroups.first { $0.id == request.into }
        let colour = b.map { Palette.colour(named: $0.colour) } ?? Palette.groups
        VStack(alignment: .leading, spacing: 10) {
            SheetTitle(symbol: "arrow.triangle.merge", colour: colour, title: "Join two groups")
            if let a, let b {
                let paths = model.library.paths(of: a)
                let inside = model.library.children(of: a.id).count + model.library.children(of: a.id, archived: true).count
                Text("Join \"\(a.name)\" into \"\(b.name)\"?").font(.headline)
                VStack(alignment: .leading, spacing: 3) {
                    line(paths.count == 1 ? "\(b.name) gets the 1 file of \(a.name) (each file only once)."
                         : "\(b.name) gets the \(paths.count) files of \(a.name) (each file only once).")
                    if !a.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { line("The note of \(a.name) goes below the note of \(b.name).") }
                    if inside > 0 { line(inside == 1 ? "The group inside \(a.name) moves into \(b.name)." : "The \(inside) groups inside \(a.name) move into \(b.name).") }
                    if b.due == nil, a.due != nil { line("\(b.name) takes the due date of \(a.name).") }
                    line("\(a.name) is removed. The files themselves stay where they are. Undo (⌘Z) takes it back.")
                }
                .font(.callout)
            } else {
                Text("One of the two groups is gone.").foregroundStyle(Palette.remove)
            }
            SheetButtons(colour: colour, saveWords: "Join", saveDisabled: a == nil || b == nil,
                         cancel: { Groups05State.shared.join = nil },
                         save: {
                             model.joinGroups05(request.from, into: request.into)
                             Groups05State.shared.join = nil
                         })
        }
        .padding(14)
        .frame(width: 420)
        .screenID("joinGroupsSheet")
    }

    private func line(_ s: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: "arrow.right").font(.caption).foregroundStyle(.secondary)
            Text(s).fixedSize(horizontal: false, vertical: true)
        }
    }
}

extension AppModel {
    /// Joins group `from` into `into`, with Undo.
    func joinGroups05(_ from: UUID, into: UUID) {
        guard let a = library.liveGroups.first(where: { $0.id == from }),
              let b = library.liveGroups.first(where: { $0.id == into }) else { say("One of the two groups is gone.", error: true); return }
        let step = startUndo("Join groups")
        guard library.joinGroups(from, into: into) else { say("These two groups cannot be joined.", error: true); return }
        keepUndo(step)
        let paths = library.liveGroups.first(where: { $0.id == into }).map { library.paths(of: $0) } ?? []
        log(.grouped, "Joined the group \(a.name) into \(b.name)", paths)
        save()
        tick += 1
        Reminders.shared.planAll(self)
        if case .group(let shown) = page, shown == from { page = .group(into) }
        say("Joined \(a.name) into \(b.name). The files stay where they are.", undo: true)
    }

    /// amsfilemate://due/<key> (the link in each Calendar item): opens the file's details or the group.
    func openDue05(_ url: URL) {
        guard let key = CalendarWorker05.key(of: url) else { return }
        let parts = key.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2, let id = UUID(uuidString: parts[1]) else { return }
        NSApp.activate(ignoringOtherApps: true)
        search = ""
        if parts[0] == "file", let r = library.record(id: id), Rules.isSafePath(r.path) {
            if entry(r.path).exists { detailsPaths = [r.path] } else { say("\((r.path as NSString).lastPathComponent) was not found. It may have been moved or removed.", error: true) }
        } else if parts[0] == "group", library.liveGroups.contains(where: { $0.id == id }) {
            page = .group(id)
        } else {
            say("This due item is no longer in AMS File Mate.", error: true)
        }
    }
}

// MARK: - 5 Due items in the Mac's Calendar app

/// The switch, the access and the state of the own calendar "AMS File Mate" (on this Mac only).
@MainActor
final class CalendarLink05: ObservableObject {
    static let shared = CalendarLink05()
    nonisolated static let calendarName = "AMS File Mate"

    static var on: Bool {
        // The demo never reads or changes this Mac's real switch.
        get { !isDemoRun && UserDefaults.standard.bool(forKey: "calendarOn05") }
        set { if !isDemoRun { UserDefaults.standard.set(newValue, forKey: "calendarOn05") } }
    }
    /// The demo and picture run (read from the start words, so it is safe while AppModel is still being made).
    nonisolated static let isDemoRun: Bool = {
        let args = ProcessInfo.processInfo.arguments
        return args.contains("-demo") || args.contains("-pictures")
    }()

    /// Why the app may not use the calendars (plain words), or nil.
    @Published var refusal: String?
    /// The last problem, or nil.
    @Published var problem: String?
    private var lastSignature: String?
    private var demo: Bool { Self.isDemoRun }
    private let worker = CalendarWorker05()

    func refreshStatus() {
        guard Self.on, !demo else { refusal = nil; return }
        refusal = Self.words(for: EKEventStore.authorizationStatus(for: .event))
    }

    private static func words(for status: EKAuthorizationStatus) -> String? {
        switch status {
        case .fullAccess, .notDetermined: return nil
        case .writeOnly: return "AMS File Mate may only add to your calendars, so it cannot keep its items up to date. In System Settings › Privacy & Security › Calendars, choose Full Access for AMS File Mate."
        default: return "AMS File Mate may not use your calendars. Allow it in System Settings › Privacy & Security › Calendars › AMS File Mate (Full Access)."
        }
    }

    static func openPrivacySettings() {
        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") { NSWorkspace.shared.open(u) }
    }

    func turnOn(_ model: AppModel) {
        Self.on = true
        problem = nil
        guard !demo else { return }
        lastSignature = nil
        if EKEventStore.authorizationStatus(for: .event) == .notDetermined {
            worker.requestAccess { granted in
                Task { @MainActor in
                    self.refreshStatus()
                    if granted { self.sync(model) }
                }
            }
        } else {
            refreshStatus()
            sync(model)
        }
    }

    func turnOff() {
        Self.on = false
        refusal = nil; problem = nil
        lastSignature = nil
    }

    /// Takes the own calendar away (only that one), after he said yes.
    func removeCalendar() {
        guard !demo, EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return }
        worker.removeOwnCalendar { problem in Task { @MainActor in self.problem = problem } }
    }

    /// Makes the own calendar equal to the due files and groups. Returns at once when nothing changed;
    /// the Calendar work runs off the main thread.
    func sync(_ model: AppModel) {
        guard Self.on, !model.isDemo, EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return }
        // Only from a library that is up to date: when another Mac saved meanwhile, coming to the front joins that in
        // first (then syncs); when the file cannot be read, nothing is synced.
        guard !model.store.readOnly, !model.store.changedOnDisk() else { return }
        // Items are taken away only when the library really loaded (no problem with its file).
        let mayRemove = model.storeProblem == nil
        let items = model.library.calendarItems().map {
            CalendarWorker05.Item(key: $0.key, title: $0.title, day: Calendar.current.startOfDay(for: $0.day), detail: $0.detail)
        }
        let signature = items.map { "\($0.key)|\($0.day.timeIntervalSince1970)|\($0.title)|\($0.detail)" }.sorted().joined(separator: "\n") + "|\(mayRemove)"
        guard signature != lastSignature else { return }
        lastSignature = signature
        worker.sync(items, mayRemove: mayRemove) { problem in
            Task { @MainActor in
                self.problem = problem
                if problem != nil { self.lastSignature = nil }
            }
        }
    }
}

/// All EventKit work, on its own queue. Touches only events in the own calendar "AMS File Mate".
final class CalendarWorker05: @unchecked Sendable {
    struct Item: Sendable { let key: String; let title: String; let day: Date; let detail: String }

    private let queue = DispatchQueue(label: "com.schabbauer.AMSFileMate.calendar", qos: .utility)
    /// Used on `queue` only.
    private var storeOnQueue: EKEventStore?
    private var store: EKEventStore {
        if let s = storeOnQueue { return s }
        let s = EKEventStore(); storeOnQueue = s; return s
    }
    private let idKey = "calendarID05"
    private let mapKey = "calendarMap05"

    func requestAccess(_ done: @escaping @Sendable (Bool) -> Void) {
        queue.async {
            self.store.requestFullAccessToEvents { granted, _ in
                // A fresh store after the answer, so it sees the calendars it may now use.
                self.queue.async { self.storeOnQueue = nil; done(granted) }
            }
        }
    }

    /// The key in an item's link amsfilemate://due/<key>.
    static func key(of url: URL?) -> String? {
        guard let url, url.scheme == "amsfilemate", url.host == "due" else { return nil }
        let k = String(url.path.dropFirst())
        return k.isEmpty ? nil : k
    }

    /// Calendars that carry the own calendar's name and may be changed.
    private func namedCalendars() -> [EKCalendar] {
        store.calendars(for: .event).filter {
            $0.title == CalendarLink05.calendarName && $0.allowsContentModifications && $0.type != .subscription && $0.type != .birthday
        }
    }

    /// Every event in a calendar this app can see (a window of 4 years back and 4 ahead; EventKit asks in 4-year pieces).
    private func events(in cal: EKCalendar) -> [EKEvent] {
        let now = Date(), span: TimeInterval = 4 * 365 * 86400
        return store.events(matching: store.predicateForEvents(withStart: now.addingTimeInterval(-span), end: now, calendars: [cal]))
            + store.events(matching: store.predicateForEvents(withStart: now, end: now.addingTimeInterval(span), calendars: [cal]))
    }

    /// The own calendar: by its name (and when two Macs each made one, the one holding the most of this app's items,
    /// then the first by identifier); made when asked to and missing. Duplicates lose this app's items, and an
    /// emptied duplicate that held nothing else is taken away.
    private func ownCalendar(create: Bool) throws -> EKCalendar? {
        let d = UserDefaults.standard
        var named = namedCalendars()
        if named.isEmpty, create {
            // Another Mac may have made it already: let the calendar accounts catch up before making one.
            store.refreshSourcesIfNecessary()
            named = namedCalendars()
        }
        if named.count == 1 { d.set(named[0].calendarIdentifier, forKey: idKey); return named[0] }
        if named.count > 1 {
            let counted = named.map { c -> (EKCalendar, [EKEvent]) in (c, events(in: c)) }
            let ours: ([EKEvent]) -> Int = { $0.filter { Self.key(of: $0.url) != nil }.count }
            let keep = counted.max { l, r in
                let a = ours(l.1), b = ours(r.1)
                return a != b ? a < b : l.0.calendarIdentifier > r.0.calendarIdentifier
            }!.0
            // Only a duplicate with strictly fewer of this app's items loses them (both Macs then agree which one stays);
            // on a tie nothing is taken away. A calendar itself is never removed here.
            let most = ours(counted.first { $0.0.calendarIdentifier == keep.calendarIdentifier }!.1)
            for (c, evs) in counted where c.calendarIdentifier != keep.calendarIdentifier {
                let mine = evs.filter { Self.key(of: $0.url) != nil }
                guard mine.count < most else { continue }
                for e in mine { try store.remove(e, span: .thisEvent, commit: false) }
            }
            try store.commit()
            d.set(keep.calendarIdentifier, forKey: idKey)
            return keep
        }
        guard create else { return nil }
        var sources: [EKSource] = []
        if let s = store.defaultCalendarForNewEvents?.source { sources.append(s) }
        sources += store.sources.filter { s in s.sourceType == .calDAV && !sources.contains(s) }
        sources += store.sources.filter { s in s.sourceType == .local && !sources.contains(s) }
        var lastError: Error?
        for source in sources {
            let c = EKCalendar(for: .event, eventStore: store)
            c.title = CalendarLink05.calendarName
            c.cgColor = NSColor.systemPurple.cgColor
            c.source = source
            do {
                try store.saveCalendar(c, commit: true)
                d.set(c.calendarIdentifier, forKey: idKey)
                return c
            } catch { lastError = error }
        }
        throw lastError ?? NSError(domain: "AMSFileMate", code: 1, userInfo: [NSLocalizedDescriptionKey: "No calendar account on this Mac takes a new calendar."])
    }

    func sync(_ items: [Item], mayRemove: Bool, done: @escaping @Sendable (String?) -> Void) {
        queue.async {
            do {
                guard let cal = try self.ownCalendar(create: true) else { done(nil); return }
                let d = UserDefaults.standard
                let map = d.dictionary(forKey: self.mapKey) as? [String: String] ?? [:]
                var found: [String: EKEvent] = [:]
                var extra: [EKEvent] = []
                for (k, id) in map {
                    if let e = self.store.event(withIdentifier: id), e.calendar?.calendarIdentifier == cal.calendarIdentifier { found[k] = e }
                }
                // Items made by another Mac, or whose identifier was lost: found by the key in their link.
                let now = Date()
                let pred = self.store.predicateForEvents(withStart: now.addingTimeInterval(-365 * 86400),
                                                         end: now.addingTimeInterval(3 * 365 * 86400), calendars: [cal])
                for e in self.store.events(matching: pred) {
                    guard let k = Self.key(of: e.url) else { continue }
                    if let have = found[k] { if have.eventIdentifier != e.eventIdentifier { extra.append(e) } } else { found[k] = e }
                }
                let days = Calendar.current
                var kept: [(String, EKEvent)] = []
                for item in items {
                    let old = found[item.key]
                    let e = old ?? EKEvent(eventStore: self.store)
                    let link = URL(string: "amsfilemate://due/\(item.key)")
                    let sameDay = e.startDate.map { days.isDate($0, inSameDayAs: item.day) } ?? false
                    if old == nil || e.title != item.title || e.notes != item.detail || !e.isAllDay || !sameDay || e.url != link {
                        e.calendar = cal
                        e.title = item.title
                        e.isAllDay = true
                        e.startDate = item.day
                        e.endDate = item.day
                        e.notes = item.detail
                        e.url = link
                        try self.store.save(e, span: .thisEvent, commit: false)
                    }
                    kept.append((item.key, e))
                }
                let wanted = Set(items.map(\.key))
                if mayRemove {
                    for (k, e) in found where !wanted.contains(k) { try self.store.remove(e, span: .thisEvent, commit: false) }
                } else {
                    for (k, e) in found where !wanted.contains(k) { kept.append((k, e)) }
                }
                for e in extra { try self.store.remove(e, span: .thisEvent, commit: false) }
                try self.store.commit()
                var newMap: [String: String] = [:]
                for (k, e) in kept { if let id = e.eventIdentifier { newMap[k] = id } }
                d.set(newMap, forKey: self.mapKey)
                done(nil)
            } catch {
                self.store.reset()
                done("The Calendar app could not be brought up to date: \(error.localizedDescription)")
            }
        }
    }

    func removeOwnCalendar(_ done: @escaping @Sendable (String?) -> Void) {
        queue.async {
            do {
                if let c = try self.ownCalendar(create: false), c.title == CalendarLink05.calendarName {
                    try self.store.removeCalendar(c, commit: true)
                }
                UserDefaults.standard.removeObject(forKey: self.idKey)
                UserDefaults.standard.removeObject(forKey: self.mapKey)
                done(nil)
            } catch {
                done("The calendar could not be removed: \(error.localizedDescription)")
            }
        }
    }
}

extension AppModel {
    /// After every save: the Mac's Calendar app follows the due dates (pick 5). Never in the demo.
    func syncCalendar05() {
        guard !isDemo, CalendarLink05.on else { return }
        CalendarLink05.shared.sync(self)
    }
}

// MARK: - Demo and pictures

extension Demo {
    /// Invented demo data for these picks (never real files).
    @MainActor static func fill05Groups(_ model: AppModel) {
        var lib = model.library
        lib.saveGroupTemplate(GroupTemplate(name: "Car service", colour: "blue", symbol: "car",
                                            note: "☐ Book the garage\n☐ Service book in the car", dueMonth: 4, dueDay: 15,
                                            repeats: .year, remindDaysBefore: 7))
        if let car = lib.liveGroups.first(where: { $0.name == "Car" }) { lib.setGroupRemindDays(3, group: car.id) }
        if let taxes = lib.liveGroups.first(where: { $0.name == "Taxes 2026" }) {
            lib.updateGroup(id: taxes.id, name: taxes.name, colour: taxes.colour, symbol: taxes.symbol, parent: taxes.parent,
                            note: "☑ Payslips\n☑ Bank statements\n☐ Receipts\n☐ Send the tax return", cover: taxes.cover)
        }
        lib.setRemindDays(7, path: "Taxes 2026/Income statement.pdf")
        model.library = lib
        model.save()
    }
}

extension Pictures {
    /// Pictures and screen checks of these picks' screens.
    @MainActor static func shots05Groups(_ shot: Shot, main: NSWindow?, panel: FinderPanel) async {
        let model = AppModel.shared
        let state = Groups05State.shared
        model.search = ""
        model.page = .groups
        await shot("check-group-bars", main)
        Pictures.expect("checklistBar-Taxes 2026", in: main)
        UserDefaults.standard.set(SettingsPage.Tab.general.rawValue, forKey: "settingsTab")
        model.page = .settings
        try? await Task.sleep(nanoseconds: 400_000_000)
        Pictures.expect("groupTemplatesPart", in: main)
        Pictures.expect("calendarPart", in: main)
        model.page = .start
        state.templateEdit = model.library.liveGroupTemplates.first { $0.name == "Tax year" }
        try? await Task.sleep(nanoseconds: 600_000_000)
        await shot("check-group-template", main?.attachedSheet)
        Pictures.expect("groupTemplateSheet", in: main?.attachedSheet)
        state.templateEdit = nil
        try? await Task.sleep(nanoseconds: 500_000_000)
        if let a = model.library.liveGroups.first(where: { $0.name == "Taxes 2026" }),
           let b = model.library.liveGroups.first(where: { $0.name == "Summer house" }) {
            state.join = JoinRequest05(from: a.id, into: b.id)
            try? await Task.sleep(nanoseconds: 600_000_000)
            await shot("check-join-groups", main?.attachedSheet)
            Pictures.expect("joinGroupsSheet", in: main?.attachedSheet)
            state.join = nil
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        model.groupEdit = GroupEdit()
        try? await Task.sleep(nanoseconds: 600_000_000)
        await shot("check-group-new-template", main?.attachedSheet)
        Pictures.expect("groupTemplateMenu", in: main?.attachedSheet)
        model.groupEdit = nil
        try? await Task.sleep(nanoseconds: 500_000_000)
    }
}
