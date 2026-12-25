import Foundation

/// Eye breaks: every so many minutes of screen time, look at something far away for a few seconds
/// (the 20-20-20 habit). They run whenever the Mac is in use, with or without a focus timer. This is the
/// rule only; the app feeds it the clock, how long the keyboard and mouse have been idle, whether a call is
/// on, and whether a Stint break is running, and shows the panel when it says so.
public struct EyeRest: Equatable, Sendable {
    public enum Event: Equatable, Sendable {
        /// Nothing to do.
        case none
        /// Time to look away: show the panel until `ends`.
        case show
        /// The eye break is over (or eye breaks were switched off while one was showing).
        case end
    }

    /// No keyboard or mouse for this long counts as having looked away already: the count starts again.
    public static let awayAfter: TimeInterval = 5 * 60
    /// A gap between two ticks longer than this (sleep, a hang) is not counted as screen time.
    static let maxStep: TimeInterval = 5

    /// Screen time since the last rest, in seconds.
    public private(set) var used: TimeInterval = 0
    /// While an eye break shows: when it ends.
    public private(set) var ends: Date?
    private var lastTick: Date?

    public init() {}

    public var showing: Bool { ends != nil }

    /// Seconds left in the eye break that shows, rounded up.
    public func secondsLeft(at now: Date) -> Int {
        guard let ends else { return 0 }
        return max(0, Int(ends.timeIntervalSince(now).rounded(.up)))
    }

    /// Called about once a second. `inCall` is only asked when an eye break is due, so a costly check
    /// runs rarely.
    public mutating func tick(now: Date, idle: TimeInterval, inCall: @autoclosure () -> Bool, onBreak: Bool,
                              settings: StintSettings) -> Event {
        let step = lastTick.map { now.timeIntervalSince($0) } ?? 0
        lastTick = now
        guard settings.eyeBreaks else {
            let wasShowing = showing
            rest()
            return wasShowing ? .end : .none
        }
        if let ends {
            if now >= ends { rest(); return .end }
            return .none
        }
        // away from the Mac, asleep, or on a Stint break: the eyes rested, start counting again
        if idle >= Self.awayAfter || step > Self.awayAfter || onBreak {
            used = 0
            return .none
        }
        used += min(max(step, 0), Self.maxStep)
        guard used >= Double(settings.eyeEveryMinutes * 60) else { return .none }
        // due, but not in the middle of a call: it shows as soon as the call ends
        if settings.eyeSkipInCalls && inCall() { return .none }
        ends = now.addingTimeInterval(Double(settings.eyeSeconds))
        return .show
    }

    /// The skip button, or the end of a break: the count starts again.
    public mutating func rest() {
        ends = nil
        used = 0
    }
}
