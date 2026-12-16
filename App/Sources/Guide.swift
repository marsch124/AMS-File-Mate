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
            GuideLine(2, "Tags: Apple's own tags in their Finder colour, with how many files carry each."),
            GuideLine(3, "Recent files: what you last opened, tagged or noted here. Click one for its details."),
            GuideLine(4, "Search finds files by name, tag, group or note. ⌘F jumps there."),
            GuideLine(5, "The side list opens each page; ⌘1 to ⌘6 do the same."),
            GuideLine(6, "Find a group, Find a tag: type and only the matching tiles stay."),
        ], marks: [(1, 0.305, 0.138), (2, 0.285, 0.29), (3, 0.345, 0.541), (4, 0.47, 0.078), (5, 0.09, 0.45), (6, 0.645, 0.157)]),
        GuidePart(title: "Folders", symbol: "folder.fill", colour: Palette.folders, picture: "guide-folders", lines: [
            GuideLine(1, "All of iCloud Drive, folder by folder. The line of names takes you back up."),
            GuideLine(2, "Each row: a small picture of the file, its tags, a mark for a note or links, and its groups."),
            GuideLine(3, "Up (⌘↑) goes to the folder above."),
            GuideLine("Select a file and its buttons appear, each with its key in grey."),
            GuideLine("Details ⌘I · Open ↩ · Show in Finder ⇧⌘R · Rename ⌘E · Move ⇧⌘M · Remove ⌘⌫."),
            GuideLine("Rename selects only the name, so the ending (such as .pdf) stays."),
            GuideLine("Remove puts the file in the Mac's Trash, where you can take it back."),
        ], marks: [(1, 0.40, 0.20), (2, 0.50, 0.366), (3, 0.66, 0.153)]),
        GuidePart(title: "Tags", symbol: "tag.fill", colour: Palette.tags, picture: "guide-tag", lines: [
            GuideLine("Click a tag to see every file in iCloud Drive that carries it."),
            GuideLine("The tags are the same as in Finder and in the Files app on the iPhone."),
            GuideLine("A tag without a colour in Finder gets a colour by its name, with a hollow mark."),
            GuideLine("Fastest: right-click a file, Tags, and click a tag to put it on or take it off."),
            GuideLine("A cloud with \"In iCloud\": the file is only in iCloud, not on this Mac yet."),
        ]),
        GuidePart(title: "Groups", symbol: "square.stack.3d.up.fill", colour: Palette.groups, picture: "guide-group", lines: [
            GuideLine(1, "A group lists files from many folders. The files stay where they are."),
            GuideLine(2, "Add files (⇧⌘A): press the button, or drag files here from Finder."),
            GuideLine(3, "Edit group (⌥⌘E): name, one of 32 colours, and any of Apple's pictures, found by typing."),
            GuideLine("Take out of group (⌥⌘⌫) only takes the file off the list."),
        ], marks: [(1, 0.375, 0.128), (2, 0.935, 0.215), (3, 0.77, 0.215)]),
        GuidePart(title: "Details and the Finder panel", symbol: "keyboard.fill", colour: Palette.links, picture: "guide-details", lines: [
            GuideLine("Select files in Finder and press ⌃⌥G, or right-click them and choose File Mate…."),
            GuideLine(1, "Tags: + Tag (⌘T) finds a tag by typing or makes a new one. The cross takes one off."),
            GuideLine(2, "Last used: your latest 5 tags, groups and links, one click or key each."),
            GuideLine("Their keys: tags ⌥⌘1–5, groups ⌃⌘1–5, links ⌃⌥⌘1–5. A tick means it is on the file."),
            GuideLine(3, "Groups: + Group (⌘G) puts the file in a group, or makes a new group."),
            GuideLine(4, "Links: + Link (⌘L) opens two boxes, Address and Name. The new link shows right below."),
            GuideLine(5, "The green Open button opens the link."),
            GuideLine(6, "Note (⌘N): a few lines of your own. The file itself is not changed."),
            GuideLine(7, "Nothing changes until Save (⌘↩). Cancel (Esc) leaves all as it was."),
        ], marks: [(1, 0.30, 0.18), (2, 0.10, 0.25), (3, 0.31, 0.333), (4, 0.28, 0.488), (5, 0.59, 0.603), (6, 0.29, 0.745), (7, 0.82, 0.907)]),
    ]

    static let signs: [GuideSign] = [
        GuideSign(Pill.tag("Manual", .green), "A tag. A filled dot is the tag's colour in Finder."),
        GuideSign(Pill.tag("Kitchen", .none), "A ring instead of a dot: no colour in Finder; the app picks one by the name."),
        GuideSign(Image(systemName: "tag").foregroundStyle(Palette.tag(name: "Kitchen", colour: .none)), "A hollow tag on a tile: the same, no colour in Finder."),
        GuideSign(Pill(text: "Summer house", colour: Palette.groups, dot: false), "A group the file is in, in the group's own colour."),
        GuideSign(Image(systemName: "note.text").foregroundStyle(Palette.notes), "The file has a note."),
        GuideSign(Image(systemName: "link").foregroundStyle(Palette.links), "The file has one or more links."),
        GuideSign(CloudMark(), "Only in iCloud, not downloaded to this Mac. Opening it downloads it."),
        GuideSign(Text("Not found").font(.caption).foregroundStyle(Palette.remove), "The file was moved or removed outside the app and could not be found again."),
        GuideSign(Image(systemName: "xmark").font(.system(size: 9, weight: .bold)), "On a tag or group in Details: take it off this file."),
        GuideSign(Image(systemName: "plus").foregroundStyle(Palette.groups), "Add: a tag, a group, a link, or files to a group."),
        GuideSign(HStack(spacing: 3) { Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)); Text("Manual").font(.caption) },
                  "A tick on a Last used chip: it is on this file. Click again to take it off."),
        GuideSign(Text("⌘E").font(.caption).foregroundStyle(.secondary), "Grey letters in a button: its key on the keyboard."),
        GuideSign(Text("Open").font(.caption).foregroundStyle(.white).padding(.horizontal, 6).padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 4).fill(Palette.open)), "The green button opens a link."),
        GuideSign(Text("3").monospacedDigit().foregroundStyle(.secondary), "The number on a tile: how many files the tag or group has."),
        GuideSign(Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.recent), "A green line at the bottom: done."),
        GuideSign(Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Palette.remove), "A red line: something could not be done, and why."),
        GuideSign(Text("Remove").foregroundStyle(Palette.remove), "Red words: this takes something away. A file goes to the Trash; a group only loses its list."),
    ]

    static let releases: [Release] = [
        Release(version: "0.2", date: "16 December 2026", sections: [
            (heading: "New", items: [
                "Finder right-click: choose File Mate… on any files to open the small panel. No key to remember; the name shows ⌃⌥G as a reminder.",
                "Last used: the panel and Details show your latest 5 tags, groups and links as chips. One click puts one on (a tick) or takes it off.",
                "Keys for the chips: tags ⌥⌘1 to ⌥⌘5, groups ⌃⌘1 to ⌃⌘5, links ⌃⌥⌘1 to ⌃⌥⌘5.",
                "Keys in the panel: + Tag ⌘T, + Group ⌘G, + Link ⌘L, Note ⌘N.",
                "+ Tag and + Group open a small list with a box to type in: it finds a tag or group as you type, ↩ takes the first one, or makes a new one.",
                "Keys for the buttons of a file: Show in Finder ⇧⌘R, Rename ⌘E, Move ⇧⌘M, Take out of group ⌥⌘⌫, Remove ⌘⌫ (Details ⌘I and Open ↩ as before).",
                "More keys: Up one folder ⌘↑, Show folder in Finder ⌥⌘R, All tags or All groups ⌘[, Edit group ⌥⌘E, Add files ⇧⌘A, Read tags again ⌘R, Remove this group ⌘⌫.",
                "Every button shows its key in grey inside it.",
                "Search boxes on the Groups and Tags pages and parts of the start page: type and only the matching tiles stay. ⌥⌘F jumps to the box on the Groups and Tags pages.",
                "20 more group colours: 32 in all, each pleasing by day and by night.",
                "Group pictures: all of Apple's pictures (more than 7,000), with a search box. The 30 from before come first.",
                "Real pictures of files: the panel shows a picture of the file itself, and every list shows a small one in place of the plain icon.",
            ]),
            (heading: "Changed", items: [
                "Tags have colour on the start page and the Tags page: their Finder colour, or, for a tag with no colour in Finder, a colour picked by its name (always the same one). Such a tag has a hollow mark and a ring instead of a dot.",
                "Links: + Link now opens two labelled boxes, Address and Name, with A file… and A folder… beside them. The new link appears right below them, lit up for a moment, and the boxes close.",
                "Links are listed newest first.",
                "The Open button of a link is full green.",
                "The small panel has a clear border and a deeper shadow, so it stands out from the windows behind it, by day and by night. Move it by dragging its background.",
                "The cloud mark after a file name now says \"In iCloud\" when there is room, and pointing at it explains: only in iCloud, not downloaded to this Mac.",
                "The app icon has thinner lines.",
                "The buttons above a list wrap onto a second line when the window is narrow.",
            ]),
            (heading: "Fixed", items: [
                "Rename selects only the name, not the dot and the ending (such as .pdf), so the ending is not typed over by mistake.",
            ]),
        ]),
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
