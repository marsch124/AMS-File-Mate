import SwiftUI
import AppKit
import FileMateCore

// 0.5 — pick 17: the History page. What the app did to files, day by day (this Mac only, 90 days).

extension HistoryEntry.Kind {
    var symbol05: String {
        switch self {
        case .tagged: return "tag.fill"
        case .untagged: return "tag.slash"
        case .moved: return "arrow.right.circle.fill"
        case .renamed: return "pencil"
        case .removed: return "trash"
        case .putAway: return "tray.and.arrow.down.fill"
        case .grouped: return "square.stack.3d.up.fill"
        case .noted: return "note.text"
        }
    }

    @MainActor var colour05: Color {
        switch self {
        case .tagged, .untagged: return Palette.tags
        case .moved, .renamed: return Palette.folders
        case .removed: return Palette.remove
        case .putAway: return Palette.inbox
        case .grouped: return Palette.groups
        case .noted: return Palette.notes
        }
    }

    var word05: String {
        switch self {
        case .tagged: return "Tagged"
        case .untagged: return "Tag taken off"
        case .moved: return "Moved"
        case .renamed: return "Renamed"
        case .removed: return "Removed"
        case .putAway: return "Put away"
        case .grouped: return "Group"
        case .noted: return "Note or links"
        }
    }
}

struct HistoryPage: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        _ = model.historyTick
        let days = History.shared.log.days()
        return VStack(alignment: .leading, spacing: 0) {
            PageHeading(title: "History", symbol: "clock.arrow.circlepath", colour: Palette.history,
                        subtitle: "What the app did to your files, newest first. Kept on this Mac for 90 days.")
                .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 6)
            Divider()
            if days.isEmpty {
                Text("Nothing yet. When you tag, move, rename, group, note or remove files in the app, each step shows here.")
                    .foregroundStyle(.secondary).font(.callout).padding(12)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("historyEmpty")
                Spacer(minLength: 0)
            } else {
                List {
                    ForEach(days, id: \.day) { day in
                        Section(dayTitle(day.day)) {
                            ForEach(day.entries) { HistoryRow(entry: $0) }
                        }
                    }
                }
                .listStyle(.inset)
                .environment(\.defaultMinListRowHeight, 22)
            }
        }
        .screenID("historyPage")
    }

    private func dayTitle(_ day: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(day) { return "Today" }
        if cal.isDateInYesterday(day) { return "Yesterday" }
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate(cal.isDate(day, equalTo: Date(), toGranularity: .year) ? "EEEEdMMMM" : "EEEEdMMMMyyyy")
        return f.string(from: day)
    }
}

struct HistoryRow: View {
    @EnvironmentObject var model: AppModel
    let entry: HistoryEntry

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(entry.when, style: .time).font(.callout).monospacedDigit().foregroundStyle(.secondary).frame(width: 48, alignment: .leading)
            Image(systemName: entry.kind.symbol05).foregroundStyle(entry.kind.colour05).frame(width: 18)
                .help(entry.kind.word05).accessibilityLabel(entry.kind.word05)
            Text(entry.words).lineLimit(1)
            ForEach(entry.paths.prefix(3), id: \.self) { path in fileButton(path) }
            // A long step keeps only its first 200 files (its words say how many): then "and more".
            if entry.paths.count > 3 { Text(entry.paths.count >= History.mostPaths ? "and more" : "and \(entry.paths.count - 3) more").font(.callout).foregroundStyle(.secondary).fixedSize() }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 1)
    }

    /// A file name: click shows the file's details; a file that is gone is grey.
    private func fileButton(_ path: String) -> some View {
        let there = entry.kind != .removed && model.entry(path).exists
        return Button { model.detailsPaths = [path] } label: {
            Text((path as NSString).lastPathComponent).font(.callout).lineLimit(1)
                .foregroundStyle(there ? Palette.history : Color.secondary)
                .underline(there)
        }
        .buttonStyle(.plain)
        .disabled(!there)
        .help(there ? "Show this file: " + path.replacingOccurrences(of: "/", with: " › ") : "No longer here")
        .contextMenu { if there { FileMenu(paths: [path]) } }
    }
}
