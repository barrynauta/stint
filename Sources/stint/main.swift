import Foundation
import StintCore

// stint: the command line side of the contract (CONTRACT.md). Changes the status file itself, under its lock,
// so it works with or without the app. `start` then opens the Stint app (in the background) when it is not
// running, because the app is what shows the timer and plays the sounds.

let usage = """
usage:
  stint start [<task>] [--focus <min>] [--break <min>] [--until <ISO time or HH:mm>] [--from <name>]
  stint stop | pause | resume
  stint task [<task>]        change what the running timer says you work on
  stint status [--json]

stint <command> --help   this text, never an action
a task title that starts with "-" goes after "--": stint start -- -1 file left

exit codes: 0 done, 1 usage, 2 refused (the message says why)
"""

func fail(_ message: String, code: Int32) -> Never {
    FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
    exit(code)
}

/// "15:30" means today at that time (tomorrow if it has passed); anything else must be ISO 8601.
func parseUntil(_ s: String) -> Date? {
    if let d = parseTime(s) { return d }
    let p = s.split(separator: ":").compactMap { Int($0) }
    guard p.count == 2, (0..<24).contains(p[0]), (0..<60).contains(p[1]) else { return nil }
    let cal = Calendar.current
    guard var d = cal.date(bySettingHour: p[0], minute: p[1], second: 0, of: Date()) else { return nil }
    if d <= Date() { d = cal.date(byAdding: .day, value: 1, to: d)! }
    return d
}

func launchApp() {
    let bundleID = "io.github.barrynauta.stint"
    let running = Process()
    running.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
    running.arguments = ["-x", "StintApp"]
    running.standardOutput = Pipe()
    try? running.run(); running.waitUntilExit()
    if running.terminationStatus == 0 { return }
    let open = Process()
    open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    open.arguments = ["-g", "-b", bundleID]
    open.standardError = Pipe()
    try? open.run(); open.waitUntilExit()
    if open.terminationStatus != 0 {
        FileHandle.standardError.write("note: the Stint app is not installed; the timer runs in the status file only\n".data(using: .utf8)!)
    }
}

func clock(_ seconds: Int) -> String { String(format: "%d:%02d", seconds / 60, seconds % 60) }

var args = Array(CommandLine.arguments.dropFirst())
guard let verb = args.first else { fail(usage, code: 1) }
args.removeFirst()
// Help anywhere on the line wins: `stint start --help` must never start a timer called "--help".
if args.contains("--help") || args.contains("-h") { print(usage); exit(0) }
let files = StintFiles()

/// What is left after the known options: the task text. An unknown option is a usage error, not part of the
/// title. A title that starts with "-" can follow "--".
func taskText() -> String? {
    var words = args
    if let dash = words.firstIndex(of: "--") {
        let before = Array(words[..<dash])
        if let bad = before.first(where: { $0.hasPrefix("-") }) { fail("unknown option: \(bad)\n\n" + usage, code: 1) }
        words.remove(at: dash)
    } else if let bad = words.first(where: { $0.hasPrefix("-") }) {
        fail("unknown option: \(bad)\n\n" + usage, code: 1)
    }
    return words.isEmpty ? nil : words.joined(separator: " ")
}

func option(_ name: String) -> String? {
    guard let i = args.firstIndex(of: name) else { return nil }
    guard i + 1 < args.count else { fail("\(name) needs a value\n\n" + usage, code: 1) }
    let v = args[i + 1]
    args.removeSubrange(i...(i + 1))
    return v
}

func minutes(_ name: String) -> Int? {
    guard let v = option(name) else { return nil }
    guard let m = Int(v), m > 0 else { fail("\(name) must be a whole number of minutes", code: 1) }
    return m
}

do {
    switch verb {
    case "start":
        let focus = minutes("--focus")
        let brk = minutes("--break")
        var until: Date?
        if let u = option("--until") {
            guard let d = parseUntil(u) else { fail("--until must be an ISO 8601 time or HH:mm", code: 1) }
            until = d
        }
        let from = option("--from")
        let task = taskText()
        let s = try Command.start(task: task, focus: focus, breakMinutes: brk, until: until, from: from).apply(to: files)
        launchApp()
        print("started: \(s.task ?? "(no task)"), \(s.phase?.label ?? "") until \(s.ends.map { $0.formatted(date: .omitted, time: .shortened) } ?? "")")
    case "stop": try Command.stop.apply(to: files); print("stopped")
    case "pause": try Command.pause.apply(to: files); print("paused")
    case "resume": let s = try Command.resume.apply(to: files); print("\(s.phase?.label ?? "running"), \(clock(s.secondsLeft())) left")
    case "task": try Command.task(taskText()).apply(to: files); print("task changed")
    case "status":
        // read only: never changes the file, works without the app
        var s = files.read()
        _ = s.advance()   // show a phase that ran out as ended, as the app will write it
        if args.contains("--json") {
            let e = JSONEncoder()
            e.dateEncodingStrategy = .iso8601
            e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            print(String(data: try e.encode(s), encoding: .utf8)!)
        } else if s.isActive {
            let what = s.state == .waiting ? "\(s.phase?.label ?? "") done, waiting" : "\(s.phase?.label ?? "") \(s.state.rawValue), \(clock(s.secondsLeft())) left"
            print("\(what): \(s.task ?? "(no task)")")
        } else {
            print(s.state.rawValue)
        }
    case "help", "--help", "-h": print(usage)
    default: fail("unknown command: \(verb)\n\n" + usage, code: 1)
    }
} catch let e as StintError {
    fail(e.errorDescription ?? "\(e)", code: 2)
} catch {
    fail("\(error.localizedDescription)", code: 2)
}
