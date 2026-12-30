import XCTest
@testable import Core

final class Memory: Backend {
    var accounts = ["icloud"], all: [ListInfo] = [ListInfo(id: "L0", title: "Family", source: "icloud", writable: true)]
    var store: [String: Item] = [:], n = 0
    var failCreate = false
    func refresh() {}
    func sources() -> [String] { accounts }
    func lists() -> [ListInfo] { all }
    func createList(_ t: String) throws -> ListInfo { n += 1; let l = ListInfo(id: "L\(n)", title: t, source: "icloud", writable: true); all.append(l); return l }
    func removeList(_ id: String) throws { all.removeAll { $0.id == id }; store = store.filter { $0.value.list != id } }
    func items(in lists: [String]) throws -> [Item] { store.values.filter { lists.contains($0.list) } }
    func item(ref: String, external: String) -> Item? { store[ref] ?? store.values.first { $0.external == external } }
    func create(_ i: Item) throws -> Item { if failCreate { throw Fail(.system) }; n += 1; var i = i; i.ref = "R\(n)"; i.external = "X\(n)"; store[i.ref] = i; return i }
    func apply(_ p: Patch, to ref: String) throws -> Item {
        guard var i = store[ref] else { throw Fail(.notFound) }
        if let x = p.title { i.title = x }; if let x = p.notes { i.notes = x }; if let x = p.due { i.due = x }
        if let x = p.priority { i.priority = x }; if let x = p.completed { i.completed = x }; if let x = p.list { i.list = x }
        store[ref] = i; return i
    }
    func remove(_ ref: String) throws { store[ref] = nil }
}

final class EngineTests: XCTestCase {
    var m: Memory!, e: Engine!, file: URL!, now = ISO8601DateFormatter().date(from: "2026-03-10T03:00:00Z")!
    let utc = TimeZone(identifier: "UTC")!
    override func setUpWithError() throws {
        m = Memory(); file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        e = try make()
    }
    override func tearDown() { try? FileManager.default.removeItem(at: file) }
    func make() throws -> Engine { try Engine(backend: m, file: file, clock: { Clock(now: self.now, zone: self.utc) }) }

    @discardableResult func go(_ args: String...) throws -> Reply { try run(args) }
    func run(_ args: [String]) throws -> Reply {
        let r = e.run(try parse(args).0)
        if let p = r.error { throw Fail(p.code, p.detail) }
        return r
    }
    func code(_ args: String...) -> Fail.Code? { do { _ = try run(args); return nil } catch { return (error as? Fail)?.code } }
    func user(_ key: String, _ f: (inout Item) -> Void) { let ref = e.ledger.entries.first { $0.key == key }!.seen.ref; f(&m.store[ref]!) }

    func testSameKeyUpdatesAndNeverDuplicates() throws {
        XCTAssertEqual(try go("add", "回小林：周五前定场地", "--key", "mail:1", "--due", "2026-03-13").results?[0].outcome, "created")
        XCTAssertEqual(try go("add", "回小林：周五前定场地", "--key", "mail:1", "--due", "2026-03-13").results?[0].outcome, "unchanged")
        let r = try go("add", "回小林：周五前定场地", "--key", "mail:1", "--due", "2026-03-16").results![0]
        XCTAssertEqual(r.outcome, "updated"); XCTAssertEqual(r.reminder?.due, "2026-03-16")
        XCTAssertEqual(m.store.count, 1)
        XCTAssertEqual(try go("changes").changes, [], "our own writes are not the user's changes")
    }
    func testLeavesAloneWhatTheUserChanged() throws {
        for (key, f) in [("a", { $0.title = "mine" }), ("b", { $0.due = .day("2026-05-01") }), ("c", { $0.notes = "note" })] as [(String, (inout Item) -> Void)] {
            try go("add", "x " + key, "--key", key); user(key, f)
            let before = m.store
            let r = try go("add", "new", "--key", key).results![0]
            XCTAssertEqual(r.outcome, "kept"); XCTAssertEqual(r.reason, "user_changed"); XCTAssertEqual(m.store, before)
        }
        try go("add", "d", "--key", "d"); user("d") { $0.completed = true }
        XCTAssertEqual(try go("add", "d2", "--key", "d").results?[0].reason, "user_completed")
        XCTAssertEqual(try go("done", "--key", "a", "--if-untouched").results?[0].outcome, "kept")
        XCTAssertEqual(try go("done", "--key", "a").results?[0].outcome, "completed")
    }
    func testDeletedIsNotMadeAgain() throws {
        try go("add", "x", "--key", "k"); m.store = [:]
        XCTAssertEqual(try go("add", "x", "--key", "k").results?[0].reason, "user_deleted")
        XCTAssertEqual(try go("changes").changes, [], "it may only be syncing")
        now += 61
        XCTAssertEqual(try go("changes").changes?.map(\.change), ["deleted"])
        now += 200 * 86400
        XCTAssertEqual(try go("add", "x", "--key", "k").results?[0].reason, "user_deleted")
        XCTAssertTrue(m.store.isEmpty)
    }
    func testSignedOutAccountIsNoDeletion() throws {
        try go("add", "x", "--key", "k")
        let (lists, items) = (m.all, m.store)
        m.accounts = []; m.all = []; m.store = [:]
        now += 86400; try go("changes"); now += 86400
        XCTAssertEqual(try go("changes").changes, [])
        XCTAssertEqual(code("add", "y"), .listMissing, "no second list beside the one that is away")
        m.accounts = ["icloud"]; m.all = lists; m.store = items
        XCTAssertEqual(try go("add", "x2", "--key", "k").results?[0].outcome, "updated")
    }
    func testChangesAndCursor() throws {
        try go("add", "a", "--key", "mail:a", "--due", "2026-03-13"); try go("add", "b", "--key", "chat:b")
        let start = try go("changes").cursor!
        user("mail:a") { $0.due = .day("2026-03-20") }; user("chat:b") { $0.completed = true }
        let r = try go("changes", "--since", String(start))
        XCTAssertEqual(Set(r.changes!.map(\.change)), ["rescheduled", "completed"])
        let c = r.changes!.first { $0.change == "rescheduled" }!
        XCTAssertEqual([c.key, c.from, c.to], ["mail:a", "2026-03-13", "2026-03-20"])
        XCTAssertEqual(try go("changes", "--key-prefix", "mail:").changes?.count, 1)
        XCTAssertEqual(try go("changes", "--since", String(r.cursor!)).changes, [])
        XCTAssertEqual(try go("changes", "--since", String(r.cursor!)).truncated, false)
        now += 100 * 86400
        XCTAssertEqual(try go("changes", "--since", String(start)).truncated, true)
        XCTAssertEqual(try go("changes", "--since", String(r.cursor!)).truncated, false)
    }
    func testTrash() throws {
        try go("add", "x", "--key", "k", "--notes", "n", "--due", "2026-03-13T15:00")
        let id = try go("rm", "--key", "k").results![0].id
        XCTAssertTrue(m.store.isEmpty)
        XCTAssertEqual(try go("add", "x", "--key", "k").results?[0].reason, "trashed")
        XCTAssertEqual(try go("trash").reminders?[0].restorableUntil, "2026-04-09")
        let r = try go("restore", id).results![0]
        XCTAssertEqual(r.id, id); XCTAssertEqual(r.reminder?.notes, "n"); XCTAssertEqual(r.reminder?.due, "2026-03-13T15:00:00Z")
        XCTAssertEqual(code("restore", id), .notInTrash)
        XCTAssertEqual(try go("changes").changes, [])
        try go("rm", id); now += 31 * 86400
        XCTAssertEqual(try go("trash").reminders, []); XCTAssertEqual(code("restore", id), .notInTrash)
        XCTAssertFalse(try String(contentsOf: file, encoding: .utf8).contains("15:00"))
        XCTAssertEqual(try go("add", "x", "--key", "k").results?[0].outcome, "kept")
    }
    func testOtherListsStayShut() throws {
        var i = Item(); i.list = "L0"; i.title = "private"
        i = try m.create(i)
        try go("add", "x", "--key", "k")
        XCTAssertEqual(try go("lists").lists?.map(\.title), ["reminders-use"])
        XCTAssertEqual(try go("show").reminders?.count, 1)
        XCTAssertEqual(try go("search", "private").reminders, [])
        for a in [["show", "--list", "Family"], ["add", "y", "--list", "Family"], ["edit", "--key", "k", "--list", "Family"], ["lists", "create", "Family"], ["lists", "rm", "Family"]] {
            XCTAssertThrowsError(try run(a)) { XCTAssertEqual(($0 as? Fail)?.code, .listNotOwned, "\(a)") }
        }
        for c in ["show", "done", "rm"] { XCTAssertEqual(code(c, "x:" + i.external), .notFound); XCTAssertEqual(code(c, "x:" + i.ref), .notFound) }
        XCTAssertThrowsError(try go("lists", "open", "Family"), "only the app's window opens a list")
        _ = try e.opened(try e.toOpen("Family").list)
        XCTAssertEqual(try go("done", "x:" + i.external).results?[0].outcome, "completed")
        try go("lists", "close", "Family")
        XCTAssertEqual(code("show", "x:" + i.external), .notFound)
    }
    func testMovedToAShutListIsNotRead() throws {
        try go("add", "x", "--key", "k")
        user("k") { $0.list = "L0"; $0.title = "secret plan" }
        let r = try go("changes")
        XCTAssertEqual(r.changes?.map(\.change), ["moved"]); XCTAssertEqual(r.changes?[0].to, "")
        XCTAssertFalse(try String(contentsOf: file, encoding: .utf8).contains("secret plan"))
        XCTAssertEqual(code("rm", "--key", "k"), .listNotOwned)
        user("k") { $0.completed = true }
        XCTAssertEqual(try go("changes", "--since", String(r.cursor!)).changes?.map(\.change), ["completed"])
    }
    func testRemovingAList() throws {
        try go("add", "x", "--list", "T"); let l = m.all.first { $0.title == "T" }!.id
        var i = Item(); i.list = l; i.title = "by hand"; i = try m.create(i)
        XCTAssertEqual(code("lists", "rm", "T"), .listNotEmpty)
        try m.remove(i.ref); try go("lists", "rm", "T")
        XCTAssertEqual(m.all.map(\.title), ["Family"])
        XCTAssertEqual(try go("restore", try go("trash").reminders![0].id).results?[0].reminder?.list, "reminders-use")
    }
    func testCutOffAdd() throws {
        try go("add", "x", "--key", "k")
        // As if we died after the system took it and before we noted so.
        e.ledger.entries[0].pending = true; e.ledger.entries[0].seen.ref = ""; try e.ledger.save(file); e = try make()
        XCTAssertEqual(try go("add", "x", "--key", "k").results?[0].outcome, "unchanged"); XCTAssertEqual(m.store.count, 1)
        // And before the system took it.
        e.ledger.entries[0].pending = true; m.store = [:]
        XCTAssertEqual(try go("add", "x", "--key", "k").results?[0].outcome, "created"); XCTAssertEqual(m.store.count, 1)
        m.failCreate = true; XCTAssertEqual(code("add", "z", "--key", "z"), .system); m.failCreate = false
        XCTAssertEqual(try go("add", "z", "--key", "z").results?[0].outcome, "created")
    }
    func testClaim() throws {
        func put(_ t: String, _ d: String?, done: Date? = nil) throws -> Item {
            var i = Item(); i.list = "L0"; i.title = t; i.due = d.map { .day($0) }; i.completed = done != nil; i.completedAt = done
            return try m.create(i)
        }
        let a = try put("send slides", "2026-03-13"), b = try put("my own words", "2026-03-13"), c = try put("lost name", "2026-03-14"), d = try put("done one", nil, done: now)
        XCTAssertEqual(code("claim", "x:" + a.ref, "--key", "p:a", "--title", "send slides", "--due", "2026-03-13"), .notFound, "the list is not open")
        _ = try e.opened(try e.toOpen("Family").list)
        let before = m.store
        XCTAssertEqual(try go("claim", "x:" + a.ref, "--key", "p:a", "--title", "send slides", "--due", "2026-03-13").results?[0].outcome, "claimed")
        XCTAssertEqual(try go("claim", "x:" + a.ref, "--key", "p:a", "--title", "send slides", "--due", "2026-03-13").results?[0].outcome, "unchanged")
        XCTAssertEqual(code("claim", "x:" + a.ref, "--key", "p:z", "--title", "send slides"), .usage)
        XCTAssertEqual(try go("claim", "x:" + b.ref, "--key", "p:b", "--title", "as written", "--due", "2026-03-13").results?[0].reason, "user_changed")
        XCTAssertEqual(try go("claim", "x:gone", "--key", "p:c", "--title", "lost name", "--due", "2026-03-14").results?[0].reminder?.title, c.title)
        XCTAssertEqual(try go("claim", "x:" + d.ref, "--key", "p:d", "--title", "done one").results?[0].reason, "user_completed")
        XCTAssertEqual(m.store, before, "claiming writes nothing")
        XCTAssertEqual(try go("changes").changes, [])
        XCTAssertEqual(try go("add", "send slides", "--key", "p:a", "--due", "2026-03-16").results?[0].outcome, "updated")
        XCTAssertEqual(try go("add", "x", "--key", "p:b").results?[0].outcome, "kept")
        XCTAssertEqual(m.store.count, 4)
    }
    func testWhenItWasTickedOff() throws {
        try go("add", "x", "--key", "k"); let ticked = now
        user("k") { $0.completed = true; $0.completedAt = ticked }
        now += 7200
        let c = try go("changes").changes![0]
        XCTAssertEqual(c.completedAt, ticked); XCTAssertEqual(c.at, now)
        XCTAssertEqual(try go("show", "--key", "k").reminders?[0].completedAt, ticked)
    }
    func testDamagedRecordStopsEverything() throws {
        try Data("{".utf8).write(to: file)
        XCTAssertThrowsError(try make()) { XCTAssertEqual(($0 as? Fail)?.code, .state) }
    }
    func testTodayAndOverdue() throws {
        try go("add", "t", "--due", "today"); try go("add", "o", "--due", "2026-03-09"); try go("add", "e", "--due", "2026-03-10T01:00"); try go("add", "n")
        XCTAssertEqual(try go("today").reminders?.map(\.title), ["e", "t"]); XCTAssertEqual(try go("overdue").reminders?.map(\.title), ["o", "e"])
        XCTAssertEqual(try go("show").reminders?.map(\.title), ["o", "e", "t", "n"])
    }
    func testDates() throws {
        let c = Clock(now: now, zone: TimeZone(identifier: "Asia/Tokyo")!)
        XCTAssertEqual(try c.parse("+3d"), .day("2026-03-13"))
        XCTAssertEqual(try c.text(c.parse("2026-03-13T15:00")), "2026-03-13T15:00:00+09:00")
        XCTAssertEqual(try c.parse("2026-03-13T15:00+09:00"), try c.parse("2026-03-13T06:00Z"))
        for s in ["2026-02-30", "2026-3-1", "friday", "2026-03-13T25:00", ""] { XCTAssertThrowsError(try c.parse(s), s) }
    }
    func testSecrets() {
        for s in ["验证码 482913", "您的验证码是：４８２９１３，5 分钟内有效", "Your verification code is 123-456", "482913 is your login code", "密码：hunter22", "password = Tr0ub4dor", "確認コード 5531", "Tu código es 90210",
                  "ghp_" + String(repeating: "aB3", count: 12), "AKIA" + "IOSFODNN7EXAMPLE", "card 4111 1111 1111 1111", "https://x.test/reset?token=abcdef123456", "k aB3dE5fG7hI9jK1lM3nO5pQ7rS9tU1vW"] { XCTAssertTrue(Secrets.found(in: s), s) }
        for s in ["回小林：周五前定场地", "重置公司邮箱的密码", "Reset the password for the wiki", "给王姐回电话 03-1234-5678", "Pay invoice 20260313 by Friday", "review PR 48213", "2026-03-13 15:00 开会", "https://example.test/docs/abcdefghijklmnopqrstuvwxyzABCDEF123456", "ask about the token budget", "问验证码功能什么时候上线，2026-03-13 前回复"] { XCTAssertFalse(Secrets.found(in: s), s) }
    }
    func testSecretIsNeverWritten() throws {
        XCTAssertEqual(code("add", "x", "--notes", "password: hunter22"), .secret); XCTAssertEqual(code("add", "验证码 482913"), .secret)
        try go("add", "x", "--key", "k"); XCTAssertEqual(code("edit", "--key", "k", "--notes", "验证码 482913"), .secret)
        XCTAssertFalse(try String(contentsOf: file, encoding: .utf8).contains("482913"))
    }
    func testArguments() throws {
        XCTAssertEqual(try parse(["add", "--due=today", "--", "-x"]).0.text, "-x")
        for a in [["add"], ["add", "a", "b"], ["nope"], ["show", "--any-list"], ["done"], ["done", "r1", "--key", "k"], ["edit", "a", "b"], ["today", "x"], ["changes", "--since", "x"], ["lists", "open"], ["add", "x", "--title", "y"]] { XCTAssertThrowsError(try parse(a), "\(a)") }
        XCTAssertTrue(try parse([]).1.help)
    }
    func testWordsInEveryLanguage() {
        for l in [Lang.en, .zh, .ja, .es] { XCTAssertTrue(Words.help(l).contains("--if-untouched")); XCTAssertFalse(Words.consent("A", l).0.isEmpty) }
        XCTAssertEqual(Lang.pick(nil, ["fr-FR", "ja-JP"]), .ja); XCTAssertEqual(Lang.pick("es", ["zh"]), .es)
    }
}
