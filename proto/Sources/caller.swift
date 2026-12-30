// Stand-in for an app such as Shikigami: runs the CLI and writes what it said.
import Foundation
let a = CommandLine.arguments
let p = Process(); let o = Pipe()
p.executableURL = URL(fileURLWithPath: a[1]); p.arguments = [a[2]]
p.standardOutput = o; p.standardError = o
try p.run()
let d = o.fileHandleForReading.readDataToEndOfFile()
p.waitUntilExit()
try d.write(to: URL(fileURLWithPath: a[3]))
