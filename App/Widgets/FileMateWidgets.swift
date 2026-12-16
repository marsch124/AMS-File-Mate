import SwiftUI
import WidgetKit

// 0.5 — pick 18: the desktop widgets. They only read the snapshot the app writes (WidgetSnapshot05).

@main
struct FileMateWidgets: WidgetBundle {
    var body: some Widget {
        DueSoonWidget()
        InboxWidget()
    }
}

// MARK: - Timeline

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot05?
}

/// One entry now and one at each of the next seven midnights, so "Today", "Tomorrow" and "Overdue" stay right
/// while the app is closed. The app asks for a fresh timeline whenever its numbers change.
struct SnapshotProvider: TimelineProvider {
    var sample: WidgetSnapshot05 {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        func day(_ n: Int) -> Date { cal.date(byAdding: .day, value: n, to: today) ?? today }
        return WidgetSnapshot05(items: [.init(title: "Tax return 2026", day: day(0), kind: "group"),
                                        .init(title: "Lease contract.pdf", day: day(1), kind: "file"),
                                        .init(title: "Garden plans", day: day(4), kind: "group"),
                                        .init(title: "Insurance letter.pdf", day: day(9), kind: "file")],
                                inboxCount: 7, made: Date())
    }

    func placeholder(in context: Context) -> SnapshotEntry { SnapshotEntry(date: Date(), snapshot: sample) }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        completion(SnapshotEntry(date: Date(), snapshot: context.isPreview ? (WidgetSnapshot05.read() ?? sample) : WidgetSnapshot05.read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let snap = WidgetSnapshot05.read()
        let cal = Calendar.current
        let now = Date()
        let today = cal.startOfDay(for: now)
        var entries = [SnapshotEntry(date: now, snapshot: snap)]
        for n in 1...7 {
            if let d = cal.date(byAdding: .day, value: n, to: today) { entries.append(SnapshotEntry(date: d, snapshot: snap)) }
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

// MARK: - Colours (the app's part colours, by day and by night)

enum WidgetColour {
    /// Palette.due ("grape") and Palette.inbox ("cobalt").
    static func due(_ scheme: ColorScheme) -> Color { hex(scheme == .dark ? 0xA987E6 : 0x5E2E91) }
    static func inbox(_ scheme: ColorScheme) -> Color { hex(scheme == .dark ? 0x6E9BFF : 0x0047AB) }
    private static func hex(_ v: UInt32) -> Color {
        Color(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

// MARK: - Due soon (small + medium)

struct DueSoonWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DueSoon", provider: SnapshotProvider()) { DueSoonView(entry: $0) }
            .configurationDisplayName("Due soon")
            .description("Files and groups due in the next two weeks, or past due.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct DueSoonView: View {
    let entry: SnapshotEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let colour = WidgetColour.due(scheme)
        let items = entry.snapshot?.dueSoon(now: entry.date) ?? []
        let shown = Array(items.prefix(family == .systemSmall ? 3 : 4))
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: "calendar.badge.clock").foregroundStyle(colour)
                Text("Due soon").font(.headline).foregroundStyle(colour)
                Spacer(minLength: 0)
                if items.count > shown.count {
                    Text("+\(items.count - shown.count) more").font(.caption2).foregroundStyle(.secondary)
                }
            }
            .widgetAccentable()
            if entry.snapshot == nil {
                Spacer(minLength: 0)
                Text("Open AMS File Mate once to fill this widget.").font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            } else if shown.isEmpty {
                Spacer(minLength: 0)
                Text("Nothing due in the next two weeks").font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            } else {
                ForEach(shown, id: \.self) { item in row(item, colour: colour) }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) { Color(nsColor: .windowBackgroundColor) }
        .widgetURL(URL(string: "amsfilemate://page/start"))
    }

    @ViewBuilder private func row(_ item: WidgetSnapshot05.Item, colour: Color) -> some View {
        let words = WidgetSnapshot05.dayWords(item.day, now: entry.date)
        if family == .systemSmall {
            VStack(alignment: .leading, spacing: 0) {
                Text(item.title).font(.caption).lineLimit(1)
                Text(words).font(.caption2).fontWeight(words == "Overdue" ? .bold : .regular).foregroundStyle(.secondary)
            }
        } else {
            HStack(spacing: 6) {
                Image(systemName: item.kind == "group" ? "square.stack.3d.up" : "doc")
                    .font(.caption).foregroundStyle(colour).frame(width: 14)
                Text(item.title).font(.callout).lineLimit(1)
                Spacer(minLength: 4)
                Text(words).font(.caption).fontWeight(words == "Overdue" ? .bold : .regular).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Inbox (small)

struct InboxWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Inbox", provider: SnapshotProvider()) { InboxView(entry: $0) }
            .configurationDisplayName("Inbox")
            .description("How many new files wait in the Inbox to be put away.")
            .supportedFamilies([.systemSmall])
    }
}

struct InboxView: View {
    let entry: SnapshotEntry
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let colour = WidgetColour.inbox(scheme)
        let count = entry.snapshot?.inboxCount ?? 0
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: "tray.and.arrow.down.fill").foregroundStyle(colour)
                Text("Inbox").font(.headline).foregroundStyle(colour)
            }
            .widgetAccentable()
            Spacer(minLength: 0)
            if entry.snapshot == nil {
                Text("Open AMS File Mate once to fill this widget.").font(.caption).foregroundStyle(.secondary)
            } else {
                Text("\(count)").font(.system(size: 40, weight: .semibold, design: .rounded)).foregroundStyle(colour)
                    .contentTransition(.numericText())
                Text(count == 0 ? "Nothing new to put away" : count == 1 ? "new file to put away" : "new files to put away")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) { Color(nsColor: .windowBackgroundColor) }
        .widgetURL(URL(string: "amsfilemate://page/inbox"))
    }
}
