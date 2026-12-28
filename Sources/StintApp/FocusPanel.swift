import AppKit
import StintCore
import SwiftUI

/// Small always-on-top window while a timer is active. It never takes keyboard focus away from your work.
/// Moved from Focus Board (21 Dec 2026); the task buttons (done, later) stay with the app that planned the task.
@MainActor
final class FocusPanel {
    static let shared = FocusPanel()
    private var panel: NSPanel?

    func show() {
        let width = FocusView.width
        if panel == nil {
            let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: width, height: FocusView.height),
                            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
                            backing: .buffered, defer: false)
            p.level = .floating
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            p.isMovableByWindowBackground = true
            p.backgroundColor = .clear
            p.isOpaque = false
            p.hasShadow = true
            p.hidesOnDeactivate = false
            let host = NSHostingView(rootView: FocusView().environmentObject(StintModel.shared))
            host.frame = p.contentRect(forFrameRect: p.frame)
            p.contentView = host
            if let screen = NSScreen.main?.visibleFrame {
                p.setFrameOrigin(NSPoint(x: screen.maxX - width - 20, y: screen.maxY - 170))
            }
            panel = p
        }
        // the tomato can be switched on or off in the menu: follow the width
        if let p = panel, p.frame.width != width {
            p.setContentSize(NSSize(width: width, height: FocusView.height))
        }
        panel?.orderFrontRegardless()
    }

    func hide() { panel?.orderOut(nil) }
}

struct FocusView: View {
    @EnvironmentObject var model: StintModel

    static let height: CGFloat = 150
    /// 340 points, plus room for the tomato when it is on.
    @MainActor static var width: CGFloat { StintModel.shared.settings.tomato ? 430 : 340 }

    private var s: Status { model.status }
    private var tint: Color { s.phase == .focus ? .red : .green }
    private var waiting: Bool { s.state == .waiting }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            if model.settings.tomato {
                Tomato(mood: .of(s)).frame(width: 82, height: 82).padding(.leading, -2)
            }
            details
        }
        .padding(14)
        .frame(width: Self.width, height: Self.height, alignment: .topLeading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(tint.opacity(waiting ? 0.9 : 0.25), lineWidth: waiting ? 2 : 1))
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(tint).frame(width: 8, height: 8)
                Text(waiting ? (s.phase == .focus ? (s.isDoneForToday(at: model.now) ? "Done for today" : "Focus done, take a break") : "Break over") : (s.phase?.label ?? "Focus"))
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                let done = s.done(on: model.now)
                Text(String(repeating: "●", count: min(done, 12)))
                    .font(.system(size: 8)).foregroundStyle(tint.opacity(0.8))
                    .help(s.dailyCap.map { "\(done) of \($0) focus periods today" } ?? "\(done) focus periods today")
            }
            Text(s.task ?? "Focus").font(.headline).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            if let until = s.until {
                Text("Until \(until.formatted(date: .omitted, time: .shortened))").font(.caption2).foregroundStyle(.secondary)
            }
            HStack {
                Text(clock(s.secondsLeft(at: model.now)))
                    .font(.system(size: 30, weight: .semibold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(s.state == .running ? .primary : .secondary)
                Spacer()
                button(waiting ? "play.fill" : (s.state == .running ? "pause.fill" : "play.fill"),
                       waiting ? (s.phase == .focus ? "Start the break" : "Start focusing") : (s.state == .running ? "Pause" : "Resume")) {
                    model.togglePause()
                }
                button("xmark", "Stop the timer") { model.run(.stop) }
            }
        }
    }

    private func button(_ symbol: String, _ help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).frame(width: 30, height: 30)
        }
        .buttonStyle(.plain)
        .background(.quaternary, in: Circle())
        .help(help)
    }
}
