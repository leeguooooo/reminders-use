import Foundation

public struct Clock {
    public var now: Date
    public var calendar: Calendar
    public init(now: Date = Date(), zone: TimeZone = .current) {
        self.now = now
        calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
    }

    public func day(_ t: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: t)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    public var today: String { day(now) }

    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0, zone: TimeZone? = nil) -> Date? {
        var cal = calendar
        if let zone { cal.timeZone = zone }
        let c = DateComponents(year: y, month: m, day: d, hour: h, minute: min)
        guard let t = cal.date(from: c) else { return nil }
        // The calendar turns Feb 30 into Mar 2; that is not what was asked.
        let b = cal.dateComponents([.year, .month, .day], from: t)
        return b.year == y && b.month == m && b.day == d && (0..<24).contains(h) && (0..<60).contains(min) ? t : nil
    }

    /// today, tomorrow, +3d, 2026-01-02, 2026-01-02T15:00, with Z or an offset if wanted.
    public func parse(_ text: String) throws -> Due {
        let s = text.trimmingCharacters(in: .whitespaces)
        let start = calendar.startOfDay(for: now)
        func plus(_ n: Int) -> Due { .day(day(calendar.date(byAdding: .day, value: n, to: start)!)) }
        switch s.lowercased() {
        case "today": return plus(0)
        case "tomorrow": return plus(1)
        default: break
        }
        if let m = s.wholeMatch(of: /\+(\d{1,4})d/) { return plus(Int(m.1)!) }
        guard let m = s.wholeMatch(of: /(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2})(?::\d{2})?(Z|[+-]\d{2}:?\d{2})?)?/) else { throw Fail(.badDate, text) }
        let (y, mo, d) = (Int(m.1)!, Int(m.2)!, Int(m.3)!)
        guard let hs = m.4, let ms = m.5 else {
            guard date(y, mo, d) != nil else { throw Fail(.badDate, text) }
            return .day(String(s.prefix(10)))
        }
        var zone: TimeZone?
        if let z = m.6 {
            if z == "Z" { zone = TimeZone(secondsFromGMT: 0) } else {
                let n = z.dropFirst().filter(\.isNumber)
                let secs = Int(n.prefix(2))! * 3600 + Int(n.suffix(2))! * 60
                zone = TimeZone(secondsFromGMT: z.first == "-" ? -secs : secs)
            }
            if zone == nil { throw Fail(.badDate, text) }
        }
        guard let t = date(y, mo, d, Int(hs)!, Int(ms)!, zone: zone) else { throw Fail(.badDate, text) }
        return .at(t)
    }

    public func text(_ due: Due) -> String {
        switch due {
        case .day(let s): return s
        case .at(let t):
            let f = ISO8601DateFormatter()
            f.timeZone = calendar.timeZone
            return f.string(from: t)
        }
    }
    public func dueToday(_ due: Due) -> Bool {
        switch due {
        case .day(let s): return s == today
        case .at(let t): return day(t) == today
        }
    }
    public func overdue(_ due: Due) -> Bool {
        switch due {
        case .day(let s): return s < today
        case .at(let t): return t < now
        }
    }
    func order(_ due: Due?) -> String {
        guard let due else { return "9999" }
        switch due {
        case .day(let s): return s + "T99"
        case .at(let t):
            let c = calendar.dateComponents([.hour, .minute], from: t)
            return day(t) + String(format: "T%02d:%02d", c.hour!, c.minute!)
        }
    }
}
