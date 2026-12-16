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
    }

    /// Files that act as "only in iCloud, not on this Mac" in the demo, so the pictures show the cloud mark.
    static let cloudOnly: Set<String> = ["Summer house/Photos/Jetty.jpg", "Travel/Ferry tickets.pdf", "Car/Service book.pdf"]

    /// A real little file of its kind, so Quick Look draws a real picture of it: a photo, a one-page letter, a text.
    private static func write(_ url: URL) {
        let name = url.deletingPathExtension().lastPathComponent
        let seed = abs(name.hashValue % 360)
        switch url.pathExtension.lowercased() {
        case "jpg":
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
               let jpg = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.8]) { try? jpg.write(to: url) }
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
        lib.setNote("Service every two years. Next: spring 2028.", links: [
            FileLink(kind: .web, target: "https://example.com/boiler", title: "Maker's support page"),
            FileLink(kind: .file, target: "Summer house/Roof invoice 4417.pdf", title: "Roof invoice 4417.pdf"),
            FileLink(kind: .folder, target: "Summer house/Photos", title: "Photos"),
        ], forPath: "Summer house/Boiler manual.pdf", now: t.addingTimeInterval(-100))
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
                    snap(window, to: folder.appendingPathComponent("\(name)-\(mode).png"))
                }
                let main = NSApp.windows.first { $0.identifier?.rawValue.contains("main") == true } ?? NSApp.windows.first { !($0 is NSPanel) }
                main?.setContentSize(NSSize(width: 920, height: 572))
                NSApp.activate(ignoringOtherApps: true)
                main?.makeKeyAndOrderFront(nil)
                model.search = ""
                model.page = .start
                await shot("guide-start", main)
                model.folderPath = "Summer house"
                model.page = .folders
                await shot("guide-folders", main)
                model.page = .tag("Manual")
                await shot("guide-tag", main)
                if let g = model.library.liveGroups.first(where: { $0.name == "Summer house" }) { model.page = .group(g.id) }
                await shot("guide-group", main)
                model.page = .tags
                await shot("check-tags", main)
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
                model.page = .start
                model.groupEdit = GroupEdit(name: "Travel", colour: "green", symbol: "airplane")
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
