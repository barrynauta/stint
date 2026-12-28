import Foundation

/// What the marble jar shows, worked out from the status file: one marble per finished focus period.
public struct Jar: Equatable, Sendable {
    public struct Day: Equatable, Sendable {
        /// yyyy-MM-dd, local time.
        public var day: String
        public var date: Date
        public var count: Int
        /// The cap of now was reached on that day.
        public var full: Bool
    }

    public var marbles: Int
    /// nil: no cap, so the jar is never full.
    public var cap: Int?
    /// The last seven days, today last.
    public var week: [Day]

    public var isFull: Bool { cap.map { marbles >= $0 } ?? false }

    public init(_ status: Status, now: Date = Date(), calendar: Calendar = .current) {
        let cap = status.dailyCap.flatMap { $0 > 0 ? $0 : nil }
        self.cap = cap
        let done = status.done(on: now)
        marbles = done
        week = (0..<7).reversed().compactMap { back in
            guard let date = calendar.date(byAdding: .day, value: -back, to: now) else { return nil }
            let key = Status.dayString(date)
            // the day in `day` may not be in `days` yet: a file from before `days` existed
            let count = back == 0 ? done : status.days?[key] ?? (status.day == key ? status.doneToday : 0)
            return Day(day: key, date: date, count: count, full: cap.map { count >= $0 } ?? false)
        }
    }

    /// Where the marbles lie, from the bottom up: rows of four and three by turns, each marble in a dip of the row
    /// below. x and y are in marble widths, from the left wall and the floor of the jar to the middle of the marble.
    public static func places(_ count: Int) -> [(x: Double, y: Double)] {
        var out: [(x: Double, y: Double)] = []
        var row = 0
        while out.count < count {
            let wide = row % 2 == 0
            // from the middle to the sides, so a row that is not full lies in the middle
            for x in wide ? [1.5, 2.5, 0.5, 3.5] : [2.0, 1.0, 3.0] where out.count < count {
                out.append((x, 0.5 + Double(row) * 0.866))
            }
            row += 1
        }
        return out
    }
}
