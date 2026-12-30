import Foundation

public struct Options: Equatable, Sendable {
    public var json = false
    public var lang: String?
    public var help = false
    public init() {}
}

/// Reads the command line. "-" as notes means standard input.
public func parse(_ argv: [String]) throws -> (Request, Options) {
    var o = Options(), q = Request(), words: [String] = [], literal = false
    var a = argv[...]
    var used: Set<String> = []
    func value(_ flag: String) throws -> String {
        guard let v = a.popFirst() else { throw Fail(.usage, flag) }
        return v
    }
    while var w = a.popFirst() {
        if literal || w == "-" || !w.hasPrefix("-") { words.append(w); continue }
        if w == "--" { literal = true; continue }
        if w.hasPrefix("--"), let eq = w.firstIndex(of: "=") { a = [String(w[w.index(after: eq)...])] + a; w = String(w[..<eq])
            guard ["--lang", "--key", "--key-prefix", "--list", "--title", "--notes", "--due", "--priority", "--since"].contains(w) else { throw Fail(.usage, w) }
        }
        used.insert(w)
        switch w {
        case "--json": o.json = true
        case "--help", "-h": o.help = true
        case "--version", "-V": words.insert("version", at: 0)
        case "--lang": o.lang = try value(w)
        case "--key": q.key = try value(w)
        case "--key-prefix": q.keyPrefix = try value(w)
        case "--list": q.list = try value(w)
        case "--title": q.title = try value(w)
        case "--notes": q.notes = try value(w)
        case "--due": q.due = try value(w)
        case "--no-due": q.noDue = true
        case "--priority": q.priority = try value(w)
        case "--done": q.includeDone = true
        case "--if-untouched": q.ifUntouched = true
        case "--check": break
        case "--since":
            guard let n = Int(try value(w)), n >= 0 else { throw Fail(.usage, w) }
            q.since = n
        default: throw Fail(.usage, w)
        }
    }
    guard let c = words.first else { o.help = true; return (q, o) }
    q.command = c
    var rest = Array(words.dropFirst())
    if o.help { return (q, o) }
    let flags: [String: Set<String>] = [
        "lists": [], "add": ["--key", "--list", "--notes", "--due", "--priority"], "show": ["--key", "--list", "--done"],
        "edit": ["--key", "--list", "--title", "--notes", "--due", "--no-due", "--priority", "--if-untouched"],
        "claim": ["--key", "--title", "--due"],
        "done": ["--key", "--if-untouched"], "undo": ["--key", "--if-untouched"], "rm": ["--key", "--if-untouched"], "restore": ["--key"], "trash": [],
        "search": ["--list", "--done"], "today": ["--list", "--done"], "overdue": ["--list"], "changes": ["--since", "--key-prefix"],
        "status": [], "authorize": [], "upgrade": ["--check"], "skill": [], "quit": [], "version": [], "help": [],
    ]
    guard let known = flags[c] else { throw Fail(.usage, c) }
    if let bad = used.subtracting(known).subtracting(["--json", "--lang", "--version", "-V"]).sorted().first { throw Fail(.usage, bad) }
    switch c {
    case "help": o.help = true
    case "lists":
        if let sub = rest.first {
            guard ["create", "open", "close", "rm"].contains(sub), rest.count == 2 else { throw Fail(.usage, "lists " + sub) }
            q.command = "lists " + sub; q.text = rest[1]
        }
    case "skill": guard rest == ["install"] else { throw Fail(.usage, "skill") }
    case "upgrade":
        if let x = rest.first { throw Fail(.usage, x) }
        q.text = used.contains("--check") ? "check" : nil
    case "add":
        guard rest.count == 1 else { throw Fail(.usage, rest.isEmpty ? "add" : rest[1]) }
        q.text = rest[0]
    case "search":
        guard !rest.isEmpty else { throw Fail(.usage, "search") }
        q.text = rest.joined(separator: " ")
    case "claim":
        guard q.key != nil, q.title != nil, rest.count <= 1 else { throw Fail(.usage, "claim") }
        q.ids = rest
    case "show", "edit", "done", "undo", "rm", "restore":
        if q.key != nil, let x = rest.first { throw Fail(.usage, x) }
        if c != "show", q.key == nil, rest.isEmpty { throw Fail(.usage, c) }
        if c == "edit", rest.count > 1 { rest.removeFirst(); throw Fail(.usage, rest[0]) }
        if q.noDue, q.due != nil { throw Fail(.usage, "--no-due") }
        q.ids = rest
    default: if let x = rest.first { throw Fail(.usage, x) }
    }
    if q.key?.isEmpty ?? false { throw Fail(.usage, "--key") }
    return (q, o)
}
