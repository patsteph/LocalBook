import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A picture lifted out of a document, as bytes a `CGImageSource` can open again (JPEG as it was in the file, PNG for
/// anything re-encoded), with where it came from.
public struct ExtractedPicture: Sendable, Equatable {
    public let data: Data
    public let width: Int
    public let height: Int
    /// 1-based page or slide; nil when the format has no pages (a Word file).
    public let page: Int?
    /// "Page 3", "Slide 2", "Picture 4": how the passage names its place.
    public let label: String

    public init(data: Data, width: Int, height: Int, page: Int?, label: String) {
        self.data = data; self.width = width; self.height = height; self.page = page; self.label = label
    }

    public var cgImage: CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// The old app's `_is_meaningful_image`: both sides at least 100 px and not a rule or a strip (aspect over 10).
    public static func meaningful(width: Int, height: Int, minSide: Int = 100) -> Bool {
        guard width >= minSide, height >= minSide else { return false }
        let aspect = Double(max(width, height)) / Double(max(1, min(width, height)))
        return aspect <= 10
    }
}

/// The raster pictures embedded in a PDF (`page.get_images()` in PyMuPDF, which the old app's multimodal extractor
/// used), read straight from each page's XObject resources with CoreGraphics. JPEG streams come out as they are;
/// raw Gray, RGB and CMYK samples are re-encoded as PNG; indexed, masked and exotic images are left out. The same
/// bytes seen twice (a logo on every page) count once.
public enum PDFPictures {
    public static func pictures(in url: URL, limit: Int = 60, minSide: Int = 100) -> [ExtractedPicture] {
        guard let doc = CGPDFDocument(url as CFURL) else { return [] }
        var out: [ExtractedPicture] = []
        var seen = Set<Int>()
        for number in 1...max(1, doc.numberOfPages) {
            guard out.count < limit, let page = doc.page(at: number), let dict = page.dictionary else { continue }
            var resources: CGPDFDictionaryRef?
            guard CGPDFDictionaryGetDictionary(dict, "Resources", &resources), let resources else { continue }
            for stream in imageStreams(in: resources, depth: 0) {
                guard out.count < limit, let picture = picture(from: stream, page: number, minSide: minSide) else { continue }
                let key = fingerprint(picture)
                guard !seen.contains(key) else { continue }
                seen.insert(key)
                out.append(picture)
            }
        }
        return out
    }

    /// Cheap identity for "the same bytes again": size and a hash of the first and last kilobyte.
    static func fingerprint(_ p: ExtractedPicture) -> Int {
        var hasher = Hasher()
        hasher.combine(p.data.count); hasher.combine(p.width); hasher.combine(p.height)
        hasher.combine(p.data.prefix(1024)); hasher.combine(p.data.suffix(1024))
        return hasher.finalize()
    }

    /// Every Image XObject reachable from `resources`, looking one level into Form XObjects (a figure placed as a form).
    static func imageStreams(in resources: CGPDFDictionaryRef, depth: Int) -> [CGPDFStreamRef] {
        var xobjects: CGPDFDictionaryRef?
        guard CGPDFDictionaryGetDictionary(resources, "XObject", &xobjects), let xobjects else { return [] }
        final class Box { var streams: [CGPDFStreamRef] = []; var forms: [CGPDFDictionaryRef] = [] }
        let box = Box()
        CGPDFDictionaryApplyBlock(xobjects, { _, value, _ in
            var stream: CGPDFStreamRef?
            guard CGPDFObjectGetValue(value, .stream, &stream), let stream, let dict = CGPDFStreamGetDictionary(stream) else { return true }
            var subtype: UnsafePointer<CChar>?
            guard CGPDFDictionaryGetName(dict, "Subtype", &subtype), let subtype else { return true }
            switch String(cString: subtype) {
            case "Image": box.streams.append(stream)
            case "Form": box.forms.append(dict)
            default: break
            }
            return true
        }, nil)
        var streams = box.streams
        if depth < 1 {
            for form in box.forms {
                var inner: CGPDFDictionaryRef?
                if CGPDFDictionaryGetDictionary(form, "Resources", &inner), let inner { streams += imageStreams(in: inner, depth: depth + 1) }
            }
        }
        return streams
    }

    static func picture(from stream: CGPDFStreamRef, page: Int, minSide: Int) -> ExtractedPicture? {
        guard let dict = CGPDFStreamGetDictionary(stream) else { return nil }
        var w: CGPDFInteger = 0, h: CGPDFInteger = 0
        guard CGPDFDictionaryGetInteger(dict, "Width", &w), CGPDFDictionaryGetInteger(dict, "Height", &h),
              ExtractedPicture.meaningful(width: Int(w), height: Int(h), minSide: minSide) else { return nil }
        var isMask: CGPDFBoolean = 0
        if CGPDFDictionaryGetBoolean(dict, "ImageMask", &isMask), isMask != 0 { return nil }
        var format = CGPDFDataFormat.raw
        guard let cfData = CGPDFStreamCopyData(stream, &format) else { return nil }
        let data = cfData as Data
        switch format {
        case .JPEG, .jpegEncoded, .JPEG2000:
            // Decodable as they are; make sure, so a broken stream never reaches the describer.
            guard let source = CGImageSourceCreateWithData(cfData, nil), CGImageSourceGetCount(source) > 0 else { return nil }
            return ExtractedPicture(data: data, width: Int(w), height: Int(h), page: page, label: "Page \(page)")
        case .raw:
            guard let image = rawImage(data, width: Int(w), height: Int(h), dict: dict), let png = png(image) else { return nil }
            return ExtractedPicture(data: png, width: Int(w), height: Int(h), page: page, label: "Page \(page)")
        @unknown default:
            return nil
        }
    }

    /// Raw samples with a device (or ICC) colour space and 8 bits a component; anything else is not worth a guess.
    static func rawImage(_ data: Data, width: Int, height: Int, dict: CGPDFDictionaryRef) -> CGImage? {
        var bpc: CGPDFInteger = 8
        _ = CGPDFDictionaryGetInteger(dict, "BitsPerComponent", &bpc)
        guard bpc == 8, let components = componentCount(dict) else { return nil }
        let bytesPerRow = width * components
        guard data.count >= bytesPerRow * height, let provider = CGDataProvider(data: data.prefix(bytesPerRow * height) as CFData) else { return nil }
        let space: CGColorSpace
        let info: CGBitmapInfo
        switch components {
        case 1: space = CGColorSpaceCreateDeviceGray(); info = CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue)
        case 3: space = CGColorSpaceCreateDeviceRGB(); info = CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue)
        case 4: space = CGColorSpaceCreateDeviceCMYK(); info = CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue)
        default: return nil
        }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8 * components, bytesPerRow: bytesPerRow,
                       space: space, bitmapInfo: info, provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// 1, 3 or 4 for DeviceGray/RGB/CMYK (and CalGray/CalRGB), or an ICCBased stream's N; nil for Indexed and the rest.
    static func componentCount(_ dict: CGPDFDictionaryRef) -> Int? {
        var name: UnsafePointer<CChar>?
        if CGPDFDictionaryGetName(dict, "ColorSpace", &name), let name { return count(forSpaceNamed: String(cString: name)) }
        var array: CGPDFArrayRef?
        guard CGPDFDictionaryGetArray(dict, "ColorSpace", &array), let array, CGPDFArrayGetCount(array) >= 2 else { return nil }
        var family: UnsafePointer<CChar>?
        guard CGPDFArrayGetName(array, 0, &family), let family else { return nil }
        switch String(cString: family) {
        case "ICCBased":
            var stream: CGPDFStreamRef?
            guard CGPDFArrayGetStream(array, 1, &stream), let stream, let d = CGPDFStreamGetDictionary(stream) else { return nil }
            var n: CGPDFInteger = 0
            return CGPDFDictionaryGetInteger(d, "N", &n) ? Int(n) : nil
        case "CalRGB": return 3
        case "CalGray": return 1
        default: return nil
        }
    }

    static func count(forSpaceNamed name: String) -> Int? {
        switch name {
        case "DeviceGray", "CalGray", "G": return 1
        case "DeviceRGB", "CalRGB", "RGB": return 3
        case "DeviceCMYK", "CMYK": return 4
        default: return nil
        }
    }

    public static func png(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }
}
