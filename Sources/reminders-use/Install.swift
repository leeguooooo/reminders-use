import Core
import Foundation

/// What concerns the installation, and needs neither the app nor the network's word on anything but a version.
enum Install {
    static func run(_ exe: String, _ args: [String], quiet: Bool) throws -> (Int32, String) {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: exe); p.arguments = args
        if quiet { p.standardOutput = out; p.standardError = FileHandle.nullDevice }
        try p.run()
        let d = quiet ? out.fileHandleForReading.readDataToEndOfFile() : Data()
        p.waitUntilExit()
        return (p.terminationStatus, String(decoding: d, as: UTF8.self))
    }

    static func upgrade(app: URL, current: String, check: Bool, json: Bool) throws -> Int32 {
        let (code, page) = try run("/usr/bin/curl", ["-fsSL", "-m", "20", "-o", "/dev/null", "-w", "%{url_effective}", "https://github.com/leeguooooo/reminders-use/releases/latest"], quiet: true)
        guard code == 0, let tag = page.split(separator: "/").last, tag.hasPrefix("v") else { throw Fail(.system, "github.com") }
        let latest = String(tag.dropFirst()), newer = current.compare(latest, options: .numeric) == .orderedAscending
        if json { print("{\"available\":\(newer),\"current\":\"\(current)\",\"latest\":\"\(latest)\",\"ok\":true}") } else { print(newer ? "\(current) -> \(latest)" : current) }
        if check || !newer { return 0 }
        return try run("/bin/sh", [app.path + "/Contents/Resources/install.sh"], quiet: json).0
    }

    /// Beside each agent that is on this Mac. A folder that is someone else's work stays as it is.
    static func skill(app: URL) throws {
        let fm = FileManager.default, text = try Data(contentsOf: app.appendingPathComponent("Contents/Resources/SKILL.md"))
        for host in [".claude", ".codex"] {
            let home = NSHomeDirectory() + "/" + host, dir = home + "/skills/reminders-use"
            guard fm.fileExists(atPath: home) else { continue }
            if (try? fm.destinationOfSymbolicLink(atPath: dir)) != nil { continue }
            if let have = try? fm.contentsOfDirectory(atPath: dir), !have.allSatisfy({ $0 == "SKILL.md" || $0 == ".DS_Store" }) { continue }
            try fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try text.write(to: URL(fileURLWithPath: dir + "/SKILL.md"), options: .atomic)
            print(dir)
        }
    }
}
