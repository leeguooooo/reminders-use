import Core
import Darwin
import Foundation

enum Place {
    static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
    static let dir = NSHomeDirectory() + "/Library/Application Support/reminders-use"
    static let socket = dir + "/host.sock"
    /// Lists opened to us are noted here, so other programs should not write it:
    /// macOS asks the user before one that is not of this team gets into a group container.
    static let group = "6ZPXG4KVVS.com.leeguooooo.reminders-use"
}

enum Wire {
    static func address<T>(_ f: (UnsafePointer<sockaddr>, socklen_t) -> T) -> T? {
        var a = sockaddr_un()
        a.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(Place.socket.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: a.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &a.sun_path) { $0.copyBytes(from: bytes) }
        return withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { f($0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }
    }
    static func connect() -> Int32? {
        let s = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        if address({ Darwin.connect(s, $0, $1) }) == 0, sameUser(s) { return s }
        close(s)
        return nil
    }
    static func sameUser(_ s: Int32) -> Bool {
        var u: uid_t = 0, g: gid_t = 0
        return getpeereid(s, &u, &g) == 0 && u == getuid()
    }
    /// One line of JSON each way.
    static func read(_ fd: Int32) -> Data {
        var out = Data(), b = [UInt8](repeating: 0, count: 65536)
        while out.count < 4 << 20 {
            let n = Darwin.read(fd, &b, b.count)
            if n < 0, errno == EINTR { continue }
            if n <= 0 { break }
            out.append(contentsOf: b[0..<n])
            if b[n - 1] == 10 { break }
        }
        return out
    }
    static func write(_ fd: Int32, _ d: Data) {
        let d = d + Data([10])
        d.withUnsafeBytes { p in
            var o = 0
            while o < p.count {
                let n = Darwin.write(fd, p.baseAddress! + o, p.count - o)
                if n < 0, errno == EINTR { continue }
                if n <= 0 { return }
                o += n
            }
        }
    }
    static func encoder(_ pretty: Bool = false) -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = pretty ? [.sortedKeys, .withoutEscapingSlashes, .prettyPrinted] : [.sortedKeys, .withoutEscapingSlashes]
        return e
    }
    static func decoder() -> JSONDecoder { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }
}
