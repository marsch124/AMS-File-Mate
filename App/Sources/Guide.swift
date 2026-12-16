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
            GuideLine(1, "Pinned: your favourite files on top. Pin one with ⌘P or a right-click."),
            GuideLine(2, "Due soon: files and groups with a due date in the next two weeks, or past it. A group leaves once every tick box is ticked."),
            GuideLine(3, "Groups: your own lists of files from any folders. \"+ 1 group inside\" means it holds smaller groups."),
            GuideLine(4, "Kept searches: a search you kept as a tile. One click searches again."),
            GuideLine(5, "Tags: Apple's own tags in their Finder colour, with how many files carry each."),
            GuideLine(6, "Search finds files by name, tag, group or note. ⌘F jumps there."),
            GuideLine(7, "Inbox: new files in Downloads; the number says how many wait."),
            GuideLine("The line at the bottom says what was just done. After a change it has an Undo button (⌘Z)."),
            GuideLine("Recent files are further down. The side list opens each page; ⌘1 to ⌘7 do the same."),
        ], marks: [(1, 0.325, 0.146), (2, 0.34, 0.282), (3, 0.555, 0.535), (4, 0.375, 0.653), (5, 0.30, 0.81), (6, 0.47, 0.078), (7, 0.135, 0.36)]),
        GuidePart(title: "Folders", symbol: "folder.fill", colour: Palette.folders, picture: "guide-folders", lines: [
            GuideLine(1, "All of iCloud Drive, folder by folder. The line of names takes you back up."),
            GuideLine(2, "Each row: a small picture, its tags, marks for a note, links, a pin or a due date, and its groups."),
            GuideLine(3, "Up (⌘↑) goes to the folder above."),
            GuideLine("Select a file and its buttons appear, each with its key in grey."),
            GuideLine("Details ⌘I · Open ↩ · Quick Look space · Rename ⌘E · Move ⇧⌘M · Remove ⌘⌫."),
            GuideLine("Select several files and Rename turns into Rename 3 files: date in front, replace words, add, or number them."),
            GuideLine("Move to: the folders you used last, one click each."),
            GuideLine("Remove puts the file in the Mac's Trash; Undo (⌘Z) takes it back."),
        ], marks: [(1, 0.40, 0.198), (2, 0.50, 0.413), (3, 0.457, 0.13)]),
        GuidePart(title: "Filter, pictures and months", symbol: "line.3.horizontal.decrease.circle.fill", colour: Palette.filter, picture: "guide-grid", lines: [
            GuideLine(1, "Filter by kind, date and tag. Pick two tags to see only files with both, or No tag at all."),
            GuideLine(2, "List, Pictures (big previews) or Months (files by the month they changed)."),
            GuideLine(3, "Make a group (⌥⌘G) turns this folder into a group in one click."),
            GuideLine(4, "Automatic tag (⌥⌘T): every new file in this folder gets a tag by itself."),
            GuideLine(5, "Space shows a file big (Quick Look); space again closes it."),
            GuideLine("Show all (⌥⌘0) clears the filter. A search can be kept as a tile with ⌘S."),
        ], marks: [(1, 0.543, 0.24), (2, 0.83, 0.20), (3, 0.634, 0.153), (4, 0.80, 0.153), (5, 0.20, 0.36)]),
        GuidePart(title: "Inbox", symbol: "tray.and.arrow.down.fill", colour: Palette.inbox, picture: "guide-inbox", lines: [
            GuideLine(1, "Put away (⇧⌘M) moves a new download into a folder of iCloud Drive, then opens its details for tags."),
            GuideLine(2, "Keep in Downloads (⌥⌘K): the file stays and leaves the Inbox."),
            GuideLine(3, "Look again (⌘R) reads Downloads anew."),
            GuideLine(4, "The number in the side list: how many new files wait."),
            GuideLine(5, "Files from the last 30 days, newest first."),
            GuideLine("Once a week the Mac reminds you to tidy, with the count. Settings sets the day and time, or switches it off."),
        ], marks: [(1, 0.19, 0.207), (2, 0.765, 0.207), (3, 0.84, 0.153), (4, 0.125, 0.395), (5, 0.19, 0.276)]),
        GuidePart(title: "Tags", symbol: "tag.fill", colour: Palette.tags, picture: "guide-tag", lines: [
            GuideLine("Click a tag to see every file in iCloud Drive that carries it."),
            GuideLine("The tags are the same as in Finder and in the Files app on the iPhone."),
            GuideLine("Name and colour (⌥⌘E): rename a tag on all its files, give it a Finder colour, or merge it into another."),
            GuideLine("Automatic tags are listed on the Tags page: a folder and the tag its new files get."),
            GuideLine("A tag without a colour in Finder gets a colour by its name, with a hollow mark."),
            GuideLine("A cloud with \"In iCloud\": only in iCloud. Download (⌃⌘D) fetches it to this Mac."),
        ]),
        GuidePart(title: "Groups", symbol: "square.stack.3d.up.fill", colour: Palette.groups, picture: "guide-group", lines: [
            GuideLine(1, "A group can sit inside another group. The line of names leads back."),
            GuideLine(2, "The group's note, with tick boxes. Click a box to tick it."),
            GuideLine(3, "Share and more: one PDF of all PDFs, a zip, an email, archive."),
            GuideLine(4, "Drag a row by its grip ≡ up or down; a line shows where it lands."),
            GuideLine(5, "A due date: the Mac reminds you at 9 that morning."),
            GuideLine(6, "The pin: this file is on the start page."),
            GuideLine("Edit group (⌥⌘E): name, colour, picture, a cover picture, the group it sits in, the note and a due date."),
            GuideLine("A group with a due date: the Mac reminds you at 9 that morning, with how many boxes are ticked."),
            GuideLine("Archive puts a finished group away; Show archived (⌥⌘A) on the Groups page brings it back."),
        ], marks: [(1, 0.37, 0.225), (2, 0.45, 0.30), (3, 0.842, 0.135), (4, 0.19, 0.572), (5, 0.555, 0.62), (6, 0.63, 0.718)]),
        GuidePart(title: "Details and the Finder panel", symbol: "keyboard.fill", colour: Palette.links, picture: "guide-details", lines: [
            GuideLine("Select files in Finder and press ⌃⌥G, right-click them and choose File Mate…, or drop them on the Dock icon."),
            GuideLine(1, "Suggested: tags that files in the same folder carry. One click puts one on."),
            GuideLine(2, "Each link: Open (⇧⌘1–5) and Remove (⇧⌥⌘1–5)."),
            GuideLine(3, "Linked from: files that link to this one."),
            GuideLine(4, "Tick box (⌘K) starts a tick list in the note; Dictate (⇧⌘D) lets you speak it."),
            GuideLine(5, "Due date (⇧⌘U): a reminder at 9 that morning."),
            GuideLine(6, "Nothing changes until Save (⌘↩). Cancel (Esc) leaves all as it was."),
            GuideLine("Further down: PARAGON task (⇧⌘P) and Copy link (⇧⌘C). The note also shows in Finder's Get Info."),
            GuideLine("A link from Safari: + Link, then Safari page (⌥⌘S). A mail from Mail Companion: copy its link, then A mail."),
        ], marks: [(1, 0.41, 0.193), (2, 0.885, 0.494), (3, 0.30, 0.597), (4, 0.61, 0.79), (5, 0.21, 0.866), (6, 0.93, 0.927)]),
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
        GuideSign(Image(systemName: "pin.fill").foregroundStyle(Palette.pinned), "Pinned: the file is on the start page."),
        GuideSign(DueMark(due: Date().addingTimeInterval(5 * 86_400)), "Due on this day. \"Overdue\" in bold: the day has passed."),
        GuideSign(Text("+ To pay").font(.caption).foregroundStyle(Palette.tags).padding(.horizontal, 5).padding(.vertical, 1)
                    .overlay(Capsule().strokeBorder(Palette.tags, style: StrokeStyle(lineWidth: 1, dash: [3, 2]))),
                  "A dashed border: a suggestion. One click puts it on."),
        GuideSign(HStack(spacing: 3) { Image(systemName: "checkmark.square"); Image(systemName: "square") }, "Tick boxes in a note: done and still to do."),
        GuideSign(Image(systemName: "line.3.horizontal").foregroundStyle(.secondary), "The grip at the front of a row in a group: drag it to sort."),
        GuideSign(Image(systemName: "arrow.uturn.left").foregroundStyle(Palette.links), "Linked from: another file links to this one."),
        GuideSign(Image(systemName: "archivebox").foregroundStyle(.secondary), "An archived group: put away, not removed."),
        GuideSign(Text("3").font(.caption2.bold()).foregroundStyle(.white).padding(.horizontal, 5).background(Capsule().fill(Palette.inbox)),
                  "The number beside Inbox: new files in Downloads."),
        GuideSign(Image(systemName: "line.3.horizontal.decrease.circle.fill").foregroundStyle(Palette.filter), "The filter: the list shows only what fits."),
        GuideSign(Image(systemName: "wand.and.stars").foregroundStyle(Palette.rules), "An automatic tag: new files in a folder get a tag by themselves."),
        GuideSign(Text("Undo").font(.caption), "The Undo button at the bottom (⌘Z): takes the last change back."),
        GuideSign(Text("⌘E").font(.caption).foregroundStyle(.secondary), "Grey letters in a button: its key on the keyboard."),
        GuideSign(Text("Open").font(.caption).foregroundStyle(.white).padding(.horizontal, 6).padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 4).fill(Palette.open)), "The green button opens a link."),
        GuideSign(Text("3").monospacedDigit().foregroundStyle(.secondary), "The number on a tile: how many files the tag or group has."),
        GuideSign(Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.recent), "A green line at the bottom: done."),
        GuideSign(Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Palette.remove), "A red line: something could not be done, and why."),
        GuideSign(Text("Remove").foregroundStyle(Palette.remove), "Red words: this takes something away. A file goes to the Trash; a group only loses its list."),
    ]

    static let releases: [Release] = [
        Release(version: "0.3.1", date: "16 December 2026", sections: [
            (heading: "New", items: [
                "A due date for a whole group: Edit group › Due date. The group shows on the start page under Due soon, with \"1 of 3 done\" from its note's tick boxes, and leaves once every box is ticked.",
                "The Mac reminds you at 9:00 on the group's due day; a click opens the group.",
                "A group's page says its due day and how many boxes are ticked, under its name.",
            ]),
            (heading: "Changed", items: [
                "Sorting the files of a group: each row has a grip ≡ at its front. Drag it up or down; a line shows where the file will land.",
            ]),
            (heading: "Fixed", items: [
                "Dragging a row in a group did not sort it in 0.3; it only drew a selection box. The grip does it now.",
                "Rename many refused two files with the same new name even when they were in different folders (for example in a search). Now only the same folder counts.",
            ]),
        ]),
        Release(version: "0.3", date: "16 December 2026", sections: [
            (heading: "New: finding files", items: [
                "Filter bar above every list: by kind (PDF, picture, text, …), by date (today, this week, this month, this year), and by tag.",
                "Two tags at once: pick a second tag to see only the files that carry both.",
                "No tag: shows the files that have no tag at all.",
                "Show all (⌥⌘0) clears the filter.",
                "Kept searches: ⌘S keeps a search, with its filter, as a tile on the start page. One click searches again; right-click removes it.",
                "Quick Look: press space to see a file big, space again to close. Also a button and a right-click item.",
                "Three views: List (⌥⌘1), Pictures with big previews (⌥⌘2), and Months, files by the month they changed (⌥⌘3).",
            ]),
            (heading: "New: start page and Inbox", items: [
                "Pinned: favourite files at the top of the start page. Pin or unpin with ⌘P or a right-click.",
                "Due soon: files with a due date in the next two weeks, or past it.",
                "Inbox (⌘6): new files in Downloads from the last 30 days. Put away (⇧⌘M) moves one into a folder of iCloud Drive and opens its details for tags. Keep in Downloads (⌥⌘K) leaves it where it is.",
                "Weekly tidy reminder: the Mac reminds you once a week how many files wait in the Inbox. Sunday at 18:00 to start; Settings changes the day and time, or switches it off.",
                "You can drop files on the File Mate icon in the Dock: the panel opens for them.",
            ]),
            (heading: "New: tags", items: [
                "Suggested tags in Details: tags that other files in the same folder carry, with a dashed border. One click puts one on.",
                "Name and colour of a tag (⌥⌘E on its page, or right-click its tile): rename it on all its files, give it a Finder colour, or merge it into another tag by giving it that tag's name.",
                "Automatic tags: Automatic tag (⌥⌘T) on a folder gives every new file there a tag by itself. The Tags page lists them; each can be removed.",
                "Tag many files at once: select several and use Details or the Tags menu; the panel says the tag goes on all of them.",
            ]),
            (heading: "New: groups", items: [
                "Groups inside groups: Edit group › Inside picks the group it sits in. A tile says \"+ 2 groups inside\"; a line of names leads back.",
                "Make a group (⌥⌘G) on a folder: a group of all its files in one click.",
                "Drag the files of a group up or down to put them in your own order.",
                "A note on a group, shown above its files, with tick boxes.",
                "A cover picture: pick a picture file of the group and its tile shows it.",
                "Archive a finished group: it leaves the start page; Show archived (⌥⌘A) on the Groups page brings it back.",
                "Share and more: one PDF of all the group's PDFs, a zip of the group, or an email with its files.",
            ]),
            (heading: "New: notes, links and dates", items: [
                "Tick boxes in notes: Tick box (⌘K) starts a line with a box; click a box to tick it. Shows \"1 of 3 done\".",
                "Dictate (⇧⌘D) a note with the Mac's own dictation.",
                "The note also goes into Finder's comment (Get Info), so Spotlight finds it. Your own Finder comment is never replaced. Settings › Notes switches it off.",
                "Due date (⇧⌘U) on a file: the Mac reminds you at 9:00 that morning; a click on the reminder opens the file's details.",
                "Links both ways: a file shows the files that link to it, under Linked from.",
                "Safari page (⌥⌘S) in + Link: the page open in Safari becomes a link in one click.",
                "A mail: paste the link of a mail from Mail Companion as a link.",
                "PARAGON task (⇧⌘P): puts a task in PARAGON's Inbox with a link back to the file.",
                "Copy link (⇧⌘C): a link that opens the file in File Mate, to paste anywhere.",
                "Keys for each link: Open ⇧⌘1 to ⇧⌘5, Remove ⇧⌥⌘1 to ⇧⌥⌘5.",
            ]),
            (heading: "New: file work", items: [
                "Undo (⌘Z, or the Undo button at the bottom) takes back the last change: rename, move, remove, tags, groups, notes, sorting.",
                "Rename with the date in front: ⌘D puts today's date, ⇧⌘D the day the file was made.",
                "Rename many files at once: date in front, replace words, add in front or at the end, or number them, with a preview first.",
                "Move to: the folders you used last, one click each.",
                "Download (⌃⌘D) fetches a file that is only in iCloud to this Mac.",
                "Shortcuts: three actions for Apple's Shortcuts app: tag files, add files to a group, and find the files with a tag.",
            ]),
            (heading: "Changed", items: [
                "Settings is now ⌘7; ⌘6 opens the Inbox.",
                "The group editor saves with ⌘↩ (not ↩), so ↩ makes a new line in its note.",
                "The Details panel keeps Cancel and Save in sight; on a short screen the parts above them scroll.",
                "Groups and tags in Details show the group a group sits in.",
                "The library in iCloud Drive has a new format. Version 0.2 sees it is newer and does not overwrite it. Put 0.3 on every Mac before using the new parts.",
                "Undo ends when something else is saved (a tick in a note, a change from another Mac), so it never wipes later work.",
            ]),
            (heading: "Fixed", items: [
                "Tags with no Finder colour showed a filled dot in two places instead of a ring.",
                "The Details panel could close the app when it grew taller.",
            ]),
        ]),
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
