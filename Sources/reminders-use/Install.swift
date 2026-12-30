import Core
import CryptoKit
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
        guard code == 0, let tag = page.split(separator: "/").last, tag.hasPrefix("v") else {
            FileHandle.standardError.write(Data("reminders-use: could not check github.com for a new version\n".utf8))
            return 2
        }
        let latest = String(tag.dropFirst()), newer = current.compare(latest, options: .numeric) == .orderedAscending
        // Read by programs (the `use` manager of this family), so the same words in every language.
        if json {
            let skills = plugin ? "[{\"channel\":\"claude-plugin\",\"update\":\"claude \(pluginUpdate.joined(separator: " "))\"}]" : "[]"
            print("{\"current\":\"\(current)\",\"latest\":\"\(latest)\",\"name\":\"reminders-use\",\"ok\":true,\"skills\":\(skills),\"update_available\":\(newer)}")
        } else { print(newer ? "reminders-use \(current) -> \(latest)" : "reminders-use \(current) is up to date") }
        if check || !newer { return 0 }
        let code2 = try run("/bin/sh", [app.path + "/Contents/Resources/install.sh"], quiet: json).0
        if code2 == 0, plugin, (try? run("/usr/bin/env", ["claude"] + pluginUpdate, quiet: json).0) != 0, !json { print("claude " + pluginUpdate.joined(separator: " ")) }
        return code2
    }
    private static let pluginUpdate = ["plugin", "update", "reminders-use@leeguooooo-plugins"]
    /// Claude Code has the skill from the plugin already.
    private static var plugin: Bool {
        (try? String(contentsOfFile: NSHomeDirectory() + "/.claude/plugins/installed_plugins.json", encoding: .utf8))?.contains("\"reminders-use@") ?? false
    }

    private static let stamp = ".reminders-use-release"
    /// Beside each agent that is on this Mac. A folder that is someone else's work stays as it is.
    static func skill(app: URL) throws {
        let fm = FileManager.default, text = try Data(contentsOf: app.appendingPathComponent("Contents/Resources/SKILL.md"))
        for host in [".claude", ".codex"] {
            let home = NSHomeDirectory() + "/" + host, dir = home + "/skills/reminders-use"
            guard fm.fileExists(atPath: home), !(host == ".claude" && plugin) else { continue }
            if (try? fm.destinationOfSymbolicLink(atPath: dir)) != nil { continue }
            if let have = try? fm.contentsOfDirectory(atPath: dir), !have.allSatisfy({ ["SKILL.md", ".DS_Store", stamp].contains($0) }) { continue }
            try fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try text.write(to: URL(fileURLWithPath: dir + "/SKILL.md"), options: .atomic)
            // Tells the `use` manager that this copy is the installer's, not the user's own work.
            let sum = SHA256.hash(data: text).map { String(format: "%02x", $0) }.joined()
            try Data("skill_sha256=\(sum)\n".utf8).write(to: URL(fileURLWithPath: dir + "/" + stamp), options: .atomic)
            print(dir)
        }
    }
}
