import SwiftUI
import AppKit
import Carbon.HIToolbox
import ServiceManagement
import Quartz
import UserNotifications
import FileMateCore

@main
struct FileMateApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var model = AppModel.shared

    var body: some Scene {
        Window("AMS File Mate", id: "main") {
            MainView()
                .modifier(Links06Sheets())
                .environmentObject(model)
                .background(WindowOpenerCatcher())
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    model.cameToFront()
                }
        }
        .defaultSize(width: 920, height: 620)
        .commands {
            CommandGroup(replacing: .newItem) {
                // Off while a sheet is open: there ⌘N writes in the note.
                Button("New Group") { model.groupEdit = GroupEdit() }.keyboardShortcut("n", modifiers: .command)
                    .disabled(model.detailsPaths != nil || model.renaming != nil || model.groupEdit != nil)
            }
            // ⌘Z: in a text box it undoes the typing; elsewhere the last thing done to files, tags and groups.
            CommandGroup(replacing: .undoRedo) {
                Button(model.undoStep.map { "Undo \($0.words)" } ?? "Undo") { EditKeys.undo(model) }
                    .keyboardShortcut("z", modifiers: .command)
                Button("Redo") { NSApp.sendAction(Selector(("redo:")), to: nil, from: nil) }
                    .keyboardShortcut("z", modifiers: [.command, .shift])
            }
            // 0.6: ⌘V with a web link copied opens the link sheet; Edit › Paste Link does the same.
            PasteCommands06(model: model)
            CommandMenu("Group") {
                let id: UUID? = { if case .group(let id) = model.page, model.search.isEmpty { return id }; return nil }()
                Button("Make One PDF of Its PDFs…") { if let id { model.combinePDFs(id) } }
                    .keyboardShortcut("p", modifiers: [.command, .control, .option]).disabled(id == nil)
                Button("Send Its Files by Mail…") { if let id { model.emailGroup(id) } }
                    .keyboardShortcut("e", modifiers: [.command, .control, .option]).disabled(id == nil)
                Button("Make a Zip File…") { if let id { model.zipGroup(id) } }
                    .keyboardShortcut("z", modifiers: [.command, .control, .option]).disabled(id == nil)
                Button("Open All Its Files") { if let id, let g = model.library.liveGroups.first(where: { $0.id == id }) { askOpenAll(g, model: model) } }
                    .keyboardShortcut("o", modifiers: [.command, .option]).disabled(id == nil)
                Button("Copy All Its Files To…") { if let id { model.copyGroup(id) } }
                    .keyboardShortcut("c", modifiers: [.command, .control, .option]).disabled(id == nil)
            }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let panel = FinderPanel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-pictures"), i + 1 < args.count {
            Pictures.run(into: URL(fileURLWithPath: args[i + 1]), panel: panel)
            return
        }
        if args.contains("-night") { NSApp.appearance = NSAppearance(named: .darkAqua) }
        guard !AppModel.shared.isDemo else { return }
        Reminders.shared.start(AppModel.shared)
        AppModel.shared.runRules()
        // The Finder right-click item "File Mate…" (a Service; see NSServices in project.yml).
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
        FinderKey.shared.onPress = { [weak self] in self?.panel.showForFinderSelection() }
        FinderKey.shared.apply()
        // 0.7: links sent from Safari's Share menu — those that waited while the app was closed, and new ones at once.
        Share07State.listen()
        AppModel.shared.takeInShared07()
        AppModel.shared.writeShareChoices07()
    }

    /// Finder › right-click › File Mate…: the same panel as the Finder key, for the files clicked on.
    @objc func openFileMate(_ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        let urls = (pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        panel.show(for: urls)
    }

    /// 0.4.1: Finder › right-click › File Mate: tag set or group… (0.4.2: groups too): a small menu at the mouse;
    /// a click puts a tag set on the files, or puts them in a group (or takes them out). Files outside iCloud Drive are left out.
    @objc func tagSetFileMate(_ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        let urls = (pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        TagSetMenu.shared.show(for: urls)
    }

    /// The window can be closed; the app stays, so the Finder key keeps working.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    // Quick Look: the Mac's preview window asks the app who fills it.
    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }
    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = QuickLook.shared; panel.delegate = QuickLook.shared }
    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {}

    /// Check links: amsfilemate://panel (as the Finder key), amsfilemate://page/<start|folders|tags|groups|recent|inbox|calendar|settings>,
    /// amsfilemate://file?path=… (0.3, a file's details: the link Copy link makes).
    /// 0.3: files dropped on the app's Dock icon open the small panel for them.
    func application(_ application: NSApplication, open urls: [URL]) {
        let files = urls.filter(\.isFileURL)
        if !files.isEmpty { panel.show(for: files) }
        for url in urls where url.scheme == "amsfilemate" {
            let model = AppModel.shared
            switch url.host {
            case "file":
                guard let path = AppLinks.path(from: url) else { continue }
                NSApp.activate(ignoringOtherApps: true)
                model.search = ""
                if model.entry(path).exists { model.detailsPaths = [path] } else { model.say("\((path as NSString).lastPathComponent) was not found. It may have been moved or removed.", error: true) }
            case "panel": panel.showForFinderSelection()
            case "due": model.openDue05(url)   // 0.5: the link in an item of the Calendar app
            case "page":
                // 0.5: a desktop widget opens a page; the window may be closed, so open it again.
                NSApp.activate(ignoringOtherApps: true)
                if let w = NSApp.windows.first(where: { $0.canBecomeMain && $0.isVisible }) { w.makeKeyAndOrderFront(nil) } else { WindowOpener.open?() }
                model.search = ""
                switch url.lastPathComponent {
                case "folders": model.page = .folders
                case "tags": model.page = .tags
                case "groups": model.page = .groups
                case "recent": model.page = .recent
                case "inbox": model.page = .inbox
                case "calendar": model.page = .calendar
                case "settings": model.page = .settings
                default: model.page = .start
                }
            default: break
            }
        }
    }
}

// MARK: - The Finder key

/// ⌃⌥G from anywhere: opens the small panel for the files selected in Finder.
@MainActor
final class FinderKey {
    static let shared = FinderKey()
    static let words = "⌃⌥G"
    var onPress: (() -> Void)?
    /// False when another app already holds the key.
    private(set) var working = false
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?

    static var wanted: Bool {
        get { UserDefaults.standard.object(forKey: "finderKey") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "finderKey") }
    }

    func apply() {
        if let ref { UnregisterEventHotKey(ref); self.ref = nil }
        working = false
        guard Self.wanted else { return }
        if handler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                DispatchQueue.main.async { MainActor.assumeIsolated { FinderKey.shared.onPress?() } }
                return noErr
            }, 1, &spec, nil, &handler)
        }
        let id = EventHotKeyID(signature: OSType(0x414D_4646), id: 1)
        var newRef: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(kVK_ANSI_G), UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &newRef)
        if status == noErr, let newRef { ref = newRef; working = true }
    }
}

enum FinderSelection {
    enum Result { case files([URL]), notAllowed, failed(String) }

    /// Asks Finder which files are selected (waits for the answer). NSAppleScript is used on the main thread only.
    @MainActor
    static func read() -> Result { ask(limit: nil) }

    /// 0.5: Follow Finder's question: only the first `limit` files, asked on the next turn of the main thread.
    @MainActor
    static func readInBackground(limit: Int, _ done: @escaping @MainActor (Result) -> Void) {
        DispatchQueue.main.async { MainActor.assumeIsolated { done(ask(limit: limit)) } }
    }

    private static func ask(limit: Int?) -> Result {
        let cap = limit.map { "if n > \($0) then set n to \($0)" } ?? ""
        let source = """
        tell application "Finder"
            set picked to selection as alias list
            set n to count of picked
            \(cap)
            set out to ""
            repeat with i from 1 to n
                set out to out & POSIX path of (item i of picked) & linefeed
            end repeat
            return out
        end tell
        """
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else { return .failed("The question to Finder could not be made.") }
        let answer = script.executeAndReturnError(&error)
        if let error {
            let number = error[NSAppleScript.errorNumber] as? Int ?? 0
            if number == -1743 { return .notAllowed }
            return .failed((error[NSAppleScript.errorMessage] as? String) ?? "Finder did not answer.")
        }
        let lines = (answer.stringValue ?? "").split(separator: "\n").map(String.init)
        return .files(lines.map { URL(fileURLWithPath: $0) })
    }
}

/// What the small panel shows.
enum PanelContent {
    case details(DetailsDraft)
    case message(title: String, text: String, settingsButton: Bool)
}

@MainActor
final class PanelState: ObservableObject {
    @Published var content: PanelContent?
}

/// The small floating window the Finder key opens.
@MainActor
final class FinderPanel: NSObject, NSWindowDelegate {
    private var window: NSPanel?
    let state = PanelState()

    func showForFinderSelection() {
        switch FinderSelection.read() {
        case .notAllowed:
            show(.message(title: "AMS File Mate may not ask Finder",
                          text: "Allow it in System Settings › Privacy & Security › Automation › AMS File Mate › Finder. Then press \(FinderKey.words) again.",
                          settingsButton: true))
        case .failed(let why):
            show(.message(title: "Finder did not answer", text: why, settingsButton: false))
        case .files(let urls):
            show(for: urls)
        }
    }

    /// The panel for these files (from the Finder key or Finder's right-click item).
    func show(for urls: [URL]) {
        let model = AppModel.shared
        do {
            if urls.isEmpty {
                show(.message(title: "Nothing is selected in Finder", text: "Select one or more files in Finder, then press \(FinderKey.words) again, or right-click them and choose File Mate….", settingsButton: false))
                return
            }
            let paths = urls.compactMap { model.path(of: $0) }.filter { !$0.isEmpty }
            if paths.isEmpty {
                show(.message(title: "Not in iCloud Drive",
                              text: urls.count == 1 ? "\"\(urls[0].lastPathComponent)\" is not in iCloud Drive. AMS File Mate works with the files of iCloud Drive."
                                                    : "These \(urls.count) files are not in iCloud Drive. AMS File Mate works with the files of iCloud Drive.",
                              settingsButton: false))
                return
            }
            let draft = DetailsDraft(model: model, paths: paths)
            if paths.count < urls.count {
                let left = urls.count - paths.count
                draft.message = left == 1 ? "One selected file is not in iCloud Drive and is left out." : "\(left) selected files are not in iCloud Drive and are left out."
            }
            show(.details(draft))
        }
    }

    func show(_ content: PanelContent) {
        if case .details(let old)? = state.content { old.cancel(in: AppModel.shared) }
        state.content = content
        if window == nil {
            // No title bar: the panel draws its own frame — a clear border and a deep shadow — so it stands out
            // from the windows behind it, by day and by night. It can be moved by its background.
            let p = KeyPanel(contentRect: NSRect(x: 0, y: 0, width: 440 + 2 * PanelFrame<EmptyView>.margin, height: 300),
                             styleMask: [.borderless], backing: .buffered, defer: false)
            p.title = "AMS File Mate"
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = false
            p.isMovableByWindowBackground = true
            p.isFloatingPanel = true
            p.level = .floating
            p.hidesOnDeactivate = false
            p.isReleasedWhenClosed = false
            p.delegate = self
            let host = NSHostingController(rootView: PanelView(close: { [weak self] in self?.close() },
                                                               resize: { [weak self] height in self?.fit(height: height) })
                .environmentObject(AppModel.shared).environmentObject(state))
            // 0.3: the panel is sized by its content's measured height, a step later — never by SwiftUI's own
            // window sizing, which could resize the panel without end and crash the app (seen on 16 Dec 2026).
            host.sizingOptions = []
            p.contentViewController = host
            window = p
        }
        guard let window else { return }
        window.layoutIfNeeded()
        // Near the mouse, kept on its screen.
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        if let visible = screen?.visibleFrame {
            let size = window.frame.size
            let x = min(max(mouse.x - size.width / 2, visible.minX + 8), visible.maxX - size.width - 8)
            let y = min(max(mouse.y - size.height / 2, visible.minY + 8), visible.maxY - size.height - 8)
            window.setFrameOrigin(NSPoint(x: x, y: y))
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        FollowFinder05.shared.shown(self)
    }

    func close() {
        window?.orderOut(nil)
        state.content = nil
        FollowFinder05.shared.closed()
    }

    /// Makes the panel as tall as its content, kept on its screen. Done a step later, and only for a real change.
    private func fit(height: CGFloat) {
        DispatchQueue.main.async { [weak self] in
            guard let window = self?.window else { return }
            let visible = (window.screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
            let h = min(height, visible.height)
            guard abs(window.frame.height - h) > 0.5 else { return }
            var frame = window.frame
            frame.origin.y += frame.height - h   // the top stays where it is
            frame.size.height = h
            frame.size.width = 440 + 2 * PanelFrame<EmptyView>.margin
            if frame.minY < visible.minY { frame.origin.y = visible.minY }
            if frame.maxY > visible.maxY { frame.origin.y = visible.maxY - frame.height }
            window.setFrame(frame, display: true)
        }
    }

    func windowWillClose(_ notification: Notification) {
        if case .details(let draft)? = state.content { draft.cancel(in: AppModel.shared) }
        state.content = nil
    }

    var panelWindow: NSWindow? { window }
}

struct PanelView: View {
    @EnvironmentObject var state: PanelState
    let close: () -> Void
    let resize: (CGFloat) -> Void

    var body: some View {
        PanelFrame(resize: resize) {
            switch state.content {
            case .details(let draft):
                // 0.5: the "Follow Finder" pin; with it on, Save keeps the panel open.
                VStack(alignment: .leading, spacing: 0) {
                    FollowFinderBar05()
                    DetailsView(draft: draft, close: { FollowFinder05.shared.close(draft, close) }).id(draft.id)
                }
            case .message(let title, let text, let settingsButton):
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        ColourSquare(symbol: "exclamationmark", colour: Palette.guide, size: 26)
                        Text(title).font(.headline).foregroundStyle(Palette.guide)
                    }
                    Text(text).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        if settingsButton {
                            Button {
                                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") { NSWorkspace.shared.open(url) }
                            } label: { HStack { Text("Open System Settings"); KeyHint(key: "⌘O") }.frame(maxWidth: .infinity) }
                            .keyboardShortcut("o", modifiers: .command)
                        }
                        Button(action: close) { HStack { Text("Close"); KeyHint(key: "esc") }.frame(maxWidth: .infinity) }
                            .buttonStyle(.borderedProminent).tint(Palette.guide).keyboardShortcut(.cancelAction)
                    }
                    .controlSize(.large)
                }
                .padding(14)
                .accessibilityIdentifier("panelMessage")
            case nil:
                Color.clear.frame(height: 10)
            }
        }
    }
}

/// A borderless panel that can still take typing.
final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// The panel's own frame: window colour, a clear border and a deep shadow around it.
struct PanelFrame<Content: View>: View {
    static var margin: CGFloat { 28 }
    @Environment(\.colorScheme) private var scheme
    var resize: (CGFloat) -> Void = { _ in }
    @ViewBuilder var content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let maxContent = ((NSScreen.main?.visibleFrame.height ?? 800) - 2 * PanelFrame<EmptyView>.margin - 16)
        // Taller than the screen: the parts scroll inside the panel.
        ScrollView(.vertical) {
            content()
                .frame(width: 440)
                .fixedSize(horizontal: false, vertical: true)
                .background(GeometryReader { g in Color.clear.preference(key: PanelHeight.self, value: g.size.height) })
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: 440)
        .frame(maxHeight: maxContent)
        .background(shape.fill(Color(nsColor: .windowBackgroundColor)))
        .clipShape(shape)
        .overlay(shape.strokeBorder(scheme == .dark ? Color.white.opacity(0.55) : Color.black.opacity(0.45), lineWidth: 1.5))
        .shadow(color: .black.opacity(scheme == .dark ? 0.8 : 0.5), radius: 20, y: 9)
        .padding(PanelFrame<EmptyView>.margin)
        .frame(maxHeight: .infinity, alignment: .top)
        .onPreferenceChange(PanelHeight.self) { h in resize(min(h, maxContent) + 2 * PanelFrame<EmptyView>.margin) }
    }
}

struct PanelHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

// MARK: - Open at login

@MainActor
enum LoginStart {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    /// Returns why it could not be changed, or nil.
    static func set(_ on: Bool) -> String? {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return nil
        } catch {
            return "Could not change this: \(error.localizedDescription)"
        }
    }
}


/// The keys of the Edit menu.
@MainActor
enum EditKeys {
    /// Typing first: in a text box with something to undo, ⌘Z undoes the typing. Otherwise the last thing done in the app.
    static func undo(_ model: AppModel) {
        if let editor = NSApp.keyWindow?.firstResponder as? NSTextView, editor.isEditable, editor.undoManager?.canUndo == true {
            NSApp.sendAction(Selector(("undo:")), to: nil, from: nil)
        } else if model.undoStep != nil {
            model.undo()
        } else {
            NSSound.beep()
        }
    }
}


// MARK: - Finder's right-click "File Mate: tag set…" (0.4.1)

/// The small menu of tag sets that Finder's second right-click item opens at the mouse.
@MainActor
final class TagSetMenu: NSObject {
    static let shared = TagSetMenu()
    private var paths: [String] = []
    private var outside = 0
    fileprivate var currentPaths: [String] { paths }

    func show(for urls: [URL]) {
        let model = AppModel.shared
        paths = []; outside = 0
        for u in urls {
            if let p = model.path(of: u), !p.isEmpty, !model.isFixed(p) { paths.append(p) } else { outside += 1 }
        }
        let sets = model.library.liveTagSets
        let menu = NSMenu()
        menu.autoenablesItems = false
        let head = NSMenuItem(title: paths.isEmpty ? "No file here is in iCloud Drive" :
                                (paths.count == 1 ? "\((paths[0] as NSString).lastPathComponent)" : "\(paths.count) files"),
                              action: nil, keyEquivalent: "")
        head.isEnabled = false
        menu.addItem(head)
        if outside > 0 && !paths.isEmpty {
            let note = NSMenuItem(title: outside == 1 ? "1 file is not in iCloud Drive and stays as it is" : "\(outside) files are not in iCloud Drive and stay as they are",
                                  action: nil, keyEquivalent: "")
            note.isEnabled = false
            menu.addItem(note)
        }
        menu.addItem(.separator())
        let setsHead = NSMenuItem(title: "Put a tag set on", action: nil, keyEquivalent: "")
        setsHead.isEnabled = false
        menu.addItem(setsHead)
        if sets.isEmpty {
            let none = NSMenuItem(title: "No tag sets yet. Make one in AMS File Mate › Tags.", action: nil, keyEquivalent: "")
            none.isEnabled = false
            menu.addItem(none)
        } else {
            for set in sets {
                let group = set.group.flatMap { id in model.library.activeGroups.first { $0.id == id }?.name }
                let item = NSMenuItem(title: set.name, action: #selector(pick(_:)), keyEquivalent: "")
                item.target = self
                item.isEnabled = !paths.isEmpty
                item.representedObject = set.id.uuidString
                item.toolTip = (set.tags + (group.map { ["group " + $0] } ?? [])).joined(separator: ", ")
                item.image = NSImage(systemSymbolName: "tag.circle", accessibilityDescription: nil)
                let words = set.tags.joined(separator: " + ") + (group.map { " · group \($0)" } ?? "")
                item.attributedTitle = NSAttributedString(string: set.name + "   ", attributes: [.font: NSFont.menuFont(ofSize: 0)])
                    .appending(NSAttributedString(string: words, attributes: [.font: NSFont.menuFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor]))
                menu.addItem(item)
            }
        }
        // 0.4.2: groups. A tick = every file is in it already; a click then takes them out.
        menu.addItem(.separator())
        let groupsHead = NSMenuItem(title: "Put in a group", action: nil, keyEquivalent: "")
        groupsHead.isEnabled = false
        menu.addItem(groupsHead)
        for g in model.library.activeGroups {
            let all = !paths.isEmpty && paths.allSatisfy { p in model.library.groups(ofPath: p).contains { $0.id == g.id } }
            let item = NSMenuItem(title: g.name, action: #selector(pickGroup(_:)), keyEquivalent: "")
            item.target = self
            item.isEnabled = !paths.isEmpty
            item.representedObject = g.id.uuidString
            item.state = all ? .on : .off
            item.toolTip = all ? "Already in this group. Click to take them out." : "Click to put them in this group. Nothing is moved."
            let image = NSImage(systemSymbolName: g.symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(paletteColors: [NSColor(Palette.colour(named: g.colour))]))
            item.image = image
            menu.addItem(item)
        }
        let newGroup = NSMenuItem(title: "New group…", action: #selector(makeGroup), keyEquivalent: "")
        newGroup.target = self
        newGroup.isEnabled = !paths.isEmpty
        newGroup.image = NSImage(systemSymbolName: "plus", accessibilityDescription: nil)
        menu.addItem(newGroup)
        menu.addItem(.separator())
        let cancel = NSMenuItem(title: "Cancel", action: nil, keyEquivalent: "")
        cancel.isEnabled = true
        menu.addItem(cancel)
        NSApp.activate(ignoringOtherApps: true)
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    @objc private func pick(_ sender: NSMenuItem) {
        let model = AppModel.shared
        guard let raw = sender.representedObject as? String, let id = UUID(uuidString: raw),
              let set = model.library.liveTagSets.first(where: { $0.id == id }), !paths.isEmpty else { return }
        model.apply(set: set, to: paths)
        let words = paths.count == 1 ? "\(set.name) is on \((paths[0] as NSString).lastPathComponent)." : "\(set.name) is on \(paths.count) files."
        model.say(words, undo: true)
        let content = UNMutableNotificationContent()
        content.title = "Tag set put on"
        content.body = words
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "tagset-\(UUID().uuidString)", content: content, trigger: nil))
    }
}

extension TagSetMenu {
    @objc fileprivate func pickGroup(_ sender: NSMenuItem) {
        let model = AppModel.shared
        guard let raw = sender.representedObject as? String, let id = UUID(uuidString: raw),
              let g = model.library.activeGroups.first(where: { $0.id == id }), !currentPaths.isEmpty else { return }
        let out = sender.state == .on
        model.setMember(currentPaths, of: id, member: !out)
        model.tick += 1
        let n = currentPaths.count
        let what = n == 1 ? (currentPaths[0] as NSString).lastPathComponent : "\(n) files"
        let words = out ? "\(what) taken out of \(g.name)." : "\(what) put in \(g.name)."
        model.say(words, undo: true)
        let content = UNMutableNotificationContent()
        content.title = out ? "Taken out of a group" : "Put in a group"
        content.body = words
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "group-\(UUID().uuidString)", content: content, trigger: nil))
    }

    /// New group…: the app comes to the front with the group editor; the files go in once it is saved.
    @objc fileprivate func makeGroup() {
        let model = AppModel.shared
        guard !currentPaths.isEmpty else { return }
        NSApp.activate(ignoringOtherApps: true)
        // The window may be closed: open it again, then show the group editor in it.
        if let w = NSApp.windows.first(where: { $0.canBecomeMain && $0.isVisible }) { w.makeKeyAndOrderFront(nil) } else { WindowOpener.open?() }
        model.search = ""
        model.groupEdit = GroupEdit(addPaths: currentPaths)
    }
}

private extension NSAttributedString {
    func appending(_ other: NSAttributedString) -> NSAttributedString {
        let m = NSMutableAttributedString(attributedString: self); m.append(other); return m
    }
}

/// 0.4.2: keeps SwiftUI's "open the main window" at hand for code outside the views (Finder's right-click menu).
@MainActor enum WindowOpener { static var open: (() -> Void)? }

private struct WindowOpenerCatcher: View {
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Color.clear.onAppear { WindowOpener.open = { openWindow(id: "main") } }
    }
}
