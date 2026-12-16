import SwiftUI
import AppKit
import FileMateCore

// 0.5 — Tags picks. Hooks the shared files already call (each helper owns its own file).

/// Its part in Settings › General (EmptyView = nothing to show).
struct TagsSettings05: View {
    @EnvironmentObject var model: AppModel
    var body: some View { EmptyView() }
}

extension Demo {
    /// Invented demo data for these picks (never real files).
    @MainActor static func fill05Tags(_ model: AppModel) {}
}

extension Pictures {
    /// Pictures and screen checks of these picks' screens. Use `shot(name, window)` and `Pictures.expect(id, in: window)`.
    @MainActor static func shots05Tags(_ shot: Shot, main: NSWindow?, panel: FinderPanel) async {}
}
