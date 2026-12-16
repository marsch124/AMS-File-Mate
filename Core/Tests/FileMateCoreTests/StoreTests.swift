import XCTest
@testable import FileMateCore

final class StoreTests: XCTestCase {
    var folder: URL!

    override func setUp() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("filemate-" + UUID().uuidString)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    func testSaveLoadAndJoinWithAnotherMac() throws {
        let file = folder.appendingPathComponent("library.json")
        let macA = LibraryStore(fileURL: file, backupFolder: folder.appendingPathComponent("copies"))
        let macB = LibraryStore(fileURL: file, backupFolder: nil)
        XCTAssertEqual(macA.load(), .fresh)
        var a = Library()
        a.setNote("from A", links: [], forPath: "a.pdf")
        try macA.save(&a)
        guard case .ok(var b) = macB.load() else { return XCTFail("B could not read A's file") }
        b.setNote("from B", links: [], forPath: "b.pdf")
        try macB.save(&b)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(5)], ofItemAtPath: file.path)
        a.setNote("more from A", links: [], forPath: "c.pdf")
        try macA.save(&a)
        XCTAssertEqual(Set(a.files.map(\.path)), ["a.pdf", "b.pdf", "c.pdf"], "A's save must keep what B wrote meanwhile")
        guard case .ok(let again) = macB.load() else { return XCTFail() }
        XCTAssertEqual(again.files.count, 3)
        XCTAssertFalse(((try? FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent("copies").path)) ?? []).isEmpty)
    }

    func testNewerFormatIsNeverOverwritten() throws {
        let file = folder.appendingPathComponent("library.json")
        try Data(#"{"format":99,"files":[],"groups":[],"future":[1,2]}"#.utf8).write(to: file)
        let store = LibraryStore(fileURL: file, backupFolder: nil)
        XCTAssertEqual(store.load(), .newer(format: 99))
        var lib = Library()
        XCTAssertThrowsError(try store.save(&lib))
        XCTAssertTrue(try String(contentsOf: file).contains("future"))
    }

    func testDamagedFileIsKeptAsACopy() throws {
        let file = folder.appendingPathComponent("library.json")
        try Data("{ this is not a library".utf8).write(to: file)
        let store = LibraryStore(fileURL: file, backupFolder: nil)
        guard case .damaged(let copy) = store.load() else { return XCTFail() }
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent(copy).path))
    }

    func testTagsGoOnTheFileAndComeBack() throws {
        let file = folder.appendingPathComponent("note.txt")
        try Data("hello".utf8).write(to: file)
        try FileTags.write(["Manual", " To pay ", "manual", ""], to: file)
        XCTAssertEqual(FileTags.read(file).map(\.name), ["Manual", "To pay"])
        try FileTags.write([], to: file)
        XCTAssertTrue(FileTags.read(file).isEmpty)
    }

    func testTagColoursAreKept() throws {
        let file = folder.appendingPathComponent("colours.txt")
        try Data("hello".utf8).write(to: file)
        try FileTags.write(["Zqmanual", "Zqpay"], to: file, colours: ["Zqmanual": .green, "Zqpay": .orange])
        XCTAssertEqual(FileTags.read(file), [FinderTag(name: "Zqmanual", colour: .green), FinderTag(name: "Zqpay", colour: .orange)])
        // Adding a tag later keeps the colours the file already has, without being told them again.
        try FileTags.write(["Zqmanual", "Zqpay", "Zqplain"], to: file)
        XCTAssertEqual(FileTags.read(file).map(\.colour), [.green, .orange, .none])
    }
}
