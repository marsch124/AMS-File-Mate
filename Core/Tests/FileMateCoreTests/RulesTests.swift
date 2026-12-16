import XCTest
@testable import FileMateCore

final class RulesTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_000_000)

    func testRelativePath() {
        let root = URL(fileURLWithPath: "/Users/kim/Cloud")
        XCTAssertEqual(Rules.relativePath(of: URL(fileURLWithPath: "/Users/kim/Cloud/House/Boiler.pdf"), root: root), "House/Boiler.pdf")
        XCTAssertEqual(Rules.relativePath(of: URL(fileURLWithPath: "/Users/kim/Cloud/House/"), root: root), "House")
        XCTAssertEqual(Rules.relativePath(of: root, root: root), "")
        XCTAssertNil(Rules.relativePath(of: URL(fileURLWithPath: "/Users/kim/Cloudy/a.txt"), root: root))
        XCTAssertNil(Rules.relativePath(of: URL(fileURLWithPath: "/Users/kim/Desktop/a.txt"), root: root))
    }

    func testDesktopAndDocumentsLinksCountAsICloudDrive() {
        let root = URL(fileURLWithPath: "/Users/kim/Cloud")
        let aliases = [(name: "Documents", target: URL(fileURLWithPath: "/Users/kim/Documents"))]
        XCTAssertEqual(Rules.relativePath(of: URL(fileURLWithPath: "/Users/kim/Documents/Tax/a.pdf"), root: root, aliases: aliases), "Documents/Tax/a.pdf")
        XCTAssertEqual(Rules.relativePath(of: URL(fileURLWithPath: "/Users/kim/Documents"), root: root, aliases: aliases), "Documents")
        XCTAssertNil(Rules.relativePath(of: URL(fileURLWithPath: "/Users/kim/Downloads/a.pdf"), root: root, aliases: aliases))
    }

    func testRecordsWithoutAProperPathAreDropped() throws {
        let json = #"{"files":[{"path":""},{"path":"../x"},{"path":"/etc/x"},{"note":"no path"},{"path":"ok/a.pdf"}]}"#
        let lib = try JSONDecoder().decode(Library.self, from: Data(json.utf8))
        XCTAssertEqual(lib.files.map(\.path), ["ok/a.pdf"])
    }

    func testMovingOntoAGoneFilesPlaceShowsTheMovedFilesNote() {
        var lib = Library()
        let g = lib.addGroup(name: "G", colour: "blue", symbol: "doc", now: t0)
        lib.setNote("old, gone file", links: [], forPath: "A/report.pdf", now: t0)
        lib.setMember(path: "A/report.pdf", of: g.id, member: true, now: t0)
        lib.setNote("the moved file", links: [], forPath: "B/report.pdf", now: t0)
        lib.pathChanged(from: "B/report.pdf", to: "A/report.pdf", now: t0.addingTimeInterval(1))
        XCTAssertEqual(lib.record(forPath: "A/report.pdf")?.note, "the moved file")
        XCTAssertEqual(lib.files.filter { $0.path == "A/report.pdf" && !$0.removed }.count, 1)
        XCTAssertTrue(lib.liveGroups[0].files.isEmpty)
    }

    func testNamesAndMoves() {
        XCTAssertNil(Rules.nameProblem("Invoice 4417.pdf"))
        XCTAssertNotNil(Rules.nameProblem("  "))
        XCTAssertNotNil(Rules.nameProblem("a/b"))
        XCTAssertNotNil(Rules.nameProblem(".hidden"))
        XCTAssertNil(Rules.moveProblem(path: "House/Old", toFolder: "Car"))
        XCTAssertNotNil(Rules.moveProblem(path: "House/Old", toFolder: "House"))
        XCTAssertNotNil(Rules.moveProblem(path: "House", toFolder: "House/Old"))
        XCTAssertNil(Rules.moveProblem(path: "House", toFolder: "Housekeeping"))
    }

    func testTypedLinks() {
        XCTAssertEqual(Rules.link(fromTyped: "example.com/help")?.target, "https://example.com/help")
        XCTAssertEqual(Rules.link(fromTyped: "example.com/help")?.kind, .web)
        XCTAssertEqual(Rules.link(fromTyped: "https://example.com")?.title, "example.com")
        let app = Rules.link(fromTyped: "amspara://note/123")
        XCTAssertEqual(app?.kind, .app)
        XCTAssertEqual(app?.title, "PARAGON link")
        XCTAssertNil(Rules.link(fromTyped: "just words"))
        XCTAssertNil(Rules.link(fromTyped: "word"))
        XCTAssertNil(Rules.link(fromTyped: ""))
    }

    func testSearchNeedsEveryWord() {
        XCTAssertTrue(Rules.matches(search: "boiler manual", name: "Boiler.pdf", tags: ["Manual"], groups: [], note: ""))
        XCTAssertTrue(Rules.matches(search: "spring", name: "Boiler.pdf", tags: [], groups: [], note: "Next service: spring 2028"))
        XCTAssertFalse(Rules.matches(search: "boiler car", name: "Boiler.pdf", tags: ["Manual"], groups: ["House"], note: ""))
        XCTAssertFalse(Rules.matches(search: "  ", name: "Boiler.pdf", tags: [], groups: [], note: ""))
    }

    func testFinderTagStoredForm() {
        XCTAssertEqual(FinderTag(stored: "To pay\n6"), FinderTag(name: "To pay", colour: .red))
        XCTAssertEqual(FinderTag(stored: "Manual"), FinderTag(name: "Manual", colour: .none))
        XCTAssertEqual(FinderTag(name: "Manual", colour: .green).stored, "Manual\n2")
    }

    func testGroupsNotesAndRecent() {
        var lib = Library()
        let g = lib.addGroup(name: "House", colour: "violet", symbol: "house", now: t0)
        XCTAssertTrue(lib.setMember(path: "A/one.pdf", of: g.id, member: true, now: t0))
        lib.setMember(path: "B/two.pdf", of: g.id, member: true, now: t0)
        lib.setMember(path: "A/one.pdf", of: g.id, member: true, now: t0)
        XCTAssertEqual(lib.paths(of: lib.liveGroups[0]), ["A/one.pdf", "B/two.pdf"])
        lib.setNote("Service every two years", links: [], forPath: "B/two.pdf", now: t0.addingTimeInterval(5))
        XCTAssertEqual(lib.recent(limit: 5).map(\.path), ["B/two.pdf"])
        XCTAssertEqual(lib.groups(ofPath: "B/two.pdf").map(\.name), ["House"])
        lib.setMember(path: "A/one.pdf", of: g.id, member: false, now: t0)
        XCTAssertEqual(lib.paths(of: lib.liveGroups[0]), ["B/two.pdf"])
        lib.removeGroup(id: g.id, now: t0)
        XCTAssertTrue(lib.liveGroups.isEmpty)
        XCTAssertFalse(lib.setMember(path: "A/one.pdf", of: g.id, member: true))
    }

    func testRenameAndMoveCarryRecordsAndLinks() {
        var lib = Library()
        lib.setNote("n", links: [FileLink(kind: .file, target: "House/Docs/b.pdf", title: "b")], forPath: "House/a.pdf", now: t0)
        lib.setNote("inside", links: [], forPath: "House/Docs/b.pdf", now: t0)
        lib.setNote("other", links: [], forPath: "Housekeeping/c.pdf", now: t0)
        lib.pathChanged(from: "House", to: "Summer house")
        XCTAssertEqual(lib.record(forPath: "Summer house/a.pdf")?.links.first?.target, "Summer house/Docs/b.pdf")
        XCTAssertEqual(lib.record(forPath: "Summer house/Docs/b.pdf")?.note, "inside")
        XCTAssertNotNil(lib.record(forPath: "Housekeeping/c.pdf"))
        XCTAssertNil(lib.record(forPath: "House/a.pdf"))
    }

    func testRemovedFileLeavesGroupsAndStaysGoneAfterMerge() {
        var mine = Library()
        let g = mine.addGroup(name: "Car", colour: "blue", symbol: "car", now: t0)
        mine.setMember(path: "Car/tyres.jpg", of: g.id, member: true, now: t0)
        var theirs = mine
        mine.pathRemoved("Car/tyres.jpg", now: t0.addingTimeInterval(10))
        XCTAssertNil(mine.record(forPath: "Car/tyres.jpg"))
        XCTAssertTrue(mine.liveGroups[0].files.isEmpty)
        theirs.touch(path: "Car/tyres.jpg", now: t0.addingTimeInterval(5))
        mine.merge(theirs)
        XCTAssertNil(mine.record(forPath: "Car/tyres.jpg"), "an older change on another Mac must not bring a removed file back")
        XCTAssertTrue(mine.recent(limit: 5).isEmpty)
    }

    func testMergeKeepsBothSides() {
        var a = Library(), b = Library()
        a.setNote("from A", links: [], forPath: "x.pdf", now: t0)
        b.setNote("from B", links: [FileLink(kind: .web, target: "https://example.com", title: "e")], forPath: "y.pdf", now: t0)
        let gb = b.addGroup(name: "Taxes", colour: "pink", symbol: "doc", now: t0)
        b.setMember(path: "x.pdf", of: gb.id, member: true, now: t0.addingTimeInterval(1))
        b.setNote("", links: [FileLink(kind: .web, target: "https://b.example", title: "b")], forPath: "x.pdf", now: t0.addingTimeInterval(2))
        a.merge(b)
        XCTAssertEqual(a.files.filter { $0.path == "x.pdf" }.count, 1, "the same file noted on two Macs becomes one record")
        XCTAssertEqual(a.record(forPath: "x.pdf")?.note, "from A")
        XCTAssertEqual(a.record(forPath: "x.pdf")?.links.count, 1)
        XCTAssertEqual(a.record(forPath: "y.pdf")?.note, "from B")
        XCTAssertEqual(a.paths(of: a.liveGroups[0]), ["x.pdf"])
    }

    func testOldAndStrangeFilesStillOpen() throws {
        let json = #"{"files":[{"path":"a.pdf"},{"id":"not-an-id","path":"b.pdf","note":7}],"groups":[{"name":"G"}],"extra":true}"#
        let lib = try JSONDecoder().decode(Library.self, from: Data(json.utf8))
        XCTAssertEqual(lib.files.map(\.path), ["a.pdf", "b.pdf"])
        XCTAssertEqual(lib.groups.first?.name, "G")
        XCTAssertEqual(lib.format, 1)
    }
}
