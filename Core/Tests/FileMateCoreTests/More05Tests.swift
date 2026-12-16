import XCTest
@testable import FileMateCore

/// One small test per rule added in 0.5.
final class More05Tests: XCTestCase {
    let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Stockholm")!; return c }()
    func day(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d, hour: h))! }

    func testGroupTemplate() {
        let tax = GroupTemplate.starters[0]
        XCTAssertEqual(tax.nextDue(today: day(2026, 12, 16), calendar: cal), day(2027, 5, 2))
        XCTAssertEqual(tax.nextDue(today: day(2027, 5, 2), calendar: cal), day(2027, 5, 2), "today counts")
        let feb = GroupTemplate(name: "x", dueMonth: 2, dueDay: 31)
        XCTAssertEqual(feb.nextDue(today: day(2027, 1, 1), calendar: cal), day(2027, 2, 28), "month end")
        var lib = Library()
        let g = lib.addGroup(from: tax, name: "Tax 2026", today: day(2026, 12, 16), calendar: cal)
        XCTAssertEqual(g.name, "Tax 2026"); XCTAssertEqual(g.due, day(2027, 5, 2)); XCTAssertEqual(g.repeats, .year)
        XCTAssertEqual(g.remindDaysBefore, 14); XCTAssertEqual(Checklist.items(in: g.note).count, 4)
        XCTAssertEqual(lib.liveGroupTemplates.count, 2)
        lib.removeGroupTemplate(id: tax.id)
        XCTAssertEqual(lib.liveGroupTemplates.map(\.name), ["Trip"])
        lib.setGroupNote("☑ a\n☐ b", group: g.id)
        let back = lib.template(from: g.id, calendar: cal)!
        XCTAssertEqual(back.note, "☐ a\n☐ b"); XCTAssertEqual(back.dueMonth, 5); XCTAssertEqual(back.dueDay, 2)
    }

    func testChecklistBarAndEarlyReminder() {
        XCTAssertEqual(Checklist.progress("☑ a\n☐ b\n☐ c\n☑ d"), 0.5)
        XCTAssertNil(Checklist.progress("no boxes"))
        let m = EarlyReminder.moments(due: day(2026, 12, 24), daysBefore: 7, now: day(2026, 12, 16), calendar: cal)
        XCTAssertEqual(m, [day(2026, 12, 17, 9), day(2026, 12, 24, 9)])
        XCTAssertEqual(EarlyReminder.moments(due: day(2026, 12, 20), daysBefore: 7, now: day(2026, 12, 16), calendar: cal),
                       [day(2026, 12, 20, 9)], "the early one has passed")
        XCTAssertEqual(EarlyReminder.word(7), "1 week before too")
    }

    func testJoinGroups() {
        var lib = Library()
        let a = lib.addGroup(name: "A", colour: "red", symbol: "x"), b = lib.addGroup(name: "B", colour: "blue", symbol: "y")
        lib.setMember(path: "1.pdf", of: a.id, member: true); lib.setMember(path: "2.pdf", of: a.id, member: true)
        lib.setMember(path: "2.pdf", of: b.id, member: true)
        lib.setGroupNote("☐ one", group: a.id); lib.setGroupNote("Note B", group: b.id)
        lib.setGroupDue(day(2027, 1, 1), group: a.id)
        let child = lib.addGroup(name: "Inside A", colour: "red", symbol: "x")
        lib.groups[2].parent = a.id
        XCTAssertFalse(lib.joinGroups(a.id, into: a.id))
        XCTAssertTrue(lib.joinGroups(a.id, into: b.id))
        let joined = lib.liveGroups.first { $0.id == b.id }!
        XCTAssertEqual(lib.paths(of: joined), ["2.pdf", "1.pdf"], "no file twice")
        XCTAssertEqual(joined.note, "Note B\n☐ one"); XCTAssertEqual(joined.due, day(2027, 1, 1))
        XCTAssertNil(lib.liveGroups.first { $0.id == a.id })
        XCTAssertEqual(lib.groups.first { $0.id == child.id }?.parent, b.id)
    }

    func testCalendarItems() {
        var lib = Library()
        lib.setDue(day(2026, 12, 20), path: "Bills/a.pdf")
        let g = lib.addGroup(name: "Rent", colour: "violet", symbol: "x")
        lib.setGroupDue(day(2026, 12, 28), group: g.id); lib.setGroupNote("☑ done", group: g.id)
        XCTAssertEqual(lib.calendarItems().map(\.title), ["Due: a.pdf"], "a group with every box ticked is done")
        XCTAssertTrue(lib.calendarItems()[0].key.hasPrefix("file:"))
    }

    func testNameRules() {
        var lib = Library()
        lib.addNameRule(word: " Rechnung ", tag: "Invoice", since: day(2026, 12, 1))
        XCTAssertEqual(lib.nameRuleTags(for: "2026 RECHNUNG Telekom.pdf", added: day(2026, 12, 10)), ["Invoice"])
        XCTAssertEqual(lib.nameRuleTags(for: "Rechnung.pdf", added: day(2026, 11, 1)), [], "added before the rule")
        XCTAssertEqual(lib.nameRuleTags(for: "photo.rechnung", added: day(2026, 12, 10)), [], "the ending does not count")
        lib.tagRenamed(from: "invoice", to: "Bill")
        XCTAssertEqual(lib.liveNameRules.first?.tag, "Bill")
        lib.forgetTag("Bill")
        XCTAssertTrue(lib.liveNameRules.isEmpty)
    }

    func testRemoveAndPasteTags() {
        XCTAssertEqual(TagWork.removing("spain", from: ["Spain", "Trip"]), ["Trip"])
        XCTAssertNil(TagWork.removing("Tax", from: ["Trip"]))
        XCTAssertEqual(TagWork.pasting(["trip", "Tax"], onto: ["Trip"]), ["Trip", "Tax"])
        XCTAssertNil(TagWork.pasting(["trip"], onto: ["Trip"]))
    }

    func testTagsInsideTags() {
        var lib = Library()
        XCTAssertTrue(lib.setParentTag("Taxes", of: "2026"))
        XCTAssertTrue(lib.setParentTag("2026", of: "Q1"))
        XCTAssertFalse(lib.setParentTag("Q1", of: "Taxes"), "never inside itself")
        let names = ["Trip", "Taxes", "2026", "Q1"]
        XCTAssertEqual(lib.tagTree(names, open: []).map(\.name), ["Taxes", "Trip"], "folded")
        XCTAssertEqual(lib.tagTree(names, open: ["taxes", "2026"]).map { "\($0.depth)\($0.name)" }, ["0Taxes", "12026", "2Q1", "0Trip"])
        XCTAssertEqual(lib.tagTree(["Q1"], open: []).map(\.name), ["Q1"], "parent not in use: at the top")
        lib.tagRenamed(from: "Taxes", to: "Tax")
        XCTAssertEqual(lib.parentTag(of: "2026"), "Tax")
        lib.setParentTag(nil, of: "2026")
        XCTAssertNil(lib.parentTag(of: "2026"))
    }

    func testPutAwayRules() {
        var lib = Library()
        lib.addPutAwayRule(word: "Auszug", folder: "Bank")
        lib.addPutAwayRule(word: "Kontoauszug", folder: "Bank/Statements")
        XCTAssertEqual(lib.putAwayFolder(for: "Kontoauszug 12.pdf"), "Bank/Statements", "the longer word wins")
        XCTAssertEqual(lib.putAwayFolder(for: "Auszug.pdf"), "Bank")
        XCTAssertNil(lib.putAwayFolder(for: "Photo.jpg"))
        lib.pathChanged(from: "Bank", to: "Money/Bank")
        XCTAssertEqual(lib.putAwayFolder(for: "Kontoauszug.pdf"), "Money/Bank/Statements")
    }

    func testScanName() {
        XCTAssertEqual(ScanName.make(date: day(2026, 12, 16), from: " Telekom ", what: "Invoice 12/2026", ending: "PDF", calendar: cal),
                       "2026-12-16 Telekom Invoice 12-2026.pdf")
        XCTAssertEqual(ScanName.make(date: day(2026, 12, 16), from: "", what: "Letter", ending: "", calendar: cal), "2026-12-16 Letter")
    }

    func testPeople() {
        var lib = Library()
        let anna = FileLink(kind: .person, target: "card-1", title: "Anna Berg")
        lib.setNote("", links: [anna], forPath: "b.pdf"); lib.setNote("", links: [anna], forPath: "a.pdf")
        XCTAssertEqual(lib.files(ofPerson: "card-1").map(\.name), ["a.pdf", "b.pdf"])
        XCTAssertEqual(lib.people().first?.name, "Anna Berg"); XCTAssertEqual(lib.people().first?.count, 2)
    }

    func testExport() {
        var lib = Library()
        let g = lib.addGroup(name: "Tax <2026>", colour: "red", symbol: "x")
        lib.setMember(path: "a.pdf", of: g.id, member: true)
        lib.setNote("Paid & done", links: [], forPath: "a.pdf")
        let html = Export.html(lib, tags: ["a.pdf": ["Invoice"]], now: day(2026, 12, 16), calendar: cal)
        XCTAssertTrue(html.contains("Tax &lt;2026&gt;")); XCTAssertTrue(html.contains("Paid &amp; done"))
        XCTAssertTrue(html.contains("<h3>Invoice</h3>")); XCTAssertTrue(html.contains("Saved 16 Dec 2026"))
    }

    func testHistory() {
        var log = HistoryLog()
        log.add(HistoryEntry(when: day(2026, 8, 1), kind: .tagged, words: "old", paths: ["a"]), now: day(2026, 8, 1))
        log.add(HistoryEntry(when: day(2026, 12, 15, 10), kind: .moved, words: "Moved to Bank", paths: ["a"]), now: day(2026, 12, 16))
        log.add(HistoryEntry(when: day(2026, 12, 16, 9), kind: .tagged, words: "Tagged Invoice", paths: ["b"]), now: day(2026, 12, 16))
        log.add(HistoryEntry(kind: .tagged, words: "nothing", paths: []), now: day(2026, 12, 16))
        XCTAssertEqual(log.entries.count, 2, "older than 90 days and empty ones go")
        XCTAssertEqual(log.days(calendar: cal).map { $0.entries[0].words }, ["Tagged Invoice", "Moved to Bank"])
    }

    func testFolderLooksAndMacSaves() {
        var lib = Library()
        lib.setLook(colour: "red", symbol: "star", folder: "Bank")
        XCTAssertEqual(lib.look(ofFolder: "Bank")?.colour, "red")
        lib.pathChanged(from: "Bank", to: "Money")
        XCTAssertEqual(lib.look(ofFolder: "Money")?.symbol, "star")
        lib.setLook(colour: nil, symbol: nil, folder: "Money")
        XCTAssertNil(lib.look(ofFolder: "Money"))
        let me = UUID(), other = UUID()
        lib.stampSave(mac: me, name: "Studio", now: day(2026, 12, 16))
        var theirs = Library(); theirs.stampSave(mac: other, name: "MacBook", now: day(2026, 12, 15))
        lib.merge(theirs)
        XCTAssertEqual(lib.otherMacs(than: me).map(\.name), ["MacBook"])
    }

    func testFormat4() throws {
        var lib = Library(); lib.addNameRule(word: "x", tag: "y")
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        let data = try e.encode(lib)
        XCTAssertEqual(try JSONSerialization.jsonObject(with: data) as? [String: Any] == nil, false)
        XCTAssertEqual((try JSONSerialization.jsonObject(with: data) as! [String: Any])["format"] as? Int, 4)
        XCTAssertEqual(try d.decode(Library.self, from: data).nameRules.count, 1)
        // A 0.4 file (format 3, no 0.5 parts) still reads.
        let old = try d.decode(Library.self, from: Data(#"{"format":3,"files":[{"path":"a.pdf"}],"groups":[]}"#.utf8))
        XCTAssertEqual(old.files.first?.remindDaysBefore, 0)
    }

    func testNoLoops() {
        var lib = Library()
        let a = lib.addGroup(name: "A", colour: "red", symbol: "x"), b = lib.addGroup(name: "B", colour: "red", symbol: "x")
        let c = lib.addGroup(name: "C", colour: "red", symbol: "x")
        lib.groups[1].parent = a.id; lib.groups[2].parent = b.id
        XCTAssertFalse(lib.joinGroups(a.id, into: c.id), "never into a group inside it")
        // Two Macs nested X in Y and Y in X: both still show.
        var tags = Library()
        tags.tagNests = [TagNest(tag: "X", parent: "Y"), TagNest(tag: "Y", parent: "X")]
        XCTAssertEqual(tags.tagTree(["X", "Y", "Z"], open: []).map(\.name), ["Z", "X", "Y"])
        // A join that would close a loop puts the joined tag at the top.
        var j = Library()
        j.setParentTag("A", of: "C"); j.setParentTag("C", of: "B")
        j.tagRenamed(from: "A", to: "B")
        XCTAssertNil(j.parentTag(of: "B"))
        XCTAssertEqual(j.tagTree(["B", "C"], open: ["B"]).map(\.name), ["B", "C"])
    }
}
