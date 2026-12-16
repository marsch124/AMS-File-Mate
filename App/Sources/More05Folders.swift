import SwiftUI
import AppKit
import FileMateCore

// 0.5 — pick 19: a folder's own colour and symbol on the Folders page.

/// A folder's own symbol in its own colour, where the plain folder icon would be.
struct FolderLookMark05: View {
    let look: FolderLook
    let size: CGFloat

    var body: some View {
        Image(systemName: look.symbol).resizable().scaledToFit()
            .foregroundStyle(Palette.colour(named: look.colour))
            .padding(size > 30 ? size * 0.18 : 1)
            .frame(width: size, height: size)
            .accessibilityLabel("Folder with its own colour and symbol")
    }
}

struct FolderLookSheet: View {
    @EnvironmentObject var model: AppModel
    let folder: String
    @State private var colour = "blue"
    @State private var symbol = "folder.fill"
    @State private var started = false

    var body: some View {
        let had = model.library.look(ofFolder: folder) != nil
        let c = Palette.colour(named: colour)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: symbol).font(.system(size: 20)).foregroundStyle(c).frame(width: 26, height: 26)
                Text("Colour and symbol of \((folder as NSString).lastPathComponent)").font(.headline).foregroundStyle(c).lineLimit(1)
            }
            Text("The Folders page shows this folder with its symbol in its colour. Finder stays as it is.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(22), spacing: 6), count: 16), alignment: .leading, spacing: 6) {
                ForEach(Palette.groupColours, id: \.self) { name in
                    Button { colour = name } label: {
                        Circle().fill(Palette.colour(named: name)).frame(width: 20, height: 20)
                            .overlay(Circle().stroke(Color.primary, lineWidth: colour == name ? 2 : 0).padding(-3))
                    }
                    .buttonStyle(.plain).help(name.capitalized).accessibilityLabel(name)
                }
            }
            SymbolPicker(symbol: $symbol, colour: c)
            HStack {
                if had {
                    Button("Plain folder") {
                        set(nil, nil)
                    }
                    .buttonStyle(.link).foregroundStyle(Palette.remove)
                    .help("Takes the colour and symbol off; the folder looks as in Finder again.")
                    .accessibilityIdentifier("plainFolder")
                }
                Spacer()
            }
            SheetButtons(colour: c, cancel: { More05State.shared.lookFolder = nil }) { set(colour, symbol) }
        }
        .padding(14)
        .frame(width: 440)
        .screenID("folderLookSheet")
        .onAppear {
            guard !started else { return }
            started = true
            if let look = model.library.look(ofFolder: folder) { colour = look.colour; symbol = look.symbol }
        }
    }

    private func set(_ colour: String?, _ symbol: String?) {
        model.keepUndo(model.startUndo(colour == nil ? "Plain folder" : "Folder colour and symbol"))
        model.library.setLook(colour: colour, symbol: symbol, folder: folder)
        model.save(); model.tick += 1
        More05State.shared.lookFolder = nil
    }
}
