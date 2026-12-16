import SwiftUI
import AppKit
import FileMateCore

// 0.5 — pick 16: the Finder panel can follow Finder. While the pin is on, the panel stays open after Save and,
// when Finder's selection changes, shows the new files — never throwing away changes that are not saved.
// Finder is asked about once a second, only while the pin is on, the panel is open and Finder is in front.

@MainActor
final class FollowFinder05: ObservableObject {
    static let shared = FollowFinder05()
    private static let key = "followFinder05"

    /// The pin (kept on this Mac).
    @Published var on = UserDefaults.standard.bool(forKey: FollowFinder05.key) {
        didSet { UserDefaults.standard.set(on, forKey: Self.key); if !on { waiting = false }; update() }
    }
    /// Finder has other files selected, but the panel has changes that are not saved.
    @Published var waiting = false

    private weak var panel: FinderPanel?
    private var timer: Timer?
    private var savedDraft: UUID?
    private var watching = false

    private func watch() {
        guard !watching else { return }
        watching = true
        NotificationCenter.default.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in FollowFinder05.shared.update() }
        }
    }

    /// FinderPanel.show calls this.
    func shown(_ p: FinderPanel) { panel = p; watch(); waiting = false; update() }
    /// FinderPanel.close calls this.
    func closed() { stop(); waiting = false }
    /// A Details save: the panel stays open after it while the pin is on.
    func saved(_ d: DetailsDraft) { savedDraft = d.id }

    /// The panel's Cancel and Save. With the pin on, Save keeps the panel open; so does Cancel while Finder has
    /// other files selected ("Save or Cancel first"). It then shows what Finder has selected now.
    func close(_ draft: DetailsDraft, _ close: () -> Void) {
        let saved = savedDraft == draft.id
        savedDraft = nil
        guard on, saved || waiting, let panel else { close(); return }
        waiting = false
        let model = AppModel.shared
        var paths = draft.paths
        if !model.isDemo, case .files(let urls) = FinderSelection.read() {
            let now = urls.compactMap { model.path(of: $0) }.filter { !$0.isEmpty }
            if !now.isEmpty { paths = now }
        }
        panel.state.content = .details(DetailsDraft(model: model, paths: paths))
    }

    func update() {
        let finderFront = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"
        var showsFiles = false
        if case .details? = panel?.state.content { showsFiles = panel?.panelWindow?.isVisible == true }
        if on && showsFiles && finderFront && !AppModel.shared.isDemo { start() } else { stop() }
    }

    private func start() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 1, repeats: true) { _ in Task { @MainActor in FollowFinder05.shared.tick() } }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        tick()
    }

    private func stop() { timer?.invalidate(); timer = nil }

    /// A question to Finder is on its way: the next tick waits for it.
    private var asking = false

    private func tick() {
        guard let panel, case .details? = panel.state.content, on else { stop(); return }
        guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" else { stop(); return }
        guard !asking else { return }
        asking = true
        // Off the main thread; a big selection: only its first 500 files.
        FinderSelection.readInBackground(limit: 500) { result in
            let me = FollowFinder05.shared
            me.asking = false
            me.apply(result)
        }
    }

    private func apply(_ result: FinderSelection.Result) {
        guard let panel, case .details(let draft)? = panel.state.content, on, timer != nil else { return }
        guard case .files(let urls) = result else { return }
        let model = AppModel.shared
        let paths = urls.compactMap { model.path(of: $0) }.filter { !$0.isEmpty }
        // Nothing selected, or nothing in iCloud Drive: the panel keeps what it shows.
        guard !paths.isEmpty else { return }
        let now = Set(paths), shown = Set(draft.paths)
        // Only the first 500 were asked for: the same big selection still shows (the panel keeps all of it).
        if now == shown || (urls.count >= 500 && now.isSubset(of: shown)) { waiting = false; return }
        if draft.hasChanges05(model) { waiting = true; return }
        waiting = false
        draft.cancel(in: model)
        panel.state.content = .details(DetailsDraft(model: model, paths: paths))
    }
}

extension DetailsDraft {
    /// Something was changed and not saved yet.
    func hasChanges05(_ model: AppModel) -> Bool {
        if tags != initialTags || groups != initialGroups || !createdGroups.isEmpty { return true }
        guard single else { return false }
        if links != initialLinks || note != initialNote { return true }
        let r = model.library.record(forPath: paths[0])
        return due != r?.due || (due != nil && (repeats != (r?.repeats ?? .never) || remindDays != (r?.remindDaysBefore ?? 0)))
    }
}

/// The pin above the panel's details: "Follow Finder".
struct FollowFinderBar05: View {
    @ObservedObject private var follow = FollowFinder05.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Button { follow.on.toggle() } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "scope")
                        Text("Follow Finder")
                    }
                    .font(.callout)
                    .foregroundStyle(follow.on ? Color.white : Palette.follow)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Capsule().fill(follow.on ? Palette.follow : Palette.follow.opacity(0.12)))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain).focusable(false)
                .help(follow.on ? "On: the panel stays open and shows the files you select in Finder. Click to switch it off."
                                : "Click to keep the panel open: it then shows the files you select in Finder.")
                .accessibilityLabel(follow.on ? "Follow Finder, on" : "Follow Finder, off")
                if follow.on {
                    Text("Shows what you select in Finder").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            if follow.waiting {
                Text("Finder has other files selected. Save or Cancel first.")
                    .font(.callout).foregroundStyle(Palette.remove).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("followFinderWait")
            }
        }
        .padding(.horizontal, 14).padding(.top, 10)
        .screenID("followFinder")
    }
}
