import XCTest
@testable import FileMateCore

/// 0.7: web links in the Go to box, and links from the Share menu (waiting folder → library).
final class More07Tests: XCTestCase {
    func testGoToAndSharedLinkRules() throws {
        var lib = Library()
        let house = lib.addGroup(name: "Summer house", colour: "green", symbol: "house")
        let car = lib.addGroup(name: "Car", colour: "red", symbol: "car")
        lib.saveWebLink(WebLink(url: "https://example.com/roof", title: "Roof plan", note: "ask Anna", tags: ["Manual"], groups: [house.id]))
        lib.saveWebLink(WebLink(url: "https://tyres.example.org/winter", title: "Winter tyres", note: "roof box too"))
        lib.saveWebLink(WebLink(url: "https://example.com/gone", title: "Roof gone"))
        lib.removeWebLink(id: lib.webLink(forURL: "https://example.com/gone")!.id)

        // Go to (⌘K): title, address and note; title hits first; removed links never; nothing typed = none.
        XCTAssertEqual(WebLinks.found(lib.webLinks, typed: "ROOF").map(\.title), ["Roof plan", "Winter tyres"])
        XCTAssertEqual(WebLinks.found(lib.webLinks, typed: "example.org").map(\.title), ["Winter tyres"])
        XCTAssertEqual(WebLinks.found(lib.webLinks, typed: "anna roof").map(\.title), ["Roof plan"])
        XCTAssertEqual(WebLinks.found(lib.webLinks, typed: "manual"), [], "tags are found as tags, not as links")
        XCTAssertEqual(WebLinks.found(lib.webLinks, typed: "  "), [])
        XCTAssertEqual(WebLinks.found(lib.webLinks, typed: "roof", limit: 1).count, 1)

        // The waiting folder: written whole, read back oldest first, a damaged or newer file is left and counted.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("fm07-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let inbox = ShareInbox(folder: folder.appendingPathComponent("Shared links"))
        XCTAssertEqual(inbox.waiting().links, [], "no folder yet is not an error")
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let fresh = SharedLink(url: "https://example.com/boat", title: " Boat trailer ", note: "price?", tags: ["Car", "car "],
                               groups: [car.id, UUID()], shared: t0.addingTimeInterval(5))
        let again = SharedLink(url: "http://www.example.com/roof/", title: "Roof plan – Example", note: "second look", tags: ["Kitchen"],
                               groups: [car.id], shared: t0)
        try inbox.add(fresh); try inbox.add(again)
        try Data("{ not json".utf8).write(to: inbox.folder.appendingPathComponent("broken.json"))
        try Data(#"{"format":2,"id":"44444444-4444-4444-8444-444444444444","url":"https://example.com/new","title":"n","note":"","tags":[],"groups":[],"shared":"2026-12-18T10:00:00Z"}"#.utf8)
            .write(to: inbox.folder.appendingPathComponent("newer.json"))
        let waiting = inbox.waiting()
        XCTAssertEqual(waiting.links.map(\.link.id), [again.id, fresh.id])
        XCTAssertEqual(waiting.unreadable, 2)

        // Into the library: a new address is added, a known one is joined (never twice), the same file twice changes nothing.
        XCTAssertEqual(lib.takeIn(fresh), .added)
        let boat = try XCTUnwrap(lib.webLink(id: fresh.id))
        XCTAssertEqual(boat.title, "Boat trailer")
        XCTAssertEqual(boat.tags, ["Car"])
        XCTAssertEqual(boat.groups, [car.id], "a group that is not there is dropped")
        XCTAssertEqual(lib.takeIn(again), .joined)
        let roof = try XCTUnwrap(lib.webLink(forURL: "https://example.com/roof"))
        XCTAssertEqual(roof.title, "Roof plan", "a title he gave stays")
        XCTAssertEqual(roof.tags, ["Manual", "Kitchen"])
        XCTAssertEqual(roof.groups, [house.id, car.id])
        XCTAssertEqual(roof.note, "ask Anna\nsecond look")
        XCTAssertEqual(lib.liveWebLinks.count, 3)
        XCTAssertEqual(lib.takeIn(fresh), .already)
        XCTAssertEqual(lib.takeIn(SharedLink(url: "https://example.com/roof", title: "", note: String(repeating: "n", count: 3995))), .joinedWithoutNote)
        XCTAssertEqual(lib.webLink(forURL: "https://example.com/roof")?.note, "ask Anna\nsecond look", "a note that does not fit is not cut in")
        lib.removeWebLink(id: fresh.id)
        XCTAssertEqual(lib.takeIn(fresh), .already, "a link he removed does not come back from a left-over waiting file")
        XCTAssertEqual(lib.takeIn(SharedLink(url: "file:///etc/hosts", title: "x")), .notALink)
        XCTAssertEqual(lib.takeIn(SharedLink(url: "https://example.com/bare", title: "")), .added)
        XCTAssertEqual(lib.webLink(forURL: "https://example.com/bare")?.title, "example.com", "no title: the site's name")

        // A waiting file goes only when asked to (after the library was written); the unreadable ones stay.
        inbox.done(waiting.links[0])
        XCTAssertEqual(inbox.waiting().links.map(\.link.id), [fresh.id])
        let kept = SharedLink(url: "https://example.com/roof", title: "", note: "long")
        try inbox.add(kept)
        XCTAssertTrue(inbox.aside(inbox.waiting().links.first { $0.link.id == kept.id }!))
        XCTAssertEqual(inbox.waiting().links.map(\.link.id), [fresh.id], "a file put aside waits no more")
        XCTAssertTrue(FileManager.default.fileExists(atPath: inbox.folder.appendingPathComponent("Notes not added/\(kept.id.uuidString).json").path))
        XCTAssertEqual(inbox.waiting().unreadable, 2)

        // Never into a newer format: the store refuses, the waiting file is still there.
        let file = folder.appendingPathComponent("library.json")
        try Data(#"{"format":99}"#.utf8).write(to: file)
        let store = LibraryStore(fileURL: file, backupFolder: nil)
        guard case .newer = store.load() else { return XCTFail("a newer file must be seen as newer") }
        var copy = lib
        XCTAssertThrowsError(try store.save(&copy))
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), #"{"format":99}"#)
        XCTAssertEqual(inbox.waiting().links.count, 1)

        // The sheet's choices and typed tags.
        let choices = ShareChoices(groups: [.init(id: car.id, name: "Car", symbol: "car", day: "E0443A", night: "FF7A70")], tags: ["Manual"], canSave: false)
        let choicesFile = folder.appendingPathComponent("share-choices.json")
        XCTAssertNil(ShareChoices.read(choicesFile))
        try choices.write(to: choicesFile)
        XCTAssertEqual(ShareChoices.read(choicesFile), choices)
        XCTAssertEqual(ShareChoices.typedTags(" Tax, car ,, Tax\nBoat"), ["Tax", "car", "Boat"])
    }
}
