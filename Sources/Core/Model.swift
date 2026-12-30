import Foundation

/// When something is due: a whole day, or a moment.
public enum Due: Equatable, Codable, Sendable {
    case day(String) // 2026-01-02
    case at(Date)

    public init(from d: Decoder) throws {
        let s = try d.singleValueContainer().decode(String.self)
        if s.count == 10 { self = .day(s); return }
        guard let t = ISO8601DateFormatter().date(from: s) else { throw Fail(.badDate, s) }
        self = .at(t)
    }
    public func encode(to e: Encoder) throws {
        var c = e.singleValueContainer()
        switch self {
        case .day(let s): try c.encode(s)
        case .at(let t): try c.encode(ISO8601DateFormatter().string(from: t))
        }
    }
    public static func == (a: Due, b: Due) -> Bool {
        switch (a, b) {
        case (.day(let x), .day(let y)): return x == y
        // Reminders keeps minutes.
        case (.at(let x), .at(let y)): return Int((x.timeIntervalSince1970 / 60).rounded(.down)) == Int((y.timeIntervalSince1970 / 60).rounded(.down))
        default: return false
        }
    }
}

public struct Rule: Equatable, Codable, Sendable {
    public struct Day: Equatable, Codable, Sendable {
        public var day: Int, week: Int
        public init(day: Int, week: Int) { self.day = day; self.week = week }
    }
    public var frequency = 0, interval = 1
    public var until: Date?
    public var count: Int?
    public var days: [Day]?
    public var monthDays: [Int]?, months: [Int]?, weeks: [Int]?, yearDays: [Int]?, positions: [Int]?
    public init() {}
}

public struct Alarm: Equatable, Codable, Sendable {
    public var at: Date?
    public var offset: Double?
    public init(at: Date? = nil, offset: Double? = nil) { self.at = at; self.offset = offset }
}

/// A reminder as the system has it.
public struct Item: Equatable, Codable, Sendable {
    public var ref = "", external = "", list = ""
    public var title = "", notes = ""
    public var due: Due?
    public var priority = 0
    public var url: String?
    public var completed = false
    public var completedAt: Date?
    public var alarms: [Alarm] = []
    public var rules: [Rule] = []
    /// It has something a snapshot cannot bring back, such as a place alarm.
    public var lossy = false
    public init() {}
}

public struct Patch: Equatable, Sendable {
    public var title: String?, notes: String?
    public var due: Due??
    public var priority: Int?
    public var completed: Bool?
    public var list: String?
    public init() {}
    public var isEmpty: Bool { self == Patch() }
}

public struct ListInfo: Equatable, Codable, Sendable {
    public var id: String, title: String, source: String, writable: Bool
    public init(id: String, title: String, source: String, writable: Bool) { self.id = id; self.title = title; self.source = source; self.writable = writable }
}

/// The reminders of this Mac. EventKit in the app, memory in tests.
public protocol Backend: AnyObject {
    func refresh()
    func sources() -> [String]
    func lists() -> [ListInfo]
    func createList(_ title: String) throws -> ListInfo
    func removeList(_ id: String) throws
    func items(in lists: [String]) throws -> [Item]
    func item(ref: String, external: String) -> Item?
    func create(_ item: Item) throws -> Item
    func apply(_ patch: Patch, to ref: String) throws -> Item
    func remove(_ ref: String) throws
}

public struct Fail: Error, Equatable {
    public enum Code: String, Codable, Sendable {
        case usage, badDate = "bad_date", secret = "looks_like_secret", notFound = "not_found", notAuthorized = "not_authorized"
        case listNotOwned = "list_not_owned", listMissing = "list_missing", listRefused = "list_refused", listNotEmpty = "list_not_empty", readOnly = "list_read_only"
        case notInTrash = "not_in_trash", hostDown = "app_not_started", state = "state_unreadable", system = "system_error"
    }
    public var code: Code, detail: String
    public init(_ code: Code, _ detail: String = "") { self.code = code; self.detail = detail }
    public var exit: Int32 {
        switch code {
        case .usage, .badDate: return 2
        case .notAuthorized: return 3
        case .notFound, .notInTrash, .listMissing: return 4
        case .secret, .listRefused, .listNotOwned, .listNotEmpty, .readOnly: return 5
        case .hostDown, .state, .system: return 1
        }
    }
}
