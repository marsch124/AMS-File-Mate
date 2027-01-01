import Foundation

/// Small rules added in 0.2: the latest used tags, groups and links; a tag's stable colour; what Rename selects.
public enum Picks {
    /// Puts the just-used items in front of the list, newest first, without doubles, at most `limit` long.
    /// `same` says when two items are the same (a tag: the name, any capitals; a link: the address).
    public static func pushed<T>(_ used: [T], onto list: [T], limit: Int = 5, same: (T, T) -> Bool) -> [T] {
        var out: [T] = []
        for item in used.reversed() + list where !out.contains(where: { same($0, item) }) {
            out.append(item)
        }
        // `used` is in the order it was used; the last one used goes first.
        return Array(out.prefix(limit))
    }

    /// Tags, compared without capitals.
    public static func pushed(tags used: [String], onto list: [String], limit: Int = 5) -> [String] {
        pushed(used, onto: list, limit: limit) { $0.lowercased() == $1.lowercased() }
    }

    /// A number that is always the same for the same name (any capitals), from 0 to count − 1.
    /// A tag without a colour in Finder gets its colour from the palette by this number.
    public static func stableIndex(of name: String, count: Int) -> Int {
        guard count > 0 else { return 0 }
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in name.lowercased().utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return Int(hash % UInt64(count))
    }

    /// What Rename selects at first, in UTF-16 units: the name without the dot and the extension.
    /// A folder, a name with no extension, or a name that is only an extension: all of it.
    public static func renameSelection(for name: String, isFolder: Bool) -> (location: Int, length: Int) {
        let all = (0, (name as NSString).length)
        guard !isFolder else { return all }
        let ext = (name as NSString).pathExtension
        guard !ext.isEmpty, !ext.contains(" ") else { return all }
        let stem = (name as NSString).length - (ext as NSString).length - 1
        return stem > 0 ? (0, stem) : all
    }

    /// Which shown items a search box keeps: every word typed must be in the name (any capitals).
    public static func filter(_ names: [String], by typed: String) -> [String] {
        let words = typed.lowercased().split(separator: " ")
        guard !words.isEmpty else { return names }
        return names.filter { n in words.allSatisfy { n.lowercased().contains($0) } }
    }
}

extension Picks {
    /// A list to choose from that never loses the value chosen now: when it is not among the names, it goes at the end.
    public static func keeping(_ current: String, in names: [String]) -> [String] {
        current.isEmpty || names.contains(current) ? names : names + [current]
    }
}
