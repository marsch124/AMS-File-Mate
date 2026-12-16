import Foundation

/// Reads and writes Apple's own tags on a file: the same ones Finder and the Files app show.
public enum FileTags {
    static let key = "com.apple.metadata:_kMDItemUserTags"

    /// The tags on a file, with the colour Finder keeps beside each.
    public static func read(_ url: URL) -> [FinderTag] {
        let path = url.path
        let size = getxattr(path, key, nil, 0, 0, 0)
        if size > 0 {
            var data = Data(count: size)
            let got = data.withUnsafeMutableBytes { getxattr(path, key, $0.baseAddress, size, 0, 0) }
            if got > 0, let list = try? PropertyListSerialization.propertyList(from: data.prefix(got), format: nil) as? [String] {
                return list.map(FinderTag.init(stored:)).filter { !$0.name.isEmpty }
            }
        }
        let names = (try? url.resourceValues(forKeys: [.tagNamesKey]))?.tagNames ?? []
        return names.map { FinderTag(name: $0) }
    }

    /// Sets the tag names of a file, the way Finder does. Throws when the file cannot be changed.
    public static func write(_ names: [String], to url: URL) throws {
        var seen = Set<String>()
        let clean = names.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
        try (url as NSURL).setResourceValue(clean, forKey: .tagNamesKey)
    }

    /// Why a tag name cannot be used; nil when it is fine.
    public static func nameProblem(_ name: String) -> String? {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if n.isEmpty { return "Type a tag name." }
        if n.contains("\n") || n.contains(",") { return "A tag cannot have a comma or a line break in it." }
        if n.count > 60 { return "This tag name is too long." }
        return nil
    }
}
