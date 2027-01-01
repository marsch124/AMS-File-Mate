import SwiftUI
import AppKit
import FileMateCore

/// An invented iCloud Drive in a temporary folder, for the guide pictures and for checks.
/// The demo copy reads and writes nothing of the real iCloud Drive or the real groups, notes and links.
enum Demo {
    private static let files: [(path: String, tags: [String])] = [
        ("Summer house/Boiler manual.pdf", ["Manual\n2"]),
        ("Summer house/Roof invoice 4417.pdf", ["To pay\n7"]),
        ("Summer house/Garden plan.jpg", []),
        ("Summer house/Photos/Jetty.jpg", []),
        ("Car/Tyre receipt.jpg", ["Insurance\n4"]),
        ("Car/Service book.pdf", ["Manual\n2"]),
        ("Car/Insurance letter.pdf", ["Insurance\n4", "Important\n6"]),
        ("Taxes 2026/Income statement.pdf", ["Important\n6"]),
        ("Taxes 2026/Deductions.txt", []),
        ("Travel/Ferry tickets.pdf", ["To pay\n7"]),
        ("Travel/Packing ideas.txt", []),
        ("Recipes/Sourdough.txt", ["Kitchen"]),
        // 0.4: a look-alike tag (kitchen / Kitchen).
        ("Recipes/Pancakes.txt", ["kitchen"]),
    ]

    static func build(base: URL, root: URL) {
        let fm = FileManager.default
        try? fm.removeItem(at: base)
        for file in files {
            let url = root.appendingPathComponent(file.path)
            try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            write(url)
            if !file.tags.isEmpty, let data = try? PropertyListSerialization.data(fromPropertyList: file.tags, format: .binary, options: 0) {
                _ = data.withUnsafeBytes { setxattr(url.path, "com.apple.metadata:_kMDItemUserTags", $0.baseAddress, data.count, 0, 0) }
            }
        }
        // Dates spread over three months, for the Months view and the date filter.
        let now = Date()
        for (i, file) in files.enumerated() {
            let when = now.addingTimeInterval(-Double(i % 4) * 26 * 86400 - Double(i) * 3600)
            try? fm.setAttributes([.modificationDate: when, .creationDate: when], ofItemAtPath: root.appendingPathComponent(file.path).path)
        }
        // A Downloads folder with new files, for the Inbox.
        let downloads = base.appendingPathComponent("Downloads")
        try? fm.createDirectory(at: downloads, withIntermediateDirectories: true)
        for name in ["Boat rental contract.pdf", "Garden centre receipt.jpg", "Kim's recipe.txt"] { write(downloads.appendingPathComponent(name)) }
        UserDefaults.standard.removeObject(forKey: "demoInboxKept")
        // 0.4: a Desktop with a fresh screenshot (the second Inbox), and an empty folder.
        let desktop = base.appendingPathComponent("Desktop")
        try? fm.createDirectory(at: desktop, withIntermediateDirectories: true)
        write(desktop.appendingPathComponent("Screenshot 2026-12-16 at 09.12.44.png"))
        try? fm.createDirectory(at: root.appendingPathComponent("Travel/Old plans"), withIntermediateDirectories: true)
        try? fm.createDirectory(at: root.appendingPathComponent("Summer house/Empty box"), withIntermediateDirectories: true)
        UserDefaults.standard.removeObject(forKey: "demoNotSameTags")
        UserDefaults.standard.removeObject(forKey: "demoRemovedLog")
    }

    /// Files that act as "only in iCloud, not on this Mac" in the demo, so the pictures show the cloud mark.
    static var cloudOnly: Set<String> = ["Summer house/Photos/Jetty.jpg", "Travel/Ferry tickets.pdf", "Car/Service book.pdf"]

    /// A real little file of its kind, so Quick Look draws a real picture of it: a photo, a one-page letter, a text.
    private static func write(_ url: URL) {
        let name = url.deletingPathExtension().lastPathComponent
        let seed = abs(name.hashValue % 360)
        switch url.pathExtension.lowercased() {
        case "jpg", "png":
            let size = NSSize(width: 480, height: 360)
            let image = NSImage(size: size, flipped: false) { rect in
                let hue = CGFloat(Picks.stableIndex(of: name, count: 360)) / 360
                NSGradient(starting: NSColor(hue: hue, saturation: 0.45, brightness: 0.95, alpha: 1),
                           ending: NSColor(hue: hue, saturation: 0.7, brightness: 0.55, alpha: 1))?.draw(in: rect, angle: -90)
                NSColor(white: 1, alpha: 0.85).setFill()
                NSBezierPath(ovalIn: NSRect(x: 330, y: 230, width: 80, height: 80)).fill()
                NSColor(hue: (hue + 0.33).truncatingRemainder(dividingBy: 1), saturation: 0.5, brightness: 0.4, alpha: 1).setFill()
                let hill = NSBezierPath()
                hill.move(to: .zero); hill.line(to: NSPoint(x: 0, y: 120)); hill.curve(to: NSPoint(x: 480, y: 90),
                    controlPoint1: NSPoint(x: 160, y: 220), controlPoint2: NSPoint(x: 300, y: 40))
                hill.line(to: NSPoint(x: 480, y: 0)); hill.close(); hill.fill()
                return true
            }
            if let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
               let out = rep.representation(using: url.pathExtension.lowercased() == "png" ? .png : .jpeg, properties: [.compressionFactor: 0.8]) {
                try? out.write(to: url)
            }
        case "pdf":
            var box = CGRect(x: 0, y: 0, width: 420, height: 595)
            guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
            ctx.beginPDFPage(nil)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
            NSColor(hue: CGFloat(seed) / 360, saturation: 0.55, brightness: 0.75, alpha: 1).setFill()
            NSRect(x: 0, y: 515, width: 420, height: 80).fill()
            (name as NSString).draw(at: NSPoint(x: 30, y: 540), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 26), .foregroundColor: NSColor.white])
            NSColor(white: 0.75, alpha: 1).setFill()
            for i in 0..<14 { NSRect(x: 30, y: 470 - i * 28, width: i % 4 == 3 ? 200 : 360, height: 8).fill() }
            NSGraphicsContext.restoreGraphicsState()
            ctx.endPDFPage()
            ctx.closePDF()
        default:
            try? Data("\(name)\n\nAn invented file for the pictures.\nFlour, water, salt and time.".utf8).write(to: url)
        }
    }

    @MainActor
    static func fill(_ model: AppModel) {
        var lib = Library()
        let t = Date()
        let house = lib.addGroup(name: "Summer house", colour: "violet", symbol: "house")
        let car = lib.addGroup(name: "Car", colour: "blue", symbol: "car")
        let taxes = lib.addGroup(name: "Taxes 2026", colour: "pink", symbol: "banknote")
        for p in ["Summer house/Boiler manual.pdf", "Summer house/Roof invoice 4417.pdf", "Summer house/Garden plan.jpg", "Car/Insurance letter.pdf"] {
            lib.setMember(path: p, of: house.id, member: true)
        }
        for p in ["Car/Tyre receipt.jpg", "Car/Service book.pdf", "Car/Insurance letter.pdf"] { lib.setMember(path: p, of: car.id, member: true) }
        for p in ["Taxes 2026/Income statement.pdf", "Taxes 2026/Deductions.txt", "Summer house/Roof invoice 4417.pdf"] {
            lib.setMember(path: p, of: taxes.id, member: true)
        }
        lib.setNote("Deductible as house repair. Ask Kim for the bank details.", links: [], forPath: "Summer house/Roof invoice 4417.pdf", now: t.addingTimeInterval(-400))
        lib.touch(path: "Car/Tyre receipt.jpg", now: t.addingTimeInterval(-300))
        lib.touch(path: "Taxes 2026/Income statement.pdf", now: t.addingTimeInterval(-200))
        lib.setPinned(true, path: "Car/Insurance letter.pdf", now: t.addingTimeInterval(-500))
        lib.setDue(Calendar.current.date(byAdding: .day, value: 5, to: t), path: "Summer house/Roof invoice 4417.pdf", now: t.addingTimeInterval(-450))
        let home = lib.addGroup(name: "Home", colour: "emerald", symbol: "house.fill")
        lib.updateGroup(id: house.id, name: "Summer house", colour: "violet", symbol: "house", parent: home.id,
                        note: "Close up for winter.\n☑ Drain the water\n☐ Call the roofer\n☐ Pay the roof invoice",
                        cover: lib.record(forPath: "Summer house/Garden plan.jpg").map(\.id) ?? lib.files.first?.id)
        for p in ["Recipes/Sourdough.txt"] { lib.setMember(path: p, of: home.id, member: true) }
        lib.setGroupDue(Calendar.current.date(byAdding: .day, value: 3, to: Calendar.current.startOfDay(for: t)), group: house.id)
        let trip = lib.addGroup(name: "Ferry trip 2025", colour: "sky", symbol: "ferry")
        lib.setMember(path: "Travel/Ferry tickets.pdf", of: trip.id, member: true)
        lib.setArchived(true, group: trip.id)
        _ = lib.saveSearch(name: "Car papers", text: "car", filter: ListFilter(kind: .pdf))
        _ = lib.addRule(folder: "Taxes 2026", tag: "Important", now: t.addingTimeInterval(-86400 * 3))
        lib.setNote("Service every two years. Next: spring 2028.", links: [
            FileLink(kind: .web, target: "https://example.com/boiler", title: "Maker's support page"),
            FileLink(kind: .file, target: "Summer house/Roof invoice 4417.pdf", title: "Roof invoice 4417.pdf"),
            FileLink(kind: .folder, target: "Summer house/Photos", title: "Photos"),
        ], forPath: "Summer house/Boiler manual.pdf", now: t.addingTimeInterval(-100))
        lib.setNote("Covers the boiler too.", links: [FileLink(kind: .file, target: "Summer house/Boiler manual.pdf", title: "Boiler manual.pdf")],
                    forPath: "Car/Insurance letter.pdf", now: t.addingTimeInterval(-50))
        // 0.4: a monthly due date with a tick box, a tag set, favourite folders, a kept search with a tag no file has.
        let cal = Calendar.current
        lib.updateGroup(id: car.id, name: "Car", colour: "blue", symbol: "car", parent: nil, note: "☐ Check the tyre pressure", cover: nil)
        lib.setGroupDue(cal.date(byAdding: .day, value: 9, to: cal.startOfDay(for: t)), group: car.id)
        lib.setGroupRepeat(.month, group: car.id)
        lib.setRepeat(.year, path: "Summer house/Roof invoice 4417.pdf")
        lib.setDue(cal.date(byAdding: .day, value: 16, to: cal.startOfDay(for: t)), path: "Taxes 2026/Income statement.pdf")
        lib.saveTagSet(TagSet(name: "Tax papers", tags: ["Important", "To pay"], group: taxes.id))
        lib.setFavourite(true, folder: "Summer house", now: t.addingTimeInterval(-60))
        lib.setFavourite(true, folder: "Taxes 2026", now: t.addingTimeInterval(-30))
        _ = lib.saveSearch(name: "Boat", text: "boat", filter: ListFilter(tags: ["Boat"]))
        var memory = InboxMemory()
        memory.learn(name: "Garden centre bill.jpg", folder: "Summer house", now: t.addingTimeInterval(-86400))
        model.inboxMemory = memory
        model.library = lib
        model.save()
        // The latest used, for the chips in Details (the demo keeps its own, apart from the real ones).
        Recents.shared.used(tags: ["Kitchen", "Insurance", "Important", "To pay", "Manual"], groups: [taxes.id, car.id, house.id],
                            links: [FileLink(kind: .folder, target: "Car", title: "Car"),
                                    FileLink(kind: .web, target: "https://example.com/boiler", title: "Maker's support page")])
    }
}

/// Takes the pictures for "How it works": every part by day and by night, from the invented demo folder.
/// Started with `-pictures <folder>`; the app quits when done.
@MainActor
enum Pictures {
    static func run(into folder: URL, panel: FinderPanel) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let model = AppModel.shared
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            for mode in ["day", "night"] {
                NSApp.appearance = NSAppearance(named: mode == "night" ? .darkAqua : .aqua)
                @MainActor func shot(_ name: String, _ window: NSWindow?) async {
                    try? await Task.sleep(nanoseconds: 900_000_000)
                    guard let window else { print("no window for \(name)"); return }
                    print("SHOT", name, window.frame); snap(window, to: folder.appendingPathComponent("\(name)-\(mode).png"))
                }
                let main = NSApp.windows.first { $0.identifier?.rawValue.contains("main") == true } ?? NSApp.windows.first { !($0 is NSPanel) }
                main?.setContentSize(NSSize(width: 920, height: 572))
                NSApp.activate(ignoringOtherApps: true)
                main?.makeKeyAndOrderFront(nil)
                if let which = ProcessInfo.processInfo.environment["FM_PANEL"] {
                    panel.show(.details(DetailsDraft(model: model, paths: [which == "1" ? "Summer house/Boiler manual.pdf" : which])))
                    await shot("guide-details", panel.panelWindow)
                    continue
                }
                model.search = ""
                model.page = .start
                await shot("guide-start", main)
                model.folderPath = "Summer house"
                model.page = .folders
                await shot("guide-folders", main)
                UserDefaults.standard.set("grid", forKey: "viewMode")
                model.folderPath = "Car"
                await shot("guide-grid", main)
                UserDefaults.standard.set("months", forKey: "viewMode")
                model.page = .recent
                await shot("check-months", main)
                UserDefaults.standard.set("list", forKey: "viewMode")
                model.page = .folders
                model.folderPath = "Car"
                model.filter = ListFilter(kind: .pdf, tags: ["Insurance", "Important"])
                await shot("check-filter", main)
                model.filter = ListFilter()
                model.page = .inbox
                await shot("guide-inbox", main)
                model.page = .tags
                await shot("guide-tag", main)
                model.page = .tag("Manual")
                await shot("check-tag-page", main)
                model.page = .calendar
                await shot("guide-calendar", main)
                model.page = .start
                model.jumping = true
                try? await Task.sleep(nanoseconds: 600_000_000)
                await shot("guide-jump", main?.attachedSheet)
                model.jumping = false
                try? await Task.sleep(nanoseconds: 500_000_000)
                model.emptyFoldersIn = ""
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                await shot("check-empty-folders", main?.attachedSheet)
                model.emptyFoldersIn = nil
                try? await Task.sleep(nanoseconds: 500_000_000)
                model.tagInsideFolder = "Car"
                try? await Task.sleep(nanoseconds: 600_000_000)
                await shot("check-folder-tag", main?.attachedSheet)
                model.tagInsideFolder = nil
                try? await Task.sleep(nanoseconds: 500_000_000)
                model.tagSetEdit = model.library.liveTagSets.first
                try? await Task.sleep(nanoseconds: 600_000_000)
                await shot("check-tag-set", main?.attachedSheet)
                model.tagSetEdit = nil
                try? await Task.sleep(nanoseconds: 500_000_000)
                model.templateEdit = model.library.liveTemplates.first
                try? await Task.sleep(nanoseconds: 600_000_000)
                await shot("check-template", main?.attachedSheet)
                model.templateEdit = nil
                try? await Task.sleep(nanoseconds: 500_000_000)
                model.removedOpen = true
                try? await Task.sleep(nanoseconds: 600_000_000)
                await shot("check-removed", main?.attachedSheet)
                model.removedOpen = false
                try? await Task.sleep(nanoseconds: 500_000_000)
                if let g = model.library.liveGroups.first(where: { $0.name == "Summer house" }) { model.page = .group(g.id) }
                await shot("guide-group", main)
                model.page = .tags
                await shot("check-tags", main)
                model.tagEdit = "Kitchen"
                try? await Task.sleep(nanoseconds: 600_000_000)
                await shot("check-tag-edit", main?.attachedSheet)
                model.tagEdit = nil
                try? await Task.sleep(nanoseconds: 500_000_000)
                model.ruleFolder = "Summer house"
                try? await Task.sleep(nanoseconds: 600_000_000)
                await shot("check-rule", main?.attachedSheet)
                model.ruleFolder = nil
                try? await Task.sleep(nanoseconds: 500_000_000)
                model.renamingMany = ["Car/Tyre receipt.jpg", "Car/Service book.pdf", "Car/Insurance letter.pdf"]
                try? await Task.sleep(nanoseconds: 600_000_000)
                await shot("check-rename-many", main?.attachedSheet)
                model.renamingMany = nil
                try? await Task.sleep(nanoseconds: 500_000_000)
                model.page = .groups
                await shot("check-groups", main)
                model.page = .recent
                await shot("check-recent", main)
                model.page = .start
                model.search = "manual"
                model.searchChanged()
                await shot("check-search", main)
                model.search = ""
                for tab in SettingsPage.Tab.allCases {
                    UserDefaults.standard.set(tab.rawValue, forKey: "settingsTab")
                    model.page = .start
                    try? await Task.sleep(nanoseconds: 100_000_000)
                    model.page = .settings
                    await shot("check-settings-\(tab.rawValue)", main)
                }
                await shots05Groups(shot, main: main, panel: panel)
                await shots05Tags(shot, main: main, panel: panel)
                await shots05Inbox(shot, main: main, panel: panel)
                await shots05More(shot, main: main, panel: panel)
                await shots06(shot, main: main)
                await shots08(shot, main: main)
                model.page = .start
                if let g = model.library.liveGroups.first(where: { $0.name == "Summer house" }) { model.groupEdit = GroupEdit(g) }
                try? await Task.sleep(nanoseconds: 600_000_000)
                await shot("check-group-editor", main?.attachedSheet)
                model.groupEdit = nil
                try? await Task.sleep(nanoseconds: 600_000_000)
                model.renaming = "Car/Service book.pdf"
                try? await Task.sleep(nanoseconds: 600_000_000)
                await shot("check-rename", main?.attachedSheet)
                model.renaming = nil
                try? await Task.sleep(nanoseconds: 600_000_000)
                panel.show(.details(DetailsDraft(model: model, paths: ["Summer house/Boiler manual.pdf"])))
                await shot("guide-details", panel.panelWindow)
                panel.show(.details(DetailsDraft(model: model, paths: ["Car/Service book.pdf", "Car/Tyre receipt.jpg"])))
                await shot("check-details-many", panel.panelWindow)
                panel.show(.message(title: "Not in iCloud Drive", text: "\"Notes.txt\" is not in iCloud Drive. AMS File Mate works with the files of iCloud Drive.", settingsButton: false))
                await shot("check-panel-message", panel.panelWindow)
                panel.close()
            }
            print(Pictures.missing.isEmpty ? "SCREEN CHECKS ALL OK" : "SCREEN CHECKS MISSING: \(Pictures.missing.joined(separator: ", "))")
            NSApp.terminate(nil)
        }
    }

    static func snap(_ window: NSWindow, to url: URL) {
        guard let view = window.contentView?.superview ?? window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        if let data = rep.representation(using: .png, properties: [:]) { try? data.write(to: url) }
    }
}
