import AppKit
import ServiceManagement
import StintCore
import SwiftUI
import UniformTypeIdentifiers

/// Marble Jar: one marble for every focus period finished in Stint. It only reads Stint's status file
/// (CONTRACT.md); it starts nothing, stops nothing and keeps nothing itself.
@main
enum Main {
    @MainActor static func main() {
        let args = CommandLine.arguments
        // --render <file> [<folder>]: the picture of the README, or the same with the pictures of a folder
        if (3...4).contains(args.count), args[1] == "--render" {
            return Picture.write(to: URL(fileURLWithPath: args[2]), look: args.count == 4 ? LookFolder(URL(fileURLWithPath: args[3])).read() : JarLook())
        }
        MarbleJarApp.main()
    }
}

struct MarbleJarApp: App {
    @StateObject private var model = JarModel()

    var body: some Scene {
        MenuBarExtra {
            JarMenu(model: model)
        } label: {
            Image(systemName: model.jar.isFull ? "checkmark.circle.fill" : "circle.grid.2x2.fill")
            Text("\(model.jar.marbles)").monospacedDigit()
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class JarModel: ObservableObject {
    @Published private(set) var jar: Jar
    @Published private(set) var look: JarLook
    /// Why a chosen picture was not taken.
    @Published var problem: String?
    private let files = StintFiles()
    let folder = LookFolder()
    private var signature: [String]
    private var ticker: Timer?

    init() {
        jar = Jar(files.read())
        look = folder.read()
        signature = folder.signature
        // a small file, read every five seconds: also right after midnight, sleep and a new cap
        ticker = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        ticker?.tolerance = 1
    }

    func refresh() {
        // pictures put in the folder by hand show too
        let now = folder.signature
        if now != signature { signature = now; look = folder.read() }
        let new = Jar(files.read())
        // the dates of the week move with the clock; only what is shown counts as a change
        if new.marbles != jar.marbles || new.cap != jar.cap || new.week.map(\.count) != jar.week.map(\.count) || new.week.map(\.day) != jar.week.map(\.day) { jar = new }
    }

    func chooseJar() { choose("Choose a picture of an empty jar", many: false) { try self.folder.setJar($0[0]) } }
    func chooseMarbles() { choose("Choose one or more pictures of a marble", many: true) { try self.folder.setMarbles($0) } }

    func drawnAgain() {
        problem = nil
        do { try folder.reset() } catch { problem = "The pictures could not be moved to the Trash." }
        refresh()
    }

    func setFit(_ change: (inout JarLook.Fit) -> Void) {
        change(&look.fit)
        do { try folder.write(look.fit); signature = folder.signature } catch { problem = "The fit could not be saved." }
    }

    private func choose(_ message: String, many: Bool, _ take: ([URL]) throws -> Void) {
        let panel = NSOpenPanel()
        panel.message = message
        panel.allowsMultipleSelection = many
        panel.allowedContentTypes = [.image]
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, !panel.urls.isEmpty else { return }
        problem = nil
        do { try take(panel.urls) } catch LookFolder.Problem.notAPicture(let name) { problem = "\(name) cannot be used as a picture. Nothing was changed." } catch { problem = "The picture could not be copied." }
        refresh()
    }
}

struct JarMenu: View {
    @ObservedObject var model: JarModel
    @State private var showsFit = false
    @State private var atLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        VStack(spacing: 12) {
            JarView(jar: model.jar, look: model.look)
            if model.look.jar != nil, showsFit { FitSliders(model: model) }
            if let p = model.problem { Text(p).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
            Divider()
            HStack {
                Menu {
                    Button("Choose a jar…") { model.chooseJar(); showsFit = model.look.jar != nil }
                    Button("Choose marbles…") { model.chooseMarbles() }
                    if model.look.jar != nil { Toggle("Fit the marbles to the jar", isOn: $showsFit) }
                    Divider()
                    Button("Open the picture folder") {
                        try? FileManager.default.createDirectory(at: model.folder.folder, withIntermediateDirectories: true)
                        NSWorkspace.shared.open(model.folder.folder)
                    }
                    if !model.look.isDrawn { Button("Use the drawn jar") { model.drawnAgain(); showsFit = false } }
                } label: { Label("Pictures", systemImage: "photo") }
                .menuStyle(.borderlessButton).fixedSize().font(.caption)
                Spacer()
            }
            HStack {
                Toggle("Open at login", isOn: Binding(get: { atLogin }, set: { on in
                    if on { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
                    atLogin = SMAppService.mainApp.status == .enabled
                })).toggleStyle(.checkbox).font(.caption)
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }.buttonStyle(.borderless).keyboardShortcut("q")
            }
        }
        .padding(14)
        .frame(width: 236)
        .onAppear { model.refresh() }
    }
}

/// Moves the pile inside the user's own jar; the jar above shows it at once.
struct FitSliders: View {
    @ObservedObject var model: JarModel

    var body: some View {
        VStack(spacing: 4) {
            row("Sides", model.look.fit.sides, JarLook.Fit.sidesRange) { v in model.setFit { $0.sides = v } }
            row("Floor", model.look.fit.floor, JarLook.Fit.floorRange) { v in model.setFit { $0.floor = v } }
        }
    }

    private func row(_ name: String, _ value: Double, _ range: ClosedRange<Double>, _ set: @escaping (Double) -> Void) -> some View {
        HStack {
            Text(name).font(.caption).frame(width: 36, alignment: .leading)
            Slider(value: Binding(get: { value }, set: set), in: range).controlSize(.mini).accessibilityLabel(name)
        }
    }
}

/// Two jars side by side, with made-up counts.
@MainActor enum Picture {
    static func write(to url: URL, look: JarLook) {
        let now = Date()
        func jar(_ n: Int) -> Jar {
            var j = Jar(Status(), now: now)
            j.cap = 6
            j.marbles = n
            for (i, c) in [4, 6, 3, 0, 5, 6, n].enumerated() { j.week[i].count = c; j.week[i].full = c >= 6 }
            return j
        }
        let view = HStack(spacing: 40) { JarView(jar: jar(3), look: look); JarView(jar: jar(6), look: look) }.padding(28).background(Color.white).environment(\.colorScheme, .light)
        let r = ImageRenderer(content: view)
        r.scale = 2
        guard let tiff = r.nsImage?.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { exit(1) }
        do { try png.write(to: url) } catch { exit(1) }
    }
}
