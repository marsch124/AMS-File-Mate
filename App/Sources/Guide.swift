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
            GuideLine(3, "Groups: your own lists of files from any folders, with small pictures of the first files and the due day. \"+ 1 group inside\" means it holds smaller groups."),
            GuideLine(4, "Kept searches: a search you kept as a tile. One click searches again."),
            GuideLine(5, "Tags: Apple's own tags in their Finder colour, with how many files carry each."),
            GuideLine(6, "Search finds files by name, tag, group or note. ⌘F jumps there."),
            GuideLine(7, "Inbox: new files in Downloads; the number says how many wait."),
            GuideLine("The line at the bottom says what was just done. After a change it has an Undo button (⌘Z)."),
            GuideLine("Done on a due file or group: a repeating one moves on to its next date, a single one loses its date."),
            GuideLine(8, "Go to (⌘K): type part of a name to jump to a group, tag, folder or page."),
            GuideLine("Recent files are further down. The side list opens each page; ⌘1 to ⌘8 do the same."),
        ], marks: [(1, 0.325, 0.146), (2, 0.34, 0.282), (3, 0.39, 0.60), (4, 0.375, 0.736), (5, 0.30, 0.895), (6, 0.47, 0.078), (7, 0.135, 0.395), (8, 0.94, 0.11)]),
        GuidePart(title: "Folders", symbol: "folder.fill", colour: Palette.folders, picture: "guide-folders", lines: [
            GuideLine(1, "All of iCloud Drive, folder by folder. The line of names takes you back up."),
            GuideLine(2, "Each row: a small picture, its tags, marks for a note, links, a pin or a due date, and its groups."),
            GuideLine(3, "Up (⌘↑) goes to the folder above."),
            GuideLine("Select a file and its buttons appear, each with its key in grey."),
            GuideLine("Details ⌘I · Open ↩ · Quick Look space · Rename ⌘E · Move ⇧⌘M · Remove ⌘⌫."),
            GuideLine("Select several files and Rename turns into Rename 3 files: date in front, replace words, add, or number them."),
            GuideLine("Move to: the folders you used last, one click each."),
            GuideLine("Remove puts the file in the Mac's Trash; Undo (⌘Z) takes it back. Recent › Removed in the app (⇧⌘T) puts back older ones."),
            GuideLine(4, "Favourite folders (⇧⌘S) sit at the top of the page: one click opens one."),
            GuideLine(5, "Empty folders (⇧⌘E) lists folders with nothing in them; tick and remove them."),
            GuideLine("Right-click a folder: Tag everything inside, or make a group of everything inside."),
        ], marks: [(1, 0.40, 0.203), (2, 0.50, 0.51), (3, 0.43, 0.13), (4, 0.54, 0.244), (5, 0.835, 0.18)]),
        GuidePart(title: "Filter, pictures and months", symbol: "line.3.horizontal.decrease.circle.fill", colour: Palette.filter, picture: "guide-grid", lines: [
            GuideLine(1, "Filter by kind, date and tag. Pick two tags to see only files with both, or No tag at all."),
            GuideLine(2, "List, Pictures (big previews) or Months (files by the month they changed)."),
            GuideLine(3, "Make a group (⌥⌘G) turns this folder into a group; with folders inside, it asks whether their files go in too."),
            GuideLine(4, "Automatic tag (⌥⌘T): every new file in this folder gets a tag by itself."),
            GuideLine(5, "Space shows a file big (Quick Look); space again closes it."),
            GuideLine("Show all (⌥⌘0) clears the filter. A search can be kept as a tile with ⌘S."),
        ], marks: [(1, 0.543, 0.288), (2, 0.83, 0.25), (3, 0.60, 0.13), (4, 0.775, 0.13), (5, 0.22, 0.40)]),
        GuidePart(title: "Inbox", symbol: "tray.and.arrow.down.fill", colour: Palette.inbox, picture: "guide-inbox", lines: [
            GuideLine(1, "Put away (⇧⌘M) moves a new file into a folder of iCloud Drive, then opens its details for tags."),
            GuideLine(6, "A dashed button: the folder files like this one went to before. One click puts it there."),
            GuideLine(2, "Keep in Downloads (⌥⌘K): the file stays and leaves the Inbox."),
            GuideLine(3, "Look again (⌘R) reads Downloads (and the Desktop, when switched on in Settings) anew."),
            GuideLine(4, "The number in the side list: how many new files wait."),
            GuideLine(5, "Files from the last 30 days, newest first."),
            GuideLine("Desktop beside a file: it is on the Desktop, the second Inbox (Settings › Inbox)."),
            GuideLine("Settings › Screenshots: new screenshots get the date in their name and the tag Screenshot."),
            GuideLine(7, "Put-away rules: a word in a new file's name sends it to a folder by itself. ⌘Z takes it back."),
            GuideLine("Right-click a new file › Name this paper…: date, from whom and what make its name (2026-12-16 Telekom Invoice.pdf)."),
            GuideLine("Settings › Also an Inbox: any folder, such as your scanner's, shows here too, marked with its name."),
            GuideLine("Once a week the Mac reminds you to tidy, with the count, even when the app is closed. Settings sets the day and time, or switches it off."),
        ], marks: [(1, 0.19, 0.229), (2, 0.66, 0.229), (3, 0.74, 0.165), (4, 0.125, 0.395), (5, 0.19, 0.30), (6, 0.76, 0.39), (7, 0.92, 0.165)]),
        GuidePart(title: "Tags", symbol: "tag.fill", colour: Palette.tags, picture: "guide-tag", lines: [
            GuideLine(1, "Tags that look the same (Kitchen and kitchen): Join puts them together as one; Not the same leaves them."),
            GuideLine(2, "Click a tag to see every file in iCloud Drive that carries it."),
            GuideLine(3, "Tag sets: several tags and a group at once. In Details one click puts the whole set on."),
            GuideLine(4, "The arrow folds a tag open: tags you put inside it (right-click › Put inside another tag…). Finder keeps them flat."),
            GuideLine("Tags no file uses: names left in automatic tags, searches or sets. Remove takes them away."),
            GuideLine("Tags by file name: a word in a new file's name (Rechnung) gives it a tag (Invoice) by itself."),
            GuideLine("Right-click a folder › Take a tag off everything inside: one tag off all its files. ⌘Z takes it back."),
            GuideLine("Copy tags (⌥⌘C) and Paste tags (⌥⌘V) in Details or a file's right-click: pasting only adds."),
            GuideLine("The tags are the same as in Finder and in the Files app on the iPhone."),
            GuideLine("Name and colour (⌥⌘E): rename a tag on all its files, give it a Finder colour, or merge it into another."),
            GuideLine("Automatic tags are listed on the Tags page: a folder and the tag its new files get."),
            GuideLine("A tag without a colour in Finder gets a colour by its name, with a hollow mark."),
            GuideLine("A cloud with \"In iCloud\": only in iCloud. Download (⌃⌘D) fetches it to this Mac."),
        ], marks: [(1, 0.43, 0.247), (2, 0.30, 0.39), (3, 0.25, 0.963), (4, 0.21, 0.388)]),
        GuidePart(title: "Groups", symbol: "square.stack.3d.up.fill", colour: Palette.groups, picture: "guide-group", lines: [
            GuideLine(1, "A group can sit inside another group. The line of names leads back."),
            GuideLine(2, "The group's note, with tick boxes. Click a box to tick it."),
            GuideLine(3, "Share and more: one PDF of all PDFs, a zip, an email, Copy all its files to a folder or USB stick (⌃⌥⌘C), archive."),
            GuideLine("Share and more › Open all its files (⌥⌘O) opens every file of the group; with more than 10 it asks first."),
            GuideLine(4, "Drag a row by its grip ≡ up or down; a line shows where it lands."),
            GuideLine(5, "A due date: the Mac reminds you at 9 that morning."),
            GuideLine(6, "The pin: this file is on the start page."),
            GuideLine(7, "Done: the group's due day is done. A repeating one moves on; a single one loses its date."),
            GuideLine("Edit group (⌥⌘E): name, colour, picture, a cover picture, the group it sits in, the note and a due date."),
            GuideLine("A group with a due date: the Mac reminds you at 9 that morning, with how many boxes are ticked."),
            GuideLine("Every month or every year: when every box is ticked, or you press Done, the date moves on and the boxes start again."),
            GuideLine("Archive puts a finished group away; Show archived (⌥⌘A) on the Groups page brings it back."),
            GuideLine("A thin bar under a group's tile: how much of its tick list is ticked."),
            GuideLine("New group › Start from a template: a ready tick list and due date, such as Tax year. Settings › Group templates keeps them."),
            GuideLine("Remind me: on the day only, or also 1 day to 1 month before."),
            GuideLine("Right-click a group › Join into…: all its files and its note go into another group."),
            GuideLine("Right-click a group › Add to PARAGON project…: PARAGON asks which project, and keeps a link to the group there."),
            GuideLine("That link opens the group here again, also after you renamed it or joined it into another. To take the link out, do that in PARAGON."),
        ], marks: [(1, 0.37, 0.24), (2, 0.45, 0.33), (3, 0.755, 0.14), (4, 0.19, 0.63), (5, 0.522, 0.63), (6, 0.608, 0.72), (7, 0.27, 0.224)]),
        GuidePart(title: "Details and the Finder panel", symbol: "keyboard.fill", colour: Palette.links, picture: "guide-details", lines: [
            GuideLine("Select files in Finder and press ⌃⌥G, right-click them and choose File Mate…, or drop them on the Dock icon."),
            GuideLine(1, "Suggested: tags that files in the same folder carry. One click puts one on."),
            GuideLine(2, "Each link: Open (⇧⌥⌘1–5) and Remove (⌃⇧⌥⌘1–5)."),
            GuideLine(3, "Linked from: files that link to this one."),
            GuideLine(4, "Tick box (⌘K) starts a tick list in the note; Dictate (⇧⌘D) lets you speak it."),
            GuideLine(5, "Tag sets: one click puts several tags and a group on."),
            GuideLine("In Finder, right-click files › File Mate: tag set or group… shows your tag sets and groups at the mouse; a click puts a set on or the files in a group, no panel needed."),
            GuideLine("Note › Template puts in a ready text, such as Invoice."),
            GuideLine("Further down, Due date (⇧⌘U): a reminder at 9 that morning. Once, every month or every year; Done moves it on."),
            GuideLine(6, "Nothing changes until Save (⌘↩). Cancel (Esc) leaves all as it was."),
            GuideLine("Further down: PARAGON task (⇧⌘P) and Copy link (⇧⌘C). The note also shows in Finder's Get Info."),
            GuideLine("A link from Safari: + Link, then Safari page (⌥⌘S). A mail from Mail Companion: copy its link, then A mail."),
            GuideLine(7, "Follow Finder: the panel stays open and shows each file you click in Finder."),
            GuideLine(8, "Copy tags and Paste tags: the same tags on other files in two clicks."),
            GuideLine(9, "+ Person: link the file to someone in Contacts."),
        ], marks: [(1, 0.31, 0.227), (2, 0.885, 0.606), (3, 0.30, 0.706), (4, 0.24, 0.895), (5, 0.36, 0.487), (6, 0.93, 0.939),
                   (7, 0.30, 0.062), (8, 0.63, 0.256), (9, 0.44, 0.546)]),
        GuidePart(title: "Web links", symbol: "link", colour: Palette.webLinks, picture: nil, lines: [
            GuideLine("Copy a link anywhere (in the Claude app: Copy link), then press ⌘V in the main window. This sheet opens."),
            GuideLine("Title: read from the page when it can be, else the site's name. Change it as you like."),
            GuideLine("Address: the link you pasted. Get title reads the title again."),
            GuideLine("Groups: pick one or more. On a group's page ⌘V starts with that group."),
            GuideLine("Tags: pick one of your tags or type a new one."),
            GuideLine("Note: a few words for yourself."),
            GuideLine("Save (⌘↩) keeps the link; Cancel (esc) forgets it."),
            GuideLine("A saved link shows above the files of its groups and tags, and on the start page. A double-click opens it in your browser."),
            GuideLine("Details on its row changes or removes it. What you copied is not a link: a line at the bottom says so."),
            GuideLine("From Safari: Share › AMS File Mate opens a small sheet with the page's title. Pick groups and tags, add a note, Save (⌘↩)."),
            GuideLine("The shared link is added at once when the app is open, otherwise the next time it opens. A page saved before gets the new groups, tags and note added."),
            GuideLine("Not in Safari's Share menu? Settings › General › Safari Share menu says how to switch it on."),
            GuideLine("Go to (⌘K) finds a saved link by its title, address or note; ↩ opens it in your browser."),
        ]),
        GuidePart(title: "Calendar", symbol: "calendar", colour: Palette.calendar, picture: "guide-calendar", lines: [
            GuideLine(1, "Every due file and group on its day; today is marked. Click one to open it."),
            GuideLine(2, "The repeat mark: it comes back every month or every year; later times show paler."),
            GuideLine(3, "Back (⌘[), Today (⌘T) and Next (⌘]) turn the months."),
            GuideLine("The small tick at the end of an item marks it done: a repeating one moves on, a single one loses its date."),
            GuideLine("Settings › Calendar app: due files and groups also show in the Mac's Calendar app, in its own calendar AMS File Mate."),
            GuideLine("Desktop widgets Due soon and Inbox: right-click the desktop › Edit Widgets…, search AMS File Mate."),
        ], marks: [(1, 0.82, 0.61), (2, 0.29, 0.75), (3, 0.84, 0.17)]),
        GuidePart(title: "Go to (⌘K)", symbol: "arrow.right.circle.fill", colour: Palette.jump, picture: "guide-jump", lines: [
            GuideLine("⌘K, or Go to beside the search, opens a box: type part of a name."),
            GuideLine("Groups, tags, folders and pages show as you type. ↑ ↓ choose, ↩ goes, esc closes."),
            GuideLine("Saved web links show too, below the places, with the green link mark: found by title, address or note. ↩ opens the page in your browser."),
        ]),
        GuidePart(title: "History", symbol: "clock.arrow.circlepath", colour: Palette.history, picture: "guide-history", lines: [
            GuideLine("History (⌘9): what the app did to your files, day by day, newest first."),
            GuideLine("Each line: the time, what was done, and the files. Click a file to see its details."),
            GuideLine("Kept on this Mac for 90 days. A grey name: the file is no longer there."),
        ]),
        GuidePart(title: "People", symbol: "person.2.fill", colour: Palette.people, picture: "guide-people", lines: [
            GuideLine("In Details, + Person links a file to someone from Contacts."),
            GuideLine("Start › People: everyone with linked files. Click one to see all their files."),
            GuideLine("Open in Contacts shows the person's card."),
        ]),
    ]

    static let signs: [GuideSign] = [
        GuideSign(Pill.tag("Manual", .green), "A tag. A filled dot is the tag's colour in Finder."),
        GuideSign(Pill.tag("Kitchen", .none), "A ring instead of a dot: no colour in Finder; the app picks one by the name."),
        GuideSign(Image(systemName: "tag").foregroundStyle(Palette.tag(name: "Kitchen", colour: .none)), "A hollow tag on a tile: the same, no colour in Finder."),
        GuideSign(Pill(text: "Summer house", colour: Palette.groups, dot: false), "A group the file is in, in the group's own colour."),
        GuideSign(Image(systemName: "note.text").foregroundStyle(Palette.notes), "The file has a note."),
        GuideSign(Image(systemName: "link").foregroundStyle(Palette.links), "The file has one or more links."),
        GuideSign(WebLinkMark(), "A saved web link: a page on the web kept in a group or under a tag. A double-click opens it in your browser. In Go to (⌘K): ↩ opens it."),
        GuideSign(HStack(spacing: 3) { Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold)); Text("Car").font(.caption) }
            .foregroundStyle(.white).padding(.horizontal, 6).padding(.vertical, 1).background(Capsule().fill(Palette.colour(named: "red"))),
                  "In Safari's Share sheet: a group or tag in full colour with a tick is chosen for the link. Pale, without a tick: not chosen."),
        GuideSign(CloudMark(), "Only in iCloud, not downloaded to this Mac. Opening it downloads it."),
        GuideSign(Text("Not found").font(.caption).foregroundStyle(Palette.remove), "The file was moved or removed outside the app and could not be found again."),
        GuideSign(Image(systemName: "xmark").font(.system(size: 9, weight: .bold)), "On a tag or group in Details: take it off this file."),
        GuideSign(Image(systemName: "plus").foregroundStyle(Palette.groups), "Add: a tag, a group, a link, or files to a group."),
        GuideSign(HStack(spacing: 3) { Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)); Text("Manual").font(.caption) },
                  "A tick on a Last used chip: it is on this file. Click again to take it off."),
        GuideSign(Image(systemName: "pin.fill").foregroundStyle(Palette.pinned), "Pinned: the file is on the start page."),
        GuideSign(DueMark(due: Date().addingTimeInterval(5 * 86_400)), "Due on this day. \"Overdue\" in bold: the day has passed."),
        GuideSign(RepeatMark(), "The repeat mark: the due date comes back every month or every year."),
        GuideSign(DoneButton(repeats: .month) {}, "Done: a repeating due date moves on to the next one; a single one goes."),
        GuideSign(Image(systemName: "checkmark.circle").foregroundStyle(Palette.due), "The small tick on a Calendar item: the same as Done, for that file or group."),
        GuideSign(Image(systemName: "paperplane"), "Add to PARAGON project: a link to the group goes to a project you choose in PARAGON."),
        GuideSign(Image(systemName: "text.badge.plus").foregroundStyle(Palette.paragon), "PARAGON task: a new task in PARAGON's Inbox, with a link back to the file."),
        GuideSign(Text("Car").font(.caption2).foregroundStyle(Palette.colour(named: "blue")).padding(.horizontal, 3)
                    .background(RoundedRectangle(cornerRadius: 3).fill(Palette.colour(named: "blue").opacity(0.16))),
                  "On the calendar: due that day. A paler one: a repeating date coming back."),
        GuideSign(HStack(spacing: 3) { Image(systemName: "tag.circle"); Text("Tax papers").font(.caption) }.foregroundStyle(Palette.tagSets),
                  "A tag set: one click puts all its tags (and its group) on."),
        GuideSign(Image(systemName: "star.fill").foregroundStyle(Palette.favourite), "A favourite folder, kept at the top of the Folders page."),
        GuideSign(Text("Desktop").font(.caption).foregroundStyle(Palette.inbox).padding(.horizontal, 5).background(Capsule().fill(Palette.inbox.opacity(0.12))),
                  "In the Inbox: where the new file is (Downloads, Desktop, or a folder you added)."),
        GuideSign(Image(systemName: "equal.circle.fill").foregroundStyle(Palette.lookAlike), "Tags that look the same: join them into one, or leave them."),
        GuideSign(Image(systemName: "arrow.uturn.backward.circle.fill").foregroundStyle(Palette.putBack), "Put back: a file removed in the app goes back from the Trash."),
        GuideSign(Text("+ To pay").font(.caption).foregroundStyle(Palette.tags).padding(.horizontal, 5).padding(.vertical, 1)
                    .overlay(Capsule().strokeBorder(Palette.tags, style: StrokeStyle(lineWidth: 1, dash: [3, 2]))),
                  "A dashed border: a suggestion (a tag, or in the Inbox a folder). One click takes it."),
        GuideSign(HStack(spacing: 3) { Image(systemName: "checkmark.square"); Image(systemName: "square") }, "Tick boxes in a note: done and still to do."),
        GuideSign(Image(systemName: "line.3.horizontal").foregroundStyle(.secondary), "The grip at the front of a row in a group: drag it to sort."),
        GuideSign(Image(systemName: "arrow.uturn.left").foregroundStyle(Palette.links), "Linked from: another file links to this one."),
        GuideSign(Image(systemName: "archivebox").foregroundStyle(.secondary), "An archived group: put away, not removed."),
        GuideSign(Text("3").font(.caption2.bold()).foregroundStyle(.white).padding(.horizontal, 5).background(Capsule().fill(Palette.inbox)),
                  "The number beside Inbox: new files in Downloads (and on the Desktop, when switched on)."),
        GuideSign(Image(systemName: "line.3.horizontal.decrease.circle.fill").foregroundStyle(Palette.filter), "The filter: the list shows only what fits."),
        GuideSign(Image(systemName: "wand.and.stars").foregroundStyle(Palette.rules), "An automatic tag: new files in a folder get a tag by themselves."),
        GuideSign(Image(systemName: "textformat.abc").foregroundStyle(Palette.rules), "Tags by file name: a word in a new file's name gives a tag by itself."),
        GuideSign(Image(systemName: "chevron.down").foregroundStyle(Palette.tags), "On the Tags page: fold or unfold the tags inside a tag."),
        GuideSign(Capsule().fill(Palette.groups).frame(width: 30, height: 3), "A thin bar under a group's tile: how much of its tick list is ticked."),
        GuideSign(Image(systemName: "rectangle.stack").foregroundStyle(Palette.groups), "A group template: a new group with a ready tick list and due date."),
        GuideSign(Image(systemName: "arrow.triangle.merge"), "Join: two tags or two groups become one."),
        GuideSign(Image(systemName: "person.crop.circle").foregroundStyle(Palette.people), "A person from Contacts the file is linked to."),
        GuideSign(Image(systemName: "scope").foregroundStyle(Palette.follow), "Follow Finder: filled, the panel shows each file you click in Finder."),
        GuideSign(Image(systemName: "star.square.fill").foregroundStyle(Palette.colour(named: "red")), "A folder in its own colour and symbol (right-click › Colour and symbol…)."),
        GuideSign(Label("folder not found", systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(Palette.remove),
                  "On a put-away rule: its folder is gone; files stay in the Inbox."),
        GuideSign(Image(systemName: "clock.arrow.circlepath").foregroundStyle(Palette.history), "History: what was done to files, day by day."),
        GuideSign(Text("Undo").font(.caption), "The Undo button at the bottom (⌘Z): takes the last change back."),
        GuideSign(Text("⌘E").font(.caption).foregroundStyle(.secondary), "Grey letters in a button: its key on the keyboard."),
        GuideSign(Text("Open").font(.caption).foregroundStyle(.white).padding(.horizontal, 6).padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 4).fill(Palette.open)), "The green button opens a link."),
        GuideSign(Text("3").monospacedDigit().foregroundStyle(.secondary), "The number on a tile: how many files the tag or group has."),
        GuideSign(Text("2").font(.caption2).opacity(0.7), "The small number on a tag set: how many tags (and group) it puts on."),
        GuideSign(Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.recent), "A green line at the bottom: done."),
        GuideSign(Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Palette.remove), "A red line: something could not be done, and why."),
        GuideSign(Text("Remove").foregroundStyle(Palette.remove), "Red words: this takes something away. A file goes to the Trash; a group only loses its list."),
    ]

    static let releases: [Release] = [
        Release(version: "0.8.1", date: "1 January 2027", sections: [
            (heading: "New: search in every long list", items: [
                "Wherever you pick from tags, groups or templates, the list now has a search box on top, ready to type in. Arrows and ↩ work; esc closes the list.",
                "A file's right-click › Tags › Choose tags…: your tags with their colours; click to put on or take off, type to find one or make a new one, Done to close. Before: a long menu.",
                "A file's right-click › Groups › Choose groups…: the same for your groups. Typing a name no group has starts the new-group window.",
                "The filter bar's Any tag list: search, tick several, Without a tag on top.",
                "Pick a tag (a folder's automatic tag, Tag everything in a folder, the word-in-the-name rule, a web link) and Pick (a tag set).",
                "Inside (a tag inside another tag, a group inside another group), the group of a tag set, Pick a group for a web link, and Join into… for two groups.",
                "A group's Cover picture, Start from a template, and the note Template button in Details.",
                "Safari's Share sheet: Choose groups… and Choose tags…; what you chose shows as chips, and a click on a chip takes it off.",
            ]),
            (heading: "Unchanged", items: ["Your files, tags and groups, what each choice does, and undo. Recent folders under Move to stay a short menu."]),
        ]),
        Release(version: "0.8", date: "1 January 2027", sections: [
            (heading: "New: a group in a PARAGON project", items: [
                "Right-click a group › Add to PARAGON project…. Also on the group's own page under Share and more, and in the Group menu at the top of the screen.",
                "PARAGON opens and asks which project. The project then has a link to the group under Material. Cancel in PARAGON adds nothing.",
                "A click on that link in PARAGON opens the group here. The files stay where they are, and nothing in the group changes.",
                "To take the link out of the project again, do that in PARAGON.",
                "The link still finds the group after you gave it a new name, archived it, put it inside another group, or joined it into another one (a line then says which).",
                "If the group is not found, a red line says that it is not in this Mac's list: it was joined, removed, or has not arrived from iCloud yet. If a new group has the same name, that one opens.",
                "With an older PARAGON that cannot ask for a project, the link goes to PARAGON's Inbox and a line says so. Without PARAGON on this Mac, a line says that.",
            ]),
            (heading: "Fixed: links into File Mate", items: [
                "Before: a link to a file, or a click on a due item in the Calendar app, showed nothing when the window was closed. Now every link brings the window back: closed, minimised, hidden, or with the app not running.",
                "Before: a link clicked while a sheet was open could throw away what you had typed there. Now a line says that it opens as soon as you close the sheet, and then it does.",
                "Right after the start your groups and notes may still be coming from iCloud. A link or a reminder then waits for them, up to a minute, and says so.",
                "A link that is wrong or incomplete says so. Before: nothing happened.",
            ]),
            (heading: "Fixed: Details never wipes what it did not show", items: [
                "Before: when a file's note, links or due date arrived from iCloud or from another Mac while its Details were open, Save could replace them with the old or empty ones. Now Save writes only what you changed there.",
                "If your groups and notes are still coming from iCloud when you press Save, Details stays open with what you typed and says so.",
                "If they were saved by a newer File Mate on another Mac, Details stays open too and says to update this Mac. Before: it closed, and what you typed was lost.",
                "The line that Finder's own comment was left as it was no longer comes when the comment already is your note.",
                "If you wrote in a note and another text for it arrived meanwhile, both stay: yours on top, the other below.",
            ]),
            (heading: "Changed: one mark, one meaning", items: [
                "Before: the ring with a tick stood for Done and also for PARAGON task. Now it only means Done. PARAGON task in Details has its own mark, lines with a plus; its words, its place and its key (⇧⌘P) are the same.",
            ]),
            (heading: "Unchanged", items: ["Everything else. The file with your groups, notes and links keeps format 5, so a Mac with 0.7 keeps working next to this one. A group joined on a Mac that still has 0.7 is not found by its old link."]),
        ]),
        Release(version: "0.7.2", date: "31 December 2026", sections: [
            (heading: "Fixed: boxes to type in", items: [
                "Before: the main search had no frame at all, and at night the other boxes almost disappeared. Now: every box you type in can be seen clearly, by day and by night, also in the Share sheet.",
            ]),
        ]),
        Release(version: "0.7.1", date: "26 December 2026", sections: [
            (heading: "Fixed: reminders", items: [
                "A click on a reminder while the window was closed, minimised or hidden did nothing you could see. Now the window comes back and shows the file, the group or the Inbox.",
                "A click on a reminder while a sheet was open could throw away what you had typed there. Now a line says that the file, the group or the Inbox opens as soon as you close the sheet, and then it does.",
                "If the file or the group of a reminder is gone, a red line says so. Before: nothing happened.",
                "If the Mac does not allow notifications from the app, or does not take a reminder, Settings › General › Weekly tidy reminder says so, and the line goes when all is well again. Before: nothing told you.",
                "If the file with your groups, notes and links could not be read, came from a newer version of the app, or iCloud Drive was not found, the reminders already set could be taken away. Now they stay until all is there again.",
                "At the start, every hour and after every save the app took all reminders away and set them again, and the window could stand still meanwhile. Now it never waits for that, and only reminders no longer needed go.",
            ]),
            (heading: "Unchanged", items: ["Everything else. The file with your groups, notes and links keeps format 5."]),
        ]),
        Release(version: "0.7", date: "18 December 2026", sections: [
            (heading: "New: keep a page from Safari's Share menu", items: [
                "In Safari, with a page open: Share (the square with the arrow, or File › Share) › AMS File Mate. A small sheet opens on top of Safari. You do not copy anything and you do not have to switch to the app.",
                "The sheet: the page's address (small, at the top), Title (the page's own title, filled in; change it as you like), Groups, Tags, Note. Cancel (esc) forgets it, Save (⌘↩) keeps it.",
                "Groups and Tags show as small buttons. Click one to choose it: it turns full colour and gets a tick. Click again to take it back. New tags: type them in the box below, with commas between.",
                "Enter in the note makes a new line; only ⌘↩ saves.",
                "When AMS File Mate is open, the link is added at once and a line at the bottom of its window says \"Web link added from the Share menu\". When the app is closed, the link waits on this Mac and is added the next time the app opens. Nothing is lost in between.",
                "A page you saved before is never saved twice: the groups and tags you picked are added to the saved link, the note is added under its note, and its title stays as you had it.",
                "If the link cannot be written, the sheet stays open and a red line says so. If the app cannot save right now (its file comes from a newer AMS File Mate on another Mac, or is still coming from iCloud), the sheet says the link will wait, and the app adds it as soon as saving works again. It is never written into a newer file.",
                "Settings › General › Safari Share menu: how to switch the item on if Safari does not show it (System Settings › General › Login Items & Extensions › Sharing › AMS File Mate), a button that opens System Settings, and how many shared links wait, if any.",
                "The groups and tags in the sheet are the ones the app last knew. A group made a moment ago shows after the app was in front once.",
            ]),
            (heading: "New: web links in Go to (⌘K)", items: [
                "⌘K now also finds your saved web links: type part of the title, the address or the note. They show below the groups, tags, folders and pages, with the green link mark and the site's name.",
                "↩ (or a click) opens the page in your browser. The window stays on the page it was on.",
                "Before: ⌘K found only groups, tags, folders and pages; a link had to be looked for with the search box.",
            ]),
            (heading: "Unchanged", items: [
                "The file with your groups, notes and links keeps format 5. A Mac with 0.6 reads and saves it as before; only the Share menu and the links in ⌘K need 0.7.",
                "How it works › Web links and Go to have new lines (words only for now; pictures come with a later version). Signs in this app has the chosen mark of the Share sheet.",
            ]),
        ]),
        Release(version: "0.6", date: "18 December 2026", sections: [
            (heading: "New: web links", items: [
                "Keep a page on the web next to your files. Copy its link anywhere (in the Claude app: Copy link), come to AMS File Mate and press ⌘V in the main window. A small sheet opens with the link in it.",
                "The sheet: Title, Address, Groups, Tags, Note. Cancel (esc) forgets it, Save (⌘↩) keeps it.",
                "The title is read from the page in the background when the page can be reached. If not (no internet, or the page needs a sign-in), the site's name is used and a line says so. A title you typed yourself is never replaced. Get title reads it again.",
                "Groups: pick one or more. Pressing ⌘V on a group's page starts with that group; on a tag's page it starts with that tag.",
                "Tags: pick from your tags or type a new one. They are the same tag names as your files; a web page cannot carry a Finder tag, so a link's tags are kept in the app.",
                "Where a saved link shows: above the files on the page of each of its groups and tags, in the search results, and on the start page under Web links (the newest 5, Show all for the rest).",
                "A link's row has its own green mark, its title, tags, groups and site. A double-click, or Open, shows the page in your browser. Details changes the title, address, groups, tags and note, and has Remove this link (it asks first). Right-click: Open, Details, Copy the address, Take out of this group, Remove.",
                "Three ways in: ⌘V, the menu Edit › Paste Link, and the button + Add link on the start page (with nothing copied you can type the address).",
                "Something else copied: a red line at the bottom says \"What you copied is not a web link\" and nothing is added. A link you saved before opens as it is, and the sheet says so.",
                "⌘Z takes back adding, changing or removing a link.",
            ]),
            (heading: "Changed", items: [
                "The number on a group's tile and a tag's tile now counts its web links too. A group's and a tag's page says \"3 items and 1 web link\".",
                "A tag that only web links carry shows on the Tags page and the start page like any other tag.",
                "Renaming or joining a tag, and joining two groups, take the web links along.",
                "Settings › Save everything as a readable page has a new part Web links.",
                "⌘V in a text box works as before, with one difference: in the main window itself (not in a sheet, not in the Finder panel), a copied web link always opens the link sheet, also while the cursor is in the search box. Paste tags (⌥⌘V) is unchanged.",
                "The file with your groups, notes and links now has format 5, because the web links are kept in it (they are not files in iCloud Drive). An older AMS File Mate (0.5) on another Mac sees \"newer\" and saves nothing until it is updated: put 0.6 on every Mac.",
                "How it works has a new part Web links (words only for now; its picture comes with a later version); Signs in this app has the web link mark.",
            ]),
        ]),
        Release(version: "0.5", date: "16 December 2026", sections: [
            (heading: "New: groups and due dates", items: [
                "Group templates: New group › Start from a template fills in a ready tick list, colour, picture, due date and repeat. Two come with the app: Tax year (due 2 May, every year, reminder 2 weeks before) and Trip. Make your own in Settings › Group templates, or right-click a group › Make a template from this group.",
                "A thin bar under every group tile (Start and Groups page) shows how much of its tick list is ticked, in the group's colour; hover says \"2 of 5 ticked\". No tick boxes, no bar.",
                "Remind me earlier: beside a due date (Details and Edit group) choose On the day only, or 1 day, 3 days, 1 week, 2 weeks or 1 month before too. The early reminder says \"Due in 7 days: …\" at 9 in the morning.",
                "Join two groups: right-click a group (or Share and more) › Join into… puts all its files and its note into the other group, moves the groups inside it along, keeps a due date, and removes the empty one. It asks first; ⌘Z takes it back.",
                "Due files and groups in the Mac's Calendar app: Settings › Calendar app (off at first). Switched on, the app asks once, makes its own calendar \"AMS File Mate\" and keeps all-day items \"Due: …\" up to date. It never touches your other calendars. Switched off, it offers to remove that calendar.",
            ]),
            (heading: "New: tags", items: [
                "Tags by file name: a word in a new file's name gives it a tag by itself, such as Rechnung → Invoice (Tags page or Settings › New word rule). It can also tag the files that have the word now.",
                "Take a tag off a whole folder: right-click a folder › Take a tag off everything inside… shows the tags found inside with how many files; one click takes one off. ⌘Z takes it back.",
                "Tags inside tags: right-click a tag › Put inside another tag… (or Inside in Name and colour). The Tags page folds them with an arrow. In Finder they stay as they are.",
                "Copy tags (⌥⌘C) and Paste tags (⌥⌘V) in a file's right-click › Tags and in Details: pasting only adds, onto one or many files.",
            ]),
            (heading: "New: Inbox", items: [
                "Put-away rules (Inbox › Put-away rules, or Settings): a word in a new file's name sends it to a folder by itself. Only files that arrive after the rule; nothing is overwritten; one line at the bottom with Undo. A rule whose folder is gone says \"folder not found\" and leaves the files.",
                "Also an Inbox (Settings): add any folder, such as your scanner's. Its new files show in the Inbox, marked with the folder's name.",
                "Name this paper (right-click a new file in the Inbox): date, from whom and what make the name, such as 2026-12-16 Telekom Invoice.pdf. Earlier \"from\" words are offered.",
            ]),
            (heading: "New: links, notes, safekeeping", items: [
                "Link a file to a person from Contacts: Details › + Person. Start › People lists everyone with linked files; click one for all their files and Open in Contacts.",
                "Save everything as a readable page (Settings): one web page with every group, tag, note and link, to keep safe or print.",
            ]),
            (heading: "New: faster and calmer", items: [
                "Follow Finder: a button on top of the Finder panel. On, the panel stays open and shows each file you click in Finder. With unsaved changes it waits and says \"Save or Cancel first\".",
                "History (⌘9): what the app did to files (tagged, moved, renamed, removed, put away, groups, notes), day by day, kept on this Mac for 90 days. Click a file name to see it.",
                "Desktop widgets: Due soon (small and medium) and Inbox (small). Right-click the desktop › Edit Widgets…, search AMS File Mate. A click opens the app on that page.",
                "Folders can get their own colour and symbol: right-click a folder › Colour and symbol… (Plain folder takes it off). They show on the Folders page and among favourite folders.",
                "Settings › Your other Macs: when each of your other Macs last saved, such as \"MacBook Air last saved today at 14:20\".",
            ]),
            (heading: "Changed and fixed", items: [
                "The number of files on a group tile always shows; on a tile with pictures and a due day it was pushed out of sight.",
                "The groups-and-notes file now has format 4. An older AMS File Mate (0.4) on another Mac sees \"newer\" and saves nothing until it is updated: put 0.5 on every Mac.",
                "Settings › How it works: History and People are new parts; Inbox, Tags, Groups, Details and Calendar have new lines and new pictures. Signs in this app has 10 new signs.",
            ]),
        ]),
        Release(version: "0.4.3", date: "16 December 2026", sections: [
            (heading: "Fixed", items: [
                "The weekly tidy reminder now comes every week by itself, on your day and hour, even when AMS File Mate has not been opened that week. Before, it was only planned one week ahead, so it skipped a week whenever the app stayed closed.",
                "Its words now say \"When AMS File Mate last looked:\" before the counts, because the counts are from the last time the app looked. With nothing waiting it says: see what is new in your Inbox and which recent files have no tag yet.",
                "Tag everything inside a folder no longer pauses the window. The tags are written in the background; the line at the bottom of the window counts along (for example 300 of 1,200), and at the end it says how many files have the tag, and how many could not be changed.",
                "It is still one step: ⌘Z takes all of it back. A tag put on one of those files while it runs is kept, and ⌘Z keeps it too.",
                "One folder at a time: starting a second one while the first runs says so. When every file has the tag already, the line says Nothing to tag.",
            ]),
        ]),
        Release(version: "0.4.2", date: "16 December 2026", sections: [
            (heading: "New", items: [
                "Finder's right-click item File Mate: tag set or group… now has your groups too, under \"Put in a group\", each with its picture in its colour. One click puts the files in that group; nothing is moved.",
                "A tick in front of a group: every clicked file is in it already. A click then takes them out again. ⌘Z in the app takes either back.",
                "New group… at the end opens the group editor in the app; the files go in once you save. It opens the window again if it was closed.",
            ]),
            (heading: "Changed", items: [
                "The right-click item was called File Mate: tag set… in 0.4.1; it is now File Mate: tag set or group…. The menu's first grey line names the file (or says how many files), then \"Put a tag set on\" and \"Put in a group\" head the two parts.",
                "How it works › Details and the Finder panel says so.",
            ]),
        ]),
        Release(version: "0.4.1", date: "16 December 2026", sections: [
            (heading: "New", items: [
                "Calendar: each due file and group has a small tick at its end. Click it to mark the day done: a repeating one moves on to its next date, a single one loses its date. ⌘Z takes it back.",
                "Finder: a second right-click item, File Mate: tag set…. It shows your tag sets right at the mouse, each with its tags and group in grey. One click puts the whole set on the files you clicked; a short message says it is done.",
                "Files outside iCloud Drive are left as they are, and the menu says how many. With no tag sets yet, it says where to make one (Tags page).",
            ]),
            (heading: "Changed", items: [
                "How it works: the Calendar part and the Details part say how to use the two new things. Signs in this app adds the Calendar's small tick.",
            ]),
        ]),
        Release(version: "0.4", date: "16 December 2026", sections: [
            (heading: "New: due dates", items: [
                "A group with a due date shows it on its tile, on the start page and the Groups page (Overdue when the day has passed).",
                "Due dates can come back: Once, Every month or Every year, beside the due date in Details and in Edit group.",
                "Done: a button beside each due file and group (start page › Due soon, the group's page, Details, right-click). A repeating one moves on to its next date; a single one loses its date. ⌘Z takes it back.",
                "A repeating group starts again by itself when every tick box of its note is ticked: the date moves on a month or a year and all boxes are open again.",
                "Calendar (⌘7): a new page with a month of due files and groups, each on its day; a repeating one also on the days it comes back (paler). Click one to open it. Back ⌘[, Today ⌘T, Next ⌘].",
                "The reminder at 9:00 says when a file's due date repeats.",
            ]),
            (heading: "New: groups", items: [
                "Small pictures of a group's first three files on its tile.",
                "Make a group on a folder with folders inside asks: only the files here, or also the files in the folders inside it (at most 3,000). Right-click a folder › Make a group of everything inside does the second at once.",
                "Open all its files (⌥⌘O) in Share and more on a group's page, the Group menu, or right-click its tile: opens every file of the group. With more than 10 it asks first.",
                "Copy all its files to… (⌃⌥⌘C) in Share and more, or the Group menu: copies the files into any folder, a USB stick too. Nothing is overwritten (a name that is there gets \"2\"); a file only in iCloud is fetched first. A line at the bottom shows how far it is.",
            ]),
            (heading: "New: tags", items: [
                "Right-click a folder › Tag everything inside: one tag on every file in it and in its folders (at most 3,000). ⌘Z takes it back.",
                "Tag sets: several tags and a group under one name (Tags page › Tag sets › New set). In Details and the Finder panel, one click on a set puts all of it on.",
                "Tags that look the same (such as Kitchen and kitchen, Invoice and Invoices): a band on the Tags page offers Join (all their files get the first one) or Not the same.",
                "Tags no file uses: names still kept in automatic tags, kept searches or tag sets that no file carries. Remove one, or all at once.",
            ]),
            (heading: "New: Inbox and tidying", items: [
                "The Desktop can be a second Inbox (Settings › Inbox, off at first). Its files are marked Desktop.",
                "The Inbox remembers where you put files away. A new file with words like an earlier one shows a dashed \"Put in …\" button: one click puts it in that folder.",
                "Screenshots (Settings › Screenshots, off at first): new screenshots get a name like 2026-12-16 Screenshot 17.30.12.png and the tag Screenshot, within a minute. Only screenshots kept in iCloud Drive (such as on a Desktop in iCloud).",
                "Empty folders (⇧⌘E on the Folders page): a list of folders with nothing in them; tick the ones to remove (to the Trash, asks first).",
            ]),
            (heading: "New: faster", items: [
                "Go to (⌘K, or the button beside the search): type part of a name and jump to a group, tag, folder or page.",
                "Favourite folders: right-click a folder › Add to favourite folders, or ⇧⌘S on its page. They sit at the top of the Folders page.",
                "Removed in the app (⇧⌘T on the Recent page): files you removed in File Mate that are still in the Trash, each with Put back.",
            ]),
            (heading: "New: notes", items: [
                "Note templates: Note › Template in Details puts in a ready text. Two come with the app: Invoice (Amount, Paid on, Paid by) and Contract (Ends on, Notice period, a tick box Cancelled). Settings › Note templates makes and changes them.",
            ]),
            (heading: "Changed", items: [
                "The side list has Calendar: Settings is now ⌘8 (was ⌘7).",
                "Inbox: Look again reads the Desktop too when it is switched on.",
                "The group editor's picture field has a picture mark (was a star; the star now means a favourite folder).",
                "Groups, notes and links are kept in format 3. Put 0.4 on every Mac: an older File Mate sees the newer file and changes nothing until it is updated.",
            ]),
            (heading: "Fixed", items: [
                "A tag renamed or joined now also changes in tag sets.",
                "Open link 3 to 5 in Details never worked: ⇧⌘3, ⇧⌘4 and ⇧⌘5 are the Mac's screenshot keys. Open a link is now ⇧⌥⌘1–5 (was ⇧⌘1–5), Remove a link ⌃⇧⌥⌘1–5 (was ⇧⌥⌘1–5).",
                "A repeating due date on the 31st stays on the 31st: 31 Jan → 28 Feb → 31 Mar (it used to stay on the 28th after February).",
                "Screenshots: a screenshot is renamed once only; a name you give it afterwards is kept.",
                "Empty folders: a folder with its own icon or any hidden file is not offered; each folder is looked at again just before it is removed.",
            ]),
        ]),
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
