import Foundation

/// Reads and writes the one file that holds groups, notes and links. It lives in iCloud Drive,
/// so the other devices get it too. Every save first joins in what another Mac wrote meanwhile.
public final class LibraryStore {
    public enum Loaded: Equatable {
        /// No file yet: a fresh start.
        case fresh
        case ok(Library)
        /// The file was made by a newer AMS File Mate. Nothing is written until this Mac is updated.
        case newer(format: Int)
        /// The file could not be read. A copy was kept beside it under this name.
        case damaged(copy: String)
    }

    public let fileURL: URL
    /// Daily safety copies go here (on this Mac only). nil = none.
    public let backupFolder: URL?
    /// The file's date when this Mac last read or wrote it.
    public private(set) var lastSeen: Date?
    /// True after a newer format was seen: saving is refused.
    public private(set) var readOnly = false

    public init(fileURL: URL, backupFolder: URL?) {
        self.fileURL = fileURL
        self.backupFolder = backupFolder
    }

    private static func decoder() -> JSONDecoder {
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d
    }

    private static func encoder() -> JSONEncoder {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]; return e
    }

    private func diskDate() -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: fileURL.path))?[.modificationDate] as? Date
    }

    /// True when the file changed since this Mac last read or wrote it (another device saved).
    public func changedOnDisk() -> Bool {
        guard let now = diskDate() else { return false }
        guard let seen = lastSeen else { return true }
        return abs(now.timeIntervalSince(seen)) > 0.001
    }

    private func readDisk() -> Loaded {
        let fm = FileManager.default
        guard fm.fileExists(atPath: fileURL.path) else { return .fresh }
        // It is there but cannot be read right now (still coming from iCloud, or no permission): never write over it.
        guard let data = try? Data(contentsOf: fileURL) else { return .damaged(copy: "") }
        if data.isEmpty { return .fresh }
        struct Peek: Decodable { let format: Int? }
        if let peek = try? Self.decoder().decode(Peek.self, from: data), let f = peek.format, f > Library.currentFormat {
            return .newer(format: f)
        }
        guard var library = try? Self.decoder().decode(Library.self, from: data) else {
            let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
            let name = "library damaged \(stamp).json"
            do {
                try fm.copyItem(at: fileURL, to: fileURL.deletingLastPathComponent().appendingPathComponent(name))
            } catch {
                return .damaged(copy: "")
            }
            return .damaged(copy: name)
        }
        // When two devices saved at the same moment, iCloud keeps both: join the other copies in.
        if let others = NSFileVersion.unresolvedConflictVersionsOfItem(at: fileURL), !others.isEmpty {
            // Join them in, WRITE the joined file, and only then let the other copies go.
            // A copy that cannot be read is left alone.
            var joined: [NSFileVersion] = []
            for version in others {
                // A copy written by a newer app holds parts this app does not know: never join it and let it go
                // (that would drop those parts). It waits for the updated app.
                if let d = try? Data(contentsOf: version.url),
                   ((try? Self.decoder().decode(Peek.self, from: d))?.format ?? 1) <= Library.currentFormat,
                   let other = try? Self.decoder().decode(Library.self, from: d) {
                    library.merge(other)
                    joined.append(version)
                }
            }
            if !joined.isEmpty, let out = try? Self.encoder().encode(library), (try? out.write(to: fileURL, options: .atomic)) != nil {
                for version in joined {
                    version.isResolved = true
                    try? version.remove()
                }
            }
        }
        return .ok(library)
    }

    public func load() -> Loaded {
        let result = readDisk()
        lastSeen = diskDate()
        switch result {
        case .newer, .damaged(copy: ""): readOnly = true
        default: readOnly = false
        }
        return result
    }

    public enum SaveError: Error, Equatable { case newerFormat, unreadable }

    /// Writes the library. If another device wrote the file meanwhile, its changes are joined in first
    /// (and `library` is updated with them).
    public func save(_ library: inout Library) throws {
        if readOnly {
            if case .newer = readDisk() { throw SaveError.newerFormat }
            throw SaveError.unreadable
        }
        if changedOnDisk() {
            switch readDisk() {
            case .ok(let theirs): library.merge(theirs)
            case .newer:
                readOnly = true
                throw SaveError.newerFormat
            case .damaged(copy: ""):
                throw SaveError.unreadable
            case .fresh, .damaged: break
            }
        }
        let fm = FileManager.default
        try fm.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        backup()
        let data = try Self.encoder().encode(library)
        try data.write(to: fileURL, options: .atomic)
        lastSeen = diskDate()
    }

    /// One safety copy a day of the file as it was, the last 14 kept.
    private func backup() {
        guard let folder = backupFolder else { return }
        let fm = FileManager.default
        guard fm.fileExists(atPath: fileURL.path) else { return }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        let copy = folder.appendingPathComponent("library \(f.string(from: Date())).json")
        guard !fm.fileExists(atPath: copy.path) else { return }
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        try? fm.copyItem(at: fileURL, to: copy)
        let all = ((try? fm.contentsOfDirectory(atPath: folder.path)) ?? [])
            .filter { $0.hasPrefix("library ") && $0.hasSuffix(".json") }.sorted()
        for old in all.dropLast(14) { try? fm.removeItem(at: folder.appendingPathComponent(old)) }
    }
}
