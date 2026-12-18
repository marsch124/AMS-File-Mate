import XCTest
@testable import FileMateCore

/// 0.6: web links — what counts as a pasted web link, the round trip through library.json, and an older file.
final class More06Tests: XCTestCase {
    func testWebLinkRules() throws {
        // What is a web link, and what is not.
        XCTAssertEqual(WebLinks.url(from: "  https://claude.ai/artifact/Ab12Cd34\n")?.absoluteString, "https://claude.ai/artifact/Ab12Cd34")
        XCTAssertEqual(WebLinks.url(from: "<http://example.com/a?b=1#c>")?.absoluteString, "http://example.com/a?b=1#c")
        XCTAssertEqual(WebLinks.url(from: "www.example.com")?.absoluteString, "https://www.example.com")
        XCTAssertEqual(WebLinks.url(from: "example.com/page")?.absoluteString, "https://example.com/page")
        for no in ["", "   ", "hello", "two words", "https://", "https://nodot", "Invoice.pdf", "file:///Users/x/a.pdf", "mailto:a@example.com",
                   "javascript:alert(1)", "amsmailcompanion://m?id=1", "https://a.com\nhttps://b.com", "https://user:pw@example.com/",
                   "Tax, Car", String(repeating: "a", count: 3000) + ".com/x"] {
            XCTAssertNil(WebLinks.url(from: no), "\"\(no.prefix(30))\" is not a web link")
        }
        XCTAssertEqual(WebLinks.siteName("https://www.Example.com/x"), "Example.com")
        XCTAssertEqual(WebLinks.key("HTTP://WWW.Example.com/a/#top"), WebLinks.key("https://example.com/a"))
        XCTAssertNotEqual(WebLinks.key("https://example.com/a?x=1"), WebLinks.key("https://example.com/a?x=2"))
        XCTAssertEqual(WebLinks.title(fromHTML: "<html><head><TITLE lang=en>\n Roof &amp; garden –  plan </title></head>"), "Roof & garden – plan")
        XCTAssertNil(WebLinks.title(fromHTML: "<title>Just a moment...</title>"))
        XCTAssertNil(WebLinks.title(fromHTML: "<p>no title here</p>"))

        // Saving, finding, groups and tags.
        var lib = Library()
        let house = lib.addGroup(name: "Summer house", colour: "green", symbol: "house")
        let car = lib.addGroup(name: "Car", colour: "red", symbol: "car")
        let link = WebLink(url: "https://example.com/roof", title: "  Roof plan ", note: "ask Anna", tags: ["Manual", " manual", "", "Kitchen"],
                           groups: [house.id, house.id, UUID()])
        lib.saveWebLink(link)
        XCTAssertEqual(lib.liveWebLinks.map(\.title), ["Roof plan"])
        XCTAssertEqual(lib.liveWebLinks[0].tags, ["Manual", "Kitchen"], "tags tidy: none empty, none twice")
        XCTAssertEqual(lib.liveWebLinks[0].groups, [house.id], "a group that is not there is dropped")
        XCTAssertEqual(lib.webLink(forURL: "http://www.example.com/roof/")?.id, link.id, "the same address is found again")
        XCTAssertEqual(lib.webLinks(inGroup: house.id).count, 1)
        XCTAssertEqual(lib.webLinks(tagged: "kitchen").count, 1)
        XCTAssertTrue(WebLinks.matches(lib.liveWebLinks[0], search: "roof anna"))
        XCTAssertFalse(WebLinks.matches(lib.liveWebLinks[0], search: "roof boat"))
        lib.tagRenamed(from: "Kitchen", to: "Manual")
        XCTAssertEqual(lib.liveWebLinks[0].tags, ["Manual"], "a renamed tag follows, never twice")
        XCTAssertTrue(lib.joinGroups(house.id, into: car.id))
        XCTAssertEqual(lib.liveWebLinks[0].groups, [car.id], "a joined group takes its links along")

        // Round trip through the file: format 5, everything back.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("filemate06-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("library.json")
        let macA = LibraryStore(fileURL: file, backupFolder: nil)
        _ = macA.load()
        try macA.save(&lib)
        XCTAssertTrue(try String(contentsOf: file).contains("\"format\" : 5"))
        let macB = LibraryStore(fileURL: file, backupFolder: nil)
        guard case .ok(var b) = macB.load() else { return XCTFail("the saved file must read back") }
        XCTAssertEqual(b.liveWebLinks.map(\.url), ["https://example.com/roof"])
        XCTAssertEqual(b.liveWebLinks[0].note, "ask Anna")

        // Two Macs change the same link: the later one wins; a link removed on one Mac stays removed.
        var mine = b.liveWebLinks[0]; mine.title = "Roof plan (B)"
        b.saveWebLink(mine, now: Date().addingTimeInterval(10))
        lib.merge(b)
        XCTAssertEqual(lib.liveWebLinks[0].title, "Roof plan (B)")
        b.removeWebLink(id: link.id, now: Date().addingTimeInterval(20))
        lib.merge(b)
        XCTAssertTrue(lib.liveWebLinks.isEmpty)
        XCTAssertEqual(lib.webLinks.count, 1, "the removed mark is kept")

        // An older file (0.5, format 4, no web links) loads as it is and is written as format 5.
        let old = folder.appendingPathComponent("old.json")
        try Data(#"{"format":4,"files":[{"id":"11111111-1111-4111-8111-111111111111","path":"Car/Service book.pdf","note":"old note","changed":"2026-12-16T10:00:00Z"}],"groups":[{"id":"22222222-2222-4222-8222-222222222222","name":"Car","files":["11111111-1111-4111-8111-111111111111"],"changed":"2026-12-16T10:00:00Z"}]}"#.utf8).write(to: old)
        let oldStore = LibraryStore(fileURL: old, backupFolder: nil)
        guard case .ok(var from05) = oldStore.load() else { return XCTFail("a 0.5 file must load") }
        XCTAssertEqual(from05.format, 4)
        XCTAssertTrue(from05.webLinks.isEmpty)
        XCTAssertEqual(from05.record(forPath: "Car/Service book.pdf")?.note, "old note")
        from05.saveWebLink(WebLink(url: "https://example.com/tyres", title: "Tyres", groups: [from05.liveGroups[0].id]))
        try oldStore.save(&from05)
        guard case .ok(let again) = LibraryStore(fileURL: old, backupFolder: nil).load() else { return XCTFail() }
        XCTAssertEqual(again.format, 5)
        XCTAssertEqual(again.record(forPath: "Car/Service book.pdf")?.note, "old note", "nothing of the old file is lost")
        XCTAssertEqual(again.webLinks(inGroup: again.liveGroups[0].id).map(\.title), ["Tyres"])

        // A file that holds something that is not a web address never gives it to the app (it would be opened).
        let bad = folder.appendingPathComponent("bad.json")
        try Data(#"{"format":5,"webLinks":[{"id":"33333333-3333-4333-8333-333333333333","url":"file:///etc/hosts","title":"x","changed":"2026-12-16T10:00:00Z"}]}"#.utf8).write(to: bad)
        guard case .ok(let cleaned) = LibraryStore(fileURL: bad, backupFolder: nil).load() else { return XCTFail() }
        XCTAssertTrue(cleaned.webLinks.isEmpty)
    }
}

extension More06Tests {
    /// Review round: pages named after #, numbered marks in titles, counts.
    func testWebLinkReviewRules() {
        XCTAssertNotEqual(WebLinks.key("https://example.com/#/page/1"), WebLinks.key("https://example.com/#/page/2"))
        XCTAssertEqual(WebLinks.key("https://example.com/a#top"), WebLinks.key("https://example.com/a"))
        XCTAssertEqual(WebLinks.title(fromHTML: "<title>K&#228;se &#x26; Brot</title>"), "Käse & Brot")
        var lib = Library()
        let g = lib.addGroup(name: "Car", colour: "red", symbol: "car")
        lib.saveWebLink(WebLink(url: "https://example.com/a", title: "A", note: String(repeating: "n", count: 9000), tags: ["Manual"], groups: [g.id]))
        XCTAssertEqual(lib.webLinkCount(tagged: "manual"), 1)
        XCTAssertEqual(lib.webLinkCount(inGroup: g.id), 1)
        XCTAssertEqual(lib.liveWebLinks[0].note.count, WebLinks.longestNote)
    }
}
