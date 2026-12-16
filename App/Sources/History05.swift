import Foundation
import AppKit
import SwiftUI
import FileMateCore

// 0.5 — pick 17: what the app did to files, day by day. Kept on this Mac only (Application Support), 90 days.

@MainActor
final class History {
    static let shared = History()
    private(set) var log = HistoryLog()
    private var file: URL?

    func start(demo: Bool) {
        let fm = FileManager.default
        let folder = demo ? fm.temporaryDirectory.appendingPathComponent("AMS File Mate Demo")
            : fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("AMS File Mate")
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        file = folder.appendingPathComponent("history.json")
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        if let file, let data = try? Data(contentsOf: file), let l = try? d.decode(HistoryLog.self, from: data) { log = l }
    }

    func add(_ e: HistoryEntry) {
        log.add(e)
        guard let file else { return }
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        if let data = try? enc.encode(log) { try? data.write(to: file, options: .atomic) }
    }
}

extension AppModel {
    /// Notes one step in the History page: what was done, in plain words, and to which files.
    func log(_ kind: HistoryEntry.Kind, _ words: String, _ paths: [String]) {
        History.shared.add(HistoryEntry(kind: kind, words: words, paths: paths))
        historyTick += 1
    }
}

extension Pictures {
    typealias Shot = (String, NSWindow?) async -> Void

    /// A screen test by identifier: says in the picture run's output whether the screen shows the element.
    @MainActor static func expect(_ id: String, in window: NSWindow?) {
        func find(_ el: Any, depth: Int) -> Bool {
            guard depth < 60, let p = el as? NSAccessibilityProtocol else { return false }
            if p.accessibilityIdentifier() == id { return true }
            let kids = p.accessibilityChildren() ?? []
            return kids.contains { find($0, depth: depth + 1) }
        }
        let ok = ScreenIDs.shown.contains(id) || (window.map { find($0, depth: 0) } ?? false)
        print(ok ? "SCREEN OK \(id)" : "SCREEN MISSING \(id)")
        if !ok { Pictures.missing.append(id) }
    }
    @MainActor static var missing: [String] = []
}

/// 0.5: the screen checks of the picture run. SwiftUI builds its accessibility elements only for an accessibility app,
/// so a view marked with `screenID` also notes itself here while it is on screen.
@MainActor enum ScreenIDs { static var shown = Set<String>() }

extension View {
    /// The accessibility identifier, also checked by `Pictures.expect` (screen test by identifier).
    func screenID(_ id: String) -> some View {
        accessibilityIdentifier(id)
            .onAppear { ScreenIDs.shown.insert(id) }
            .onDisappear { ScreenIDs.shown.remove(id) }
    }
}
