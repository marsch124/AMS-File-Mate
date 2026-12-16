import SwiftUI
import AppKit

/// Every SF Symbol the Mac has, for a group's picture. Read once from the Mac's own symbol list;
/// if that cannot be read, from the list kept in the app (taken from macOS 26).
enum Symbols {
    static let suggested = ["square.stack.3d.up", "house", "car", "doc.text", "banknote", "cross.case", "airplane", "bicycle",
                            "figure.run", "wrench.and.screwdriver", "camera", "book", "heart", "leaf", "graduationcap", "bag",
                            "sailboat", "pawprint", "fork.knife", "shippingbox", "tent", "desktopcomputer", "music.note", "star",
                            "cart", "dumbbell", "stethoscope", "key", "gift", "photo"]

    static let all: [String] = {
        let base = URL(fileURLWithPath: "/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources")
        var names = (NSArray(contentsOf: base.appendingPathComponent("symbol_order.plist")) as? [String]) ?? []
        if names.count < 1000, let url = Bundle.main.url(forResource: "SFSymbols", withExtension: "txt"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            names = text.split(separator: "\n").map(String.init)
        }
        // Symbols of Apple's own products may only stand for those products: left out.
        let restricted = (NSDictionary(contentsOf: base.appendingPathComponent("symbol_restrictions.strings")) as? [String: String]) ?? [:]
        var seen = Set<String>()
        return names.filter { restricted[$0] == nil && seen.insert($0).inserted }
    }()

    /// The suggested ones first, then all the others: made once, not at every key typed.
    static let ordered: [String] = {
        let first = Set(suggested)
        return suggested + all.filter { !first.contains($0) }
    }()
}

/// The picture part of the group editor: a search box and every symbol, the suggested ones first.
struct SymbolPicker: View {
    @Binding var symbol: String
    let colour: Color
    @State private var typed = ""
    @FocusState private var searchFocused: Bool

    private var shown: [String] {
        let words = typed.lowercased().split(separator: " ")
        if words.isEmpty { return Symbols.ordered }
        return Symbols.all.filter { name in words.allSatisfy { name.contains($0) } }
    }

    var body: some View {
        let list = shown
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(Palette.search)
                TextField("Find a picture, such as house, car or leaf", text: $typed)
                    .textFieldStyle(.plain).focused($searchFocused)
                    .accessibilityIdentifier("symbolSearch")
                KeyHint(key: "⌥⌘F").foregroundStyle(.secondary)
            }
            .padding(.horizontal, 7).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.1)))
            .background(Button("") { searchFocused = true }.keyboardShortcut("f", modifiers: [.command, .option]).opacity(0).accessibilityHidden(true))
            Text(typed.isEmpty ? "\(Symbols.all.count) pictures. Type to find one." : (list.isEmpty ? "No picture has that word in its name." : "\(list.count) found"))
                .font(.caption).foregroundStyle(.secondary)
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(30), spacing: 4), count: 11), alignment: .leading, spacing: 4) {
                    ForEach(list, id: \.self) { s in
                        Button { symbol = s } label: {
                            Image(systemName: s).font(.system(size: 17)).frame(width: 30, height: 28)
                                .foregroundStyle(symbol == s ? Color.white : colour)
                                .background(RoundedRectangle(cornerRadius: 6).fill(symbol == s ? colour : colour.opacity(0.12)))
                        }
                        .buttonStyle(.plain).help(s).accessibilityLabel(s)
                    }
                }
            }
            .frame(height: 166)
        }
        .accessibilityIdentifier("symbolPicker")
    }
}
