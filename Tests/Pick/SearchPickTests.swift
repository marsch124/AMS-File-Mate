import XCTest
final class SearchPickTests: XCTestCase {
    func testSearchPickFindsAndOrders() {
        let n = { (t: String) in PickSearch.hits(t, in: sample).map(\.name) }
        XCTAssertEqual(n("alp"), ["Alpha", "Alpine tent", "New Alpha"])
        XCTAssertEqual(n("creme"), ["Crème"]); XCTAssertEqual(n("ore"), ["Øre"]); XCTAssertEqual(n("GARDEN"), ["Beta"])
        XCTAssertEqual(n("tent alp"), ["Alpine tent"]); XCTAssertEqual(n("  ").first, "None"); XCTAssertEqual(n("qqq"), [])
        let two = [PickItem(id: 1, name: "Insurance car"), PickItem(id: 2, name: "Insurance"), PickItem(id: 3, name: "Mal")]
        XCTAssertEqual(PickSearch.hits("insurance", in: two).map(\.id), [2, 1]); XCTAssertEqual(PickSearch.newName("M\u{E5}l", in: two), "M\u{E5}l")
        XCTAssertEqual(PickSearch.hits("co2", in: [PickItem(id: 1, name: "CO\u{2082} table")]).count, 1)
        XCTAssertNil(PickSearch.newName("alpha ", in: sample)); XCTAssertEqual(PickSearch.newName(" Gamma ", in: sample), "Gamma")
    }
    func testSearchPickWithFiveThousand() {
        let many = (0..<5000).map { PickItem(id: $0, name: "Ånging thing number \($0)", detail: "shelf \($0 % 40)") }
        let index = PickIndex(many); let t = Date(); for q in ["t", "th", "thing 4", "shelf 7"] { _ = index.hits(q) }
        let s = Date().timeIntervalSince(t) / 4; print("SECONDS PER KEY", s); XCTAssertLessThan(s, 0.15)
    }
}
let names = ["Zürich note", "Alpha", "Beta", "Alpine tent", "Crème", "Øre", "New Alpha"] + (1...60).map { "Thing \($0)" }
let sample = [PickItem(id: -1, name: "None", pinned: true)] + names.enumerated().map { i, n in PickItem(id: i, name: n, detail: i == 2 ? "garden" : "", section: i < 7 ? "First" : "Many", symbol: "tag") }
