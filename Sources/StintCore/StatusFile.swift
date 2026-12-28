import Foundation

/// Stint's settings, in settings.json next to the status file. The lengths are the defaults for a start
/// that does not give its own; the sounds are macOS system sounds by name. Moved from Focus Board.
public struct StintSettings: Codable, Equatable, Sendable {
    public var workMinutes = 25
    public var shortBreakMinutes = 5
    public var longBreakMinutes = 15
    public var longBreakEvery = 4
    /// After this many focus periods Stint says "Done for today". 0: no cap.
    public var dailyCap = 6
    /// The tomato in the timer panel.
    public var tomato = true
    /// Played when a focus period ends, and when a timer with an end time reaches it.
    public var focusEndSound = "Hero"
    /// Played when a break ends.
    public var breakEndSound = "Glass"
    /// Eye breaks (EyeRest): every `eyeEveryMinutes` of screen time, look away for `eyeSeconds`.
    public var eyeBreaks = true
    public var eyeEveryMinutes = 20
    public var eyeSeconds = 20
    /// No eye break while the camera or microphone is in use (a call); it shows when the call ends.
    public var eyeSkipInCalls = true
    /// Soft sounds when an eye break starts and ends.
    public var eyeStartSound = "Tink"
    public var eyeEndSound = "Pop"

    public init() {}

    // tolerant decoding: a missing field keeps its default
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = StintSettings()
        workMinutes = try c.decodeIfPresent(Int.self, forKey: .workMinutes) ?? d.workMinutes
        shortBreakMinutes = try c.decodeIfPresent(Int.self, forKey: .shortBreakMinutes) ?? d.shortBreakMinutes
        longBreakMinutes = try c.decodeIfPresent(Int.self, forKey: .longBreakMinutes) ?? d.longBreakMinutes
        longBreakEvery = try c.decodeIfPresent(Int.self, forKey: .longBreakEvery) ?? d.longBreakEvery
        dailyCap = max(0, try c.decodeIfPresent(Int.self, forKey: .dailyCap) ?? d.dailyCap)
        tomato = try c.decodeIfPresent(Bool.self, forKey: .tomato) ?? d.tomato
        focusEndSound = try c.decodeIfPresent(String.self, forKey: .focusEndSound) ?? d.focusEndSound
        breakEndSound = try c.decodeIfPresent(String.self, forKey: .breakEndSound) ?? d.breakEndSound
        eyeBreaks = try c.decodeIfPresent(Bool.self, forKey: .eyeBreaks) ?? d.eyeBreaks
        eyeEveryMinutes = try c.decodeIfPresent(Int.self, forKey: .eyeEveryMinutes) ?? d.eyeEveryMinutes
        eyeSeconds = try c.decodeIfPresent(Int.self, forKey: .eyeSeconds) ?? d.eyeSeconds
        eyeSkipInCalls = try c.decodeIfPresent(Bool.self, forKey: .eyeSkipInCalls) ?? d.eyeSkipInCalls
        eyeStartSound = try c.decodeIfPresent(String.self, forKey: .eyeStartSound) ?? d.eyeStartSound
        eyeEndSound = try c.decodeIfPresent(String.self, forKey: .eyeEndSound) ?? d.eyeEndSound
    }
}

/// The folder ~/Library/Application Support/Stint/ with status.json (the contract), settings.json and a
/// lock file. STINT_HOME overrides the folder (tests, or a second setup).
public struct StintFiles: Sendable {
    public let folder: URL

    public init(folder: URL? = nil) {
        if let folder { self.folder = folder; return }
        if let h = ProcessInfo.processInfo.environment["STINT_HOME"] {
            self.folder = URL(fileURLWithPath: NSString(string: h).expandingTildeInPath)
            return
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        self.folder = base.appendingPathComponent("Stint")
    }

    public var status: URL { folder.appendingPathComponent("status.json") }
    public var settings: URL { folder.appendingPathComponent("settings.json") }
    var lock: URL { folder.appendingPathComponent(".lock") }

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { dec in
            let s = try dec.singleValueContainer().decode(String.self)
            guard let date = parseTime(s) else {
                throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: "not an ISO 8601 time: \(s)"))
            }
            return date
        }
        return d
    }()

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return e
    }()

    /// The timer as it is now; no file (or an unreadable one) is an idle timer.
    public func read() -> Status {
        guard let d = try? Data(contentsOf: status), let s = try? Self.decoder.decode(Status.self, from: d) else { return Status() }
        return s
    }

    public func readSettings() -> StintSettings {
        guard let d = try? Data(contentsOf: settings), let s = try? Self.decoder.decode(StintSettings.self, from: d) else { return StintSettings() }
        return s
    }

    public func writeSettings(_ s: StintSettings) throws {
        try ensureFolder()
        try Self.encoder.encode(s).write(to: settings, options: .atomic)
    }

    /// Writes status.json atomically (a temporary file, then a rename): a reader never sees half a file.
    public func write(_ s: Status, now: Date = Date()) throws {
        try ensureFolder()
        var s = s
        s.version = contractVersion
        let cap = readSettings().dailyCap
        s.dailyCap = cap > 0 ? cap : nil
        s.updated = now
        try Self.encoder.encode(s).write(to: status, options: .atomic)
    }

    /// Read, change and write the status under an exclusive lock, so the app and the CLI never undo each
    /// other's change. A refused command (the body throws) leaves the timer as it was and records the error.
    @discardableResult
    public func update<R>(now: Date = Date(), _ body: (inout Status) throws -> R) throws -> R {
        try ensureFolder()
        let fd = open(lock.path, O_CREAT | O_RDWR, 0o644)
        guard fd >= 0 else { throw StintError.badRequest("cannot open \(lock.path)") }
        defer { close(fd) }
        flock(fd, LOCK_EX)
        defer { flock(fd, LOCK_UN) }
        var s = read()
        let before = s
        do {
            let r = try body(&s)
            if s != before { try write(s, now: now) }
            return r
        } catch let e as StintError {
            var failed = before
            failed.lastError = e.errorDescription
            failed.lastErrorAt = now
            try? write(failed, now: now)
            throw e
        }
    }

    func ensureFolder() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }
}

/// ISO 8601, with or without fractional seconds or a time zone offset.
public func parseTime(_ s: String) -> Date? {
    let f = ISO8601DateFormatter()
    if let d = f.date(from: s) { return d }
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return f.date(from: s)
}
