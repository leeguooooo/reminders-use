import AppKit
import Core

/// The app: holds the grant, does the work, quits when idle.
final class Host: @unchecked Sendable {
    private let backend = EventKitBackend()
    private var engine: Engine?
    /// One change at a time; a window waiting for the user holds up nobody else.
    private let work = NSLock(), window = NSLock(), count = NSLock()
    private var busy = 0, last = Date()

    static func run() -> Never {
        signal(SIGPIPE, SIG_IGN)
        umask(0o077)
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let h = Host()
        h.serve()
        withExtendedLifetime(h) { app.run() }
        exit(0)
    }

    private func serve() {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: Place.dir, withIntermediateDirectories: true)
        guard chmod(Place.dir, 0o700) == 0 else { exit(1) }
        // Two at once would each keep their own record.
        let lock = Darwin.open(Place.dir + "/host.lock", O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard lock >= 0, flock(lock, LOCK_EX | LOCK_NB) == 0 else { exit(0) }
        unlink(Place.socket)
        let s = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard Wire.address({ bind(s, $0, $1) }) == 0, listen(s, 32) == 0 else { exit(1) }
        Thread.detachNewThread { [self] in
            while true {
                let c = accept(s, nil, nil)
                if c < 0 { usleep(10_000); continue }
                guard Wire.sameUser(c) else { close(c); continue }
                count.withLock { busy += 1 }
                Thread.detachNewThread { [self] in
                    // One that connects and says nothing must not keep the app up.
                    var t = timeval(tv_sec: 10, tv_usec: 0)
                    setsockopt(c, SOL_SOCKET, SO_RCVTIMEO, &t, socklen_t(MemoryLayout<timeval>.size))
                    let q = try? Wire.decoder().decode(Request.self, from: Wire.read(c))
                    let r = q.map(answer) ?? Reply(Fail(.usage))
                    if let d = try? Wire.encoder().encode(r) { Wire.write(c, d) }
                    close(c)
                    count.withLock { busy -= 1; last = Date() }
                    if r.restart == true { quit() }
                }
            }
        }
        Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [self] _ in
            if count.withLock({ busy == 0 && Date().timeIntervalSince(last) > 60 }) { quit() }
        }
    }
    /// Not in the middle of a change.
    private func quit() -> Never { work.lock(); unlink(Place.socket); exit(0) }

    private func answer(_ q: Request) -> Reply {
        if q.command == "quit" || q.version != Place.version { var r = Reply(); r.restart = true; return r }
        if q.command == "authorize", EventKitBackend.access == "not_asked" { window.withLock { backend.ask() } }
        let access = EventKitBackend.access
        if q.command == "status" || q.command == "authorize" {
            var r = Reply()
            r.ok = q.command == "status" || access == "granted"
            let titles = access == "granted" ? work.withLock { (try? ready())?.ownTitles ?? [] } : []
            r.status = StatusView(access: access, version: Place.version, lists: titles, next: ["not_asked": "authorize", "denied": "open_settings"][access])
            return r
        }
        // Without access every reminder would look deleted.
        guard access == "granted" else { return Reply(Fail(.notAuthorized)) }
        do {
            if q.command == "lists open" { return try open(q) }
            return try work.withLock { try ready().run(q) }
        } catch { return Reply(error as? Fail ?? Fail(.system, error.localizedDescription)) }
    }

    private func ready() throws -> Engine {
        if let engine { return engine }
        guard let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Place.group) else { throw Fail(.state, Place.group) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let e = try Engine(backend: backend, file: dir.appendingPathComponent("state.json"))
        engine = e
        return e
    }

    /// Only the user, in this window, opens a list that is theirs.
    private func open(_ q: Request) throws -> Reply {
        try window.withLock {
            let (list, already) = try work.withLock { try ready().toOpen(q.text) }
            if !already {
                let yes = DispatchQueue.main.sync { MainActor.assumeIsolated { Host.consent(list.title) } }
                if !yes { throw Fail(.listRefused, list.title) }
            }
            return try work.withLock { try ready().opened(list) }
        }
    }
    @MainActor private static func consent(_ list: String) -> Bool {
        let w = Words.consent(list, Lang.pick(nil, Locale.preferredLanguages))
        let a = NSAlert()
        a.messageText = w.0; a.informativeText = w.1
        // The first is what Return presses: no.
        a.addButton(withTitle: w.3)
        a.addButton(withTitle: w.2)
        a.window.level = .floating
        NSApp.activate(ignoringOtherApps: true)
        let t = Timer(timeInterval: 300, repeats: false) { _ in MainActor.assumeIsolated { NSApp.abortModal() } }
        RunLoop.main.add(t, forMode: .modalPanel)
        defer { t.invalidate() }
        return a.runModal() == .alertSecondButtonReturn
    }
}
