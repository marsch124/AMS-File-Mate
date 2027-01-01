import XCTest

/// 0.8.1: the most used new list, the filter bar's tag list, opened by its identifier, typed in, picked.
/// Runs on the invented demo folder (-demo). It opens a window, so it is run only when the Mac is free.
final class PickScreenTests: XCTestCase {
    func testPickATagInTheFilterBar() {
        let app = XCUIApplication()
        app.launchArguments = ["-demo"]
        app.launch()
        app.typeKey("f", modifierFlags: .command)
        app.typeText("a")
        let button = app.buttons["filterTags"]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.click()
        let search = app.textFields["filterTags-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.typeText("manu")
        app.buttons["filterTags-row-Manual"].click()
        app.buttons["filterTags-cancel"].click()
        XCTAssertTrue(button.label.contains("Manual"))
    }
}
