import Foundation

/// What the command line asks of the app.
public struct Request: Codable, Equatable, Sendable {
    public var command = ""
    public var ids: [String] = []
    public var text: String?
    public var key: String?
    public var keyPrefix: String?
    public var list: String?
    public var title: String?
    public var notes: String?
    public var due: String?
    public var noDue = false
    public var priority: String?
    public var since: Int?
    public var includeDone = false
    public var ifUntouched = false
    public var version = ""
    public init(_ command: String = "") { self.command = command }
}

public struct ReminderView: Codable, Equatable, Sendable {
    public var id: String
    public var key: String?
    public var title: String
    public var notes: String?
    public var due: String?
    public var overdue: Bool
    public var list: String
    public var completed: Bool
    public var completedAt: Date?
    public var priority: String
    /// The user changed it after we wrote it.
    public var touched: Bool
    /// In the trash: until when it can come back.
    public var restorableUntil: String?
}

public struct ListView: Codable, Equatable, Sendable {
    public var title: String
    public var mine: Bool
    public var writable: Bool
}

public struct StatusView: Codable, Equatable, Sendable {
    public var access: String // granted not_asked denied restricted
    public var version: String
    public var lists: [String]
    /// authorize, open_settings, or nothing left to do.
    public var next: String?
    public init(access: String, version: String, lists: [String], next: String?) { self.access = access; self.version = version; self.lists = lists; self.next = next }
}

public struct Reply: Codable, Equatable, Sendable {
    public struct Problem: Codable, Equatable, Sendable {
        public var code: Fail.Code
        public var detail: String
        public var message: String?
    }
    public struct Result: Codable, Equatable, Sendable {
        /// created updated unchanged kept completed reopened edited trashed restored claimed
        public var outcome: String
        /// Why it was kept: user_changed user_completed user_deleted trashed
        public var reason: String?
        public var id: String
        public var reminder: ReminderView?
        /// It had something that restoring cannot bring back.
        public var lossy: Bool?
    }
    public var ok = true
    public var error: Problem?
    public var results: [Result]?
    public var reminders: [ReminderView]?
    public var lists: [ListView]?
    public var changes: [Change]?
    /// Pass it to the next changes --since.
    public var cursor: Int?
    /// Changes older than what is kept were asked for: look at everything again.
    public var truncated: Bool?
    public var status: StatusView?
    /// The app is of another version and is quitting; ask again.
    public var restart: Bool?
    public init() {}
    public init(_ f: Fail) { ok = false; error = Problem(code: f.code, detail: f.detail, message: nil) }
}
