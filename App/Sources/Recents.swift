import SwiftUI
import FileMateCore

/// The latest 5 tags, groups and links used in Details and the panel: one-click chips there.
/// Kept on this Mac only. The demo copy keeps its own, so it never mixes with the real ones.
@MainActor
final class Recents: ObservableObject {
    static let shared = Recents()
    static let limit = 5
    private let defaults: UserDefaults

    @Published private(set) var tags: [String] = []
    @Published private(set) var groups: [UUID] = []
    @Published private(set) var links: [FileLink] = []

    init() {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-demo") || args.contains("-pictures"), let demo = UserDefaults(suiteName: "com.schabbauer.AMSFileMate.demo") {
            demo.removePersistentDomain(forName: "com.schabbauer.AMSFileMate.demo")
            defaults = demo
        } else {
            defaults = .standard
        }
        tags = defaults.stringArray(forKey: "recentTags") ?? []
        groups = (defaults.stringArray(forKey: "recentGroups") ?? []).compactMap(UUID.init(uuidString:))
        if let data = defaults.data(forKey: "recentLinks"), let list = try? JSONDecoder().decode([FileLink].self, from: data) { links = list }
    }

    func used(tags newTags: [String] = [], groups newGroups: [UUID] = [], links newLinks: [FileLink] = []) {
        if !newTags.isEmpty {
            tags = Picks.pushed(tags: newTags, onto: tags, limit: Self.limit)
            defaults.set(tags, forKey: "recentTags")
        }
        if !newGroups.isEmpty {
            groups = Picks.pushed(newGroups, onto: groups, limit: Self.limit) { $0 == $1 }
            defaults.set(groups.map(\.uuidString), forKey: "recentGroups")
        }
        if !newLinks.isEmpty {
            links = Picks.pushed(newLinks, onto: links, limit: Self.limit) { $0.kind == $1.kind && $0.target == $1.target }
            if let data = try? JSONEncoder().encode(links) { defaults.set(data, forKey: "recentLinks") }
        }
    }
}
