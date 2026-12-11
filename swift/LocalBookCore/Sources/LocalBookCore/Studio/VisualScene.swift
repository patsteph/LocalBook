import CoreGraphics
import Foundation

/// What a visual is made of once it is laid out: shapes with resolved positions, sizes and style roles, in a
/// 1600×900 frame. The model never sees this; `VisualLayout` builds it from a `VisualSpec`, and every output
/// (the SwiftUI canvas, the PNG, the SVG) is drawn from the same scene, so they cannot disagree. Colours are
/// roles, not values: `VisualTheme` turns a role into a colour for light or dark.
public struct VisualScene: Sendable, Equatable {
    public static let size = CGSize(width: 1600, height: 900)
    public var size: CGSize = VisualScene.size
    public var nodes: [VisualNode] = []
    /// The spec's title, for the picture's accessibility label and the SVG's `<title>`.
    public var title: String = ""
    /// The shrink the layout settled on (1 = the normal type size); the lint reports when it had to go small.
    public var scale: CGFloat = 1

    public init() {}
    public mutating func add(_ node: VisualNode) { nodes.append(node) }

    /// Every rectangle that carries words or a card, for the lint's overlap and overflow checks.
    public var frames: [CGRect] {
        nodes.compactMap { node -> CGRect? in
            switch node {
            case .card(let r, _, _, _, _): return r
            case .text(let t): return t.frame
            case .symbol(_, let r, _): return r
            default: return nil
            }
        }
    }
}

/// A colour's meaning in the picture. The theme gives each a value.
public enum VisualRole: Sendable, Hashable {
    case ink, quiet, surface, rule, background, onAccent
    /// Over a painted backdrop: a dark veil so white words read on any picture, and the white itself. The same in
    /// every theme and appearance, because the picture under them is not the theme's.
    case scrim, onImage
    /// Over a full-page painted ground: the theme's veil, so the picture fades behind the words (Photo darkens it,
    /// Sketch pulls it towards the paper). Clear in themes without a ground.
    case veil
    /// The nth accent (wraps round the theme's palette) and its pale tint.
    case accent(Int), tint(Int)
}

public struct VisualTextStyle: Sendable, Equatable {
    public enum Weight: Sendable { case regular, semibold, bold, heavy }
    public enum Align: Sendable { case leading, center, trailing }
    public var size: CGFloat
    public var weight: Weight = .regular
    /// Figures in the rounded face, whatever the theme (big numbers read better rounded).
    public var rounded = false
    public var role: VisualRole = .ink
    public var align: Align = .leading
    /// The theme's face; the layout sets it when it measures, so the renderers and the metrics agree.
    public var design: VisualTheme.Design = .system

    public init(size: CGFloat, weight: Weight = .regular, rounded: Bool = false, role: VisualRole = .ink, align: Align = .leading) {
        self.size = size; self.weight = weight; self.rounded = rounded; self.role = role; self.align = align
    }
}

/// What a symbol means in the picture; the theme says which SF Symbol draws it.
public enum VisualIcon: String, Sendable, Hashable, CaseIterable {
    case point, benefit, pro, con, before, after
}

/// Words wrapped into a box: the lines are already broken with the real font, so the renderers only place them.
public struct VisualTextBlock: Sendable, Equatable {
    public var frame: CGRect
    public var lines: [String]
    public var style: VisualTextStyle
    public var lineHeight: CGFloat
    public var ascent: CGFloat
    /// Lines were dropped because the box could not hold them; the lint reports it.
    public var truncated: Bool
}

public enum VisualSegment: Sendable, Equatable {
    case move(CGPoint)
    case line(CGPoint)
    case curve(to: CGPoint, control1: CGPoint, control2: CGPoint)
}

public enum VisualNode: Sendable, Equatable {
    /// A rounded box. `hit` is the branch index a tap on it toggles (mind-map branches open in place).
    case card(CGRect, fill: VisualRole, stroke: VisualRole?, radius: CGFloat, hit: Int?)
    case text(VisualTextBlock)
    case stroke([VisualSegment], role: VisualRole, width: CGFloat, dashed: Bool)
    /// A filled polygon (arrowheads).
    case fill([CGPoint], role: VisualRole)
    case dot(CGPoint, radius: CGFloat, fill: VisualRole, stroke: VisualRole?)
    /// A symbol fitted in a box, drawn as the theme's SF Symbol for it; the SVG draws a dot in its place.
    case symbol(VisualIcon, CGRect, role: VisualRole)
    /// The item's painted backdrop, filling the box (cropped, corners rounded); a tinted band when the item has none.
    case image(CGRect, radius: CGFloat)
    /// The item's painted backdrop behind the whole picture (Whiteboard, Sketch, Photo), under the theme's veil; the
    /// first node when it is there. Nothing is drawn for it when the item has no picture on this device.
    case ground
}

/// The tokens a picture is dressed with: colours by role for light and dark, a type face, radii, strokes and the
/// symbols. Four themes to start; a theme is data, so a fifth is one more entry in `all`.
public struct VisualTheme: Sendable, Equatable, Identifiable {
    public struct RGB: Sendable, Equatable {
        public var r: Double, g: Double, b: Double, a: Double
        public init(_ hex: UInt32, alpha: Double = 1) {
            r = Double((hex >> 16) & 0xff) / 255; g = Double((hex >> 8) & 0xff) / 255; b = Double(hex & 0xff) / 255; a = alpha
        }
        /// From `#rrggbb` (or `rrggbb`); nil for anything else.
        public init?(hex text: String) {
            let t = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: "")
            guard t.count == 6, let v = UInt32(t, radix: 16) else { return nil }
            self.init(v)
        }
        /// `#rrggbb` for the SVG.
        public var hex: String { String(format: "#%02x%02x%02x", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded())) }
        /// Relative luminance (WCAG), for the contrast check.
        public var luminance: Double {
            func lin(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
            return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
        }
        /// WCAG contrast ratio between two opaque colours.
        public static func contrast(_ a: RGB, _ b: RGB) -> Double {
            let la = a.luminance, lb = b.luminance
            return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
        }
    }
    public struct Palette: Sendable, Equatable {
        public var ink: RGB, quiet: RGB, surface: RGB, rule: RGB, background: RGB, onAccent: RGB
        public var accents: [RGB]
        /// How strong an accent's tint is on this background.
        public var tintAlpha: Double
    }
    /// The type face: the system face, a serif (Editorial), the rounded face, a felt marker (Whiteboard: Marker Felt)
    /// or handwriting (Sketch: Noteworthy). The last two are faces every Mac and iPhone ships with.
    public enum Design: Sendable, Equatable { case system, serif, rounded, marker, hand }

    /// What stands behind the picture: nothing (the hero forms carry a band), or a painting of the subject or of a
    /// surface behind every form. Only the Mac paints; where the picture is missing the theme draws without it.
    public enum Ground: Sendable, Equatable {
        case none
        /// A painting of the subject in the theme's medium (Sketch, Photo): the answer model writes the scene.
        case scene
        /// A painting of a surface that is not about the subject (Whiteboard: an empty board); no scene is written.
        case surface
        public var isPainted: Bool { self != .none }
    }

    public var id: String
    public var name: String
    /// One line for the picker.
    public var tagline: String
    public var light: Palette
    public var dark: Palette
    public var design: Design = .system
    /// Headings one step heavier (Deck).
    public var heavyHeadings = false
    /// Corner radii relative to Clean (0.25 squares them, as Editorial does).
    public var radiusScale: CGFloat = 1
    /// Line widths relative to Clean.
    public var strokeScale: CGFloat = 1
    /// Cards drawn with an ink outline, as if ruled by hand (Sketch).
    public var outlinedCards = false
    /// Cards cast a soft shadow (Deck).
    public var shadows = false
    /// The font family the SVG names; the canvas uses the system faces, which is what these measure with.
    public var svgFontFamily = "-apple-system, 'SF Pro Text', 'Helvetica Neue', Helvetica, Arial, sans-serif"
    /// The SF Symbol for each meaning; anything missing falls back to `VisualTheme.defaultIcons`.
    public var icons: [VisualIcon: String] = [:]
    /// What the image model paints behind the picture, if anything.
    public var ground: Ground = .none
    /// The colour laid over a painted ground so the words read; nil leaves the picture as painted.
    public var veil: RGB? = nil
    /// Card outlines and straight lines drawn with a hand's small waver (Whiteboard, Sketch), in every renderer.
    public var handDrawn = false
    /// The theme's first accents take the colours of the painted picture (Photo); a whiteboard's markers keep theirs.
    public var matchesPalette = true
    /// The medium the image model is asked for: one sentence that every prompt for this theme carries.
    public var art = "Modern flat vector illustration: soft gradients, rounded geometric shapes, a muted palette with one or two accent colours, light and airy."

    public static let defaultIcons: [VisualIcon: String] = [.point: "sparkle", .benefit: "star.fill", .pro: "checkmark.circle.fill", .con: "xmark.circle.fill", .before: "circle.fill", .after: "circle.fill"]
    public func symbol(for icon: VisualIcon) -> String { icons[icon] ?? Self.defaultIcons[icon] ?? "circle.fill" }

    public func color(_ role: VisualRole, dark isDark: Bool) -> RGB {
        let set = isDark ? dark : light
        switch role {
        case .ink: return set.ink
        case .quiet: return set.quiet
        case .surface: return set.surface
        case .rule: return set.rule
        case .background: return set.background
        case .onAccent: return set.onAccent
        case .scrim: return RGB(0x000000, alpha: 0.45)
        case .onImage: return RGB(0xffffff)
        case .veil: return veil ?? RGB(0x000000, alpha: 0)
        case .accent(let i): return set.accents[((i % set.accents.count) + set.accents.count) % set.accents.count]
        case .tint(let i):
            var c = set.accents[((i % set.accents.count) + set.accents.count) % set.accents.count]
            c.a = set.tintAlpha
            return c
        }
    }

    /// The pairs that fall short of readable contrast: ink and quiet words on the background and surfaces need
    /// 4.5, words on an accent need 3 (WCAG). Empty for every shipped theme; the test holds it so.
    public func contrastProblems() -> [String] {
        var out: [String] = []
        for (name, set) in [("light", light), ("dark", dark)] {
            for (w, word) in [("ink", set.ink), ("quiet", set.quiet)] {
                for (g, ground) in [("background", set.background), ("surface", set.surface)] where RGB.contrast(word, ground) < 4.5 {
                    out.append("\(id) \(name): \(w) on \(g) is \(String(format: "%.1f", RGB.contrast(word, ground)))")
                }
            }
            for (i, a) in set.accents.enumerated() where RGB.contrast(set.onAccent, a) < 3 {
                out.append("\(id) \(name): words on accent \(i) are \(String(format: "%.1f", RGB.contrast(set.onAccent, a)))")
            }
        }
        return out
    }

    /// This theme with its first accents taken from a painted backdrop's colours, each pushed until words on it
    /// read (WCAG 3). Fewer than two usable colours leaves the theme as it is.
    public func matched(to hexes: [String]?) -> VisualTheme {
        let colours = (hexes ?? []).compactMap { RGB(hex: $0) }
        guard colours.count >= 2 else { return self }
        func legible(_ c: RGB, against on: RGB) -> RGB {
            var c = c
            for _ in 0..<10 where RGB.contrast(c, on) < 3 {
                // Move away from the words: darker under light words, lighter under dark ones.
                if on.luminance > 0.5 { c.r *= 0.85; c.g *= 0.85; c.b *= 0.85 }
                else { c.r += (1 - c.r) * 0.2; c.g += (1 - c.g) * 0.2; c.b += (1 - c.b) * 0.2 }
            }
            return c
        }
        var out = self
        for keyPath in [\VisualTheme.light, \VisualTheme.dark] {
            var set = out[keyPath: keyPath]
            for (i, c) in colours.prefix(set.accents.count).enumerated() { set.accents[i] = legible(c, against: set.onAccent) }
            out[keyPath: keyPath] = set
        }
        return out
    }

    /// Every theme, in picker order; Clean is the house default until Patrick names another. The last three paint
    /// the whole page (on a Mac with an image model) and draw by hand.
    public static let all: [VisualTheme] = [.clean, .editorial, .deck, .sketch, .whiteboard, .photo]
    /// The themes whose ground the image model paints.
    public static var painted: [VisualTheme] { all.filter { $0.ground.isPainted } }
    /// The theme with this id, or Clean for nil and for ids from a later version.
    public static func named(_ id: String?) -> VisualTheme { all.first { $0.id == id } ?? .clean }

    /// Crisp, quiet, one accent per item: the look the phone has shipped with, refined.
    public static let clean = VisualTheme(
        id: "clean", name: "Clean", tagline: "Quiet surfaces, one colour per item",
        light: Palette(ink: RGB(0x1d1d1f), quiet: RGB(0x6e6e73), surface: RGB(0xf5f5f7), rule: RGB(0xd2d2d7), background: RGB(0xffffff),
                   onAccent: RGB(0xffffff),
                   accents: [RGB(0x2f6fed), RGB(0xd4731a), RGB(0x2ea04a), RGB(0xe2487e), RGB(0x7c4dff), RGB(0x17a2b8)],
                   tintAlpha: 0.12),
        dark: Palette(ink: RGB(0xf5f5f7), quiet: RGB(0xa1a1a6), surface: RGB(0x2c2c2e), rule: RGB(0x48484a), background: RGB(0x1c1c1e),
                  onAccent: RGB(0x1c1c1e),
                  accents: [RGB(0x5e93ff), RGB(0xffa14a), RGB(0x4cc764), RGB(0xff6b9d), RGB(0x9d7bff), RGB(0x3cc7dd)],
                  tintAlpha: 0.22)
    )

    /// Serif headings, square corners, thin rules, restrained ink colours: a newspaper graphic.
    public static let editorial = VisualTheme(
        id: "editorial", name: "Editorial", tagline: "Serif type, rules and restrained colour",
        light: Palette(ink: RGB(0x141414), quiet: RGB(0x5b5b5b), surface: RGB(0xf4f1ea), rule: RGB(0xcfc9bd), background: RGB(0xfbfaf6),
                   onAccent: RGB(0xffffff),
                   accents: [RGB(0x9b2226), RGB(0x1f3a5f), RGB(0x4f6d3a), RGB(0x7a5c2e), RGB(0x3d3d6b), RGB(0x5c6b73)],
                   tintAlpha: 0.10),
        dark: Palette(ink: RGB(0xeae6dc), quiet: RGB(0xa8a39a), surface: RGB(0x2a2824), rule: RGB(0x4a463f), background: RGB(0x1b1a17),
                  onAccent: RGB(0x1b1a17),
                  accents: [RGB(0xd4595d), RGB(0x6f93c4), RGB(0x8fb06f), RGB(0xc99a55), RGB(0x8d8dc9), RGB(0x9aabb5)],
                  tintAlpha: 0.22),
        design: .serif, radiusScale: 0.25, strokeScale: 0.8,
        svgFontFamily: "'New York', Georgia, 'Times New Roman', serif",
        icons: [.point: "diamond.fill", .benefit: "seal.fill", .pro: "plus.circle.fill", .con: "minus.circle.fill"],
        art: "Flat editorial illustration in the manner of a quality magazine: limited muted palette, bold simple shapes, subtle paper grain, confident negative space."
    )

    /// Dark in both appearances, heavy type, vivid accents and big numbers: a slide for a room.
    public static let deck = VisualTheme(
        id: "deck", name: "Deck", tagline: "Dark, bold, big numbers",
        light: Palette(ink: RGB(0xf7f7f8), quiet: RGB(0xb5b5bf), surface: RGB(0x26262e), rule: RGB(0x3f3f4a), background: RGB(0x15151b),
                   onAccent: RGB(0x15151b),
                   accents: [RGB(0xffb020), RGB(0x3ddc97), RGB(0x4da3ff), RGB(0xff5c8a), RGB(0xb388ff), RGB(0x2ee6d6)],
                   tintAlpha: 0.20),
        dark: Palette(ink: RGB(0xf7f7f8), quiet: RGB(0xb5b5bf), surface: RGB(0x26262e), rule: RGB(0x3f3f4a), background: RGB(0x15151b),
                  onAccent: RGB(0x15151b),
                  accents: [RGB(0xffb020), RGB(0x3ddc97), RGB(0x4da3ff), RGB(0xff5c8a), RGB(0xb388ff), RGB(0x2ee6d6)],
                  tintAlpha: 0.24),
        heavyHeadings: true, radiusScale: 0.8, strokeScale: 1.1, shadows: true,
        icons: [.point: "bolt.fill", .benefit: "star.fill"],
        art: "Clean isometric illustration on a deep dark background: glowing accent colours, soft volumetric light, crisp geometric forms, a sense of depth."
    )

    /// A pencil drawing: handwriting, warm paper, outlines with a hand's waver, and on a Mac with an image model a
    /// graphite sketch of the subject behind the whole page, faded towards the paper. Paper is paper in both
    /// appearances.
    public static let sketch: VisualTheme = {
        let paper = Palette(ink: RGB(0x2b2118), quiet: RGB(0x6d5f55), surface: RGB(0xfff8ec, alpha: 0.88), rule: RGB(0x8c7b6b), background: RGB(0xfaf3e4),
                            onAccent: RGB(0xffffff),
                            accents: [RGB(0xc0392b), RGB(0x1f6f8b), RGB(0xb7791f), RGB(0x4f7a3a), RGB(0x6d4c9f), RGB(0xc2622d)],
                            tintAlpha: 0.18)
        return VisualTheme(
            id: "sketch", name: "Sketch", tagline: "Pencil on paper, drawn by hand",
            light: paper, dark: paper,
            design: .hand, radiusScale: 0.9, strokeScale: 1.2,
            svgFontFamily: "Noteworthy, 'Bradley Hand', 'Segoe Print', 'Comic Sans MS', cursive",
            icons: [.point: "pencil.and.scribble", .benefit: "hand.thumbsup.fill", .pro: "hand.thumbsup", .con: "hand.thumbsdown"],
            ground: .scene, veil: RGB(0xfaf3e4, alpha: 0.58), handDrawn: true, matchesPalette: false,
            art: "A graphite pencil sketch on warm cream drawing paper: confident loose linework, cross-hatching for shade, faint construction lines, a little smudging, the paper's grain showing, no colour, soft and uncluttered."
        )
    }()

    /// A whiteboard: marker type, marker colours, boxes and arrows with a hand's waver, and on a Mac with an image
    /// model a photograph of an empty board behind the whole page. The board is white in both appearances.
    public static let whiteboard: VisualTheme = {
        let board = Palette(ink: RGB(0x1b2430), quiet: RGB(0x4b5563), surface: RGB(0xffffff, alpha: 0.92), rule: RGB(0x6b7480), background: RGB(0xf7f8f9),
                            onAccent: RGB(0xffffff),
                            accents: [RGB(0x1f5fbf), RGB(0xd23f31), RGB(0x2e8b57), RGB(0xd96f12), RGB(0x6f42c1), RGB(0x138496)],
                            tintAlpha: 0.14)
        return VisualTheme(
            id: "whiteboard", name: "Whiteboard", tagline: "Markers on a whiteboard",
            light: board, dark: board,
            design: .marker, radiusScale: 0.6, strokeScale: 1.5,
            svgFontFamily: "'Marker Felt', 'Segoe Print', 'Comic Sans MS', sans-serif",
            icons: [.point: "circle.fill", .benefit: "star.fill", .pro: "checkmark", .con: "xmark"],
            ground: .surface, veil: RGB(0xffffff, alpha: 0.22), handDrawn: true, matchesPalette: false,
            art: "A photograph of a large clean whiteboard filling the whole frame, seen straight on: bright even office light, faint ghosting of old marker, soft reflections, a thin aluminium frame and a marker tray along the bottom edge, one or two small coloured sticky notes near a corner. The board itself empty and white."
        )
    }()

    /// A photograph of the subject behind the whole page under a dark veil, frosted dark cards and white type: a
    /// magazine opener. Dark in both appearances, as Deck is.
    public static let photo: VisualTheme = {
        let night = Palette(ink: RGB(0xf7f7f8), quiet: RGB(0xc9c9d1), surface: RGB(0x101216, alpha: 0.74), rule: RGB(0x8a8a96), background: RGB(0x15151b),
                            onAccent: RGB(0x15151b),
                            accents: [RGB(0xffb020), RGB(0x3ddc97), RGB(0x4da3ff), RGB(0xff5c8a), RGB(0xb388ff), RGB(0x2ee6d6)],
                            tintAlpha: 0.30)
        return VisualTheme(
            id: "photo", name: "Photo", tagline: "A photograph behind white type",
            light: night, dark: night,
            heavyHeadings: true, radiusScale: 0.8, strokeScale: 1.1,
            icons: [.point: "circle.fill", .benefit: "star.fill"],
            ground: .scene, veil: RGB(0x000000, alpha: 0.46),
            art: "A photograph: natural light, a 35 mm lens, shallow depth of field, rich true colours, a cinematic composition with one clear subject and calm, softly blurred surroundings, high detail."
        )
    }()
}
