import SwiftUI
import AppKit
import QuickLookThumbnailing
import FileMateCore

/// Real pictures of files (Quick Look thumbnails), kept so a long list stays quick.
/// A folder, or a file Quick Look cannot draw, shows its plain icon.
@MainActor
enum Thumbs {
    private static let cache = NSCache<NSString, NSImage>()

    private static func key(_ url: URL, _ size: CGFloat) -> NSString {
        let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate?.timeIntervalSince1970 ?? 0
        return "\(url.path)|\(Int(size))|\(Int(date))" as NSString
    }

    static func cached(_ url: URL, size: CGFloat) -> NSImage? { cache.object(forKey: key(url, size)) }

    static func make(_ url: URL, size: CGFloat) async -> NSImage? {
        let k = key(url, size)
        if let image = cache.object(forKey: k) { return image }
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: size, height: size), scale: scale,
                                                   representationTypes: .thumbnail)
        guard let rep = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request) else { return nil }
        let image = rep.nsImage
        cache.setObject(image, forKey: k)
        return image
    }
}

/// A file's picture: its real thumbnail when Quick Look can draw one, else its icon.
struct Thumb: View {
    @EnvironmentObject var model: AppModel
    let entry: Entry
    var size: CGFloat = 18
    @State private var image: NSImage?

    var body: some View {
        let icon = Icons.icon(for: entry, model: model)
        Group {
            if entry.isFolder, let look = model.library.look(ofFolder: entry.path) {
                FolderLookMark05(look: look, size: size)   // 0.5: the folder's own symbol and colour
            } else if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: size > 30 ? 4 : 2))
            } else {
                Image(nsImage: icon).resizable().aspectRatio(contentMode: .fit)
            }
        }
        .frame(width: size, height: size)
        .task(id: "\(entry.path)|\(entry.downloaded)") {
            // A file only in iCloud keeps its plain icon: asking Quick Look for its picture could download it.
            guard entry.exists, !entry.isFolder, entry.downloaded else { image = nil; return }
            let url = model.url(entry.path)
            if let hit = Thumbs.cached(url, size: size) { image = hit; return }
            image = await Thumbs.make(url, size: size)
        }
    }
}
