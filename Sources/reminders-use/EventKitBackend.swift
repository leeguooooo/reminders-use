import Core
import EventKit

/// Reminders through public EventKit.
final class EventKitBackend: Backend {
    let store = EKEventStore()

    static var access: String {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .fullAccess: return "granted"
        case .notDetermined: return "not_asked"
        case .restricted: return "restricted"
        default: return "denied"
        }
    }
    func ask() {
        let sem = DispatchSemaphore(value: 0)
        store.requestFullAccessToReminders { _, _ in sem.signal() }
        sem.wait()
        store.reset()
    }

    func refresh() { store.refreshSourcesIfNecessary() }
    func sources() -> [String] { store.sources.map(\.sourceIdentifier) }
    func lists() -> [ListInfo] {
        store.calendars(for: .reminder).map { ListInfo(id: $0.calendarIdentifier, title: $0.title, source: $0.source?.sourceIdentifier ?? "", writable: $0.allowsContentModifications && !$0.isSubscribed) }
    }

    /// Where the user's own new reminders go, else iCloud, else this Mac: not every account takes a new list.
    func createList(_ title: String) throws -> ListInfo {
        var sources = [store.defaultCalendarForNewReminders()?.source].compactMap { $0 }
        sources += store.sources.filter { $0.sourceType == .calDAV && $0.title == "iCloud" } + store.sources.filter { $0.sourceType == .local }
        var last: Error = Fail(.system, "no account takes a new list")
        for s in sources {
            let c = EKCalendar(for: .reminder, eventStore: store)
            c.title = title; c.source = s
            do {
                try store.saveCalendar(c, commit: true)
                return ListInfo(id: c.calendarIdentifier, title: c.title, source: s.sourceIdentifier, writable: true)
            } catch { last = error }
        }
        throw last
    }
    func removeList(_ id: String) throws {
        guard let c = store.calendar(withIdentifier: id) else { return }
        try store.removeCalendar(c, commit: true)
    }

    func items(in lists: [String]) throws -> [Item] {
        let cals = lists.compactMap { store.calendar(withIdentifier: $0) }
        // An empty choice would mean every list.
        if cals.isEmpty { return [] }
        let sem = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var got: [EKReminder]?
        store.fetchReminders(matching: store.predicateForReminders(in: cals)) { got = $0; sem.signal() }
        sem.wait()
        guard let got else { throw Fail(.system, "fetch") }
        return got.map(EventKitBackend.item)
    }
    func item(ref: String, external: String) -> Item? {
        if !ref.isEmpty, let r = store.calendarItem(withIdentifier: ref) as? EKReminder { return EventKitBackend.item(r) }
        if external.isEmpty { return nil }
        return store.calendarItems(withExternalIdentifier: external).lazy.compactMap { $0 as? EKReminder }.first.map(EventKitBackend.item)
    }

    func create(_ i: Item) throws -> Item {
        let r = EKReminder(eventStore: store)
        guard let c = store.calendar(withIdentifier: i.list) else { throw Fail(.listMissing) }
        r.calendar = c; r.title = i.title; r.notes = i.notes.isEmpty ? nil : i.notes
        r.priority = i.priority; r.url = i.url.flatMap(URL.init(string:))
        r.dueDateComponents = i.due.map(EventKitBackend.components)
        for a in i.alarms { if let t = a.at { r.addAlarm(EKAlarm(absoluteDate: t)) } else if let o = a.offset { r.addAlarm(EKAlarm(relativeOffset: o)) } }
        if i.alarms.isEmpty, case .at(let t) = i.due { r.addAlarm(EKAlarm(absoluteDate: t)) }
        for x in i.rules { if let rule = EventKitBackend.rule(x) { r.addRecurrenceRule(rule) } }
        if i.completed { r.isCompleted = true; if let t = i.completedAt { r.completionDate = t } }
        try store.save(r, commit: true)
        return EventKitBackend.item(r)
    }
    func apply(_ p: Patch, to ref: String) throws -> Item {
        guard let r = store.calendarItem(withIdentifier: ref) as? EKReminder else { throw Fail(.notFound) }
        if let x = p.title { r.title = x }
        if let x = p.notes { r.notes = x.isEmpty ? nil : x }
        if let x = p.priority { r.priority = x }
        if let due = p.due {
            // The alert at the old time goes with it; others the user set stay.
            if case .at(let old) = EventKitBackend.due(r) { for a in r.alarms ?? [] where a.absoluteDate.map({ abs($0.timeIntervalSince(old)) < 60 }) ?? false { r.removeAlarm(a) } }
            r.dueDateComponents = due.map(EventKitBackend.components)
            if case .at(let t) = due { r.addAlarm(EKAlarm(absoluteDate: t)) }
        }
        if let x = p.list {
            guard let c = store.calendar(withIdentifier: x) else { throw Fail(.listMissing) }
            r.calendar = c
        }
        if let x = p.completed { r.isCompleted = x }
        do { try store.save(r, commit: true) } catch { store.reset(); throw error }
        return EventKitBackend.item(r)
    }
    func remove(_ ref: String) throws {
        guard let r = store.calendarItem(withIdentifier: ref) as? EKReminder else { throw Fail(.notFound) }
        try store.remove(r, commit: true)
    }

    // MARK: to and from EventKit

    static func item(_ r: EKReminder) -> Item {
        var i = Item()
        i.ref = r.calendarItemIdentifier; i.external = r.calendarItemExternalIdentifier ?? ""
        i.list = r.calendar?.calendarIdentifier ?? ""
        i.title = r.title ?? ""; i.notes = r.notes ?? ""; i.due = due(r); i.priority = r.priority
        i.url = r.url?.absoluteString; i.completed = r.isCompleted; i.completedAt = r.completionDate
        for a in r.alarms ?? [] {
            if a.structuredLocation != nil { i.lossy = true } else if let t = a.absoluteDate { i.alarms.append(Alarm(at: t)) } else { i.alarms.append(Alarm(offset: a.relativeOffset)) }
        }
        i.rules = (r.recurrenceRules ?? []).map(rule)
        return i
    }
    static func due(_ r: EKReminder) -> Due? {
        guard let c = r.dueDateComponents, let y = c.year, let m = c.month, let d = c.day else { return nil }
        guard c.hour != nil else { return .day(String(format: "%04d-%02d-%02d", y, m, d)) }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = c.timeZone ?? .current
        return cal.date(from: DateComponents(year: y, month: m, day: d, hour: c.hour, minute: c.minute ?? 0)).map { .at($0) }
    }
    static func components(_ due: Due) -> DateComponents {
        let cal = Calendar(identifier: .gregorian)
        switch due {
        case .day(let s):
            let p = s.split(separator: "-").compactMap { Int($0) }
            var c = DateComponents(); c.calendar = cal
            if p.count == 3 { c.year = p[0]; c.month = p[1]; c.day = p[2] }
            return c
        case .at(let t): return cal.dateComponents([.calendar, .timeZone, .year, .month, .day, .hour, .minute], from: t)
        }
    }
    static func rule(_ r: EKRecurrenceRule) -> Rule {
        var x = Rule()
        x.frequency = r.frequency.rawValue; x.interval = r.interval
        x.until = r.recurrenceEnd?.endDate
        if let n = r.recurrenceEnd?.occurrenceCount, n > 0 { x.count = n }
        x.days = r.daysOfTheWeek?.map { .init(day: $0.dayOfTheWeek.rawValue, week: $0.weekNumber) }
        x.monthDays = r.daysOfTheMonth?.map(\.intValue); x.months = r.monthsOfTheYear?.map(\.intValue)
        x.weeks = r.weeksOfTheYear?.map(\.intValue); x.yearDays = r.daysOfTheYear?.map(\.intValue); x.positions = r.setPositions?.map(\.intValue)
        return x
    }
    static func rule(_ x: Rule) -> EKRecurrenceRule? {
        guard let f = EKRecurrenceFrequency(rawValue: x.frequency) else { return nil }
        func n(_ a: [Int]?) -> [NSNumber]? { a?.map { NSNumber(value: $0) } }
        let end = x.until.map { EKRecurrenceEnd(end: $0) } ?? x.count.map { EKRecurrenceEnd(occurrenceCount: $0) }
        let days = x.days?.compactMap { d in EKWeekday(rawValue: d.day).map { EKRecurrenceDayOfWeek($0, weekNumber: d.week) } }
        return EKRecurrenceRule(recurrenceWith: f, interval: max(1, x.interval), daysOfTheWeek: days, daysOfTheMonth: n(x.monthDays), monthsOfTheYear: n(x.months), weeksOfTheYear: n(x.weeks), daysOfTheYear: n(x.yearDays), setPositions: n(x.positions), end: end)
    }
}
