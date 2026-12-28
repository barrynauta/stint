import CoreGraphics
import Foundation

/// How the jar looks: the drawn one, or the user's own pictures. They are plain files in one folder, so they
/// can be changed by hand as well:
///
///     ~/Library/Application Support/Marble Jar/jar.png           the empty jar
///     ~/Library/Application Support/Marble Jar/marble-01.png ... one or more marbles, used by turns
///     ~/Library/Application Support/Marble Jar/look.json         where the inside of the jar is
///
/// Each kind is optional: without a jar picture the drawn jar is used, without marbles the drawn marbles.
struct JarLook {
    var jar: CGImage?
    var marbles: [CGImage] = []
    var fit = Fit()

    /// Where the marbles lie in the jar picture, as parts of its width and height.
    struct Fit: Codable, Equatable {
        /// From each side of the picture to the inside of the glass.
        var sides = 0.12
        /// From the bottom of the picture to the floor of the jar.
        var floor = 0.06

        static let sidesRange = 0.0...0.4, floorRange = 0.0...0.4

        init() {}
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            sides = min(max(try c.decodeIfPresent(Double.self, forKey: .sides) ?? sides, 0), 0.4)
            floor = min(max(try c.decodeIfPresent(Double.self, forKey: .floor) ?? floor, 0), 0.4)
        }
    }

    var isDrawn: Bool { jar == nil && marbles.isEmpty }
}

struct LookFolder {
    static let kinds = ["png", "jpg", "jpeg", "heic", "webp", "tiff"]
    let folder: URL

    /// `MARBLE_JAR_HOME` moves the folder (tests, or a second set of pictures).
    init(_ folder: URL? = nil) {
        if let folder { self.folder = folder } else if let home = ProcessInfo.processInfo.environment["MARBLE_JAR_HOME"], !home.isEmpty {
            self.folder = URL(fileURLWithPath: NSString(string: home).expandingTildeInPath)
        } else {
            self.folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Marble Jar")
        }
    }

    private var fitFile: URL { folder.appendingPathComponent("look.json") }

    private func pictures(_ wanted: (String) -> Bool) -> [URL] {
        let all = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return all.filter { Self.kinds.contains($0.pathExtension.lowercased()) && wanted($0.deletingPathExtension().lastPathComponent.lowercased()) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    var jarFiles: [URL] { pictures { $0 == "jar" } }
    var marbleFiles: [URL] { pictures { $0.hasPrefix("marble") } }

    /// Changes when a file is added, changed or taken away.
    var signature: [String] {
        (jarFiles + marbleFiles + [fitFile]).map { f in
            let a = try? FileManager.default.attributesOfItem(atPath: f.path)
            return "\(f.lastPathComponent) \(a?[.size] ?? 0) \((a?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0)"
        }
    }

    /// A picture that cannot be read is left out, never an error.
    func read() -> JarLook {
        JarLook(jar: jarFiles.first.flatMap { Cutout.load($0, round: false) }, marbles: marbleFiles.compactMap { Cutout.load($0, round: true) }, fit: readFit())
    }

    func readFit() -> JarLook.Fit {
        (try? Data(contentsOf: fitFile)).flatMap { try? JSONDecoder().decode(JarLook.Fit.self, from: $0) } ?? JarLook.Fit()
    }

    func write(_ fit: JarLook.Fit) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        try e.encode(fit).write(to: fitFile, options: .atomic)
    }

    enum Problem: Error, Equatable { case notAPicture(String) }

    /// Copies the chosen pictures in, in place of the old ones of that kind. Every picture is tried first, so a
    /// bad one changes nothing. Old copies go to the Trash.
    func setJar(_ file: URL) throws { try replace(jarFiles, with: [(file, "jar")], round: false) }
    func setMarbles(_ files: [URL]) throws {
        try replace(marbleFiles, with: files.enumerated().map { ($1, String(format: "marble-%02d", $0 + 1)) }, round: true)
    }

    private func replace(_ old: [URL], with new: [(file: URL, name: String)], round: Bool) throws {
        // read before anything is moved: a chosen file may be one of the old ones
        let data = try new.map { item -> (Data, String) in
            guard Cutout.load(item.file, round: round) != nil, let d = try? Data(contentsOf: item.file) else { throw Problem.notAPicture(item.file.lastPathComponent) }
            return (d, "\(item.name).\(item.file.pathExtension.lowercased())")
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for f in old { try FileManager.default.trashItem(at: f, resultingItemURL: nil) }
        for (d, name) in data { try d.write(to: folder.appendingPathComponent(name), options: .atomic) }
    }

    /// Back to the drawn jar; the pictures go to the Trash.
    func reset() throws {
        for f in jarFiles + marbleFiles { try FileManager.default.trashItem(at: f, resultingItemURL: nil) }
    }
}
