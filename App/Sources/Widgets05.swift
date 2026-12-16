import SwiftUI
import WidgetKit
import FileMateCore

// 0.5 — pick 18: desktop widgets (Due soon, Inbox count).
// The app writes a small snapshot into the shared group folder; the widget extension (App/Widgets) only reads it.

extension AppModel {
    /// After every save and every Inbox read: the widgets get the new numbers.
    /// Writes only when something the widgets show changed; never in the demo.
    func refreshWidgets05() {
        guard !isDemo else { return }
        let snap = WidgetSnapshot05(items: Self.widgetItems05(library), inboxCount: inbox.count, made: Date())
        if let last = Self.lastWidgetSnapshot05, last == snap { return }
        if Self.lastWidgetSnapshot05 == nil, let onDisk = WidgetSnapshot05.read(), onDisk == snap {
            Self.lastWidgetSnapshot05 = onDisk
            return
        }
        guard let url = WidgetSnapshot05.fileURL, let data = try? snap.encoded() else { return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            Self.lastWidgetSnapshot05 = snap
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            // The widgets keep their last numbers; nothing else depends on this file.
        }
    }

    @MainActor private static var lastWidgetSnapshot05: WidgetSnapshot05?

    /// Due files and groups (not done), soonest first. Three weeks ahead, so the widget stays right for a week without the app.
    static func widgetItems05(_ library: Library, now: Date = Date()) -> [WidgetSnapshot05.Item] {
        let until = now.addingTimeInterval(21 * 86400)
        let files = library.dueFiles.filter { $0.due! < until }.map { WidgetSnapshot05.Item(title: $0.name, day: $0.due!, kind: "file") }
        let groups = library.dueGroups.filter { $0.due! < until }.map { WidgetSnapshot05.Item(title: $0.name, day: $0.due!, kind: "group") }
        return Array((groups + files).sorted { $0.day < $1.day }.prefix(12))
    }
}
