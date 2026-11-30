import CoreGraphics
import Foundation
import ImageIO

/// The painted picture behind a visual: a wide picture made by an image model from the spec's words, saved beside
/// the item and drawn under vector text (words never go through the image model). In Clean, Editorial and Deck it
/// is a band behind the title of the two hero forms; in Sketch and Photo it is a painting of the subject behind the
/// whole page, and in Whiteboard a photograph of an empty board. Which pictures want one, what the model is told,
/// and where the file lives are all here; whether a picture can be made at all is the app's business
/// (`StudioEngine.imagery`), and a picture without one draws its band or its plain background.
public enum VisualHero {
    /// The picture's size in pixels: 16:9, multiples of 16 as diffusion models want.
    public static let width = 1024
    public static let height = 576

    /// Whether this picture carries a painting: every form in a theme that paints the page; the two hero forms elsewhere.
    public static func wants(_ spec: VisualSpec) -> Bool {
        spec.dressing.ground.isPainted || wants(spec.layout)
    }
    /// The forms that carry a band in the themes that do not paint the page.
    public static func wants(_ layout: VisualSpec.Layout) -> Bool { layout == .valueProposition || layout == .infographic }

    /// Whether the answer model should write a scene first: not for a ground that is a surface (the whiteboard), whose
    /// prompt is the theme's own and has nothing to do with the subject.
    public static func wantsScene(_ spec: VisualSpec) -> Bool { spec.dressing.ground != .surface }

    /// The clause every prompt ends with: words never go through the image model (it misspells), the vector text
    /// carries them, and the title sits on the upper part of the picture under a dark veil.
    public static let noWords = "No text, no letters, no words, no numbers, no logos, no watermark. Calm composition with quiet open space across the upper third."
    /// For a painting behind the whole page: the cards go everywhere, so the picture must be calm everywhere.
    public static let noWordsAnywhere = "No text, no letters, no words, no numbers, no logos, no watermark. Calm, uncluttered, with soft even areas across the frame where a diagram can be laid over it."

    /// The theme's medium: what kind of painting sits behind its cards (`VisualTheme.art`).
    public static func direction(forTheme id: String?) -> String { VisualTheme.named(id).art }

    /// The clause for this picture's theme.
    static func closing(for spec: VisualSpec) -> String { spec.dressing.ground.isPainted ? noWordsAnywhere : noWords }

    /// What the image model is asked for when the answer model writes no art direction: the title as a subject, the
    /// first points as hints, in the theme's style, with no words of its own. A surface ground (the whiteboard) is
    /// the theme's sentence alone: the board is not about the subject.
    public static func prompt(for spec: VisualSpec) -> String {
        if spec.dressing.ground == .surface { return direction(forTheme: spec.theme) + " " + noWordsAnywhere }
        let subject = spec.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let hints = spec.items.prefix(3).map(\.title).filter { !$0.isEmpty }.joined(separator: ", ")
        let what = spec.dressing.ground == .scene ? "A wide picture of" : "A wide illustration about"
        var p = "\(what) \(subject.isEmpty ? "the subject" : subject)."
        if !hints.isEmpty { p += " It touches on \(hints)." }
        p += " " + direction(forTheme: spec.theme) + " " + closing(for: spec)
        return p
    }

    /// The answer model writes the art direction: one rich sentence that turns the title into a wordless scene. A
    /// language model is far better than a template at finding the visual metaphor, and the image model follows a
    /// concrete description far better than an abstract subject.
    public static func enrichment(for spec: VisualSpec) -> (instructions: String, prompt: String, tokens: Int) {
        let subject = spec.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let points = (spec.items + spec.stats).prefix(5).map { $0.title + ($0.detail.isEmpty ? "" : ": " + $0.detail) }.joined(separator: "; ")
        let who = switch spec.dressing.id { case "photo": "a photographer"; case "sketch": "a sketch artist"; default: "an illustrator" }
        let instructions = "You are an art director briefing \(who). You describe one wordless picture in one paragraph of at most 60 words: the concrete scene or visual metaphor, its main objects, the composition, the light and the colours. Never mention text, letters, labels, charts or diagrams. Reply with the paragraph only."
        let prompt = "A wide \(spec.dressing.ground.isPainted ? "full-page picture behind" : "backdrop illustration for") a one-page summary titled “\(subject.isEmpty ? "Overview" : subject)”. The page covers: \(points.isEmpty ? "the subject" : points). Style: \(direction(forTheme: spec.theme))"
        return (instructions, prompt, 140)
    }

    /// The model's paragraph made into the image prompt: fences and quotes off, one paragraph, cut at a sentence
    /// before 500 characters, the theme's style and the no-words clause on the end. nil for an empty or odd reply.
    public static func enriched(_ reply: String, for spec: VisualSpec) -> String? {
        var t = reply.replacingOccurrences(of: "```", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        t = t.trimmingCharacters(in: CharacterSet(charactersIn: "\"“”'"))
        if let para = t.components(separatedBy: "\n\n").first { t = para.replacingOccurrences(of: "\n", with: " ") }
        guard t.count >= 20, !t.lowercased().hasPrefix("i can") else { return nil }
        if t.count > 500 {
            let head = String(t.prefix(500))
            if let dot = head.lastIndex(where: { ".!".contains($0) }) { t = String(head[...dot]) } else { t = head }
        }
        return t + " " + direction(forTheme: spec.theme) + " " + closing(for: spec)
    }

    /// The second pass: the same picture painted again from itself, for finer detail and cleaner shapes.
    public static func refinePrompt(for spec: VisualSpec) -> String {
        let finer = switch spec.dressing.ground {
        case .scene where spec.dressing.id == "photo": "The same photograph, sharper and more detailed, with truer light and colour."
        case .scene: "The same drawing, redrawn with finer, more confident lines and richer shading."
        case .surface: "The same photograph, sharper, with truer light and a cleaner surface."
        case .none: "The same picture, redrawn with finer detail, cleaner shapes, richer lighting and smoother gradients."
        }
        return finer + " Keep the composition, the subject and the colours exactly. " + direction(forTheme: spec.theme) + " " + closing(for: spec)
    }

    /// Up to three colours that carry the picture (the most common saturated, mid-light hues), as `#rrggbb`, for
    /// `VisualSpec.palette`. The picture is read at thumbnail size; a grey or near-black picture gives fewer, or none.
    public static func palette(from image: CGImage, count: Int = 3) -> [String] {
        let w = 64, h = 36
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let drawn = pixels.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return [] }
        // 4 bits per channel: 4096 bins; each bin keeps a running mean so the colour returned is real, not the bin centre.
        var count4 = [Int](repeating: 0, count: 4096), sum = [Double](repeating: 0, count: 4096 * 3)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[i]) / 255, g = Double(pixels[i + 1]) / 255, b = Double(pixels[i + 2]) / 255
            let mx = max(r, g, b), mn = min(r, g, b)
            let sat = mx == 0 ? 0 : (mx - mn) / mx
            guard sat > 0.25, mx > 0.2, (r + g + b) / 3 < 0.9 else { continue }      // not grey, not black, not white
            let bin = (Int(pixels[i]) >> 4) << 8 | (Int(pixels[i + 1]) >> 4) << 4 | (Int(pixels[i + 2]) >> 4)
            count4[bin] += 1; sum[bin * 3] += r; sum[bin * 3 + 1] += g; sum[bin * 3 + 2] += b
        }
        var picked: [VisualTheme.RGB] = []
        for bin in count4.indices.sorted(by: { count4[$0] > count4[$1] }) where count4[bin] >= 8 && picked.count < count {
            let n = Double(count4[bin])
            let c = VisualTheme.RGB(hex: String(format: "%02x%02x%02x", Int(sum[bin * 3] / n * 255), Int(sum[bin * 3 + 1] / n * 255), Int(sum[bin * 3 + 2] / n * 255)))!
            // Distinct from what is already picked: at least a visible hue or lightness step apart.
            if picked.allSatisfy({ abs($0.r - c.r) + abs($0.g - c.g) + abs($0.b - c.b) > 0.35 }) { picked.append(c) }
        }
        return picked.map(\.hex)
    }

    /// A stable seed from the title, so the same ask paints the same backdrop on every Mac.
    public static func seed(for spec: VisualSpec) -> UInt64 {
        var h: UInt64 = 5381
        for b in spec.title.lowercased().utf8 { h = (h &* 33) &+ UInt64(b) }
        return h
    }

    /// The file an item's backdrop is saved as, in the Studio folder beside the item.
    public static func fileName(forItem id: String) -> String { id + "-hero.png" }
    public static func url(_ name: String) -> URL { StudioStore.folder.appendingPathComponent(name) }

    // NSCache is thread-safe; the compiler cannot see that.
    nonisolated(unsafe) private static let cache = NSCache<NSString, CGImage>()

    /// The saved backdrop, decoded once and kept; nil when the file is not on this device (the phone, before a
    /// sync) and the form draws its band instead.
    public static func image(named name: String?) -> CGImage? {
        guard let name else { return nil }
        if let hit = cache.object(forKey: name as NSString) { return hit }
        let url = url(name)
        guard FileManager.default.fileExists(atPath: url.path),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        cache.setObject(image, forKey: name as NSString)
        return image
    }

    /// Writes a backdrop as PNG beside the item; returns its size in bytes.
    @discardableResult
    public static func save(_ image: CGImage, as name: String) throws -> Int {
        let url = url(name)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
        cache.setObject(image, forKey: name as NSString)
        return (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
    }

    /// The PNG bytes of a saved backdrop, for the SVG's inline image.
    public static func data(named name: String?) -> Data? {
        guard let name else { return nil }
        return try? Data(contentsOf: url(name))
    }

    /// Removes an item's backdrop when the item goes.
    public static func remove(named name: String?) {
        guard let name else { return }
        cache.removeObject(forKey: name as NSString)
        try? FileManager.default.removeItem(at: url(name))
    }
}
