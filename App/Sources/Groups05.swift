import SwiftUI
import AppKit
import FileMateCore

// 0.5 — Groups picks. Hooks the shared files already call (each helper owns its own file).

/// Its part in Settings › General (EmptyView = nothing to show).
struct GroupsSettings05: View {
    @EnvironmentObject var model: AppModel
    var body: some View { EmptyView() }
}

extension Demo {
    /// Invented demo data for these picks (never real files).
    @MainActor static func fill05Groups(_ model: AppModel) {}
}

extension Pictures {
    /// Pictures and screen checks of these picks' screens. Use `shot(name, window)` and `Pictures.expect(id, in: window)`.
    @MainActor static func shots05Groups(_ shot: Shot, main: NSWindow?, panel: FinderPanel) async {}
}

extension AppModel {
    /// After every save: the Mac's Calendar app follows the due dates (pick 5).
    func syncCalendar05() {}
}
