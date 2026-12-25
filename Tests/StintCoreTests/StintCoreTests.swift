import Foundation
@testable import StintCore
import XCTest

final class TimerTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)   // whole seconds, so ISO 8601 round trips exactly
    let settings = StintSettings()

    func testStartRunsAFocusPeriodOfTheSettingsLength() throws {
        var s = Status()
        try s.start(task: "Write the note", settings: settings, now: t0)
        XCTAssertEqual(s.state, .running)
        XCTAssertEqual(s.phase, .focus)
        XCTAssertEqual(s.task, "Write the note")
        XCTAssertEqual(s.started, t0)
        XCTAssertEqual(s.ends, t0.addingTimeInterval(25 * 60))
        XCTAssertEqual(s.secondsLeft(at: t0.addingTimeInterval(60)), 24 * 60)
    }

    func testCallerLengthsWin() throws {
        var s = Status()
        try s.start(task: nil, focus: 50, breakMinutes: 10, settings: settings, now: t0)
        XCTAssertEqual(s.ends, t0.addingTimeInterval(50 * 60))
        _ = s.advance(now: t0.addingTimeInterval(50 * 60))
        try s.resume(now: t0.addingTimeInterval(51 * 60))
        XCTAssertEqual(s.phase, .shortBreak)
        XCTAssertEqual(s.ends, t0.addingTimeInterval(61 * 60))
    }

    func testSecondStartIsRefused() throws {
        var s = Status()
        try s.start(task: "A", settings: settings, now: t0)
        XCTAssertThrowsError(try s.start(task: "B", settings: settings, now: t0)) { e in
            XCTAssertEqual(e as? StintError, .busy(task: "A"))
        }
        try s.pause(now: t0)
        XCTAssertThrowsError(try s.start(task: "B", settings: settings, now: t0))
        XCTAssertEqual(s.task, "A")
    }

    func testPauseKeepsWhatIsLeft() throws {
        var s = Status()
        try s.start(task: nil, settings: settings, now: t0)
        try s.pause(now: t0.addingTimeInterval(10 * 60))
        XCTAssertEqual(s.state, .paused)
        XCTAssertEqual(s.remaining, 15 * 60)
        XCTAssertNil(s.ends)
        XCTAssertNil(s.advance(now: t0.addingTimeInterval(3600)), "a paused timer never runs out")
        try s.resume(now: t0.addingTimeInterval(3600))
        XCTAssertEqual(s.ends, t0.addingTimeInterval(3600 + 15 * 60))
    }

    func testFocusThenWaitThenBreakThenFocus() throws {
        var s = Status()
        try s.start(task: nil, settings: settings, now: t0)
        XCTAssertNil(s.advance(now: t0.addingTimeInterval(25 * 60 - 1)))
        XCTAssertEqual(s.advance(now: t0.addingTimeInterval(25 * 60)), .focusDone)
        XCTAssertEqual(s.state, .waiting)
        XCTAssertEqual(s.round, 1)
        XCTAssertEqual(s.done(on: t0), 1)
        try s.resume(now: t0.addingTimeInterval(26 * 60))
        XCTAssertEqual(s.phase, .shortBreak)
        XCTAssertEqual(s.advance(now: t0.addingTimeInterval(31 * 60)), .breakDone)
        try s.resume(now: t0.addingTimeInterval(32 * 60))
        XCTAssertEqual(s.phase, .focus)
    }

    func testLongBreakEveryFourth() throws {
        var s = Status()
        try s.start(task: nil, settings: settings, now: t0)
        var now = t0
        var breaks: [Phase] = []
        for _ in 0..<4 {
            now = s.ends!
            XCTAssertEqual(s.advance(now: now), .focusDone)
            try s.resume(now: now)
            breaks.append(s.phase!)
            now = s.ends!
            _ = s.advance(now: now)
            try s.resume(now: now)
        }
        XCTAssertEqual(breaks, [.shortBreak, .shortBreak, .shortBreak, .longBreak])
    }

    func testUntilRunsOneFocusPeriodAndFinishes() throws {
        var s = Status()
        let end = t0.addingTimeInterval(45 * 60)
        try s.start(task: "Planned block", until: end, settings: settings, now: t0)
        XCTAssertEqual(s.ends, end)
        XCTAssertEqual(s.advance(now: end), .timeUp)
        XCTAssertEqual(s.state, .finished)
        XCTAssertFalse(s.isActive)
        try s.start(task: "Next", settings: settings, now: end)   // finished accepts a start
        XCTAssertEqual(s.state, .running)
    }

    func testUntilGetsAtLeastAMinute() throws {
        var s = Status()
        try s.start(task: nil, until: t0.addingTimeInterval(10), settings: settings, now: t0)
        XCTAssertEqual(s.ends, t0.addingTimeInterval(60))
        XCTAssertThrowsError(try Status().startCopy(until: t0.addingTimeInterval(-1), now: t0))
    }

    func testStopKeepsTodaysCount() throws {
        var s = Status()
        try s.start(task: nil, settings: settings, now: t0)
        _ = s.advance(now: s.ends!)
        s.stop()
        XCTAssertEqual(s.state, .idle)
        XCTAssertNil(s.task)
        XCTAssertEqual(s.done(on: t0), 1)
        XCTAssertEqual(s.done(on: t0.addingTimeInterval(86400 * 2)), 0)
    }

    func testRetitleOnlyWhileActive() throws {
        var s = Status()
        XCTAssertThrowsError(try s.retitle("x"))
        try s.start(task: "A", settings: settings, now: t0)
        try s.retitle("B")
        XCTAssertEqual(s.task, "B")
        XCTAssertEqual(s.ends, t0.addingTimeInterval(25 * 60))
    }

    func testPauseOrResumeWithoutTimerIsRefused() {
        var s = Status()
        XCTAssertThrowsError(try s.pause(now: t0))
        XCTAssertThrowsError(try s.resume(now: t0))
    }
}

private extension Status {
    func startCopy(until: Date, now: Date) throws {
        var s = self
        try s.start(task: nil, until: until, settings: StintSettings(), now: now)
    }
}

final class StatusFileTests: XCTestCase {
    var folder: URL!
    var files: StintFiles!
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUp() {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("stint-test-\(UUID().uuidString)")
        files = StintFiles(folder: folder)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    func testNoFileIsIdle() {
        XCTAssertEqual(files.read().state, .idle)
    }

    func testRoundTripAndContractFields() throws {
        var s = Status()
        try s.start(task: "Write the note", from: "focus-board", settings: StintSettings(), now: t0)
        try files.write(s, now: t0)
        let back = files.read()
        XCTAssertEqual(back.task, "Write the note")
        XCTAssertEqual(back.ends, s.ends)
        XCTAssertEqual(back.started, t0)
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: files.status)) as! [String: Any]
        for key in ["state", "task", "phase", "started", "ends", "version", "from"] {
            XCTAssertNotNil(json[key], "status.json lacks \(key)")
        }
        XCTAssertEqual(json["version"] as? Int, 1)
        XCTAssertEqual(json["state"] as? String, "running")
        XCTAssertEqual(json["phase"] as? String, "focus")
        XCTAssertEqual(json["started"] as? String, "2027-01-15T08:00:00Z")
    }

    func testAtomicWriteLeavesOnlyTheFile() throws {
        try files.write(Status(), now: t0)
        try files.write(Status(), now: t0)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { !$0.hasPrefix(".") }
        XCTAssertEqual(names, ["status.json"])
    }

    func testUnreadableFileIsIdleAndUnknownFieldsAreIgnored() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: files.status)
        XCTAssertEqual(files.read().state, .idle)
        try Data(#"{"state":"paused","remaining":90,"version":1,"later":"field"}"#.utf8).write(to: files.status)
        XCTAssertEqual(files.read().secondsLeft(), 90)
    }

    func testCommandsGoThroughTheFile() throws {
        try Command.start(task: "A", focus: 10, breakMinutes: nil, until: nil, from: nil).apply(to: files, now: t0)
        XCTAssertEqual(files.read().ends, t0.addingTimeInterval(600))
        XCTAssertThrowsError(try Command.start(task: "B", focus: nil, breakMinutes: nil, until: nil, from: nil).apply(to: files, now: t0))
        let refused = files.read()
        XCTAssertEqual(refused.task, "A", "a refused start leaves the timer alone")
        XCTAssertNotNil(refused.lastError)
        try Command.pause.apply(to: files, now: t0.addingTimeInterval(60))
        XCTAssertEqual(files.read().remaining, 540)
        try Command.resume.apply(to: files, now: t0.addingTimeInterval(120))
        XCTAssertNil(files.read().lastError)
        try Command.stop.apply(to: files, now: t0.addingTimeInterval(130))
        XCTAssertEqual(files.read().state, .idle)
    }

    func testRestartResumes() throws {
        // what the app does at launch: read the file and end a phase that ran out while it was closed
        try Command.start(task: "A", focus: 25, breakMinutes: nil, until: nil, from: nil).apply(to: files, now: t0)
        let later = StintFiles(folder: folder)
        XCTAssertEqual(later.read().secondsLeft(at: t0.addingTimeInterval(600)), 900)
        let s = try later.update(now: t0.addingTimeInterval(3600)) { s in _ = s.advance(now: t0.addingTimeInterval(3600)); return s }
        XCTAssertEqual(s.state, .waiting)
        XCTAssertEqual(later.read().state, .waiting)
    }

    func testSettingsDefaultsAndPartialFile() throws {
        XCTAssertEqual(files.readSettings(), StintSettings())
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"{"workMinutes":50}"#.utf8).write(to: files.settings)
        let s = files.readSettings()
        XCTAssertEqual(s.workMinutes, 50)
        XCTAssertEqual(s.shortBreakMinutes, 5)
        XCTAssertEqual(s.focusEndSound, "Hero")
    }
}

final class LinkTests: XCTestCase {
    func testStartLink() throws {
        let c = try Command(url: URL(string: "stint://start?task=Write%20the%20note&focus=25&break=5&from=focus-board")!)
        XCTAssertEqual(c, .start(task: "Write the note", focus: 25, breakMinutes: 5, until: nil, from: "focus-board"))
    }

    func testUntilLink() throws {
        let c = try Command(url: URL(string: "stint://start?task=Block&until=2026-12-21T15:30:00%2B01:00")!)
        XCTAssertEqual(c, .start(task: "Block", focus: nil, breakMinutes: nil, until: parseTime("2026-12-21T14:30:00Z"), from: nil))
    }

    func testOtherLinks() throws {
        XCTAssertEqual(try Command(url: URL(string: "stint://stop")!), .stop)
        XCTAssertEqual(try Command(url: URL(string: "stint://pause")!), .pause)
        XCTAssertEqual(try Command(url: URL(string: "stint://resume")!), .resume)
        XCTAssertEqual(try Command(url: URL(string: "stint://task?task=Next")!), .task("Next"))
    }

    func testBadLinks() {
        XCTAssertThrowsError(try Command(url: URL(string: "stint://explode")!))
        XCTAssertThrowsError(try Command(url: URL(string: "stint://start?focus=abc")!))
        XCTAssertThrowsError(try Command(url: URL(string: "stint://start?until=tomorrow")!))
        XCTAssertThrowsError(try Command(url: URL(string: "https://start")!))
    }
}

final class EyeRestTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    let settings = StintSettings()

    /// Ticks once a second for `seconds`, starting at `from`; returns the events that were not .none.
    private func run(_ e: inout EyeRest, from: Date, seconds: Int, idle: TimeInterval = 0, inCall: Bool = false,
                     onBreak: Bool = false, settings: StintSettings? = nil) -> [(Int, EyeRest.Event)] {
        var out: [(Int, EyeRest.Event)] = []
        for i in 0...seconds {
            let ev = e.tick(now: from.addingTimeInterval(Double(i)), idle: idle, inCall: inCall, onBreak: onBreak,
                            settings: settings ?? self.settings)
            if ev != .none { out.append((i, ev)) }
        }
        return out
    }

    func testShowsAfterTwentyMinutesAndEndsAfterTwentySeconds() {
        var e = EyeRest()
        let events = run(&e, from: t0, seconds: 20 * 60 + 20)
        XCTAssertEqual(events.map(\.1), [.show, .end])
        XCTAssertEqual(events[0].0, 20 * 60)
        XCTAssertEqual(events[1].0, 20 * 60 + 20)
        XCTAssertFalse(e.showing)
        XCTAssertEqual(e.used, 0)
    }

    func testBeingAwayFiveMinutesStartsTheCountAgain() {
        var e = EyeRest()
        _ = run(&e, from: t0, seconds: 15 * 60)
        _ = e.tick(now: t0.addingTimeInterval(15 * 60 + 1), idle: EyeRest.awayAfter, inCall: false, onBreak: false, settings: settings)
        XCTAssertEqual(e.used, 0)
    }

    func testSleepIsNotScreenTime() {
        var e = EyeRest()
        _ = run(&e, from: t0, seconds: 15 * 60)
        // the Mac slept for an hour; on wake the mouse moves at once
        _ = e.tick(now: t0.addingTimeInterval(75 * 60), idle: 0, inCall: false, onBreak: false, settings: settings)
        XCTAssertEqual(e.used, 0)
    }

    func testAStintBreakCountsAsRest() {
        var e = EyeRest()
        _ = run(&e, from: t0, seconds: 15 * 60)
        XCTAssertEqual(run(&e, from: t0.addingTimeInterval(15 * 60 + 1), seconds: 10, onBreak: true).count, 0)
        XCTAssertEqual(e.used, 0)
    }

    func testWaitsDuringACallAndShowsWhenItEnds() {
        var e = EyeRest()
        XCTAssertTrue(run(&e, from: t0, seconds: 25 * 60, inCall: true).isEmpty)
        let after = run(&e, from: t0.addingTimeInterval(25 * 60 + 1), seconds: 1)
        XCTAssertEqual(after.first?.1, .show)
        XCTAssertEqual(after.first?.0, 0)
    }

    func testCallsAreIgnoredWhenTheSettingIsOff() {
        var s = StintSettings()
        s.eyeSkipInCalls = false
        var e = EyeRest()
        XCTAssertEqual(run(&e, from: t0, seconds: 20 * 60, inCall: true, settings: s).first?.1, .show)
    }

    func testTheCallCheckOnlyRunsWhenABreakIsDue() {
        var e = EyeRest()
        var asked = 0
        func call() -> Bool { asked += 1; return false }
        for i in 0..<(10 * 60) {
            _ = e.tick(now: t0.addingTimeInterval(Double(i)), idle: 0, inCall: call(), onBreak: false, settings: settings)
        }
        XCTAssertEqual(asked, 0)
    }

    func testSwitchedOffNothingCountsAndAShowingBreakEnds() {
        var e = EyeRest()
        _ = run(&e, from: t0, seconds: 20 * 60)
        XCTAssertTrue(e.showing)
        var off = StintSettings()
        off.eyeBreaks = false
        XCTAssertEqual(e.tick(now: t0.addingTimeInterval(20 * 60 + 1), idle: 0, inCall: false, onBreak: false, settings: off), .end)
        XCTAssertTrue(run(&e, from: t0.addingTimeInterval(20 * 60 + 2), seconds: 60 * 60, settings: off).isEmpty)
        XCTAssertEqual(e.used, 0)
    }

    func testSkipStartsTheCountAgain() {
        var e = EyeRest()
        _ = run(&e, from: t0, seconds: 20 * 60)
        e.rest()
        XCTAssertFalse(e.showing)
        XCTAssertEqual(e.used, 0)
    }

    func testOldSettingsFilesGetEyeBreakDefaults() throws {
        let old = #"{"workMinutes": 50, "tomato": false}"#.data(using: .utf8)!
        let s = try JSONDecoder().decode(StintSettings.self, from: old)
        XCTAssertEqual(s.workMinutes, 50)
        XCTAssertTrue(s.eyeBreaks)
        XCTAssertEqual(s.eyeEveryMinutes, 20)
        XCTAssertEqual(s.eyeSeconds, 20)
        XCTAssertTrue(s.eyeSkipInCalls)
    }
}
