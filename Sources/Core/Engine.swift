import Foundation

/// The rules: what may be written, when to leave a reminder alone, what changed.
public final class Engine {
    public static let defaultList = "reminders-use"
    static let trashDays = 30.0, changeDays = 90.0
    /// A reminder or list that is out of sight may only be syncing.
    static let itemGrace: TimeInterval = 60, listGrace: TimeInterval = 600

    let backend: Backend
    let file: URL
    let clock: () -> Clock
    var ledger: Ledger

    public init(backend: Backend, file: URL, clock: @escaping () -> Clock = { Clock() }) throws {
        self.backend = backend; self.file = file; self.clock = clock
        ledger = try Ledger.load(file)
    }

    public var ownTitles: [String] { ledger.lists.map(\.title) }

    public func run(_ q: Request) -> Reply {
        do {
            backend.refresh()
            sync()
            let r = try handle(q)
            try ledger.save(file)
            return r
        } catch {
            try? ledger.save(file)
            return Reply(error as? Fail ?? Fail(.system, error.localizedDescription))
        }
    }

    private func handle(_ q: Request) throws -> Reply {
        var r = Reply()
        switch q.command {
        case "lists": r.lists = listViews()
        case "lists create": r.lists = [view(try createList(try need(q.text)))]
        case "lists close": try close(try need(q.text)); r.lists = listViews()
        case "lists rm": try removeList(try need(q.text)); r.lists = listViews()
        case "add": r.results = [try add(q)]
        case "claim": r.results = [try claim(q)]
        case "edit": r.results = [try edit(q)]
        case "done": r.results = try targets(q).map { try complete($0, true, q) }
        case "undo": r.results = try targets(q).map { try complete($0, false, q) }
        case "rm": r.results = try targets(q).map { try trash($0, q) }
        case "restore": r.results = try targets(q).map(restore)
        case "trash":
            r.reminders = ledger.entries.filter { $0.trashedAt != nil }.map(view)
        case "show":
            if q.ids.isEmpty && q.key == nil { r.reminders = try select(q) { _ in true } } else { r.reminders = try targets(q).map { t in
                switch t {
                case .ours(let i): return view(ledger.entries[i])
                case .other(let item): return view(item)
                }
            } }
        case "search":
            let words = try need(q.text).split(separator: " ").map(String.init)
            r.reminders = try select(q) { i in words.allSatisfy { (i.title + "\n" + i.notes).localizedCaseInsensitiveContains($0) } }
        case "today": let c = clock(); r.reminders = try select(q) { $0.due.map(c.dueToday) ?? false }
        case "overdue": let c = clock(); r.reminders = try select(q) { !$0.completed && ($0.due.map(c.overdue) ?? false) }
        case "changes":
            let since = q.since ?? 0
            r.changes = ledger.changes.filter { $0.seq > since && ($0.key ?? "").hasPrefix(q.keyPrefix ?? "") }
            r.cursor = ledger.seq
            r.truncated = since < (ledger.changes.first?.seq ?? ledger.seq + 1) - 1
        default: throw Fail(.usage, q.command)
        }
        return r
    }

    private func need(_ s: String?) throws -> String {
        guard let s = s?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { throw Fail(.usage) }
        return s
    }

    // MARK: lists

    /// Lists we made and lists the user opened to us. Of the others not even the name is told.
    private func ours(_ list: String) -> Bool { ledger.lists.contains { $0.id == list } }
    private func listViews() -> [ListView] { backend.lists().filter { ours($0.id) }.map(view) }
    private func view(_ l: ListInfo) -> ListView { ListView(title: l.title, mine: ledger.lists.contains { $0.id == l.id && $0.created }, writable: l.writable) }

    private func createList(_ title: String) throws -> ListInfo {
        if Secrets.found(in: title) { throw Fail(.secret) }
        let same = backend.lists().filter { $0.title == title }
        if let l = same.first(where: { s in ledger.lists.contains { $0.id == s.id } }) { return l }
        if !same.isEmpty { throw Fail(.listNotOwned, title) }
        let l = try backend.createList(title)
        ledger.lists.append(OwnList(id: l.id, title: l.title, source: l.source, created: true))
        try ledger.save(file)
        return l
    }

    /// The first half of opening a list of the user's: which one, and is it open already?
    /// The app then asks the user in a window of its own. No request can carry the answer.
    public func toOpen(_ title: String?) throws -> (list: ListInfo, open: Bool) {
        let title = try need(title)
        backend.refresh()
        let same = backend.lists().filter { $0.title == title }
        guard let l = same.first(where: { !ours($0.id) }) ?? same.first else { throw Fail(.listMissing, title) }
        return (l, ours(l.id))
    }
    /// The second half, once the user agreed.
    public func opened(_ l: ListInfo) throws -> Reply {
        if !ours(l.id) { ledger.lists.append(OwnList(id: l.id, title: l.title, source: l.source, created: false)) }
        try ledger.save(file)
        var r = Reply(); r.lists = [view(l)]
        return r
    }
    private func close(_ title: String) throws {
        guard let l = ledger.lists.first(where: { $0.title == title && !$0.created }) else { throw Fail(.listMissing, title) }
        ledger.lists.removeAll { $0.id == l.id }
    }

    /// Only one we made, and only if nothing in it is the user's own.
    private func removeList(_ title: String) throws {
        guard let own = ledger.lists.first(where: { $0.title == title }) else { throw Fail(.listNotOwned, title) }
        guard own.created else { throw Fail(.listNotOwned, title) }
        let inside = try backend.items(in: [own.id])
        guard inside.allSatisfy({ i in entry(for: i) != nil }) else { throw Fail(.listNotEmpty, title) }
        for i in inside { if let n = entry(for: i) { ledger.entries[n].seen = i; ledger.entries[n].trashedAt = clock().now } }
        try ledger.save(file)
        try backend.removeList(own.id)
        ledger.lists.removeAll { $0.id == own.id }
    }

    /// Where a reminder is to go.
    private func target(_ name: String?) throws -> ListInfo {
        let title = name ?? Engine.defaultList
        let all = backend.lists().filter { $0.title == title }
        let own = ledger.lists.filter { $0.title == title }
        if let l = all.first(where: { a in own.contains { $0.id == a.id } }) {
            guard l.writable else { throw Fail(.readOnly, title) }
            return l
        }
        if !all.isEmpty { throw Fail(.listNotOwned, title) }
        // We made one and it is gone: the user removed it, or it has yet to sync.
        if !own.isEmpty { throw Fail(.listMissing, title) }
        return try createList(title)
    }

    // MARK: writing

    private func check(_ texts: String?...) throws {
        if texts.contains(where: { $0.map(Secrets.found) ?? false }) { throw Fail(.secret) }
    }
    private func priority(_ s: String?) throws -> Int? {
        guard let s else { return nil }
        guard let n = ["none": 0, "high": 1, "medium": 5, "low": 9][s] else { throw Fail(.usage, "--priority " + s) }
        return n
    }

    private func add(_ q: Request) throws -> Reply.Result {
        let title = try need(q.text)
        try check(title, q.notes)
        let due = try q.due.map { try clock().parse($0) }
        if let key = q.key, let n = ledger.entries.firstIndex(where: { $0.key == key }) {
            if ledger.entries[n].pending { try settle(n) }
            if n < ledger.entries.count, ledger.entries[n].key == key { return try again(n, title, due, q) }
        }
        var item = Item()
        item.title = title; item.notes = q.notes ?? ""; item.due = due; item.priority = try priority(q.priority) ?? 0
        item.list = try target(q.list).id
        // Noted first: if we die in between, the next add with this key looks for it.
        let id = newID()
        ledger.entries.append(Entry(id: id, key: q.key, written: item, seen: item, pending: true))
        try ledger.save(file)
        do {
            let made = try backend.create(item)
            let n = ledger.entries.count - 1
            ledger.entries[n].written = made; ledger.entries[n].seen = made; ledger.entries[n].pending = false
            return .init(outcome: "created", id: id, reminder: view(ledger.entries[n]))
        } catch {
            ledger.entries.removeAll { $0.id == id }
            throw error
        }
    }

    /// An add that was cut off: find what it wrote, or forget it.
    private func settle(_ n: Int) throws {
        let e = ledger.entries[n]
        let known = Set(ledger.entries.filter { !$0.pending }.map(\.seen.ref))
        if let i = try backend.items(in: [e.written.list]).first(where: { !known.contains($0.ref) && $0.title == e.written.title && $0.due == e.written.due }) {
            ledger.entries[n].written = i; ledger.entries[n].seen = i; ledger.entries[n].pending = false
        } else { ledger.entries.remove(at: n) }
    }

    /// Takes over what another program wrote in a list that is open to us. --title and --due say how that one wrote it:
    /// if it reads otherwise by now, the user changed it, and it stays theirs. A second time changes nothing.
    private func claim(_ q: Request) throws -> Reply.Result {
        guard let key = q.key else { throw Fail(.usage, "--key") }
        let title = try need(q.title), due = try q.due.map { try clock().parse($0) }
        if let e = ledger.entries.first(where: { $0.key == key }) { return .init(outcome: "unchanged", reason: handsOff(e), id: e.id, reminder: view(e)) }
        var found: Item?
        if let id = q.ids.first {
            guard id.hasPrefix("x:") else { throw Fail(.usage, id) }
            let ref = String(id.dropFirst(2))
            found = backend.item(ref: ref, external: ref).flatMap { ours($0.list) ? $0 : nil }
        }
        // Its name may have changed when it synced: then by what it says.
        if found == nil { found = try backend.items(in: ledger.lists.map(\.id)).first { entry(for: $0) == nil && Engine.plain($0.title) == Engine.plain(title) && $0.due == due } }
        guard let item = found else { throw Fail(.notFound, key) }
        if let n = entry(for: item) {
            guard ledger.entries[n].key == nil else { throw Fail(.usage, "--key " + key) }
            ledger.entries[n].key = key
            return .init(outcome: "claimed", reason: handsOff(ledger.entries[n]), id: ledger.entries[n].id, reminder: view(ledger.entries[n]))
        }
        var was = item
        was.title = title; was.due = due; was.completed = false; was.completedAt = nil
        let touched = Engine.plain(item.title) != Engine.plain(title) || item.due != due
        let e = Entry(id: newID(), key: key, written: was, seen: item, touched: touched)
        ledger.entries.append(e)
        return .init(outcome: "claimed", reason: handsOff(e), id: e.id, reminder: view(e))
    }

    /// The same key once more: change it only if it is still as we wrote it.
    private func again(_ n: Int, _ title: String, _ due: Due?, _ q: Request) throws -> Reply.Result {
        let e = ledger.entries[n]
        if let why = handsOff(e) { return .init(outcome: "kept", reason: why, id: e.id, reminder: view(e)) }
        var p = Patch()
        if title != e.seen.title { p.title = title }
        if let notes = q.notes, notes != e.seen.notes { p.notes = notes }
        // An add says the whole thing: no date any more means no date.
        if due != e.seen.due { p.due = .some(due) }
        if let x = try priority(q.priority), x != e.seen.priority { p.priority = x }
        if p.isEmpty { return .init(outcome: "unchanged", id: e.id, reminder: view(e)) }
        try write(p, n)
        return .init(outcome: "updated", id: e.id, reminder: view(ledger.entries[n]))
    }

    private func handsOff(_ e: Entry) -> String? {
        if e.trashedAt != nil { return "trashed" }
        if e.deleted || e.missingSince != nil { return "user_deleted" }
        if e.seen.completed { return e.written.completed ? "completed" : "user_completed" }
        return e.touched ? "user_changed" : nil
    }

    private func write(_ p: Patch, _ n: Int) throws {
        let now = try backend.apply(p, to: ledger.entries[n].seen.ref)
        ledger.entries[n].written = now
        ledger.entries[n].seen = now
    }

    private func edit(_ q: Request) throws -> Reply.Result {
        try check(q.title, q.notes)
        var p = Patch()
        p.title = try q.title.map { try need($0) }
        p.notes = q.notes
        p.priority = try priority(q.priority)
        if q.noDue { p.due = .some(nil) } else if let d = q.due { p.due = .some(try clock().parse(d)) }
        let all = try targets(q)
        guard all.count == 1, let t = all.first else { throw Fail(.usage) }
        if let l = q.list { p.list = try target(l).id }
        if p.isEmpty { throw Fail(.usage) }
        return try change(t, p, "edited", q)
    }

    private func complete(_ t: Target, _ done: Bool, _ q: Request) throws -> Reply.Result {
        var p = Patch(); p.completed = done
        if case .ours(let n) = t, live(n), ledger.entries[n].seen.completed == done { return .init(outcome: "unchanged", id: ledger.entries[n].id, reminder: view(ledger.entries[n])) }
        return try change(t, p, done ? "completed" : "reopened", q)
    }

    private func live(_ n: Int) -> Bool { let e = ledger.entries[n]; return e.trashedAt == nil && !e.deleted && e.missingSince == nil }

    private func change(_ t: Target, _ p: Patch, _ outcome: String, _ q: Request) throws -> Reply.Result {
        switch t {
        case .ours(let n):
            let e = ledger.entries[n]
            if q.ifUntouched, let why = handsOff(e) { return .init(outcome: "kept", reason: why, id: e.id, reminder: view(e)) }
            guard live(n) else { throw Fail(.notFound, e.id) }
            try write(p, n)
            return .init(outcome: outcome, id: e.id, reminder: view(ledger.entries[n]))
        case .other(let i):
            let now = try backend.apply(p, to: i.ref)
            return .init(outcome: outcome, id: otherID(now), reminder: view(now))
        }
    }

    // MARK: trash

    private func trash(_ t: Target, _ q: Request) throws -> Reply.Result {
        var n: Int
        switch t {
        case .ours(let i):
            let e = ledger.entries[i]
            if e.trashedAt != nil { return .init(outcome: "unchanged", id: e.id, reminder: view(e)) }
            if q.ifUntouched, let why = handsOff(e) { return .init(outcome: "kept", reason: why, id: e.id, reminder: view(e)) }
            guard live(i) else { throw Fail(.notFound, e.id) }
            n = i
        case .other(let item):
            n = ledger.entries.count
            ledger.entries.append(Entry(id: newID(), written: item, seen: item))
        }
        // The copy is on disk before the reminder goes.
        ledger.entries[n].trashedAt = clock().now
        try ledger.save(file)
        do { try backend.remove(ledger.entries[n].seen.ref) } catch {
            if case .other = t { ledger.entries.remove(at: n) } else { ledger.entries[n].trashedAt = nil }
            throw error
        }
        let e = ledger.entries[n]
        return .init(outcome: "trashed", id: e.id, reminder: view(e), lossy: e.seen.lossy ? true : nil)
    }

    private func restore(_ t: Target) throws -> Reply.Result {
        guard case .ours(let n) = t, ledger.entries[n].trashedAt != nil else { throw Fail(.notInTrash) }
        var item = ledger.entries[n].seen
        // Its list may have gone since.
        if !backend.lists().contains(where: { $0.id == item.list }) { item.list = try target(nil).id }
        let made = try backend.create(item)
        ledger.entries[n].written = made; ledger.entries[n].seen = made
        ledger.entries[n].trashedAt = nil; ledger.entries[n].deleted = false; ledger.entries[n].missingSince = nil
        return .init(outcome: "restored", id: ledger.entries[n].id, reminder: view(ledger.entries[n]), lossy: item.lossy ? true : nil)
    }

    // MARK: finding

    enum Target { case ours(Int), other(Item) }

    private func targets(_ q: Request) throws -> [Target] {
        if let key = q.key {
            guard let n = ledger.entries.firstIndex(where: { $0.key == key }) else { throw Fail(.notFound, key) }
            return [try allowed(.ours(n), q)]
        }
        if q.ids.isEmpty { throw Fail(.usage) }
        // All of them are found before any is changed.
        return try q.ids.map { id in
            if let n = ledger.entries.firstIndex(where: { $0.id == id }) { return try allowed(.ours(n), q) }
            guard id.hasPrefix("x:") else { throw Fail(.notFound, id) }
            let ref = String(id.dropFirst(2))
            // One in a list that is not open looks the same as none.
            guard let i = backend.item(ref: ref, external: ref), ours(i.list) else { throw Fail(.notFound, id) }
            if let n = entry(for: i) { return try allowed(.ours(n), q) }
            return .other(i)
        }
    }

    /// What was moved to a list of the user's is theirs, too.
    private func allowed(_ t: Target, _ q: Request) throws -> Target {
        guard case .ours(let n) = t, live(n), !q.ifUntouched, !ours(ledger.entries[n].seen.list) else { return t }
        throw Fail(.listNotOwned)
    }

    private func entry(for i: Item) -> Int? {
        ledger.entries.firstIndex { !$0.pending && $0.trashedAt == nil && ($0.seen.ref == i.ref || (!i.external.isEmpty && $0.seen.external == i.external)) }
    }

    private func select(_ q: Request, _ keep: (Item) -> Bool) throws -> [ReminderView] {
        var lists = backend.lists().filter { ours($0.id) }
        if let name = q.list {
            lists = lists.filter { $0.title == name }
            if lists.isEmpty { throw Fail(backend.lists().contains { $0.title == name } ? .listNotOwned : .listMissing, name) }
        }
        if lists.isEmpty { return [] }
        let c = clock()
        return try backend.items(in: lists.map(\.id)).filter { (q.includeDone || !$0.completed) && keep($0) }
            .sorted { (c.order($0.due), $0.title) < (c.order($1.due), $1.title) }
            .map { i in entry(for: i).map { view(ledger.entries[$0]) } ?? view(i) }
    }

    // MARK: views

    private func title(of list: String) -> String { !ours(list) ? "" : backend.lists().first { $0.id == list }?.title ?? ledger.lists.first { $0.id == list }?.title ?? "" }
    private func otherID(_ i: Item) -> String { "x:" + (i.external.isEmpty ? i.ref : i.external) }

    private func view(_ i: Item) -> ReminderView {
        let c = clock()
        return ReminderView(id: otherID(i), title: i.title, notes: i.notes.isEmpty ? nil : i.notes, due: i.due.map(c.text), overdue: !i.completed && (i.due.map(c.overdue) ?? false), list: title(of: i.list),
                            completed: i.completed, completedAt: i.completed ? i.completedAt : nil, priority: i.priority == 0 ? "none" : i.priority < 5 ? "high" : i.priority == 5 ? "medium" : "low", touched: false)
    }
    private func view(_ e: Entry) -> ReminderView {
        var v = view(e.seen)
        v.id = e.id; v.key = e.key; v.touched = e.touched
        v.restorableUntil = e.trashedAt.map { clock().day($0.addingTimeInterval(Engine.trashDays * 86400)) }
        return v
    }

    private func newID() -> String {
        let letters = Array("abcdefghjkmnpqrstuvwxyz23456789")
        while true {
            let id = "r" + String((0..<7).map { _ in letters.randomElement()! })
            if !ledger.entries.contains(where: { $0.id == id }) { return id }
        }
    }

    // MARK: what the user did

    private static func plain(_ s: String) -> String { s.replacingOccurrences(of: "\r\n", with: "\n").trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Compares every reminder of ours with how it was last seen.
    func sync() {
        let now = clock().now
        let sources = Set(backend.sources()), present = Dictionary(backend.lists().map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for n in ledger.lists.indices {
            if let l = present[ledger.lists[n].id] { ledger.lists[n].title = l.title; ledger.lists[n].missingSince = nil }
            else if ledger.lists[n].missingSince == nil { ledger.lists[n].missingSince = now }
        }
        guard let all = try? backend.items(in: ledger.lists.map(\.id).filter { present[$0] != nil }) else { return }
        let byRef = Dictionary(all.map { ($0.ref, $0) }, uniquingKeysWith: { a, _ in a })
        for n in ledger.entries.indices where !ledger.entries[n].pending && ledger.entries[n].trashedAt == nil {
            let e = ledger.entries[n]
            guard var i = byRef[e.seen.ref] ?? backend.item(ref: e.seen.ref, external: e.seen.external) else {
                if e.deleted { continue }
                let list = ledger.lists.first { $0.id == e.seen.list }
                // Signed out of the account, or not back in yet: that is no deletion.
                if let list, !sources.contains(list.source) { continue }
                let since = e.missingSince ?? now
                ledger.entries[n].missingSince = since
                let grace = present[e.seen.list] == nil ? Engine.listGrace : Engine.itemGrace
                if now.timeIntervalSince(since) >= grace {
                    ledger.entries[n].deleted = true; ledger.entries[n].touched = true
                    note(e, "deleted")
                }
                continue
            }
            if e.deleted { ledger.entries[n].deleted = false; note(e, "reappeared") }
            ledger.entries[n].missingSince = nil
            // Moved to a list that is not open to us: follow whether it is done and when it is due, not what it says.
            if !ours(i.list) { i.title = e.seen.title; i.notes = e.seen.notes; i.priority = e.seen.priority; i.url = e.seen.url }
            let c = clock(); let was = e.seen; var changed = false
            if was.completed != i.completed { note(e, i.completed ? "completed" : "reopened", completedAt: i.completed ? i.completedAt : nil); changed = true }
            // A repeating reminder moves its own date when it is ticked off.
            if was.due != i.due { note(e, "rescheduled", was.due.map(c.text), i.due.map(c.text)); changed = true }
            if Engine.plain(was.title) != Engine.plain(i.title) { note(e, "edited", was.title, i.title); changed = true }
            else if Engine.plain(was.notes) != Engine.plain(i.notes) || was.priority != i.priority { note(e, "edited"); changed = true }
            if was.list != i.list { note(e, "moved", title(of: was.list), title(of: i.list)); changed = true }
            if changed { ledger.entries[n].touched = true }
            ledger.entries[n].seen = i
        }
        ledger.changes.removeAll { now.timeIntervalSince($0.at) > Engine.changeDays * 86400 }
        // Past its days the copy goes; the key stays, so that nothing comes back by itself.
        for n in ledger.entries.indices {
            guard let t = ledger.entries[n].trashedAt, now.timeIntervalSince(t) > Engine.trashDays * 86400 else { continue }
            var gone = Item(); gone.list = ledger.entries[n].seen.list
            ledger.entries[n].seen = gone; ledger.entries[n].written = gone
            ledger.entries[n].trashedAt = nil; ledger.entries[n].deleted = true
        }
        ledger.entries.removeAll { $0.deleted && $0.key == nil && $0.seen.ref.isEmpty }
    }

    private func note(_ e: Entry, _ what: String, _ from: String? = nil, _ to: String? = nil, completedAt: Date? = nil) {
        ledger.seq += 1
        ledger.changes.append(Change(seq: ledger.seq, at: clock().now, id: e.id, key: e.key, change: what, title: e.seen.title, from: from, to: to, completedAt: completedAt))
    }
}
