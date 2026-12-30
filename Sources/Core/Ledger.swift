import Foundation

/// What we wrote and what became of it. One JSON file, readable by its owner only.
public struct Entry: Codable, Sendable {
    public var id: String
    public var key: String?
    /// As we last wrote it, and as it was when last looked at.
    public var written: Item
    public var seen: Item
    /// The user changed it in some way since; automation leaves it alone.
    public var touched = false
    public var missingSince: Date?
    public var deleted = false
    /// Not known yet whether the system took it.
    public var pending = false
    public var trashedAt: Date?
}

public struct Change: Codable, Equatable, Sendable {
    public var seq: Int
    public var at: Date
    public var id: String
    public var key: String?
    public var change: String // completed reopened rescheduled edited moved deleted reappeared
    public var title: String
    public var from: String?
    public var to: String?
    /// When the user ticked it off, which may be long before this Mac heard of it.
    public var completedAt: Date?
}

public struct OwnList: Codable, Equatable, Sendable {
    public var id: String, title: String, source: String
    /// False for one the user handed over.
    public var created: Bool
    public var missingSince: Date?
}

public struct Ledger: Codable, Sendable {
    public var version = 1
    public var lists: [OwnList] = []
    public var entries: [Entry] = []
    public var changes: [Change] = []
    public var seq = 0
    public init() {}

    public static func load(_ url: URL) throws -> Ledger {
        guard FileManager.default.fileExists(atPath: url.path) else { return Ledger() }
        do {
            let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
            return try d.decode(Ledger.self, from: Data(contentsOf: url))
        } catch {
            // Starting over would write every reminder a second time.
            throw Fail(.state, url.path)
        }
    }
    public func save(_ url: URL) throws {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.sortedKeys]
        do {
            try e.encode(self).write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch { throw Fail(.system, error.localizedDescription) }
    }
}
