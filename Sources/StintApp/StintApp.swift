import AppKit
import ServiceManagement
import StintCore
import SwiftUI

/// Stint: one focus timer for any app. A menu bar item with the tomato and the time left; a small panel
/// while a timer runs. Apps drive it with stint:// links or the `stint` command, and read its status file
/// (CONTRACT.md). The planning stays with the caller: what to work on and for how long.
@main
struct StintApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var model = StintModel.shared

    var body: some Scene {
        MenuBarExtra {
            StintMenu().environmentObject(model)
        } label: {
            let s = model.status
            Image(nsImage: model.icon(.of(s)))
            if s.isActive {
                Text(s.state == .waiting ? "next" : clock(s.secondsLeft(at: model.now))).monospacedDigit()
            }
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        listenForLinks()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        listenForLinks()   // again: SwiftUI may have put its own handler in place meanwhile
        MainActor.assumeIsolated { StintModel.shared.start() }
    }

    private func listenForLinks() {
        NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(openLink(_:reply:)),
                                                     forEventClass: AEEventClass(kInternetEventClass),
                                                     andEventID: AEEventID(kAEGetURL))
    }

    @objc func openLink(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let text = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue, let url = URL(string: text) else { return }
        MainActor.assumeIsolated {
            do { StintModel.shared.run(try Command(url: url)) } catch {
                // a malformed link: say so in the status file, where a caller looks
                _ = try? StintModel.shared.files.update { _ in throw error as? StintError ?? .badRequest("\(error)") }
            }
        }
    }
}

struct StintMenu: View {
    @EnvironmentObject var model: StintModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if model.status.isActive {
                FocusView()
            } else {
                HStack(spacing: 10) {
                    Tomato(mood: .paused).frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Stint").font(.headline)
                        Text("No timer running. Start one from an app such as Focus Board, or with `stint start`.")
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if let e = model.status.lastError, let at = model.status.lastErrorAt, model.now.timeIntervalSince(at) < 600 {
                Text("Refused: \(e)").font(.caption).foregroundStyle(.orange)
            }
            Divider()
            HStack {
                Menu {
                    Picker("Focus", selection: Binding(get: { model.settings.workMinutes }, set: { v in model.update { $0.workMinutes = v } })) {
                        ForEach([15, 20, 25, 30, 45, 50, 60], id: \.self) { Text("\($0) minutes").tag($0) }
                    }
                    Picker("Short break", selection: Binding(get: { model.settings.shortBreakMinutes }, set: { v in model.update { $0.shortBreakMinutes = v } })) {
                        ForEach([3, 5, 10], id: \.self) { Text("\($0) minutes").tag($0) }
                    }
                    Picker("Long break", selection: Binding(get: { model.settings.longBreakMinutes }, set: { v in model.update { $0.longBreakMinutes = v } })) {
                        ForEach([10, 15, 20, 30], id: \.self) { Text("\($0) minutes").tag($0) }
                    }
                    Picker("Done for today after", selection: Binding(get: { model.settings.dailyCap }, set: { v in model.update { $0.dailyCap = v } })) {
                        Text("No cap").tag(0)
                        ForEach([2, 3, 4, 5, 6, 8, 10, 12], id: \.self) { Text("\($0) focus periods").tag($0) }
                    }
                    Divider()
                    Toggle("Eye breaks", isOn: Binding(get: { model.settings.eyeBreaks }, set: { v in model.update { $0.eyeBreaks = v } }))
                    Picker("Look away every", selection: Binding(get: { model.settings.eyeEveryMinutes }, set: { v in model.update { $0.eyeEveryMinutes = v } })) {
                        ForEach([15, 20, 30, 45, 60], id: \.self) { Text("\($0) minutes").tag($0) }
                    }
                    Picker("For", selection: Binding(get: { model.settings.eyeSeconds }, set: { v in model.update { $0.eyeSeconds = v } })) {
                        ForEach([20, 30, 60], id: \.self) { Text("\($0) seconds").tag($0) }
                    }
                    Toggle("Not during calls", isOn: Binding(get: { model.settings.eyeSkipInCalls }, set: { v in model.update { $0.eyeSkipInCalls = v } }))
                    Divider()
                    Toggle("Tomato in the panel", isOn: Binding(get: { model.settings.tomato }, set: { v in model.update { $0.tomato = v } }))
                    if model.status.isActive { Button("Show the timer panel") { FocusPanel.shared.show() } }
                    Button("Open the status folder") {
                        try? FileManager.default.createDirectory(at: model.files.folder, withIntermediateDirectories: true)
                        NSWorkspace.shared.open(model.files.folder)
                    }
                    Toggle("Open at login", isOn: Binding(
                        get: { SMAppService.mainApp.status == .enabled },
                        set: { on in
                            if on { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
                            model.objectWillChange.send()
                        }))
                } label: {
                    Label("\(model.settings.workMinutes)/\(model.settings.shortBreakMinutes) min", systemImage: "gearshape")
                }
                .menuStyle(.borderlessButton).fixedSize()
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }.keyboardShortcut("q")
            }
            .buttonStyle(.borderless)
        }
        .padding(12)
        .frame(width: 454)
    }
}
