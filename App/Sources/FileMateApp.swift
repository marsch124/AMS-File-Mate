import SwiftUI
import AppKit
import Carbon.HIToolbox
import ServiceManagement
import FileMateCore

@main
struct FileMateApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var model = AppModel.shared

    var body: some Scene {
        Window("AMS File Mate", id: "main") {
            MainView()
                .environmentObject(model)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    model.cameToFront()
                }
        }
        .defaultSize(width: 920, height: 620)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Group") { model.groupEdit = GroupEdit() }.keyboardShortcut("n", modifiers: .command)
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
        FinderKey.shared.onPress = { [weak self] in self?.panel.showForFinderSelection() }
        FinderKey.shared.apply()
    }

    /// The window can be closed; the app stays, so the Finder key keeps working.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Check links: amsfilemate://panel (as the Finder key), amsfilemate://page/<start|folders|tags|groups|recent|settings>.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls where url.scheme == "amsfilemate" {
            let model = AppModel.shared
            switch url.host {
            case "panel": panel.showForFinderSelection()
            case "page":
                model.search = ""
                switch url.lastPathComponent {
                case "folders": model.page = .folders
                case "tags": model.page = .tags
                case "groups": model.page = .groups
                case "recent": model.page = .recent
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

    /// Asks Finder which files are selected.
    @MainActor
    static func read() -> Result {
        let source = """
        tell application "Finder"
            set picked to selection as alias list
            set out to ""
            repeat with one in picked
                set out to out & POSIX path of one & linefeed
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
        let model = AppModel.shared
        switch FinderSelection.read() {
        case .notAllowed:
            show(.message(title: "AMS File Mate may not ask Finder",
                          text: "Allow it in System Settings › Privacy & Security › Automation › AMS File Mate › Finder. Then press \(FinderKey.words) again.",
                          settingsButton: true))
        case .failed(let why):
            show(.message(title: "Finder did not answer", text: why, settingsButton: false))
        case .files(let urls):
            if urls.isEmpty {
                show(.message(title: "Nothing is selected in Finder", text: "Select one or more files in Finder, then press \(FinderKey.words) again.", settingsButton: false))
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
            let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 440, height: 300),
                            styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            p.title = "AMS File Mate"
            p.isFloatingPanel = true
            p.level = .floating
            p.hidesOnDeactivate = false
            p.isReleasedWhenClosed = false
            p.delegate = self
            let host = NSHostingController(rootView: PanelView(close: { [weak self] in self?.close() })
                .environmentObject(AppModel.shared).environmentObject(state))
            host.sizingOptions = [.preferredContentSize]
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
    }

    func close() {
        window?.orderOut(nil)
        state.content = nil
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

    var body: some View {
        Group {
            switch state.content {
            case .details(let draft):
                DetailsView(draft: draft, close: close).id(draft.id)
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
                            } label: { Text("Open System Settings").frame(maxWidth: .infinity) }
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
        .frame(width: 440)
    }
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
