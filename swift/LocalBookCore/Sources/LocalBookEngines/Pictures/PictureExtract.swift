import Foundation
import LocalBookCore
import ImageIO
import ZIPFoundation

/// The pictures inside a document, for describing: embedded images from a PDF (CoreGraphics), the media parts of a
/// slide deck or a Word file (the zip's `ppt/media` and `word/media`, tied to their slide where the deck says).
/// The old app's `multimodal_extractor.extract_images_from_pdf`, with its caps: at most 60 pictures a document, each at
/// least 100 px a side and not a strip.
public enum PictureExtract {
    public static let maxPerDocument = 60
    public static let minSide = 100

    /// Formats whose pictures this reads.
    public static let formats = ["pdf", "pptx", "docx"]
    public static func canRead(format: String) -> Bool { formats.contains(format) }

    public static func pictures(in url: URL, format: String) throws -> [ExtractedPicture] {
        switch format {
        case "pdf": return PDFPictures.pictures(in: url, limit: maxPerDocument, minSide: minSide)
        case "pptx": return try slides(url)
        case "docx": return try word(url)
        default: return []
        }
    }

    /// Every picture a slide shows, in slide order, labelled with its slide.
    static func slides(_ url: URL) throws -> [ExtractedPicture] {
        let archive = try Archive(url: url, accessMode: .read)
        guard let pres = try OfficePackage.part(archive, "ppt/presentation.xml") else { return [] }
        let order = PPTXReader.SlideListParser(); order.parse(pres)
        let rels = try OfficePackage.relationships(archive, relsPath: "ppt/_rels/presentation.xml.rels", base: "ppt")
        var out: [ExtractedPicture] = []
        var seen = Set<String>()
        var number = 0
        for rid in order.slideIds {
            guard let path = rels[rid] else { continue }
            number += 1
            let file = (path as NSString).lastPathComponent
            let dir = (path as NSString).deletingLastPathComponent
            let slideRels = try OfficePackage.relationships(archive, relsPath: "\(dir)/_rels/\(file).rels", base: dir)
            for target in slideRels.values.sorted() where target.contains("/media/") && !seen.contains(target) {
                guard out.count < maxPerDocument else { return out }
                seen.insert(target)
                if let picture = media(archive, path: target, page: number, label: "Slide \(number)") { out.append(picture) }
            }
        }
        return out
    }

    /// Every picture the body of a Word file places, in the order it places them.
    static func word(_ url: URL) throws -> [ExtractedPicture] {
        let archive = try Archive(url: url, accessMode: .read)
        guard let body = try OfficePackage.part(archive, "word/document.xml"), let xml = String(data: body, encoding: .utf8) else { return [] }
        let rels = try OfficePackage.relationships(archive, relsPath: "word/_rels/document.xml.rels", base: "word")
        var out: [ExtractedPicture] = []
        var seen = Set<String>()
        for match in xml.matches(of: #/r:embed="([^"]+)"/#) {
            guard out.count < maxPerDocument else { break }
            guard let target = rels[String(match.1)], target.contains("/media/"), !seen.contains(target) else { continue }
            seen.insert(target)
            if let picture = media(archive, path: target, page: nil, label: "Picture \(out.count + 1)") { out.append(picture) }
        }
        return out
    }

    /// One media part as a picture, when ImageIO can open it (PNG, JPEG, GIF, TIFF, HEIC; not EMF/WMF/SVG) and it is
    /// big enough to mean something.
    static func media(_ archive: Archive, path: String, page: Int?, label: String) -> ExtractedPicture? {
        guard let data = try? OfficePackage.part(archive, path), !data.isEmpty,
              let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0,
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = props[kCGImagePropertyPixelWidth] as? Int, let height = props[kCGImagePropertyPixelHeight] as? Int,
              ExtractedPicture.meaningful(width: width, height: height, minSide: minSide) else { return nil }
        return ExtractedPicture(data: data, width: width, height: height, page: page, label: label)
    }
}
