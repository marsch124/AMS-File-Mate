import SwiftUI
import AppKit
import FileMateCore

// 0.8 — links into the app always bring its window, a link opens a group, and a group can be handed to a PARAGON project.

/// Only the last clicked link or reminder counts: one that still waits gives way to a newer one.
@MainActor
final class LinkDoor08 {
    static let shared = LinkDoor08()
    private(set) var turn = 0
    func next() -> Int { turn += 1; return turn }
    /// The line "Waiting for your groups…" while it stands.
    var waiting: Notice?
    /// When a hand-over went off (a double click never opens PARAGON twice); nil once the Mac answered.
    var handingSince: Date?
    /// Without an answer from the Mac the next try is free again after 10 seconds.
    var handing: Bool { handingSince.map { abs($0.timeIntervalSinceNow) < 10 } ?? false }
}

// MARK: - The window, the open sheet, the library

extension AppModel {
    /// Brings the main window back (closed, minimised, hidden, or the app just starting), then does the work.
    func bringWindow08(_ work: @escaping @MainActor () -> Void) {
        let mine = LinkDoor08.shared.next()
        // What an older link was still waiting for is given up, and so is its line.
        ReminderWait.shared.drop()
        endWaitingLine08()
        let ready = reminderWindow?.isVisible == true && !NSApp.isHidden
        NSApp.unhide(nil)
        NSApp.activate(ignoringOtherApps: true)
        if ready { reminderWindow?.makeKeyAndOrderFront(nil); work(); return }
        awaitWindow08(mine, tries: 0, work)
    }

    private func awaitWindow08(_ mine: Int, tries: Int, _ work: @escaping @MainActor () -> Void) {
        guard mine == LinkDoor08.shared.turn else { return }
        let window = reminderWindow
        if window?.isVisible == true || tries >= 100 {
            window?.makeKeyAndOrderFront(nil)
            // A moment for the page to be there before something opens on it.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                MainActor.assumeIsolated { if mine == LinkDoor08.shared.turn { work() } }
            }
            return
        }
        // Asked again once a second: while the app is starting the first time may come too early.
        if tries % 10 == 0 {
            if let window, window.isMiniaturized { window.deminiaturize(nil) } else { WindowOpener.open?() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            MainActor.assumeIsolated { self?.awaitWindow08(mine, tries: tries + 1, work) }
        }
    }

    /// With a sheet open the work waits until it is closed, so nothing typed there is lost.
    /// `again` starts from the beginning then: meanwhile the file or group may have gone.
    func whenNoSheet08(_ what: String, again: @escaping @MainActor () -> Void, _ work: () -> Void) {
        guard let window = reminderWindow, window.attachedSheet != nil else { work(); return }
        say("\(what) opens as soon as you close the sheet that is open.", error: true)
        let mine = LinkDoor08.shared.turn
        ReminderWait.shared.untilSheetCloses(on: window) { if mine == LinkDoor08.shared.turn { again() } }
    }

    /// The library has to be here first: right after the start it may still be coming from iCloud. Only reads.
    /// For a file's details (`forFile`) it waits only while the library is there but cannot be read, or iCloud Drive is
    /// missing; a Mac without any library opens the file at once. A group or a due item needs the library itself.
    func whenLibraryIsHere08(forFile: Bool = false, _ work: @escaping @MainActor () -> Void) {
        awaitLibrary08(LinkDoor08.shared.turn, tries: 0, forFile: forFile, work)
    }

    private func endWaitingLine08() {
        if let line = LinkDoor08.shared.waiting, notice == line { notice = nil }
        LinkDoor08.shared.waiting = nil
    }

    private func awaitLibrary08(_ mine: Int, tries: Int, forFile: Bool, _ work: @escaping @MainActor () -> Void) {
        guard mine == LinkDoor08.shared.turn else { return }
        pickUpLibrary()
        rootMissing = !FileManager.default.fileExists(atPath: root.path)
        // It should be here but is not yet. (A newer app's file never becomes readable here: no use waiting.)
        let coming = (store.readOnly && !libraryTooNew) || rootMissing
        if isDemo || (forFile ? !coming : hasRead || !library.groups.isEmpty) { endWaitingLine08(); work(); return }
        if !forFile {
            if libraryTooNew { endWaitingLine08(); say("This cannot open here: your groups were saved by a newer AMS File Mate. Update this Mac's app.", error: true); return }
            if startedEmpty { endWaitingLine08(); say("This cannot open now: the file with your groups could not be read.", error: true); return }
        }
        // No library file at all: a few seconds are enough. Otherwise up to a minute.
        guard tries < (coming ? 20 : 2) else {
            endWaitingLine08()
            say("Your groups and notes are not on this Mac yet. Click again in a moment.", error: true); return
        }
        if tries == 0 {
            say("Waiting for your groups and notes from iCloud. It opens when they are here.", seconds: 65)
            LinkDoor08.shared.waiting = notice
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            MainActor.assumeIsolated { self?.awaitLibrary08(mine, tries: tries + 1, forFile: forFile, work) }
        }
    }
}

// MARK: - What each link opens

extension AppModel {
    /// A name from a link, short enough for the line at the bottom.
    private static func short(_ name: String) -> String {
        let clean = GroupLink.cleanName(name)
        return clean.count > 60 ? clean.prefix(60) + "…" : clean
    }

    /// amsfilemate://file?path=…: the file's details.
    func openFileLink08(_ url: URL) {
        bringWindow08 { [self] in
            guard let path = AppLinks.path(from: url) else { say("This link does not name a file of your iCloud Drive.", error: true); return }
            openFile08(path) { [self] in openFileLink08(url) }
        }
    }

    func openFile08(_ path: String, again: @escaping @MainActor () -> Void) {
        whenLibraryIsHere08(forFile: true) { [self] in
            // A double click: its details are open already.
            if detailsPaths == [path] { return }
            let name = Self.short((path as NSString).lastPathComponent)
            guard entry(path).exists else { say("\(name) was not found. It may have been moved or removed.", error: true); return }
            whenNoSheet08(name, again: again) { search = ""; detailsPaths = [path] }
        }
    }

    /// amsfilemate://page/<name>.
    func openPageLink08(_ url: URL) {
        let wanted: Page
        switch url.lastPathComponent.lowercased() {
        case "folders": wanted = .folders
        case "tags": wanted = .tags
        case "groups": wanted = .groups
        case "recent": wanted = .recent
        case "inbox": wanted = .inbox
        case "calendar": wanted = .calendar
        case "settings": wanted = .settings
        default: wanted = .start
        }
        bringWindow08 { [self] in whenNoSheet08("The page", again: { [self] in openPageLink08(url) }) { search = ""; page = wanted } }
    }

    /// amsfilemate://due/<key> (the link in each Calendar item): the file's details or the group.
    func openDueLink08(_ url: URL) {
        bringWindow08 { [self] in
            let parts = (CalendarWorker05.key(of: url) ?? "").split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2, let id = UUID(uuidString: parts[1]) else { say("This link does not name a due file or group.", error: true); return }
            whenLibraryIsHere08 { [self] in
                if parts[0] == "file", let r = library.record(id: id), Rules.isSafePath(r.path) { openFile08(r.path) { [self] in openDueLink08(url) } }
                else if parts[0] == "group", case .group(let found, let joined) = library.findGroup(.init(id: id, name: "")) { showGroup08(found, joined: joined) { [self] in openDueLink08(url) } }
                else { say("This due item is not in this Mac's list. It was removed, or has not arrived from iCloud yet.", error: true) }
            }
        }
    }

    /// amsfilemate://group/<id>?name=<name>: the group's page (the link kept in a PARAGON project).
    func openGroupLink08(_ url: URL) {
        guard let request = GroupLink.request(from: url) else { return }
        bringWindow08 { [self] in
            guard request.id != nil || !request.name.isEmpty else { say("This link does not name a group.", error: true); return }
            whenLibraryIsHere08 { [self] in
                switch library.findGroup(request) {
                case .group(let id, let joined): showGroup08(id, joined: joined) { [self] in openGroupLink08(url) }
                case .several(let name): say("The group of this link is gone, and more than one group is called \"\(Self.short(name))\". Open it on the Groups page.", error: true)
                case .gone(let name):
                    say(name.isEmpty ? "The group of this link is not in this Mac's list. It was joined, removed, or has not arrived from iCloud yet."
                        : "The group \"\(Self.short(name))\" is not in this Mac's list. It was joined, removed, or has not arrived from iCloud yet.", error: true)
                }
            }
        }
    }

    func showGroup08(_ id: UUID, joined: String?, again: @escaping @MainActor () -> Void) {
        whenNoSheet08("The group", again: again) {
            search = ""
            page = .group(id)
            if let joined, let g = library.liveGroups.first(where: { $0.id == id }) {
                say("\(Self.short(joined)) was joined into \(Self.short(g.name)).", seconds: 8)
            }
        }
    }
}

// MARK: - A group into a PARAGON project

extension AppModel {
    /// Hands the group's link to PARAGON's project chooser. Nothing changes here; he picks the project (or Cancel) there.
    func groupToParagon08(_ id: UUID) {
        guard let g = library.liveGroups.first(where: { $0.id == id }) else { say("This group is gone.", error: true); return }
        guard !LinkDoor08.shared.handing, let chooser = GroupLink.chooser(id: id, name: g.name), let inbox = GroupLink.inbox(id: id, name: g.name) else { return }
        let space = NSWorkspace.shared
        let link: URL, words: String, old: Bool
        if space.urlForApplication(toOpen: chooser) != nil {
            (link, words, old) = (chooser, "Handed to PARAGON. Choose the project there. To take it out again later, do that in PARAGON.", false)
        } else if space.urlForApplication(toOpen: inbox) != nil {
            (link, words, old) = (inbox, "Update PARAGON to choose a project. Sent to its Inbox.", true)
        } else { say("PARAGON is not on this Mac.", error: true); return }
        // The invented demo never sends anything.
        if isDemo { say(words, error: old, seconds: 8); return }
        LinkDoor08.shared.handingSince = Date()
        space.open(link, configuration: NSWorkspace.OpenConfiguration()) { [weak self] _, error in
            let failed = error != nil
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    LinkDoor08.shared.handingSince = nil
                    if failed { self?.say("PARAGON did not open, so nothing was handed over. Try again.", error: true) }
                    else { self?.say(words, error: old, seconds: 8) }
                }
            }
        }
    }
}

/// "Add to PARAGON project…": in a group's right-click menu and its "Share and more" menu.
struct ParagonGroupButton08: View {
    @EnvironmentObject var model: AppModel
    let group: FileGroup

    var body: some View {
        Button { model.groupToParagon08(group.id) } label: { Label("Add to PARAGON project…", systemImage: "paperplane") }
            .help("A link to this group goes into the Material of a project you choose in PARAGON. Take it out again in PARAGON.")
            .accessibilityIdentifier("groupToParagon")
    }
}

// MARK: - The picture run's check of the links

extension Pictures {
    /// A link to a group by its id, one to a joined group and one that finds nothing (invented groups, demo only).
    @MainActor static func shots08(_ shot: Shot, main: NSWindow?) async {
        let model = AppModel.shared
        func check(_ id: String, _ ok: Bool) {
            print(ok ? "SCREEN OK \(id)" : "SCREEN MISSING \(id)")
            if !ok { Pictures.missing.append(id) }
        }
        let before = model.library
        let boat = model.library.addGroup(name: "Boat", colour: "blue", symbol: "sailboat")
        guard let house = model.library.liveGroups.first(where: { $0.name == "Summer house" }),
              let toBoat = URL(string: GroupLink.address(id: boat.id, name: "Boat")),
              let toNone = URL(string: GroupLink.address(id: UUID(), name: "Garden 100%")) else { check("groupLink", false); return }
        model.page = .start
        model.openGroupLink08(toBoat)
        try? await Task.sleep(nanoseconds: 700_000_000)
        check("groupLink", model.page == .group(boat.id))
        _ = model.library.joinGroups(boat.id, into: house.id)
        model.page = .start
        model.openGroupLink08(toBoat)
        try? await Task.sleep(nanoseconds: 700_000_000)
        check("groupLinkJoined", model.page == .group(house.id))
        await shot("check-group-link-joined", main)
        model.page = .start
        model.openGroupLink08(toNone)
        try? await Task.sleep(nanoseconds: 700_000_000)
        check("groupLinkGone", model.page == .start && model.notice?.isError == true)
        await shot("check-group-link-gone", main)
        model.groupToParagon08(house.id)
        await shot("check-group-to-paragon", main)
        model.library = before
        model.notice = nil
        model.page = .start
    }
}
