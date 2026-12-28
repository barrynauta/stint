import CoreGraphics
import Foundation
import ImageIO

/// Makes a picture ready for the jar: a plain background is cut away and the empty edge is trimmed.
/// Picture generators often deliver no real transparency, so this works on a picture with a flat background too.
enum Cutout {
    /// Pictures are made smaller than this (points on the long side) before anything else.
    static let longest = 1024
    /// How far a colour may be from the background colour (0 to 255 per channel, the largest difference counts).
    static let tolerance = 26

    static func load(_ url: URL, round: Bool) -> CGImage? {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                       kCGImageSourceThumbnailMaxPixelSize: longest] as [CFString: Any]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return make(image, round: round)
    }

    /// `round`: a marble. When its picture has no transparency it is also cut to a circle.
    static func make(_ image: CGImage, round: Bool) -> CGImage? {
        let w = image.width, h = image.height
        guard w > 2, h > 2, var px = pixels(image) else { return nil }
        let border = edge(w, h)
        let transparent = border.contains { px[$0 * 4 + 3] < 250 }
        if !transparent { clear(&px, w, h, border) }
        guard let box = content(px, w, h), let cut = picture(px, w, h)?.cropping(to: box) else { return nil }
        return round && !transparent ? circle(cut) : cut
    }

    private static let space = CGColorSpace(name: CGColorSpace.sRGB)!
    private static let format = CGImageAlphaInfo.premultipliedLast.rawValue

    private static func pixels(_ image: CGImage) -> [UInt8]? {
        let w = image.width, h = image.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let done = px.withUnsafeMutableBytes { raw -> Bool in
            guard let c = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space, bitmapInfo: format) else { return false }
            c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return done ? px : nil
    }

    private static func picture(_ px: [UInt8], _ w: Int, _ h: Int) -> CGImage? {
        guard let data = CGDataProvider(data: Data(px) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: format), provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    private static func edge(_ w: Int, _ h: Int) -> [Int] {
        (0..<w).flatMap { [$0, (h - 1) * w + $0] } + (0..<h).flatMap { [$0 * w, $0 * w + w - 1] }
    }

    /// Takes the background away from the edges inwards. A part of the same colour inside the object stays.
    private static func clear(_ px: inout [UInt8], _ w: Int, _ h: Int, _ border: [Int]) {
        // the background is the middle colour of the edge; when most of the edge has another colour there is none
        let base = (0..<3).map { c in Int(border.map { px[$0 * 4 + c] }.sorted()[border.count / 2]) }
        func away(_ i: Int) -> Int { (0..<3).map { abs(Int(px[i * 4 + $0]) - base[$0]) }.max()! }
        guard border.filter({ away($0) <= tolerance }).count * 4 >= border.count * 3 else { return }
        var seen = [Bool](repeating: false, count: w * h)
        var stack = border.filter { away($0) <= tolerance }
        for i in stack { seen[i] = true }
        var gone: [Int] = []
        while let i = stack.popLast() {
            gone.append(i)
            let x = i % w, y = i / w
            for (nx, ny) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)] where nx >= 0 && nx < w && ny >= 0 && ny < h {
                let n = ny * w + nx
                if !seen[n], away(n) <= tolerance { seen[n] = true; stack.append(n) }
            }
        }
        for i in gone { for c in 0..<4 { px[i * 4 + c] = 0 } }
    }

    /// The part of the picture that is not empty.
    private static func content(_ px: [UInt8], _ w: Int, _ h: Int) -> CGRect? {
        var x0 = w, x1 = -1, y0 = h, y1 = -1
        for y in 0..<h { for x in 0..<w where px[(y * w + x) * 4 + 3] > 12 {
            x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y)
        } }
        return x1 < x0 ? nil : CGRect(x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1)
    }

    private static func circle(_ image: CGImage) -> CGImage? {
        let side = min(image.width, image.height)
        guard let c = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: format) else { return nil }
        c.addEllipse(in: CGRect(x: 0, y: 0, width: side, height: side).insetBy(dx: 1, dy: 1))
        c.clip()
        c.draw(image, in: CGRect(x: (side - image.width) / 2, y: (side - image.height) / 2, width: image.width, height: image.height))
        return c.makeImage()
    }
}
