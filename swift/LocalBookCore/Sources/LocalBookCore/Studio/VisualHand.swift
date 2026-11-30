import CoreGraphics
import Foundation

/// The hand's waver for the Whiteboard and Sketch themes: every card's outline and every straight line in a laid-out
/// scene is redrawn as a slightly uneven path, the way a marker or a pencil moves. Deterministic (the waver is a hash
/// of where the point is), so the same picture draws the same on every device and in every renderer; nothing is
/// measured again, so the lint's view of the picture is unchanged (the cards keep their frames and the strokes add
/// no words).
public enum VisualHand {
    /// How far a point may wander, in scene units (the scene is 1600 wide).
    static let amplitude: CGFloat = 1.7
    /// The spacing of the points along an edge.
    static let step: CGFloat = 18

    public static func redraw(_ scene: VisualScene, theme: VisualTheme) -> VisualScene {
        var out = scene
        out.nodes = []
        for node in scene.nodes {
            switch node {
            case .card(let r, let fill, let stroke, let radius, let hit):
                // The fill stays a clean card (the renderers add no outline: the theme does not ask for one);
                // the outline is the hand's.
                out.add(.card(r, fill: fill, stroke: nil, radius: radius, hit: hit))
                out.add(.stroke(outline(r, radius: radius), role: stroke ?? .ink, width: 2.2, dashed: false))
            case .stroke(let segments, let role, let width, let dashed):
                out.add(.stroke(wavered(segments), role: role, width: width, dashed: dashed))
            default:
                out.add(node)
            }
        }
        return out
    }

    /// A small, repeatable offset for a point: the same point always wavers the same way.
    static func jitter(_ p: CGPoint, _ salt: Int) -> CGPoint {
        var h: UInt64 = 1469598103934665603
        for v in [Int(p.x.rounded()), Int(p.y.rounded()), salt] { h = (h ^ UInt64(bitPattern: Int64(v))) &* 1099511628211 }
        let a = CGFloat(Double(h & 0xffff) / 65535 - 0.5) * 2 * amplitude
        let b = CGFloat(Double((h >> 16) & 0xffff) / 65535 - 0.5) * 2 * amplitude
        return CGPoint(x: p.x + a, y: p.y + b)
    }

    /// The straight line from `a` to `b` as points every `step`, each nudged; the ends are nudged less so joins meet.
    static func points(from a: CGPoint, to b: CGPoint, salt: Int) -> [CGPoint] {
        let dx = b.x - a.x, dy = b.y - a.y
        let len = (dx * dx + dy * dy).squareRoot()
        let n = max(1, Int((len / step).rounded()))
        return (0...n).map { i in
            let t = CGFloat(i) / CGFloat(n)
            let p = CGPoint(x: a.x + dx * t, y: a.y + dy * t)
            let j = jitter(p, salt)
            // Ends stay close to where they were asked, so arrowheads and corners still meet the line.
            let k: CGFloat = (i == 0 || i == n) ? 0.35 : 1
            return CGPoint(x: p.x + (j.x - p.x) * k, y: p.y + (j.y - p.y) * k)
        }
    }

    /// A rounded rectangle as one wavering closed path: four edges and four corner arcs (three points each).
    static func outline(_ r: CGRect, radius: CGFloat) -> [VisualSegment] {
        let rad = min(radius, r.width / 2, r.height / 2)
        var pts: [CGPoint] = []
        func arc(_ c: CGPoint, from: CGFloat, to: CGFloat) {
            for i in 1...3 {
                let a = from + (to - from) * CGFloat(i) / 4
                pts.append(jitter(CGPoint(x: c.x + rad * cos(a), y: c.y + rad * sin(a)), 7))
            }
        }
        pts += points(from: CGPoint(x: r.minX + rad, y: r.minY), to: CGPoint(x: r.maxX - rad, y: r.minY), salt: 1)
        if rad > 0 { arc(CGPoint(x: r.maxX - rad, y: r.minY + rad), from: -.pi / 2, to: 0) }
        pts += points(from: CGPoint(x: r.maxX, y: r.minY + rad), to: CGPoint(x: r.maxX, y: r.maxY - rad), salt: 2)
        if rad > 0 { arc(CGPoint(x: r.maxX - rad, y: r.maxY - rad), from: 0, to: .pi / 2) }
        pts += points(from: CGPoint(x: r.maxX - rad, y: r.maxY), to: CGPoint(x: r.minX + rad, y: r.maxY), salt: 3)
        if rad > 0 { arc(CGPoint(x: r.minX + rad, y: r.maxY - rad), from: .pi / 2, to: .pi) }
        pts += points(from: CGPoint(x: r.minX, y: r.maxY - rad), to: CGPoint(x: r.minX, y: r.minY + rad), salt: 4)
        if rad > 0 { arc(CGPoint(x: r.minX + rad, y: r.minY + rad), from: .pi, to: 3 * .pi / 2) }
        guard let first = pts.first else { return [] }
        // The pen comes back a touch past where it started, as a hand's box does.
        return [.move(first)] + pts.dropFirst().map { .line($0) } + [.line(CGPoint(x: first.x + 2, y: first.y + 1))]
    }

    /// Straight segments wavered; curves kept (a curve already looks drawn).
    static func wavered(_ segments: [VisualSegment]) -> [VisualSegment] {
        var out: [VisualSegment] = []
        var pen = CGPoint.zero
        for seg in segments {
            switch seg {
            case .move(let p): out.append(.move(p)); pen = p
            case .line(let p):
                out += points(from: pen, to: p, salt: 5).dropFirst().map { .line($0) }
                pen = p
            case .curve(let to, _, _): out.append(seg); pen = to
            }
        }
        return out
    }
}
