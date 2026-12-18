import XCTest
@testable import FileMateCore

/// One small test per rule added in 0.3.
final class MoreTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func testFilterKindDateAndTwoTags() {
        let now = t0
        let f = ListFilter(kind: .pdf, date: .month, tags: ["Car", "insurance"])
        XCTAssertTrue(f.passes(name: "a.PDF", isFolder: false, modified: now, tags: ["car", "Insurance", "x"], now: now))
        XCTAssertFalse(f.passes(name: "a.pdf", isFolder: false, modified: now, tags: ["Car"], now: now), "both tags must be on it")
        XCTAssertFalse(f.passes(name: "a.jpg", isFolder: false, modified: now, tags: ["Car", "Insurance"], now: now))
        XCTAssertFalse(f.passes(name: "a.pdf", isFolder: false, modified: now.addingTimeInterval(-86400 * 70), tags: ["Car", "Insurance"], now: now))
        XCTAssertTrue(ListFilter(noTag: true).passes(name: "x", isFolder: false, modified: nil, tags: []))
        XCTAssertFalse(ListFilter(noTag: true).passes(name: "x", isFolder: false, modified: nil, tags: ["A"]))
        XCTAssertEqual(FileKind.of(name: "Budget.numbers"), .sheet)
        XCTAssertEqual(f.words, "PDF · This month · Car + insurance")
    }

    func testFormatTwoKeepsNewPartsAndOldFileStillOpens() throws {
        var lib = Library()
        lib.setPinned(true, path: "a.pdf", now: t0)
        lib.setDue(t0, path: "a.pdf", now: t0)
        let g = lib.addGroup(name: "G", colour: "violet", symbol: "x")
        lib.setGroupNote("☐ call", group: g.id)
        _ = lib.saveSearch(name: "S", text: "invoice", filter: ListFilter(kind: .pdf))
        _ = lib.addRule(folder: "Inbox", tag: "New")
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = .sortedKeys
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        let back = try d.decode(Library.self, from: e.encode(lib))
        XCTAssertEqual(try e.encode(back), try e.encode(lib), "every 0.3 part comes back")
        XCTAssertTrue(String(decoding: try e.encode(Library(format: 1)), as: UTF8.self).contains("\"format\":5"))
    }

    func testGroupsInsideGroupsNeverLoop() {
        var lib = Library()
        let a = lib.addGroup(name: "Home", colour: "violet", symbol: "x")
        let b = lib.addGroup(name: "Summer house", colour: "blue", symbol: "x")
        lib.updateGroup(id: b.id, name: "Summer house", colour: "blue", symbol: "x", parent: a.id, note: "", cover: nil)
        XCTAssertEqual(lib.children(of: a.id).map(\.name), ["Summer house"])
        XCTAssertFalse(lib.canNest(a.id, under: b.id), "Home cannot go inside its own group")
        lib.updateGroup(id: a.id, name: "Home", colour: "violet", symbol: "x", parent: b.id, note: "", cover: nil)
        XCTAssertNil(lib.groups.first { $0.id == a.id }?.parent)
        XCTAssertEqual(lib.trail(of: b.id).map(\.name), ["Home", "Summer house"])
        lib.removeGroup(id: a.id); lib.liftChildren(of: a.id)
        XCTAssertNil(lib.groups.first { $0.id == b.id }?.parent)
    }

    func testSortFilesInGroupAndArchive() {
        var lib = Library()
        let g = lib.addGroup(name: "G", colour: "violet", symbol: "x")
        for p in ["a", "b", "c", "d"] { lib.setMember(path: p, of: g.id, member: true) }
        lib.moveFiles(in: g.id, paths: ["d"], before: "b")
        XCTAssertEqual(lib.paths(of: lib.liveGroups[0]), ["a", "d", "b", "c"])
        lib.moveFiles(in: g.id, paths: ["a"], before: nil)
        XCTAssertEqual(lib.paths(of: lib.liveGroups[0]), ["d", "b", "c", "a"])
        lib.setArchived(true, group: g.id)
        XCTAssertTrue(lib.activeGroups.isEmpty)
        XCTAssertEqual(lib.liveGroups.count, 1)
    }

    func testChecklist() {
        let note = "Buy:\n☐ milk\n☑ bread"
        XCTAssertEqual(Checklist.items(in: note).map(\.text), ["milk", "bread"])
        XCTAssertEqual(Checklist.toggled(note, line: 1), "Buy:\n☑ milk\n☑ bread")
        XCTAssertEqual(Checklist.summary(note), "1 of 2 done")
        XCTAssertEqual(Checklist.adding(to: "x\n"), "x\n☐ ")
    }

    func testLinksBothWaysAndPinsAndDue() {
        var lib = Library()
        lib.setNote("", links: [FileLink(kind: .file, target: "b.pdf", title: "b")], forPath: "a.pdf")
        XCTAssertEqual(lib.linkedFrom("b.pdf").map(\.path), ["a.pdf"])
        lib.setPinned(true, path: "z", now: t0); lib.setPinned(true, path: "y", now: t0.addingTimeInterval(1))
        XCTAssertEqual(lib.pinnedFiles.map(\.path), ["z", "y"])
        lib.setDue(t0.addingTimeInterval(9), path: "late"); lib.setDue(t0, path: "soon")
        XCTAssertEqual(lib.dueFiles.map(\.path), ["soon", "late"])
        lib.pathRemoved("soon")
        XCTAssertEqual(lib.dueFiles.map(\.path), ["late"])
    }

    func testUndoPutsLibraryBack() {
        var lib = Library()
        lib.setNote("old", links: [], forPath: "a", now: t0)
        let before = lib
        lib.setNote("new", links: [], forPath: "a", now: t0.addingTimeInterval(5))
        _ = lib.addGroup(name: "Made", colour: "violet", symbol: "x")
        lib.restore(before, now: t0.addingTimeInterval(10))
        XCTAssertEqual(lib.record(forPath: "a")?.note, "old")
        XCTAssertEqual(lib.record(forPath: "a")?.changed, t0.addingTimeInterval(10), "the put-back wins on other Macs")
        XCTAssertTrue(lib.liveGroups.isEmpty)
    }

    func testRenamer() {
        let day = Renamer.dayFormat.date(from: "2026-12-16")!
        XCTAssertEqual(Renamer.apply(.dateInFront(day), to: "Invoice.pdf"), "2026-12-16 Invoice.pdf")
        XCTAssertEqual(Renamer.apply(.dateInFront(day), to: "2025-01-02 Invoice.pdf"), "2026-12-16 Invoice.pdf")
        XCTAssertEqual(Renamer.apply(.replace("scan", with: "Receipt"), to: "Scan 3.jpg"), "Receipt 3.jpg")
        XCTAssertEqual(Renamer.apply(.number(base: "Jetty"), to: "IMG_1.jpg", index: 2), "Jetty 2.jpg")
        XCTAssertEqual(Renamer.apply(.addAfter(" old"), to: "Photos", isFolder: true), "Photos old")
        XCTAssertNotNil(Renamer.plan(.replace("a", with: ""), names: ["a.pdf", "aa.pdf"]).problem, "a name may not be empty")
        XCTAssertNil(Renamer.plan(.number(base: "X"), names: ["a.pdf", "b.jpg"]).problem)
        XCTAssertNotNil(Renamer.plan(.addBefore(""), names: ["a.pdf", "A.pdf"]).problem, "two the same")
        // 0.3.1: the same new name in two different folders is fine; in one folder it is not.
        XCTAssertNil(Renamer.plan(.dateInFront(day), names: ["Invoice.pdf", "Invoice.pdf"], parents: ["Car", "House"]).problem)
        XCTAssertNotNil(Renamer.plan(.dateInFront(day), names: ["Invoice.pdf", "invoice.pdf"], parents: ["Car", "car"]).problem)
    }

    func testGroupDueDate() throws {
        // An old file without "due" still reads; a due date survives saving and the newer Mac wins.
        let old = try JSONDecoder().decode(FileGroup.self, from: Data(#"{"name":"Roof"}"#.utf8))
        XCTAssertNil(old.due)
        var lib = Library()
        let g = lib.addGroup(name: "Roof", colour: "red", symbol: "house", now: t0)
        let day = t0.addingTimeInterval(3 * 86400)
        lib.setGroupDue(day, group: g.id, now: t0.addingTimeInterval(1))
        lib.setGroupNote("☑ Call roofer\n☐ Pay invoice", group: g.id, now: t0.addingTimeInterval(2))
        let back = try JSONDecoder().decode(Library.self, from: JSONEncoder().encode(lib))
        XCTAssertEqual(back.groups.first?.due, day)
        XCTAssertEqual(lib.dueGroups.map(\.id), [g.id], "open tick box: shows under Due soon")
        lib.setGroupNote("☑ Call roofer\n☑ Pay invoice", group: g.id, now: t0.addingTimeInterval(3))
        XCTAssertTrue(lib.dueGroups.isEmpty, "every box ticked: done")
        var other = back
        other.setGroupDue(nil, group: g.id, now: t0.addingTimeInterval(9))
        lib.merge(other)
        XCTAssertNil(lib.groups.first?.due, "the newer change wins")
        XCTAssertEqual(Library.currentFormat, 5)
    }

    func testTagRenameAndSuggestions() {
        XCTAssertEqual(TagWork.renamed(["Car", "Auto", "x"], from: "auto", to: "Car"), ["Car", "x"], "merge into an existing tag")
        let s = TagWork.suggestions(forPath: "Car/Insurance letter.pdf", known: ["Car", "Insurance", "Kitchen", "To pay"],
                                    tagsInFolder: ["Manual": 3, "Important": 1], has: ["Car"])
        XCTAssertEqual(s, ["Insurance", "Manual", "Important"])
    }

    func testRulesAndLinksToOtherApps() {
        let r = TagRule(folder: "Scans", tag: "To file", since: t0)
        XCTAssertTrue(r.applies(toPath: "Scans/a.pdf", added: t0.addingTimeInterval(1)))
        XCTAssertFalse(r.applies(toPath: "Scans/a.pdf", added: t0.addingTimeInterval(-1)), "older files are left alone")
        XCTAssertFalse(r.applies(toPath: "Scans2/a.pdf", added: t0.addingTimeInterval(1)))
        let link = AppLinks.fileLink(path: "Car/Tyre receipt.jpg")
        XCTAssertEqual(AppLinks.path(from: link), "Car/Tyre receipt.jpg")
        XCTAssertNil(AppLinks.path(from: URL(string: "amsfilemate://file?path=../x")!))
        let task = AppLinks.paragonTask(path: "Car/#1 [old].pdf").absoluteString
        XCTAssertTrue(task.hasPrefix("amspara://capture?text="))
        XCTAssertFalse(URLComponents(string: task)!.queryItems![0].value!.contains("#1 [old]"))
        XCTAssertEqual(AppLinks.mailLink(from: "amsmailcompanion://m?id=abc%40x")?.title, "Mail")
        XCTAssertNil(AppLinks.mailLink(from: "https://example.com"))
    }
}
