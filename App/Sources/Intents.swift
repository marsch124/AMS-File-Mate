import AppIntents
import Foundation
import FileMateCore

// 0.3: AMS File Mate's actions in Apple's Shortcuts app. They work on files of iCloud Drive only.

struct TagFilesIntent: AppIntent {
    static let title: LocalizedStringResource = "Tag Files"
    static let description = IntentDescription("Puts a tag on files of iCloud Drive, with AMS File Mate. The tag is Apple's own, the same as in Finder.")

    @Parameter(title: "Files") var files: [IntentFile]
    @Parameter(title: "Tag") var tag: String

    static var parameterSummary: some ParameterSummary { Summary("Tag \(\.$files) with \(\.$tag)") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = AppModel.shared
        let name = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        if let problem = FileTags.nameProblem(name) { throw ShortcutProblem(problem) }
        var done = 0
        for file in files {
            guard let u = file.fileURL, let p = model.path(of: u), !p.isEmpty else { continue }
            var names = model.tags(of: p).map(\.name)
            if !names.contains(where: { $0.lowercased() == name.lowercased() }) { names.append(name) }
            if model.setTags(names, on: p) { done += 1 }
        }
        model.tick += 1
        return .result(dialog: done == files.count ? "Tagged \(done) files with \(name)." : "Tagged \(done) of \(files.count) files; the others are not in iCloud Drive.")
    }
}

struct AddToGroupIntent: AppIntent {
    static let title: LocalizedStringResource = "Add Files to a Group"
    static let description = IntentDescription("Puts files of iCloud Drive in one of your AMS File Mate groups. The files stay where they are.")

    @Parameter(title: "Files") var files: [IntentFile]
    @Parameter(title: "Group name") var group: String

    static var parameterSummary: some ParameterSummary { Summary("Add \(\.$files) to the group \(\.$group)") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = AppModel.shared
        guard let g = model.library.activeGroups.first(where: { $0.name.lowercased() == group.trimmingCharacters(in: .whitespaces).lowercased() }) else {
            throw ShortcutProblem("There is no group called \(group).")
        }
        let paths = files.compactMap { $0.fileURL.flatMap(model.path(of:)) }.filter { !$0.isEmpty }
        model.setMember(paths, of: g.id, member: true)
        model.tick += 1
        return .result(dialog: "Added \(paths.count) files to \(g.name).")
    }
}

struct FilesWithTagIntent: AppIntent {
    static let title: LocalizedStringResource = "Find Files with a Tag"
    static let description = IntentDescription("Gives the files of iCloud Drive that carry a tag.")

    @Parameter(title: "Tag") var tag: String

    static var parameterSummary: some ParameterSummary { Summary("Find files tagged \(\.$tag)") }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[IntentFile]> {
        let model = AppModel.shared
        // Right after the app starts, the tags are still being read: wait a moment for them.
        for _ in 0..<40 where model.readingTags { try? await Task.sleep(nanoseconds: 250_000_000) }
        let key = model.tagIndex.keys.first { $0.lowercased() == tag.trimmingCharacters(in: .whitespaces).lowercased() }
        let paths = key.flatMap { model.tagIndex[$0] } ?? []
        return .result(value: paths.prefix(500).map { IntentFile(fileURL: model.url($0)) })
    }
}

struct ShortcutProblem: Error, CustomLocalizedStringResourceConvertible {
    let words: String
    init(_ words: String) { self.words = words }
    var localizedStringResource: LocalizedStringResource { LocalizedStringResource(stringLiteral: words) }
}
