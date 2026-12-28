import StintCore
import SwiftUI

/// The jar with its marbles, the count, and the last seven days.
struct JarView: View {
    var jar: Jar
    var look = JarLook()
    /// More marbles than this are a number under the jar.
    static let drawn = 14
    static let colours: [Color] = [.red, .orange, .yellow, .green, .teal, .blue, .purple]

    var body: some View {
        VStack(spacing: 10) {
            picture.accessibilityHidden(true)
            VStack(spacing: 2) {
                Text(jar.isFull ? "Done for today" : title).font(.headline)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            week
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(jar.isFull ? "Done for today" : title). \(subtitle).")
    }

    private var title: String { jar.marbles == 0 ? "An empty jar" : jar.marbles == 1 ? "1 marble" : "\(jar.marbles) marbles" }

    private var subtitle: String {
        guard let cap = jar.cap else { return "focus periods today" }
        return jar.marbles > cap ? "\(jar.marbles) focus periods, \(jar.marbles - cap) over the cap" : "\(jar.marbles) of \(cap) focus periods"
    }

    /// The size of the jar, and where its inside is, in points.
    private var space: (size: CGSize, left: Double, floor: Double, marble: Double) {
        guard let image = look.jar else { return (CGSize(width: 132, height: 150), 10, 5, 28) }
        let scale = min(190 / Double(image.width), 180 / Double(image.height))
        let size = CGSize(width: Double(image.width) * scale, height: Double(image.height) * scale)
        return (size, size.width * look.fit.sides, size.height * look.fit.floor, size.width * (1 - 2 * look.fit.sides) / 4)
    }

    @ViewBuilder private var picture: some View {
        let s = space
        if let image = look.jar {
            // the picture may be solid inside, so it stands behind the marbles
            ZStack(alignment: .bottomLeading) {
                Image(decorative: image, scale: 1).resizable().interpolation(.high)
                marbles(s.left, s.floor, s.marble)
            }
            .frame(width: s.size.width, height: s.size.height)
        } else {
            ZStack(alignment: .bottomLeading) {
                marbles(s.left, s.floor, s.marble)
                Glass().stroke(Color.primary.opacity(0.35), lineWidth: 3)
            }
            .frame(width: s.size.width, height: s.size.height)
            .background(Glass().fill(Color.primary.opacity(0.05)))
        }
    }

    private func marbles(_ left: Double, _ floor: Double, _ size: Double) -> some View {
        // no marble above the jar: a low, wide jar holds fewer rows
        let fits = Jar.places(Self.drawn).filter { floor + ($0.y + 0.5) * size <= space.size.height * 0.95 }
        return ZStack(alignment: .bottomLeading) {
            Color.clear
            ForEach(Array(fits.prefix(jar.marbles).enumerated()), id: \.offset) { n, place in
                Group {
                    if look.marbles.isEmpty { Marble(colour: Self.colours[n % Self.colours.count]) } else {
                        Image(decorative: look.marbles[n % look.marbles.count], scale: 1).resizable().interpolation(.high).scaledToFit()
                    }
                }
                .frame(width: size, height: size)
                .offset(x: left + (place.x - 0.5) * size, y: -(floor + (place.y - 0.5) * size))
                .transition(.offset(y: -space.size.height).combined(with: .opacity))
            }
        }
        .animation(.interpolatingSpring(stiffness: 90, damping: 11), value: jar.marbles)
    }

    private var week: some View {
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(jar.week, id: \.day) { d in
                VStack(spacing: 3) {
                    ZStack {
                        Circle().fill(d.count == 0 ? Color.primary.opacity(0.08) : Color.teal.opacity(d.full ? 1 : 0.35))
                        Text("\(d.count)").font(.system(size: 10, weight: .semibold, design: .rounded)).foregroundStyle(d.full ? Color.white : .primary)
                    }
                    .frame(width: 20, height: 20)
                    Text(d.date.formatted(.dateTime.weekday(.narrow))).font(.system(size: 9)).foregroundStyle(.secondary)
                }
                .help("\(d.date.formatted(date: .abbreviated, time: .omitted)): \(d.count)")
            }
        }
    }
}

/// A jar: straight walls with round corners at the bottom, and a neck with a rim.
struct Glass: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let neck = 12.0, top = 16.0, corner = 20.0
        p.move(to: CGPoint(x: r.minX + neck - 5, y: r.minY + 2))
        p.addLine(to: CGPoint(x: r.maxX - neck + 5, y: r.minY + 2))
        p.move(to: CGPoint(x: r.minX + neck, y: r.minY + 2))
        p.addLine(to: CGPoint(x: r.minX + neck, y: r.minY + top - 6))
        p.addQuadCurve(to: CGPoint(x: r.minX + 5, y: r.minY + top + 12), control: CGPoint(x: r.minX + 5, y: r.minY + top))
        p.addLine(to: CGPoint(x: r.minX + 5, y: r.maxY - corner))
        p.addQuadCurve(to: CGPoint(x: r.minX + 5 + corner, y: r.maxY - 2), control: CGPoint(x: r.minX + 5, y: r.maxY - 2))
        p.addLine(to: CGPoint(x: r.maxX - 5 - corner, y: r.maxY - 2))
        p.addQuadCurve(to: CGPoint(x: r.maxX - 5, y: r.maxY - corner), control: CGPoint(x: r.maxX - 5, y: r.maxY - 2))
        p.addLine(to: CGPoint(x: r.maxX - 5, y: r.minY + top + 12))
        p.addQuadCurve(to: CGPoint(x: r.maxX - neck, y: r.minY + top - 6), control: CGPoint(x: r.maxX - 5, y: r.minY + top))
        p.addLine(to: CGPoint(x: r.maxX - neck, y: r.minY + 2))
        return p
    }
}

struct Marble: View {
    var colour: Color

    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            Circle()
                .fill(RadialGradient(colors: [colour.opacity(0.55), colour, colour.opacity(0.8)], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: w * 0.75))
                .overlay(Circle().stroke(.black.opacity(0.18), lineWidth: 1))
                .overlay(Ellipse().fill(.white.opacity(0.75)).frame(width: w * 0.26, height: w * 0.17).rotationEffect(.degrees(-30)).offset(x: -w * 0.17, y: -w * 0.22))
        }
    }
}
