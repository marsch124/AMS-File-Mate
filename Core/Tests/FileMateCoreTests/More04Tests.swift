import XCTest
@testable import FileMateCore

/// One small test per rule added in 0.4.
final class More04Tests: XCTestCase {
    let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Stockholm")!; return c }()
    func day(_ y: Int, _ m: Int, _ d: Int) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d))! }

    func testRepeatingDueDates() {
        XCTAssertEqual(Repeat.month.next(after: day(2026, 1, 31), today: day(2026, 1, 1), calendar: cal), day(2026, 2, 28))
        // An old bill jumps to the coming one, counted from the first day (31 Jan → 31 Mar, not 28 Mar).
        XCTAssertEqual(Repeat.month.next(after: day(2026, 1, 31), today: day(2026, 3, 10), calendar: cal), day(2026, 3, 31))
        // Done twice in a row keeps the 31st: counted from the date he picked, not from 28 Feb.
        XCTAssertEqual(Repeat.month.next(after: day(2026, 2, 28), from: day(2026, 1, 31), today: day(2026, 2, 1), calendar: cal), day(2026, 3, 31))
        XCTAssertEqual(Repeat.month.next(after: day(2028, 1, 31), today: day(2028, 1, 1), calendar: cal), day(2028, 2, 29), "leap year")
        XCTAssertEqual(Repeat.year.next(after: day(2029, 2, 28), from: day(2028, 2, 29), today: day(2029, 1, 1), calendar: cal), day(2030, 2, 28))
        XCTAssertEqual(Repeat.month.days(from: day(2026, 2, 28), anchor: day(2026, 1, 31),
                                         in: DateInterval(start: day(2026, 3, 1), end: day(2026, 4, 1)), calendar: cal), [day(2026, 3, 31)])
        XCTAssertEqual(Repeat.year.next(after: day(2025, 6, 1), today: day(2026, 12, 16), calendar: cal), day(2027, 6, 1))
        XCTAssertNil(Repeat.never.next(after: day(2026, 1, 1), calendar: cal))
        let dec = DateInterval(start: day(2026, 12, 1), end: day(2027, 1, 1))
        XCTAssertEqual(Repeat.month.days(from: day(2026, 10, 5), in: dec, calendar: cal), [day(2026, 12, 5)])
        XCTAssertEqual(Repeat.never.days(from: day(2026, 10, 5), in: dec, calendar: cal), [])

        var lib = Library()
        let g = lib.addGroup(name: "Rent", colour: "violet", symbol: "x")
        lib.setGroupNote("Pay\n☑ transfer\n☐ file receipt", group: g.id)
        lib.setGroupDue(day(2026, 12, 1), group: g.id)
        lib.setGroupRepeat(.month, group: g.id)
        XCTAssertNil(lib.rollIfAllTicked(g.id, today: day(2026, 12, 2), calendar: cal), "one box still open")
        lib.setGroupNote(Checklist.toggled(lib.groups[0].note, line: 2), group: g.id)
        // The test's own calendar goes in: GitHub's Macs run on another clock (UTC), where 1 Dec 00:00 Stockholm is still 30 Nov.
        XCTAssertEqual(lib.rollIfAllTicked(g.id, today: day(2026, 12, 2), calendar: cal), day(2027, 1, 1))
        XCTAssertEqual(lib.groups[0].note, "Pay\n☐ transfer\n☐ file receipt", "boxes open again")
        lib.setDue(day(2026, 12, 20), path: "a.pdf")
        XCTAssertNil(lib.fileDone(path: "a.pdf", calendar: cal), "a single due date goes")
        XCTAssertNil(lib.record(forPath: "a.pdf")?.due)
    }

    func testLookAlikeTags() {
        XCTAssertTrue(TagWork.lookAlike("Spain", "spain"))
        XCTAssertTrue(TagWork.lookAlike("Invoice", "Invoices"))
        XCTAssertTrue(TagWork.lookAlike("Receipt", "Reciept") == false, "two letters swapped are two changes")
        XCTAssertTrue(TagWork.lookAlike("Garden", "Gardin"))
        XCTAssertFalse(TagWork.lookAlike("Car", "Cat"), "short words stay apart")
        XCTAssertFalse(TagWork.lookAlike("Work", "Home"))
        let groups = TagWork.lookAlikes(["spain", "Spain", "Car", "Invoices", "Invoice"], uses: ["Spain": 5, "Invoice": 2])
        XCTAssertEqual(groups, [["Invoice", "Invoices"], ["Spain", "spain"]])
    }

    func testInboxSuggestsWhereSimilarFilesWent() {
        var m = InboxMemory()
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        m.learn(name: "Invoice 4417 Telia.pdf", folder: "Bills/Telia", now: t)
        m.learn(name: "Holiday photo.jpg", folder: "Photos", now: t)
        m.learn(name: "Telia contract.pdf", folder: "Contracts", now: t.addingTimeInterval(10))
        XCTAssertEqual(m.suggest(for: "Invoice 5120 Telia.pdf"), "Bills/Telia", "two words beat one")
        XCTAssertEqual(m.suggest(for: "Telia offer.pdf"), "Contracts", "a tie goes to the newest")
        XCTAssertNil(m.suggest(for: "IMG_0001.HEIC"))
        XCTAssertNil(m.suggest(for: "Invoice 1.pdf", exists: { $0 != "Bills/Telia" }), "a folder that is gone is never offered")
        XCTAssertEqual(InboxMemory.words(of: "2026-12-16 Invoice_Telia.pdf"), ["invoice", "telia"])
    }

    func testScreenshotNames() {
        var c = DateComponents(); c.year = 2026; c.month = 12; c.day = 16; c.hour = 17; c.minute = 30; c.second = 12
        let made = Calendar.current.date(from: c)!
        XCTAssertEqual(Screenshots.newName(made: made, ending: "PNG"), "2026-12-16 Screenshot 17.30.12.png")
        XCTAssertTrue(Screenshots.looksLikeScreenshot("Screenshot 2026-12-16 at 17.30.12.png"))
        XCTAssertTrue(Screenshots.looksLikeScreenshot("Bildschirmfoto 2026-12-16 um 17.30.12.png"))
        XCTAssertFalse(Screenshots.looksLikeScreenshot("2026-12-16 Screenshot 17.30.12.png"), "already renamed")
        XCTAssertFalse(Screenshots.looksLikeScreenshot("Screen Recording 2026.mov"))
    }

    func testTagSetsTemplatesAndFavouritesJoinBetweenMacsAndKeepFormatThree() throws {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        var a = Library()
        a.saveTagSet(TagSet(name: "Tax", tags: ["Tax", "2026"]), now: t0)
        a.setFavourite(true, folder: "Bills", now: t0)
        a.setRepeat(.year, path: "a.pdf", now: t0)
        var b = a
        b.saveTagSet(TagSet(id: a.tagSets[0].id, name: "Tax 2026", tags: ["Tax", "2026"]), now: t0.addingTimeInterval(5))
        b.saveTemplate(NoteTemplate(name: "Car", text: "Km: "), now: t0)
        a.setFavourite(false, folder: "Bills", now: t0.addingTimeInterval(9))
        a.merge(b)
        XCTAssertEqual(a.liveTagSets.map(\.name), ["Tax 2026"], "newer wins")
        XCTAssertEqual(a.liveTemplates.map(\.name), ["Car", "Contract", "Invoice"], "starters plus his own")
        XCTAssertEqual(a.favouriteFolders, [], "the newer unpin wins")
        a.tagRenamed(from: "Tax", to: "Taxes")
        XCTAssertEqual(a.liveTagSets[0].tags, ["Taxes", "2026"])
        XCTAssertEqual(a.unusedTags(onFiles: ["2026"]), ["Taxes"])
        a.forgetTag("Taxes")
        XCTAssertEqual(a.liveTagSets[0].tags, ["2026"])
        a.setFavourite(true, folder: "Bills/Telia")
        a.pathChanged(from: "Bills", to: "Paid")
        XCTAssertEqual(a.favouriteFolders, ["Paid/Telia"])

        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        let data = try e.encode(a)
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("\"format\":5"))
        let back = try d.decode(Library.self, from: data)
        XCTAssertEqual(back.record(forPath: "a.pdf")?.repeats, .year)
        XCTAssertEqual(back.liveTagSets.map(\.name), ["Tax 2026"])
        XCTAssertEqual(back.favouriteFolders, ["Paid/Telia"])
    }
}
