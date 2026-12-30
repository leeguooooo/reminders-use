// Authorization probe. One executable, two roles:
//   client  (terminal, launchd job, another app) sends its argv over a Unix socket
//   host    (same binary, started by LaunchServices with --host) owns the EventKit grant
// LaunchServices makes the host its own responsible process, so macOS asks and
// records the grant for this app, whoever ran the client. Public API only.
import AppKit
import EventKit
import Darwin

let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
let dir = NSHomeDirectory() + "/Library/Application Support/reminders-use"
let sockPath = dir + "/host.sock"

func die(_ s: String) -> Never { FileHandle.standardError.write((s + "\n").data(using: .utf8)!); exit(1) }
func json(_ o: [String: Any]) -> Data { try! JSONSerialization.data(withJSONObject: o, options: [.sortedKeys]) + Data([10]) }

func withAddr<T>(_ f: (UnsafePointer<sockaddr>, socklen_t) -> T) -> T {
    var a = sockaddr_un()
    a.sun_family = sa_family_t(AF_UNIX)
    let bytes = Array(sockPath.utf8)
    precondition(bytes.count < MemoryLayout.size(ofValue: a.sun_path))
    withUnsafeMutableBytes(of: &a.sun_path) { $0.copyBytes(from: bytes) }
    return withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { f($0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }
}
func readLine(_ fd: Int32) -> Data {
    var out = Data(); var b = [UInt8](repeating: 0, count: 4096)
    while !out.contains(10) { let n = read(fd, &b, b.count); if n <= 0 { break }; out.append(contentsOf: b[0..<n]) }
    return out
}
func send(_ fd: Int32, _ d: Data) { d.withUnsafeBytes { p in var o = 0; while o < p.count { let n = write(fd, p.baseAddress! + o, p.count - o); if n <= 0 { return }; o += n } } }

// MARK: host
final class Host: @unchecked Sendable {
    let store = EKEventStore()
    var last = Date()
    var busy = false
    func status() -> String {
        switch EKEventStore.authorizationStatus(for: .reminder) {
        case .notDetermined: return "notDetermined"
        case .fullAccess: return "fullAccess"
        case .denied: return "denied"
        case .restricted: return "restricted"
        case .writeOnly: return "writeOnly"
        @unknown default: return "unknown"
        }
    }
    func base() -> [String: Any] { ["status": status(), "hostPid": getpid(), "hostParent": getppid(), "hostVersion": version, "bundle": Bundle.main.bundleIdentifier ?? "none"] }
    func ask() -> [String: Any] {
        let sem = DispatchSemaphore(value: 0); var err = ""
        store.requestFullAccessToReminders { _, e in err = e.map { "\($0)" } ?? ""; sem.signal() }
        sem.wait()
        var r = base(); if !err.isEmpty { r["error"] = err }; return r
    }
    /// Makes its own list, adds, reads back, deletes that list. Never reads another list.
    func roundtrip() -> [String: Any] {
        var r = base()
        guard status() == "fullAccess" else { return r }
        let list = EKCalendar(for: .reminder, eventStore: store)
        list.title = "reminders-use 授权测试 " + UUID().uuidString.prefix(8)
        list.source = store.sources.first { $0.sourceType == .local } ?? store.defaultCalendarForNewReminders()?.source
        do {
            try store.saveCalendar(list, commit: true)
            defer { do { try store.removeCalendar(list, commit: true); r["listRemoved"] = true } catch { r["listRemoved"] = "\(error)" } }
            let item = EKReminder(eventStore: store)
            item.title = "probe"; item.calendar = list
            try store.save(item, commit: true)
            let sem = DispatchSemaphore(value: 0); var n = -1
            store.fetchReminders(matching: store.predicateForReminders(in: [list])) { n = $0?.count ?? -1; sem.signal() }
            sem.wait()
            r["readBack"] = n
        } catch { r["error"] = "\(error)" }
        r["listLeft"] = store.calendar(withIdentifier: list.calendarIdentifier) != nil
        return r
    }
    func serve() {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        unlink(sockPath)
        let s = socket(AF_UNIX, SOCK_STREAM, 0)
        umask(0o077)
        guard withAddr({ bind(s, $0, $1) }) == 0, listen(s, 16) == 0 else { die("bind: \(errno)") }
        Thread.detachNewThread { [self] in
            while true {
                let c = accept(s, nil, nil); if c < 0 { continue }
                var u: uid_t = 0, g: gid_t = 0
                guard getpeereid(c, &u, &g) == 0, u == getuid() else { close(c); continue }
                last = Date(); busy = true
                let q = (try? JSONSerialization.jsonObject(with: readLine(c)) as? [String: Any]) ?? [:]
                switch q["op"] as? String {
                case "status": send(c, json(base()))
                case "ask": send(c, json(ask()))
                case "roundtrip": send(c, json(roundtrip()))
                case "quit": send(c, json(base())); close(c); unlink(sockPath); exit(0)
                default: send(c, json(["error": "unknown op"]))
                }
                close(c); last = Date(); busy = false
            }
        }
        Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [self] _ in
            if !busy, Date().timeIntervalSince(last) > 60 { unlink(sockPath); exit(0) }
        }
    }
}

// MARK: client
func connectHost() -> Int32? {
    let s = socket(AF_UNIX, SOCK_STREAM, 0)
    if withAddr({ connect(s, $0, $1) }) == 0 { return s }
    close(s); return nil
}
func client(_ op: String) {
    signal(SIGPIPE, SIG_IGN)
    let t0 = Date(); var cold = false
    var fd = connectHost()
    if fd == nil {
        cold = true
        var buf = [CChar](repeating: 0, count: Int(PATH_MAX)); var n = UInt32(PATH_MAX)
        _NSGetExecutablePath(&buf, &n)
        let exe = URL(fileURLWithPath: String(cString: buf)).resolvingSymlinksInPath()
        let app = exe.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        p.arguments = ["-g", "-j", app.path, "--args", "--host"]
        do { try p.run() } catch { die("open: \(error)") }
        p.waitUntilExit()
        if p.terminationStatus != 0 { die("open exited \(p.terminationStatus)") }
        let end = Date().addingTimeInterval(20)
        while fd == nil && Date() < end { usleep(20_000); fd = connectHost() }
    }
    guard let fd else { die("host did not start") }
    send(fd, json(["op": op]))
    guard var r = try? JSONSerialization.jsonObject(with: readLine(fd)) as? [String: Any] else { die("no answer") }
    r["ms"] = Int(Date().timeIntervalSince(t0) * 1000); r["cold"] = cold; r["clientVersion"] = version
    r["directStatus"] = EKEventStore.authorizationStatus(for: .reminder).rawValue
    FileHandle.standardOutput.write(json(r))
}

if CommandLine.arguments.contains("--host") {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let h = Host()
    h.serve()
    withExtendedLifetime(h) { app.run() }
} else {
    client(CommandLine.arguments.dropFirst().first ?? "status")
}
