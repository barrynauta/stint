import AppKit
@testable import MarbleJar
import XCTest

final class LookTests: XCTestCase {
    var dir: URL!
    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("marble-jar-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("in"), withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    private func image(_ w: Int, _ h: Int, _ back: CGColor?, _ draw: (CGContext) -> Void) -> CGImage {
        let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        if let back { c.setFillColor(back); c.fill(CGRect(x: 0, y: 0, width: w, height: h)) }
        draw(c)
        return c.makeImage()!
    }

    private func alpha(_ i: CGImage, _ x: Int, _ y: Int) -> Double { NSBitmapImageRep(cgImage: i).colorAt(x: x, y: y)!.alphaComponent }

    private func save(_ i: CGImage, _ name: String) throws -> URL {
        let url = dir.appendingPathComponent("in/\(name)")
        try NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])!.write(to: url)
        return url
    }

    /// A black outline on white, white inside: like a generated jar.
    private var jar: CGImage {
        image(200, 240, .white) { $0.setStrokeColor(.black); $0.setLineWidth(6); $0.stroke(CGRect(x: 40, y: 30, width: 120, height: 180)) }
    }
    private var ball: CGImage { image(100, 100, .white) { $0.setFillColor(NSColor.red.cgColor); $0.fill(CGRect(x: 20, y: 20, width: 60, height: 60)) } }

    func testAPlainBackgroundGoesAndTheInsideStays() {
        let cut = Cutout.make(jar, round: false)!
        XCTAssertEqual(cut.width, 126, accuracy: 2)
        XCTAssertEqual(cut.height, 186, accuracy: 2)
        XCTAssertEqual(alpha(cut, 63, 93), 1, "the white inside the outline is part of the jar")
    }

    func testAMarbleWithoutTransparencyIsCutToACircle() {
        let cut = Cutout.make(ball, round: true)!
        XCTAssertEqual(cut.width, 60, accuracy: 2)
        XCTAssertEqual(alpha(cut, 1, 1), 0)
        XCTAssertEqual(alpha(cut, 30, 30), 1)
    }

    func testRealTransparencyIsKeptAsItIs() {
        let star = image(100, 100, nil) { $0.setFillColor(NSColor.blue.cgColor); $0.fill(CGRect(x: 30, y: 10, width: 40, height: 80)) }
        let cut = Cutout.make(star, round: true)!
        XCTAssertEqual([cut.width, cut.height], [40, 80])
        XCTAssertEqual(alpha(cut, 0, 0), 1, "no circle: the shape is the user's own")
    }

    func testABusyBackgroundStays() {
        let busy = image(80, 80, .white) { c in
            for n in 0..<8 where n % 2 == 0 { c.setFillColor(.black); c.fill(CGRect(x: n * 10, y: 0, width: 10, height: 80)) }
        }
        XCTAssertEqual(Cutout.make(busy, round: false)!.width, 80)
    }

    func testPicturesAreCopiedReplacedAndUsedInOrder() throws {
        let f = LookFolder(dir.appendingPathComponent("look"))
        XCTAssertTrue(f.read().isDrawn)
        let a = try save(ball, "a.png")
        try f.setMarbles(Array(repeating: a, count: 11))
        try f.setJar(try save(jar, "My Jar.png"))
        XCTAssertEqual(f.marbleFiles.map(\.lastPathComponent).prefix(2), ["marble-01.png", "marble-02.png"])
        XCTAssertEqual(f.read().marbles.count, 11)
        XCTAssertNotNil(f.read().jar)
        let old = f.signature
        try f.setMarbles([f.marbleFiles[3]])   // one of its own files
        XCTAssertEqual(f.marbleFiles.count, 1)
        XCTAssertNotEqual(f.signature, old)
        try f.reset()
        XCTAssertTrue(f.read().isDrawn)
    }

    func testABadPictureChangesNothing() throws {
        let f = LookFolder(dir.appendingPathComponent("look"))
        try f.setMarbles([try save(ball, "a.png")])
        let bad = dir.appendingPathComponent("in/bad.png")
        try Data("no picture".utf8).write(to: bad)
        XCTAssertThrowsError(try f.setMarbles([bad])) { XCTAssertEqual($0 as? LookFolder.Problem, .notAPicture("bad.png")) }
        XCTAssertEqual(f.marbleFiles.count, 1)
    }

    func testTheFitIsKeptAndAWildOneIsLimited() throws {
        let f = LookFolder(dir.appendingPathComponent("look"))
        XCTAssertEqual(f.readFit(), JarLook.Fit())
        var fit = JarLook.Fit(); fit.sides = 0.2
        try f.write(fit)
        XCTAssertEqual(f.readFit().sides, 0.2)
        try Data(#"{"sides": 9, "floor": -3}"#.utf8).write(to: f.folder.appendingPathComponent("look.json"))
        XCTAssertEqual(f.readFit().sides, 0.4)
        XCTAssertEqual(f.readFit().floor, 0)
    }
}
