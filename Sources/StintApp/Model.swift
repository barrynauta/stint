import AppKit
import StintCore
import SwiftUI

/// The app's side of the timer: reads the status file every second, ends a phase when its time is up,
/// plays the sound and shows the panel. Commands (stint:// links, the panel's buttons) go through
/// StintCore, the same code the CLI uses, so the status file is the one truth.
@MainActor
final class StintModel: ObservableObject {
    static let shared = StintModel()

    let files = StintFiles()
    @Published private(set) var status = Status()
    @Published private(set) var settings = StintSettings()
    @Published private(set) var now = Date()
    /// The eye breaks (EyeRest in StintCore), counted on the same one-second tick as the timer.
    @Published private(set) var eyes = EyeRest()
    private var ticker: Timer?
    private var icons: [Tomato.Mood: NSImage] = [:]

    func start() {
        settings = files.readSettings()
        tick()
        ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated { StintModel.shared.tick() }
        }
    }

    func tick() {
        now = Date()
        tickEyes()
        let old = status
        var fresh = files.read()
        if fresh.state == .running, let ends = fresh.ends, now >= ends {
            fresh = (try? files.update(now: now) { s in _ = s.advance(now: now); return s }) ?? fresh
        }
        guard fresh != old else { return }
        status = fresh
        react(from: old, to: fresh)
    }

    /// Sounds and the panel follow what changed, whoever changed it (the app, a link or the CLI).
    private func react(from old: Status, to new: Status) {
        if old.state == .running && new.state == .waiting {
            NSSound(named: new.phase == .focus ? settings.focusEndSound : settings.breakEndSound)?.play()
            FocusPanel.shared.show()
        } else if old.state == .running && new.state == .finished {
            NSSound(named: settings.focusEndSound)?.play()
        }
        if !old.isActive && new.isActive { FocusPanel.shared.show() }
        if !new.isActive { FocusPanel.shared.hide() }
    }

    private func tickEyes() {
        let onBreak = status.state == .running && status.phase != .focus
        switch eyes.tick(now: now, idle: Sensors.idleSeconds(), inCall: Sensors.inCall(), onBreak: onBreak, settings: settings) {
        case .show:
            NSSound(named: settings.eyeStartSound)?.play()
            EyePanel.shared.show()
        case .end:
            if settings.eyeBreaks { NSSound(named: settings.eyeEndSound)?.play() }
            EyePanel.shared.hide()
        case .none:
            break
        }
    }

    func skipEyeBreak() {
        eyes.rest()
        EyePanel.shared.hide()
    }

    func run(_ command: Command) {
        // a refused command is written to the status file as lastError; nothing else to do here
        _ = try? command.apply(to: files)
        tick()
    }

    /// The play button: pause, carry on, or start the next phase.
    func togglePause() {
        run(status.state == .running ? .pause : .resume)
    }

    func update(_ change: (inout StintSettings) -> Void) {
        var s = settings
        change(&s)
        let old = settings.dailyCap
        settings = s
        try? files.writeSettings(s)
        if old != s.dailyCap { try? files.update { $0.dailyCap = s.dailyCap > 0 ? s.dailyCap : nil } }   // readers see the new cap at once
    }

    /// The tomato as a menu bar picture, one per face.
    func icon(_ mood: Tomato.Mood) -> NSImage {
        if let i = icons[mood] { return i }
        let r = ImageRenderer(content: Tomato(mood: mood, animated: false).frame(width: 18, height: 18))
        r.scale = 2
        let image = r.nsImage ?? NSImage()
        image.isTemplate = false
        icons[mood] = image
        return image
    }
}

func clock(_ seconds: Int) -> String {
    String(format: "%d:%02d", seconds / 60, seconds % 60)
}
