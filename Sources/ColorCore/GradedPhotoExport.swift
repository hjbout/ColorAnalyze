import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Applies the suggested grading to a photo at its full resolution and writes it as a 16-bit TIFF, or as a JPEG, HEIC or AVIF.
public enum GradedPhotoExport {
    public enum ExportError: LocalizedError {
        case unreadable(URL)
        case renderFailed
        case writeFailed(URL)

        public var errorDescription: String? {
            switch self {
            case .unreadable(let url): "Could not read “\(url.lastPathComponent)” at full resolution."
            case .renderFailed: "The graded photo could not be rendered."
            case .writeFailed(let url): "Could not write “\(url.lastPathComponent)”."
            }
        }
    }

    /// Rows per strip: bounds the memory of the floating-point buffers, whatever the size of the photo.
    private static let stripRows = 256

    public enum Format: String, Sendable, CaseIterable, Identifiable {
        case tiff, jpeg, heic, avif
        public var id: Self { self }

        public var type: UTType {
            switch self {
            case .tiff: .tiff
            case .jpeg: .jpeg
            case .heic: .heic
            case .avif: UTType("public.avif")!
            }
        }

        public var fileExtension: String {
            switch self {
            case .tiff: "tiff"
            case .jpeg: "jpg"
            case .heic: "heic"
            case .avif: "avif"
            }
        }

        public var displayName: String {
            switch self {
            case .tiff: "TIFF"
            case .jpeg: "JPEG"
            case .heic: "HEIC"
            case .avif: "AVIF"
            }
        }

        /// Whether the format's quality is set by a 0–100 slider (the lossy formats) or it is always lossless (TIFF).
        public var isLossy: Bool { self != .tiff }

        /// "a" or "an", for the spoken name ("a JPEG", "an AVIF").
        public var article: String { self == .avif ? "an" : "a" }
    }

    /// How TIFF pixels are packed: LZW and ZIP are both lossless; LZW is the most widely compatible, ZIP usually compresses
    /// photographic detail a little tighter.
    public enum TIFFCompression: Int, Sendable, CaseIterable, Identifiable {
        case none = 1, lzw = 5, zip = 8
        public var id: Self { self }

        public var displayName: String {
            switch self {
            case .none: "None"
            case .lzw: "LZW"
            case .zip: "ZIP"
            }
        }
    }

    /// The format-specific settings a dialog lets the user choose before exporting.
    public struct Options: Sendable {
        /// 0–1, for the lossy formats (JPEG, HEIC, AVIF); ignored for TIFF.
        public var quality: Double = 0.95
        /// JPEG only: encodes the scan progressively (loads coarse-to-fine) instead of baseline.
        public var jpegProgressive = false
        /// TIFF only.
        public var tiffCompression: TIFFCompression = .lzw

        public init(quality: Double = 0.95, jpegProgressive: Bool = false, tiffCompression: TIFFCompression = .lzw) {
            self.quality = quality
            self.jpegProgressive = jpegProgressive
            self.tiffCompression = tiffCompression
        }
    }

    /// A photo at its own size, oriented, as ImageIO decodes it (RAW included), with the metadata of the file.
    public struct FullPhoto: @unchecked Sendable {
        public let image: CGImage
        public let properties: [CFString: Any]
    }

    /// `data`, when given, is the photo itself (a pasted one) and `url` only names it.
    public static func loadFullResolution(url: URL, data: Data? = nil) throws -> FullPhoto {
        let opened = data.map { CGImageSourceCreateWithData($0 as CFData, nil) } ?? CGImageSourceCreateWithURL(url as CFURL, nil)
        guard let source = opened else { throw ExportError.unreadable(url) }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        let width = properties[kCGImagePropertyPixelWidth] as? Int ?? 0
        let height = properties[kCGImagePropertyPixelHeight] as? Int ?? 0
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(width, height, ImageLoader.displayMaxDimension),
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw ExportError.unreadable(url)
        }
        return FullPhoto(image: image, properties: properties)
    }

    /// Grades `source` strip by strip into a 16-bit image of the same size, in the color space of the source
    /// (sRGB when that cannot be an RGB output): colors outside sRGB survive the grading and are only
    /// clipped to the gamut of the source's own space.
    public static func render(_ source: CGImage, settings: GradePreviewSettings) -> CGImage? {
        let plan = GradePreview.Plan(settings)
        let w = source.width, h = source.height
        var space = source.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!
        if space.model != .rgb { space = CGColorSpace(name: CGColorSpace.sRGB)! }
        guard let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 16, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue)
        else { return nil }
        context.interpolationQuality = .none
        let working = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!
        var top = 0
        while top < h {
            let rows = min(stripRows, h - top)
            guard let strip = source.cropping(to: CGRect(x: 0, y: top, width: w, height: rows)) else { return nil }
            let buffer = PixelBuffer(image: strip, maxDimension: max(w, rows))
            guard buffer.width == w, buffer.height == rows else { return nil }
            let linear = buffer.linear, lab = buffer.lab
            var floats = [Float](repeating: 1, count: w * rows * 4)
            floats.withUnsafeMutableBufferPointer { out in
                nonisolated(unsafe) let pixels = out.baseAddress!
                let bands = min(rows, 16)
                DispatchQueue.concurrentPerform(iterations: bands) { band in
                    for i in (band * rows / bands * w)..<((band + 1) * rows / bands * w) {
                        let graded = plan.applyLinear(linear: linear[i], lab: lab[i])
                        pixels[i * 4] = graded.x
                        pixels[i * 4 + 1] = graded.y
                        pixels[i * 4 + 2] = graded.z
                    }
                }
            }
            let stripImage: CGImage? = floats.withUnsafeMutableBytes { raw in
                CGContext(data: raw.baseAddress, width: w, height: rows, bitsPerComponent: 32, bytesPerRow: w * 16,
                          space: working, bitmapInfo: CGBitmapInfo.floatComponents.rawValue
                              | CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipLast.rawValue)?.makeImage()
            }
            guard let stripImage else { return nil }
            context.draw(stripImage, in: CGRect(x: 0, y: h - top - rows, width: w, height: rows))
            top += rows
        }
        return context.makeImage()
    }

    /// The metadata of the original for the graded file: pixels are already upright and the size and
    /// encoding belong to the new file, so those keys go and the orientation becomes 1.
    static func metadata(from original: [CFString: Any], format: Format, options: Options) -> [CFString: Any] {
        var out = original
        for key in [kCGImagePropertyPixelWidth, kCGImagePropertyPixelHeight, kCGImagePropertyDepth, kCGImagePropertyColorModel,
                    kCGImagePropertyProfileName, kCGImagePropertyHasAlpha, kCGImagePropertyJFIFDictionary,
                    kCGImagePropertyRawDictionary, kCGImagePropertyDNGDictionary, kCGImagePropertyIsFloat,
                    kCGImagePropertyIsIndexed] { out[key] = nil }
        out[kCGImagePropertyOrientation] = 1
        var tiff = out[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
        tiff[kCGImagePropertyTIFFOrientation] = 1
        tiff[kCGImagePropertyTIFFCompression] = format == .tiff ? options.tiffCompression.rawValue : nil
        out[kCGImagePropertyTIFFDictionary] = tiff
        if format == .jpeg {
            out[kCGImagePropertyJFIFDictionary] = [kCGImagePropertyJFIFIsProgressive: options.jpegProgressive]
        }
        if var exif = out[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            exif[kCGImagePropertyExifPixelXDimension] = nil
            exif[kCGImagePropertyExifPixelYDimension] = nil
            out[kCGImagePropertyExifDictionary] = exif
        }
        return out
    }

    /// Reads the photo at `url`, grades it and writes it to `destination` (TIFF: 16 bits, losslessly; JPEG, HEIC and AVIF:
    /// lossy, at `options.quality`), in the photo's own color space and with its metadata.
    public static func write(photo url: URL, data: Data? = nil, settings: GradePreviewSettings, format: Format = .tiff, options: Options = .init(),
                              to destination: URL) throws {
        let photo = try loadFullResolution(url: url, data: data)
        guard let graded = render(photo.image, settings: settings) else { throw ExportError.renderFailed }
        guard let target = CGImageDestinationCreateWithURL(destination as CFURL, format.type.identifier as CFString, 1, nil)
        else { throw ExportError.writeFailed(destination) }
        var properties = metadata(from: photo.properties, format: format, options: options)
        if format.isLossy { properties[kCGImageDestinationLossyCompressionQuality] = options.quality }
        // A 16-bit source makes ImageIO write 10-bit HEIC/AVIF, which many apps (PhotoLab among them) cannot read;
        // the lossy formats get the plain 8-bit RGB that Apple's own exports use.
        var output = graded
        if format == .heic || format == .avif, let space = graded.colorSpace,
           let context = CGContext(data: nil, width: graded.width, height: graded.height, bitsPerComponent: 8, bytesPerRow: 0,
                                   space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) {
            context.interpolationQuality = .none
            context.draw(graded, in: CGRect(x: 0, y: 0, width: graded.width, height: graded.height))
            if let eight = context.makeImage() { output = eight }
        }
        CGImageDestinationAddImage(target, output, properties as CFDictionary)
        guard CGImageDestinationFinalize(target) else { throw ExportError.writeFailed(destination) }
    }
}
