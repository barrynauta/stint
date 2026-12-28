import Foundation

/// The version of the contract in CONTRACT.md. The status file carries it as "version".
public let contractVersion = 1

/// What the timer is doing.
public enum TimerState: String, Codable, Sendable {
    /// No timer. A start is accepted.
    case idle
    /// A phase is counting down to `ends`.
    case running
    /// Stopped in the middle of a phase; `remaining` seconds are left.
    case paused
    /// A phase ended; the next one starts on resume (a focus period is followed by a break, a break by focus).
    case waiting
    /// A timer started with `until` reached its end time. A start is accepted, as with idle.
    case finished
}

public enum Phase: String, Codable, Sendable {
    case focus, shortBreak, longBreak

    public var label: String { self == .focus ? "Focus" : self == .shortBreak ? "Short break" : "Long break" }
}

/// Why a command was not carried out. The caller decides what to do next.
public enum StintError: Error, LocalizedError, Equatable {
    /// A start while a timer runs (also paused or waiting). Stop it first, or leave it.
    case busy(task: String?)
    /// pause, resume or task when there is no timer, or pause when it is not running.
    case notActive(command: String)
    case badRequest(String)

    public var errorDescription: String? {
        switch self {
        case .busy(let task): return "A timer is already running" + (task.map { " (\($0))" } ?? "") + ". Stop it first."
        case .notActive(let c): return "Cannot \(c): " + (c == "pause" ? "no timer is running." : "there is no timer.")
        case .badRequest(let m): return m
        }
    }
}

/// The timer, as written to the status file (see CONTRACT.md). Every time is stored, never a countdown,
/// so the app can quit or restart and carry on where the clock says it is.
public struct Status: Codable, Equatable, Sendable {
    public var version = contractVersion
    public var state: TimerState = .idle
    /// What the caller said you are working on.
    public var task: String?
    /// Who started it (optional, e.g. "focus-board"), so an app can tell its own timer from another's.
    public var from: String?
    public var phase: Phase?
    /// When the current phase started.
    public var started: Date?
    /// While running: when the current phase ends.
    public var ends: Date?
    /// While paused: seconds left in the phase.
    public var remaining: Int?
    /// Set when started with an end time: one focus period that ends then, no breaks.
    public var until: Date?
    /// The lengths of this run, in minutes (from the start command, or the settings).
    public var focusMinutes: Int?
    public var shortBreakMinutes: Int?
    public var longBreakMinutes: Int?
    public var longBreakEvery: Int?
    /// Focus periods finished in this run.
    public var round = 0
    /// Focus periods finished today (the day in `day`, yyyy-MM-dd, local time).
    public var doneToday = 0
    public var day: String?
    /// Focus periods finished per day, the last `daysKept` days that had any, today included.
    public var days: [String: Int]?
    /// The daily cap from Stint's settings, for readers of the file. No field: no cap.
    public var dailyCap: Int?
    /// The last time the file was written.
    public var updated: Date?
    /// The last command that was refused, and when (for stint:// callers, who get no answer).
    public var lastError: String?
    public var lastErrorAt: Date?

    public init() {}

    /// running, paused or waiting: a start is refused.
    public var isActive: Bool { state == .running || state == .paused || state == .waiting }

    /// Seconds left in the current phase.
    public func secondsLeft(at now: Date = Date()) -> Int {
        switch state {
        case .running: return max(0, Int((ends ?? now).timeIntervalSince(now).rounded(.up)))
        case .paused: return remaining ?? 0
        default: return 0
        }
    }

    // tolerant decoding: a field added later, or missing, never makes the file unreadable
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? contractVersion
        state = (try? c.decodeIfPresent(TimerState.self, forKey: .state)) ?? .idle
        task = try c.decodeIfPresent(String.self, forKey: .task)
        from = try c.decodeIfPresent(String.self, forKey: .from)
        phase = try? c.decodeIfPresent(Phase.self, forKey: .phase)
        started = try c.decodeIfPresent(Date.self, forKey: .started)
        ends = try c.decodeIfPresent(Date.self, forKey: .ends)
        remaining = try c.decodeIfPresent(Int.self, forKey: .remaining)
        until = try c.decodeIfPresent(Date.self, forKey: .until)
        focusMinutes = try c.decodeIfPresent(Int.self, forKey: .focusMinutes)
        shortBreakMinutes = try c.decodeIfPresent(Int.self, forKey: .shortBreakMinutes)
        longBreakMinutes = try c.decodeIfPresent(Int.self, forKey: .longBreakMinutes)
        longBreakEvery = try c.decodeIfPresent(Int.self, forKey: .longBreakEvery)
        round = try c.decodeIfPresent(Int.self, forKey: .round) ?? 0
        doneToday = try c.decodeIfPresent(Int.self, forKey: .doneToday) ?? 0
        day = try c.decodeIfPresent(String.self, forKey: .day)
        days = (try? c.decodeIfPresent([String: Int].self, forKey: .days)) ?? nil
        dailyCap = (try? c.decodeIfPresent(Int.self, forKey: .dailyCap)) ?? nil
        updated = try c.decodeIfPresent(Date.self, forKey: .updated)
        lastError = try c.decodeIfPresent(String.self, forKey: .lastError)
        lastErrorAt = try c.decodeIfPresent(Date.self, forKey: .lastErrorAt)
    }
}

/// What happened when a phase ran out, for the sound and the panel.
public enum TimerEvent: Equatable, Sendable {
    case focusDone, breakDone, timeUp
}

// MARK: the timer rules (moved from Focus Board's Store, 21 Dec 2026)

extension Status {
    /// Start a timer: the Pomodoro cycle (focus, then a break) or, with `until`, one focus period that ends
    /// at that time. Refused while a timer is active.
    public mutating func start(task: String?, focus: Int? = nil, breakMinutes: Int? = nil, until: Date? = nil,
                               from: String? = nil, settings: StintSettings, now: Date = Date()) throws {
        if isActive { throw StintError.busy(task: self.task) }
        if let f = focus, f < 1 { throw StintError.badRequest("focus must be at least 1 minute") }
        if let b = breakMinutes, b < 1 { throw StintError.badRequest("break must be at least 1 minute") }
        if let u = until, u <= now { throw StintError.badRequest("until is in the past") }
        clear()
        self.task = task
        self.from = from
        self.until = until
        focusMinutes = focus ?? settings.workMinutes
        shortBreakMinutes = breakMinutes ?? settings.shortBreakMinutes
        longBreakMinutes = settings.longBreakMinutes
        longBreakEvery = settings.longBreakEvery
        if let until {
            // a planned block: at least a minute, as Focus Board did
            phase = .focus
            state = .running
            started = now
            ends = max(until, now.addingTimeInterval(60))
        } else {
            begin(.focus, now: now)
        }
    }

    public mutating func stop() {
        clear()
    }

    /// No timer; what was counted stays.
    private mutating func clear() {
        var s = Status()
        s.doneToday = doneToday
        s.day = day
        s.days = days
        s.dailyCap = dailyCap
        self = s
    }

    static let daysKept = 30

    /// One more focus period finished, on the day of `now`.
    private mutating func countFocus(now: Date) {
        let today = Self.dayString(now)
        var all = days ?? [:]
        if let day, doneToday > 0 { all[day] = doneToday }   // also a file from before `days` existed
        if day != today { day = today; doneToday = 0 }
        doneToday += 1
        all[today] = doneToday
        for old in all.keys.sorted().dropLast(Self.daysKept) { all[old] = nil }
        days = all
    }

    public mutating func pause(now: Date = Date()) throws {
        guard state == .running else { throw StintError.notActive(command: "pause") }
        remaining = secondsLeft(at: now)
        ends = nil
        state = .paused
    }

    /// Carry on after a pause, or start the next phase when one is waiting.
    public mutating func resume(now: Date = Date()) throws {
        switch state {
        case .paused:
            ends = now.addingTimeInterval(TimeInterval(remaining ?? 0))
            remaining = nil
            state = .running
        case .waiting:
            if phase == .focus {
                let every = max(1, longBreakEvery ?? 4)
                begin(round % every == 0 ? .longBreak : .shortBreak, now: now)
            } else {
                begin(.focus, now: now)
            }
        case .running:
            break
        default:
            throw StintError.notActive(command: "resume")
        }
    }

    /// Change what the running timer says you work on (e.g. the caller ticked a task off and goes on with
    /// the next one). The clock is not touched.
    public mutating func retitle(_ task: String?) throws {
        guard isActive else { throw StintError.notActive(command: "task") }
        self.task = task
    }

    /// Called every second by the app: ends the phase when its time is up.
    public mutating func advance(now: Date = Date()) -> TimerEvent? {
        guard state == .running, let ends, now >= ends else { return nil }
        remaining = nil
        self.ends = nil
        if until != nil {
            state = .finished
            countFocus(now: ends)
            return .timeUp
        }
        state = .waiting
        if phase == .focus {
            round += 1
            countFocus(now: ends)
            return .focusDone
        }
        return .breakDone
    }

    /// Focus periods finished on the day of `now`.
    public func done(on now: Date = Date()) -> Int { day == Self.dayString(now) ? doneToday : 0 }

    /// The daily cap is reached on the day of `now`. A sign to stop, never a lock: a start still works.
    public func isDoneForToday(at now: Date = Date()) -> Bool { dailyCap.map { $0 > 0 && done(on: now) >= $0 } ?? false }

    private mutating func begin(_ p: Phase, now: Date) {
        phase = p
        state = .running
        started = now
        remaining = nil
        let minutes = p == .focus ? (focusMinutes ?? 25) : p == .shortBreak ? (shortBreakMinutes ?? 5) : (longBreakMinutes ?? 15)
        ends = now.addingTimeInterval(TimeInterval(60 * minutes))
    }

    static func dayString(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }
}
