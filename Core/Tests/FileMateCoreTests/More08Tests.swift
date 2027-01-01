import XCTest
@testable import FileMateCore

/// 0.8: a group handed to PARAGON, and the link back to it.
final class More08Tests: XCTestCase {
    private func text(_ url: URL?) -> String? {
        url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems?.first { $0.name == "text" }?.value
    }

    func testHandOverSurvivesOddNames() throws {
        let id = UUID()
        for name in ["Summer house", "Räksmörgås & co #1 100% + [draft] (old)", "👨‍👩‍👧‍👦 Family", "50%25 %zz ?name=x&id=y", "a\nb\t c"] {
            let url = try XCTUnwrap(GroupLink.chooser(id: id, name: name))
            XCTAssertEqual(url.scheme, "amspara-pick")
            XCTAssertFalse(url.absoluteString.contains("+"))
            let line = try XCTUnwrap(text(url))
            let m = try XCTUnwrap(line.firstMatch(of: #/^\[([^\[\]\n]*)\]\(([^()\s]+)\)$/#), "one whole link: \(line)")
            let back = try XCTUnwrap(URL(string: String(m.2)))
            XCTAssertEqual(GroupLink.request(from: back), .init(id: id, name: GroupLink.cleanName(name)))
        }
        XCTAssertEqual(GroupLink.title(" \n "), "Group")
        XCTAssertEqual(GroupLink.cleanName(String(repeating: "👨‍👩‍👧‍👦", count: 50_000)).last, "👨‍👩‍👧‍👦")
        XCTAssertEqual(GroupLink.cleanName(String(repeating: "x", count: 5_000)).count, 200)
    }

    func testFindGroup() throws {
        var lib = Library()
        let house = lib.addGroup(name: "Summer house", colour: "green", symbol: "house")
        let roof = lib.addGroup(name: "Café roof", colour: "red", symbol: "house")
        let inner = lib.addGroup(name: "Tiles", colour: "red", symbol: "house")
        lib.updateGroup(id: inner.id, name: "Tiles", colour: "red", symbol: "house", parent: roof.id, note: "", cover: nil)
        let long = lib.addGroup(name: String(repeating: "å", count: 900), colour: "red", symbol: "house")
        func find(_ id: UUID?, _ name: String) -> GroupFound { lib.findGroup(.init(id: id, name: GroupLink.cleanName(name))) }

        XCTAssertEqual(find(inner.id, "anything"), .group(inner.id, joined: nil))
        XCTAssertEqual(find(UUID(), "CAFE ROOF"), .group(roof.id, joined: nil))
        XCTAssertEqual(find(UUID(), long.name), .group(long.id, joined: nil))
        XCTAssertEqual(find(UUID(), "Nope 100%"), .gone("Nope 100%"))
        XCTAssertEqual(find(nil, ""), .gone(""))

        // Joined twice: still found, also after a save and a read (format 5, as 0.7 reads and writes it).
        lib.updateGroup(id: inner.id, name: "Tiles", colour: "red", symbol: "house", parent: nil, note: "", cover: nil)
        XCTAssertTrue(lib.joinGroups(roof.id, into: inner.id))
        XCTAssertTrue(lib.joinGroups(inner.id, into: house.id))
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        lib = try d.decode(Library.self, from: e.encode(lib))
        XCTAssertEqual(lib.format, 5)
        XCTAssertEqual(find(roof.id, "Café roof"), .group(house.id, joined: "Café roof"))

        // The target goes too: nothing found. A removed group with a cover picture is not taken for a joined one.
        lib.updateGroup(id: house.id, name: "Summer house", colour: "green", symbol: "house", parent: nil, note: "", cover: UUID())
        lib.removeGroup(id: house.id)
        XCTAssertEqual(find(roof.id, ""), .gone("Café roof"))
        // Two with the name: none is guessed.
        _ = lib.addGroup(name: "Boat", colour: "red", symbol: "house"); _ = lib.addGroup(name: "boat", colour: "red", symbol: "house")
        XCTAssertEqual(find(UUID(), "Boat"), .several("Boat"))

        for odd in ["amsfilemate://group", "amsfilemate://group/", "amsfilemate://group/x/y?name", "amsfilemate://group/%FF?name=%FF%zz", "AMSFileMate://GROUP/1?name=a+b"] {
            if let url = URL(string: odd) { _ = lib.findGroup(try XCTUnwrap(GroupLink.request(from: url))) }
        }
        XCTAssertNil(GroupLink.request(from: URL(string: "amsfilemate://file?path=a")!))
    }

    func testDetailsWritesOnlyWhatChanged() {
        let p = "Car/Tyres.pdf", day = Date(timeIntervalSince1970: 1_800_000_000)
        let old = FileLink(kind: .web, target: "https://example.com", title: "Shop")
        var full = Library()
        full.setNote("Winter set", links: [old], forPath: p, now: day)
        full.setDue(day, path: p, now: day); full.setRepeat(.year, path: p, now: day)

        // Details opened empty, the library came, he saved without a change or with one link more.
        var lib = full
        lib.saveDetails(from: DetailsFields(), to: DetailsFields(), path: p)
        XCTAssertEqual(lib, full)
        let new = FileLink(kind: .web, target: "https://example.org", title: "Garage")
        lib.saveDetails(from: DetailsFields(), to: DetailsFields(links: [new]), path: p)
        var r = lib.record(forPath: p)!
        XCTAssertEqual(r.note, "Winter set"); XCTAssertEqual(r.links, [old, new]); XCTAssertEqual(r.due, day); XCTAssertEqual(r.repeats, .year)
        // A note on both sides: neither is lost. What he really clears goes.
        lib.saveDetails(from: DetailsFields(), to: DetailsFields(note: "Ask Anna"), path: p)
        XCTAssertEqual(lib.record(forPath: p)?.note, "Ask Anna\nWinter set")
        lib.saveDetails(from: DetailsFields(lib.record(forPath: p)), to: DetailsFields(), path: p)
        r = lib.record(forPath: p)!
        XCTAssertEqual(r.note, ""); XCTAssertEqual(r.links, []); XCTAssertNil(r.due); XCTAssertEqual(r.repeats, .never)

        // A new date: its repeat and early reminder are written too, over what is still there from before.
        lib.setRepeat(.year, path: p); lib.setRemindDays(7, path: p)
        lib.saveDetails(from: DetailsFields(), to: DetailsFields(due: day), path: p)
        r = lib.record(forPath: p)!
        XCTAssertEqual(r.due, day); XCTAssertEqual(r.repeats, .never); XCTAssertEqual(r.remindDaysBefore, 0)
    }

    /// Each Mac made its own record of the same file: a date taken away stays away however often they sync.
    func testClearedDateStaysClearedOnTwoMacs() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("fm08-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let p = "Car/Tyres.pdf", t = Date(timeIntervalSince1970: 1_800_000_000)
        let macA = LibraryStore(fileURL: file, backupFolder: nil), macB = LibraryStore(fileURL: file, backupFolder: nil)
        var a = Library(), b = Library(), clock = t
        // Saves with a file date of its own, so the other store sees that the file changed.
        func save(_ store: LibraryStore, _ lib: inout Library) throws {
            try store.save(&lib)
            clock += 10
            try FileManager.default.setAttributes([.modificationDate: clock], ofItemAtPath: file.path)
        }
        a.touch(path: p, now: t); b.touch(path: p, now: t + 1)
        XCTAssertNotEqual(a.files[0].id, b.files[0].id)
        try save(macA, &a); try save(macB, &b)
        a.setDue(t, path: p, now: t + 2); a.setPinned(true, path: p, now: t + 2)
        try save(macA, &a); try save(macB, &b)
        XCTAssertEqual(b.record(forPath: p)?.due, t)
        a.setDue(nil, path: p, now: t + 3); a.setPinned(false, path: p, now: t + 3)
        for _ in 1...2 { try save(macA, &a); try save(macB, &b) }
        try save(macA, &a)
        for lib in [a, b] { XCTAssertNil(lib.record(forPath: p)?.due); XCTAssertNil(lib.record(forPath: p)?.pinned) }
    }
}
