import AppKit
import SwiftUI

/// The eye break: a small panel at the top of the screen, "Look away", with the seconds left and a skip
/// button. Like the timer panel it floats on top and never takes the keyboard; it closes by itself.
@MainActor
final class EyePanel {
    static let shared = EyePanel()
    private var panel: NSPanel?
    static let size = NSSize(width: 300, height: 92)

    func show() {
        if panel == nil {
            let p = NSPanel(contentRect: NSRect(origin: .zero, size: Self.size),
                            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
                            backing: .buffered, defer: false)
            p.level = .floating
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            p.isMovableByWindowBackground = true
            p.backgroundColor = .clear
            p.isOpaque = false
            p.hasShadow = true
            p.hidesOnDeactivate = false
            let host = NSHostingView(rootView: EyeView().environmentObject(StintModel.shared))
            host.frame = p.contentRect(forFrameRect: p.frame)
            p.contentView = host
            panel = p
        }
        if let p = panel, let screen = NSScreen.main?.visibleFrame {
            p.setFrameOrigin(NSPoint(x: screen.midX - Self.size.width / 2, y: screen.maxY - Self.size.height - 40))
        }
        panel?.orderFrontRegardless()
    }

    func hide() { panel?.orderOut(nil) }
}

struct EyeView: View {
    @EnvironmentObject var model: StintModel

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "eye").font(.system(size: 26, weight: .medium)).foregroundStyle(.teal)
            VStack(alignment: .leading, spacing: 3) {
                Text("Look away").font(.headline)
                Text("Look at something far away until the sound.").font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            VStack(spacing: 4) {
                Text("\(model.eyes.secondsLeft(at: model.now))")
                    .font(.system(size: 24, weight: .semibold, design: .rounded)).monospacedDigit()
                Button("Skip") { model.skipEyeBreak() }.buttonStyle(.borderless).font(.caption)
            }
        }
        .padding(14)
        .frame(width: EyePanel.size.width, height: EyePanel.size.height)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.teal.opacity(0.5), lineWidth: 1))
    }
}
