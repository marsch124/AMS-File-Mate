import XCTest
@testable import FileMateCore

final class PicksTests: XCTestCase {
    func testLatestFiveNewestFirstWithoutDoubles() {
        var list: [String] = []
        list = Picks.pushed(tags: ["Manual", "To pay"], onto: list)
        XCTAssertEqual(list, ["To pay", "Manual"])
        list = Picks.pushed(tags: ["manual"], onto: list)
        XCTAssertEqual(list, ["manual", "To pay"])
        list = Picks.pushed(tags: ["A", "B", "C", "D"], onto: list)
        XCTAssertEqual(list, ["D", "C", "B", "A", "manual"])
        let links = Picks.pushed([("example.com", 1)], onto: [("example.com", 0), ("x.org", 0)]) { $0.0 == $1.0 }
        XCTAssertEqual(links.map(\.1), [1, 0])
    }

    func testTagColourIsStableByName() {
        let a = Picks.stableIndex(of: "Spain", count: 32)
        XCTAssertEqual(a, Picks.stableIndex(of: "spain", count: 32))
        XCTAssertTrue((0..<32).contains(a))
        let spread = Set(["Spain", "Kitchen", "Taxes", "Car", "House", "Work", "Boat", "Garden"].map { Picks.stableIndex(of: $0, count: 32) })
        XCTAssertGreaterThan(spread.count, 4)
    }

    func testRenameSelectsOnlyTheName() {
        XCTAssertTrue(Picks.renameSelection(for: "Invoice 4417.pdf", isFolder: false) == (0, 12))
        XCTAssertTrue(Picks.renameSelection(for: "photo.tar.gz", isFolder: false) == (0, 9))
        XCTAssertTrue(Picks.renameSelection(for: "Notes", isFolder: false) == (0, 5))
        XCTAssertTrue(Picks.renameSelection(for: "Taxes 2026.old", isFolder: true) == (0, 14))
        XCTAssertTrue(Picks.renameSelection(for: "Résumé ü.txt", isFolder: false) == (0, 8))
    }

    func testFilterByTyping() {
        XCTAssertEqual(Picks.filter(["Summer house", "Car", "House boat"], by: "hou"), ["Summer house", "House boat"])
        XCTAssertEqual(Picks.filter(["Summer house", "Car"], by: " "), ["Summer house", "Car"])
        XCTAssertEqual(Picks.filter(["Summer house", "House boat"], by: "house sum"), ["Summer house"])
    }
}

final class KeepingTests: XCTestCase {
    /// "Inside" and the other single choices never lose the value chosen now; "None" adds nothing.
    func testKeepsTheChosenValueInTheList() {
        XCTAssertEqual(Picks.keeping("Old", in: ["A", "B"]), ["A", "B", "Old"])
        XCTAssertEqual(Picks.keeping("B", in: ["A", "B"]), ["A", "B"])
        XCTAssertEqual(Picks.keeping("", in: ["A"]), ["A"])
    }
}
