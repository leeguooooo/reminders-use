import Core
import Foundation

// One executable, two roles. Run from anywhere it is the command line, which
// only passes requests on. Started by LaunchServices with --host it is the app,
// answerable for itself, so the grant is its own whoever ran the command.

if CommandLine.arguments.dropFirst().first == "--host" { Host.run() }

func appURL() -> URL {
    var n = UInt32(PATH_MAX), buf = [CChar](repeating: 0, count: Int(PATH_MAX))
    _NSGetExecutablePath(&buf, &n)
    return URL(fileURLWithPath: String(cString: buf)).resolvingSymlinksInPath().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
}
let app = appURL()
// Through a link, Bundle.main is not the app.
let version = Bundle(url: app)?.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"

func ask(_ q: Request) throws -> Reply {
    var q = q
    q.version = version
    let end = Date().addingTimeInterval(30)
    var opened = Date.distantPast
    while Date() < end {
        guard let fd = Wire.connect() else {
            if Date().timeIntervalSince(opened) > 3 {
                opened = Date()
                let p = Process()
                p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
                p.arguments = ["-g", "-j", app.path, "--args", "--host"]
                p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
                try p.run()
                p.waitUntilExit()
            }
            usleep(20_000)
            continue
        }
        defer { close(fd) }
        Wire.write(fd, try Wire.encoder().encode(q))
        let d = Wire.read(fd)
        // It quit as we came in: nothing was read, so nothing was done.
        if d.isEmpty { if q.command == "quit" { return Reply() }; throw Fail(.hostDown) }
        let r = try Wire.decoder().decode(Reply.self, from: d)
        if r.restart == true { if q.command == "quit" { return Reply() }; usleep(100_000); continue }
        return r
    }
    throw Fail(.hostDown)
}

signal(SIGPIPE, SIG_IGN)
let argv = Array(CommandLine.arguments.dropFirst())
let env = ProcessInfo.processInfo.environment
var options = Options()
options.json = argv.contains("--json")
var reply: Reply
var exitCode: Int32 = 0
do {
    var (q, o) = try parse(argv)
    options = o
    let l = Lang.pick(o.lang ?? env["REMINDERS_USE_LANG"], Locale.preferredLanguages)
    if o.help { print(Words.help(l)); exit(0) }
    if q.command == "version" { print(o.json ? "{\"ok\":true,\"version\":\"\(version)\"}" : version); exit(0) }
    if q.command == "upgrade" { exit(try Install.upgrade(app: app, current: version, check: q.text == "check", json: o.json)) }
    if q.command == "skill" { try Install.skill(app: app); exit(0) }
    if q.notes == "-" { q.notes = String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self) }
    reply = try ask(q)
} catch { reply = Reply(error as? Fail ?? Fail(.system, error.localizedDescription)) }

let lang = Lang.pick(options.lang ?? env["REMINDERS_USE_LANG"], Locale.preferredLanguages)
if let p = reply.error {
    reply.error?.message = Words.problem(p, lang)
    exitCode = Fail(p.code).exit
} else if !reply.ok { exitCode = 3 }
if options.json {
    print(String(decoding: try Wire.encoder(true).encode(reply), as: UTF8.self))
} else if reply.ok || reply.status != nil { print(render(reply, lang)) } else { FileHandle.standardError.write(Data((render(reply, lang) + "\n").utf8)) }
exit(exitCode)
