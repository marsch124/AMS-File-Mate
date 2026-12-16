import SwiftUI
import FileMateCore

// "How it works" and "What's new" of AMS File Mate. Everything to edit is in the lists of `GuideData`:
// `parts` (one picture and a few one-sentence lines per part), `signs` and `releases` (newest first).

enum Guide {
    static var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1" }
    static var build: String { Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1" }
}

/// One line under a picture: one short sentence. A number ties it to the numbered circle on the picture.
struct GuideLine: Identifiable {
    let id = UUID()
    let number: Int?
    let text: String
    init(_ text: String) { number = nil; self.text = text }
    init(_ number: Int, _ text: String) { self.number = number; self.text = text }
}

/// One part of "How it works".
struct GuidePart: Identifiable {
    var id: String { title }
    let title: String
    let symbol: String
    let colour: Color
    /// The picture's name: "<name>-day.png" and "<name>-night.png" in the app. nil = no picture.
    let picture: String?
    let lines: [GuideLine]
    /// Numbered circles on the picture: number, and the place as 0…1 from the left and from the top.
    var marks: [(number: Int, x: Double, y: Double)] = []
}

/// A sign in "Signs in this app".
struct GuideSign: Identifiable {
    let id = UUID()
    let sample: AnyView
    let meaning: String
    init<V: View>(_ sample: V, _ meaning: String) { self.sample = AnyView(sample); self.meaning = meaning }
}

/// One version in "What's new": small headings, each with plain-word bullets.
struct Release: Identifiable {
    var id: String { version }
    let version: String
    let date: String
    let sections: [(heading: String, items: [String])]
}

enum GuideData {
    static let parts: [GuidePart] = [
        GuidePart(title: "The start page", symbol: "square.grid.2x2.fill", colour: Palette.start, picture: "guide-start", lines: [
            GuideLine(1, "Groups: your own lists of files from any folders. Click one to see its files."),
            GuideLine(2, "Tags: Apple's own tags, with how many files carry each."),
            GuideLine(3, "Recent files: what you last opened, tagged or noted here. Click one for its details."),
            GuideLine(4, "Search finds files by name, tag, group or note. ⌘F jumps there."),
            GuideLine(5, "The side list opens each page; ⌘1 to ⌘6 do the same."),
        ], marks: [(1, 0.305, 0.138), (2, 0.285, 0.29), (3, 0.345, 0.541), (4, 0.47, 0.078), (5, 0.09, 0.45)]),
        GuidePart(title: "Folders", symbol: "folder.fill", colour: Palette.folders, picture: "guide-folders", lines: [
            GuideLine(1, "All of iCloud Drive, folder by folder. The line of names takes you back up."),
            GuideLine(2, "Each row shows the file's tags, a mark for a note or links, and its groups."),
            GuideLine("Select a file and its buttons appear: Details, Open, Show in Finder, Rename, Move, Remove."),
            GuideLine("Double-click opens a file or goes into a folder. Right-click shows the same actions."),
            GuideLine("Remove puts the file in the Mac's Trash, where you can take it back."),
        ], marks: [(1, 0.40, 0.20), (2, 0.50, 0.366)]),
        GuidePart(title: "Tags", symbol: "tag.fill", colour: Palette.tags, picture: "guide-tag", lines: [
            GuideLine("Click a tag to see every file in iCloud Drive that carries it."),
            GuideLine("The tags are the same as in Finder and in the Files app on the iPhone."),
            GuideLine("Fastest: right-click a file, Tags, and click a tag to put it on or take it off."),
            GuideLine("A new tag has no colour at first. Give it one in Finder and it shows here."),
        ]),
        GuidePart(title: "Groups", symbol: "square.stack.3d.up.fill", colour: Palette.groups, picture: "guide-group", lines: [
            GuideLine(1, "A group lists files from many folders. The files stay where they are."),
            GuideLine(2, "Add files: press the button, or drag files here from Finder."),
            GuideLine(3, "Edit group changes its name, colour and picture, or removes the group."),
            GuideLine("Take out of group only takes the file off the list."),
        ], marks: [(1, 0.375, 0.128), (2, 0.935, 0.215), (3, 0.81, 0.215)]),
        GuidePart(title: "Details and the Finder key", symbol: "keyboard.fill", colour: Palette.links, picture: "guide-details", lines: [
            GuideLine("Select files in Finder and press ⌃⌥G: this small panel opens for them."),
            GuideLine(1, "Tags: add from the list or make a new one. The small cross takes one off."),
            GuideLine(2, "Groups: put the file in a group, or make a new group."),
            GuideLine(3, "Links: to another file, a folder, a web page, or a PARAGON note or task."),
            GuideLine(4, "Note: a few lines of your own. The file itself is not changed."),
            GuideLine(5, "Nothing changes until Save (⌘↩). Cancel (Esc) leaves all as it was."),
            GuideLine("With several files selected, a tag or group you add goes on all of them."),
        ], marks: [(1, 0.20, 0.225), (2, 0.24, 0.33), (3, 0.21, 0.437), (4, 0.20, 0.705), (5, 0.50, 0.934)]),
    ]

    static let signs: [GuideSign] = [
        GuideSign(Pill(text: "Manual", colour: Palette.tag(.green), dot: true), "A tag. The dot is the tag's colour in Finder."),
        GuideSign(Pill(text: "Kitchen", colour: Palette.tag(.none), dot: true), "A tag with a grey dot has no colour in Finder yet."),
        GuideSign(Pill(text: "Summer house", colour: Palette.groups, dot: false), "A group the file is in, in the group's own colour."),
        GuideSign(Image(systemName: "note.text").foregroundStyle(Palette.notes), "The file has a note."),
        GuideSign(Image(systemName: "link").foregroundStyle(Palette.links), "The file has one or more links."),
        GuideSign(Image(systemName: "icloud.and.arrow.down").foregroundStyle(.secondary), "The file is in iCloud but not on this Mac yet. Opening it fetches it."),
        GuideSign(Text("Not found").font(.caption).foregroundStyle(Palette.remove), "The file was moved or removed outside the app and could not be found again."),
        GuideSign(Image(systemName: "xmark").font(.system(size: 9, weight: .bold)), "On a tag or group in Details: take it off this file."),
        GuideSign(Image(systemName: "plus").foregroundStyle(Palette.groups), "Add: a tag, a group, a link, or files to a group."),
        GuideSign(Text("3").monospacedDigit().foregroundStyle(.secondary), "The number on a tile: how many files the tag or group has."),
        GuideSign(Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.recent), "A green line at the bottom: done."),
        GuideSign(Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Palette.remove), "A red line: something could not be done, and why."),
        GuideSign(Text("Remove").foregroundStyle(Palette.remove), "Red words: this takes something away. A file goes to the Trash; a group only loses its list."),
    ]

    static let releases: [Release] = [
        Release(version: "0.1", date: "16 December 2026", sections: [
            (heading: "New: the app", items: [
                "AMS File Mate is a layer on top of your iCloud Drive folders. Your files stay where they are; nothing is copied.",
                "Start page with your groups and tags as coloured tiles, and your recent files below.",
                "Folders: all of iCloud Drive, folder by folder.",
                "Tags: Apple's own tags, the same as in Finder. Put one on or take it off with a right-click, or in Details.",
                "Groups: lists of files from any folders, each with a name, a colour and a picture. Drag files onto a group from Finder.",
                "Notes: a few lines of your own on any file.",
                "Links: from a file to another file, a folder, a web page, or a PARAGON note or task.",
                "Search by name, tag, group or note.",
                "File work: Open, Show in Finder, Rename, Move, and Remove (to the Mac's Trash).",
            ]),
            (heading: "New: the Finder key", items: [
                "Select files in Finder and press ⌃⌥G: a small panel opens to add tags, groups, links and a note. Save with ⌘↩.",
                "With several files selected, a tag or group goes on all of them at once.",
                "The key can be switched off in Settings › General.",
            ]),
            (heading: "Good to know", items: [
                "Groups, notes and links are kept in iCloud Drive › AMS File Mate, so they follow to your other devices.",
                "Desktop and Documents count as part of iCloud Drive when you keep them in iCloud.",
                "A file you rename or move in Finder is found again by the app when it comes to the front.",
                "A file that is in iCloud but not on this Mac cannot be searched inside; its name, tags and notes still work.",
                "Settings › General can open the app when the Mac starts. It is off until you switch it on.",
            ]),
        ]),
    ]
}
