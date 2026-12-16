import Foundation

// 0.5 — pick 18: what the app hands to its desktop widgets. Compiled into the app and into the widget extension.

/// A small file in the shared group folder: the next due files and groups, and the Inbox count.
struct WidgetSnapshot05: Codable, Equatable {
    struct Item: Codable, Equatable, Hashable {
        /// The file's or the group's name.
        var title: String
        /// Its (next) due day.
        var day: Date
        /// "file" or "group".
        var kind: String
    }
    var items: [Item]
    var inboxCount: Int
    /// When the app wrote it (not compared: a new time alone is no reason to write).
    var made: Date

    static func == (a: Self, b: Self) -> Bool { a.items == b.items && a.inboxCount == b.inboxCount }

    /// The shared group folder (~/Library/Group Containers/D24ENP83QQ.amsfilemate). Team-prefixed, so macOS allows it without a profile.
    static let group = "D24ENP83QQ.amsfilemate"
    static var fileURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appendingPathComponent("widgets.json")
    }

    static func read() -> WidgetSnapshot05? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(WidgetSnapshot05.self, from: data)
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }

    /// The items due in the next two weeks seen from `now`, or past due, soonest first.
    func dueSoon(now: Date = Date(), calendar: Calendar = .current) -> [Item] {
        let soon = calendar.date(byAdding: .day, value: 14, to: calendar.startOfDay(for: now)) ?? now
        return items.filter { $0.day < soon }.sorted { $0.day < $1.day }
    }

    /// "Overdue", "Today", "Tomorrow" or "Wed 23 Dec".
    static func dayWords(_ day: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let today = calendar.startOfDay(for: now)
        let d = calendar.startOfDay(for: day)
        if d < today { return "Overdue" }
        if d == today { return "Today" }
        if calendar.date(byAdding: .day, value: 1, to: today) == d { return "Tomorrow" }
        return day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }
}
