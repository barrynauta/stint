import Foundation

/// One command of the contract, from a stint:// link or the CLI.
public enum Command: Equatable, Sendable {
    case start(task: String?, focus: Int?, breakMinutes: Int?, until: Date?, from: String?)
    case stop, pause, resume
    case task(String?)

    /// stint://start?task=Write%20the%20note&focus=25&break=5, stint://start?task=...&until=2026-12-21T15:30:00Z,
    /// stint://stop, stint://pause, stint://resume, stint://task?task=...
    public init(url: URL) throws {
        guard url.scheme?.lowercased() == "stint" else { throw StintError.badRequest("not a stint:// link") }
        let parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let name = (url.host ?? parts?.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")) ?? "").lowercased()
        var q: [String: String] = [:]
        for item in parts?.queryItems ?? [] { q[item.name] = item.value ?? "" }
        func minutes(_ key: String) throws -> Int? {
            guard let v = q[key], !v.isEmpty else { return nil }
            guard let m = Int(v), m > 0 else { throw StintError.badRequest("\(key) must be a whole number of minutes") }
            return m
        }
        switch name {
        case "start":
            var until: Date?
            if let u = q["until"], !u.isEmpty {
                guard let d = parseTime(u) else { throw StintError.badRequest("until must be an ISO 8601 time") }
                until = d
            }
            self = .start(task: q["task"].flatMap { $0.isEmpty ? nil : $0 }, focus: try minutes("focus"),
                          breakMinutes: try minutes("break"), until: until, from: q["from"].flatMap { $0.isEmpty ? nil : $0 })
        case "stop": self = .stop
        case "pause": self = .pause
        case "resume": self = .resume
        case "task": self = .task(q["task"].flatMap { $0.isEmpty ? nil : $0 })
        default: throw StintError.badRequest("unknown command: \(name)")
        }
    }

    /// Carry the command out on the status file, under its lock. Throws when it is refused.
    @discardableResult
    public func apply(to files: StintFiles, now: Date = Date()) throws -> Status {
        let settings = files.readSettings()
        return try files.update(now: now) { s in
            _ = s.advance(now: now)   // a phase that ran out while nobody looked
            switch self {
            case let .start(task, focus, b, until, from):
                try s.start(task: task, focus: focus, breakMinutes: b, until: until, from: from, settings: settings, now: now)
            case .stop: s.stop()
            case .pause: try s.pause(now: now)
            case .resume: try s.resume(now: now)
            case .task(let t): try s.retitle(t)
            }
            s.lastError = nil
            s.lastErrorAt = nil
            return s
        }
    }
}
