import CoreGraphics
import CoreImage
import Foundation
import LocalBookCore
import MLXLMCommon
import Vision

/// Turns a picture into a passage: the text in it when it is mostly text (Vision, on the CPU, no model), otherwise
/// the answer model's description of the figure or chart. The old app's `describe_image` with its OCR-first triage
/// (`_OCR_TEXT_FLOOR` 240) and its two prompts, folded into one that also says which kind it saw.
public enum PictureDescriber {
    /// Characters of recognised text at which a picture counts as a text block and never reaches the model.
    public static let ocrFloor = 240
    /// Pictures a document may send to the answer model; the rest get their text only.
    public static let maxDescribed = 25
    /// Longest side given to the vision encoder.
    static let visionSide = 1024

    public enum Kind: String, Sendable { case text, image, chart }

    public struct Description: Sendable, Equatable {
        public let kind: Kind
        public let text: String
    }

    /// The words Vision can read in the picture, one line each.
    public static func recognizedText(_ cg: CGImage) async -> String {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .utility).async {
                let req = VNRecognizeTextRequest()
                req.recognitionLevel = .accurate
                req.usesLanguageCorrection = true
                try? VNImageRequestHandler(cgImage: cg).perform([req])
                let lines = req.results?.compactMap { $0.topCandidates(1).first?.string } ?? []
                cont.resume(returning: lines.joined(separator: "\n"))
            }
        }
    }

    static let instructions = "You describe pictures from documents for a search index. Be concrete and brief. Never invent numbers you cannot read."

    static func prompt(label: String, context: String) -> String {
        var lines = ["This picture is \(label.lowercased()) of the document “\(context)”.",
                     "Start your reply with CHART: if it is a chart, graph or plot, or IMAGE: otherwise.",
                     "Then describe it in a few sentences: what is shown, the key information it conveys, any labels, captions or annotations.",
                     "For a chart: its type, what data it shows, the key values or trends, and what it concludes.",
                     "If you can read discrete values off a chart, end with a line “Chart data:” and a small Markdown table of them; otherwise end with “Exact values not legible.”"]
        lines.append("Reply with the description only.")
        return lines.joined(separator: "\n")
    }

    /// Asks the loaded answer model (with its vision tower) about the picture. Throws when the model cannot answer.
    @MainActor
    public static func describe(_ cg: CGImage, label: String, context: String, with model: ModelContainer) async throws -> Description {
        let image = CIImage(cgImage: fitted(cg))
        let session = ChatSession(model, instructions: instructions, generateParameters: GenerateParameters(maxTokens: 360, temperature: 0))
        let reply = try await session.respond(to: prompt(label: label, context: context), image: .ciImage(image))
        return parse(reply)
    }

    /// "CHART: …" / "IMAGE: …" into kind and text; a reply with neither is an image.
    public static func parse(_ reply: String) -> Description {
        var text = reply.trimmingCharacters(in: .whitespacesAndNewlines)
        var kind = Kind.image
        for (tag, k) in [("CHART:", Kind.chart), ("IMAGE:", Kind.image)] where text.uppercased().hasPrefix(tag) {
            kind = k
            text = String(text.dropFirst(tag.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            break
        }
        return Description(kind: kind, text: text)
    }

    /// The passage a description becomes, in the old app's shape so old and new libraries read alike:
    /// "=== VISUAL CONTENT ===" then "Page 3: [CHART] …".
    public static func passage(_ d: Description, label: String) -> String {
        let tag: String
        switch d.kind {
        case .chart: tag = "[CHART]"
        case .image: tag = "[IMAGE]"
        case .text: tag = "[TEXT IN IMAGE]"
        }
        return "=== VISUAL CONTENT ===\n\(label): \(tag) \(d.text)"
    }

    /// The picture no larger than `visionSide` on its longest side.
    static func fitted(_ cg: CGImage) -> CGImage {
        let longest = max(cg.width, cg.height)
        guard longest > visionSide else { return cg }
        let scale = Double(visionSide) / Double(longest)
        let w = max(1, Int(Double(cg.width) * scale)), h = max(1, Int(Double(cg.height) * scale))
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return cg }
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage() ?? cg
    }
}
