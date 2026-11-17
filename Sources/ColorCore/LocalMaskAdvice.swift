import CoreGraphics
import Foundation

/// The simplest PhotoLab mask for a local adjustment of one color.
///
/// The HSL wheel inside the local adjustment, set to one channel, already picks the color: the mask does not have to
/// select it. It only has to keep out the pixels the channel would also catch but that must not turn (the "conflicts"):
/// other colors in the same channel. Often a mask that ignores color altogether does that: none at all, the subject or
/// the background, a graduated filter, or one Control Point.
public struct LocalMaskAdvice: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        /// No other color falls in the channel: the adjustment can cover the whole photo.
        case wholePhoto
        /// PhotoLab's AI mask on the subject.
        case subject
        /// The same, inverted.
        case background
        /// A graduated filter, full at `start` and on the side away from `end`, gone at `end`. Points in 0...1 of the
        /// photo's width and height, from the top-left.
        case gradient(start: CGPoint, end: CGPoint)
        /// A Control Point at `center` (0...1 of width and height); `radius` is a fraction of the photo's long side.
        case controlPoint(center: CGPoint, radius: Double)
    }

    public let kind: Kind
    /// Share of the color (chroma-weighted) the mask covers.
    public let coverage: Double
    /// Share of the conflicting pixels the mask still covers.
    public let leak: Double
    /// True when the conflicting pixels are so few next to the color that leaking into them hardly matters.
    public let conflictIsMinor: Bool
    /// True when even the best simple mask leaks or misses too much: brush the red areas out of it.
    public let needsBrush: Bool

    /// The color's pixels and the conflicting ones, at the analysis size, to show over the photo.
    public let width: Int
    public let height: Int
    public let target: [Float]
    public let conflict: [Float]

    /// Below this, a mask covers too little of the color.
    public static let wantedCoverage = 0.85
    /// Above this, a mask catches too many conflicting pixels.
    public static let allowedLeak = 0.1
    /// Conflicts weighing at most this share of the color are ignored: the whole photo will do.
    public static let minorConflict = 0.05

    // MARK: Advice

    /// The mask for a color with these per-pixel weights (row-major from the top-left, `width`×`height`): `target` is
    /// how much each pixel belongs to the color, `conflict` how much it would be wrongly caught. `foreground` (1 =
    /// subject) at the same size, when the photo has one. Nil when the color has no pixels.
    public static func advise(width: Int, height: Int, target: [Float], conflict: [Float],
                              foreground: [Float]? = nil) -> LocalMaskAdvice? {
        let count = width * height
        guard width > 0, height > 0, target.count == count, conflict.count == count else { return nil }
        let targetTotal = target.reduce(0, +), conflictTotal = conflict.reduce(0, +)
        guard targetTotal > 0 else { return nil }

        func advice(_ kind: Kind, coverage: Double, leak: Double, minor: Bool = false, brush: Bool = false) -> LocalMaskAdvice {
            LocalMaskAdvice(kind: kind, coverage: coverage, leak: leak, conflictIsMinor: minor, needsBrush: brush,
                            width: width, height: height, target: target, conflict: conflict)
        }

        if Double(conflictTotal) <= minorConflict * Double(targetTotal) {
            return advice(.wholePhoto, coverage: 1, leak: 1, minor: true)
        }

        let grid = Grid(width: width, height: height, target: target, conflict: conflict,
                        foreground: foreground?.count == count ? foreground : nil)
        // Simplest first: the first kind of mask that is good enough wins.
        let categories: [[Candidate]] = [grid.subjectCandidates(), grid.gradientCandidates(), grid.controlPointCandidates()]
        var best: Candidate?
        for candidates in categories {
            guard let top = candidates.max(by: { $0.score < $1.score }) else { continue }
            if top.coverage >= wantedCoverage && top.leak <= allowedLeak {
                return advice(top.kind, coverage: top.coverage, leak: top.leak)
            }
            if best.map({ top.score > $0.score }) ?? true { best = top }
        }
        guard let best else { return nil }
        return advice(best.kind, coverage: best.coverage, leak: best.leak, brush: true)
    }

    /// The weights `advise` takes, for the color at `index` of `colors` (OKLab) in `buffer`, after the photo-wide grading
    /// (`graded` maps a pixel's linear sRGB and OKLab to its graded linear sRGB): a pixel counts by how chromatic it is
    /// once graded, and only when it is then in `channel`. The color's own pixels are its region (the nearest-color rule
    /// of the coverage); the others in the channel are the conflicts.
    public static func weights(in buffer: PixelBuffer, colors: [SIMD3<Float>], index: Int, channel: DxOChannel,
                               graded: (SIMD3<Float>, SIMD3<Float>) -> SIMD3<Float>) -> (target: [Float], conflict: [Float]) {
        let count = buffer.width * buffer.height
        var target = [Float](repeating: 0, count: count), conflict = target, own = target
        guard colors.indices.contains(index) else { return (target, conflict) }
        for i in 0..<count {
            let color = SRGBColor(linear: graded(buffer.linear[i], buffer.lab[i])).clamped
            let weight = Float(min(1, color.chroma / 0.1))
            let inside = KMeans.nearest(buffer.lab[i], in: colors) == index
            if inside { own[i] = weight }
            guard weight > 0, DxOMapping.channel(for: color) == channel else { continue }
            if inside { target[i] = weight } else { conflict[i] = weight }
        }
        // A color that the grading pushes just out of the channel is still the one to mask.
        if !target.contains(where: { $0 > 0 }) { target = own }
        return (target, conflict)
    }

    // MARK: Overlay

    /// Over the photo: the color's pixels as they are, the conflicting ones tinted red, everything else dimmed.
    public func overlayImage(dim: Double = 0.62) -> CGImage? {
        let dimAlpha = Float(min(1, max(0, dim)))
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        for i in 0..<(width * height) {
            let t = min(1, target[i] * 2), c = min(1, conflict[i] * 2)
            if c > 0 && c >= t {
                // Premultiplied red.
                let alpha = 0.3 + 0.4 * c
                bytes[i * 4] = UInt8((alpha * 235).rounded())
                bytes[i * 4 + 1] = UInt8((alpha * 40).rounded())
                bytes[i * 4 + 2] = UInt8((alpha * 40).rounded())
                bytes[i * 4 + 3] = UInt8((alpha * 255).rounded())
            } else {
                bytes[i * 4 + 3] = UInt8((dimAlpha * (1 - t) * 255).rounded())
            }
        }
        return bytes.withUnsafeMutableBytes { raw in
            CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                      bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
        }
    }

    // MARK: Search

    struct Candidate {
        var kind: Kind
        var coverage: Double
        var leak: Double
        /// Missing a little of the color is better than turning a conflicting color.
        var score: Double { coverage - 2 * leak }
    }

    /// The weights summed into cells of at most `maxCells` on the long side, with each cell's center in coordinates
    /// scaled by the long side (so distances and angles are true to the photo).
    struct Grid {
        static let maxCells = 64

        let columns: Int
        let rows: Int
        let target: [Double]
        let conflict: [Double]
        let foreground: [Double]?
        let targetTotal: Double
        let conflictTotal: Double
        /// The photo's size in long-side units: one of them is 1.
        let extent: (x: Double, y: Double)
        let width: Int
        let height: Int

        init(width: Int, height: Int, target: [Float], conflict: [Float], foreground: [Float]?) {
            let scale = min(1, Double(Self.maxCells) / Double(max(width, height)))
            columns = max(1, Int((Double(width) * scale).rounded()))
            rows = max(1, Int((Double(height) * scale).rounded()))
            self.width = width
            self.height = height
            var t = [Double](repeating: 0, count: columns * rows), c = t, f = t, n = t
            for y in 0..<height {
                let row = min(rows - 1, y * rows / height)
                for x in 0..<width {
                    let cell = row * columns + min(columns - 1, x * columns / width), i = y * width + x
                    t[cell] += Double(target[i])
                    c[cell] += Double(conflict[i])
                    if let foreground { f[cell] += Double(foreground[i]) }
                    n[cell] += 1
                }
            }
            self.target = t
            self.conflict = c
            self.foreground = foreground == nil ? nil : zip(f, n).map { $1 > 0 ? $0 / $1 : 0 }
            targetTotal = t.reduce(0, +)
            conflictTotal = c.reduce(0, +)
            let long = Double(max(width, height))
            extent = (Double(width) / long, Double(height) / long)
        }

        /// A cell's center in long-side units.
        func center(_ cell: Int) -> (x: Double, y: Double) {
            ((Double(cell % columns) + 0.5) / Double(columns) * extent.x, (Double(cell / columns) + 0.5) / Double(rows) * extent.y)
        }

        func normalized(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: x / extent.x, y: y / extent.y)
        }

        func evaluate(_ kind: Kind, strength: (Int) -> Double) -> Candidate {
            var covered = 0.0, leaked = 0.0
            for cell in target.indices {
                let m = strength(cell)
                guard m > 0 else { continue }
                covered += target[cell] * m
                leaked += conflict[cell] * m
            }
            return Candidate(kind: kind, coverage: targetTotal > 0 ? covered / targetTotal : 0,
                             leak: conflictTotal > 0 ? leaked / conflictTotal : 0)
        }

        func subjectCandidates() -> [Candidate] {
            guard let foreground else { return [] }
            return [evaluate(.subject) { foreground[$0] }, evaluate(.background) { 1 - foreground[$0] }]
        }

        /// Straight transitions in eight directions, at every position and three widths.
        func gradientCandidates() -> [Candidate] {
            let corners = [(0.0, 0.0), (extent.x, 0.0), (0.0, extent.y), (extent.x, extent.y)]
            let centers = target.indices.map(center)
            var candidates: [Candidate] = []
            for step in 0..<8 {
                let angle = Double(step) * .pi / 4
                // Full on the low side of the projection on (dx, dy), gone past the end line.
                let dx = cos(angle), dy = sin(angle)
                let projections = corners.map { $0.0 * dx + $0.1 * dy }
                guard let low = projections.min(), let high = projections.max(), high > low else { continue }
                let span = high - low
                let projected = centers.map { $0.x * dx + $0.y * dy }
                let middle = (x: extent.x / 2, y: extent.y / 2), middleProjection = middle.x * dx + middle.y * dy
                func point(at p: Double) -> CGPoint {
                    normalized(middle.x + (p - middleProjection) * dx, middle.y + (p - middleProjection) * dy)
                }
                for band in [0.05, 0.15, 0.3] {
                    for f in stride(from: 0.0, through: 1 - band, by: 0.025) {
                        let start = low + f * span, end = start + band * span
                        let kind = Kind.gradient(start: point(at: start), end: point(at: end))
                        candidates.append(evaluate(kind) { cell in
                            min(1, max(0, (end - projected[cell]) / (end - start)))
                        })
                    }
                }
            }
            return candidates
        }

        /// One Control Point: full in the inner part of its circle, fading out to its edge.
        func controlPointCandidates() -> [Candidate] {
            let centers = target.indices.map(center)
            let step = max(1, max(columns, rows) / 16)
            var candidates: [Candidate] = []
            for row in stride(from: 0, to: rows, by: step) {
                for column in stride(from: 0, to: columns, by: step) where target[row * columns + column] > 0 {
                    let c = center(row * columns + column)
                    for radius in [0.08, 0.14, 0.22, 0.32, 0.45] {
                        let kind = Kind.controlPoint(center: normalized(c.x, c.y), radius: radius)
                        let inner = radius * 0.6
                        candidates.append(evaluate(kind) { cell in
                            let d = hypot(centers[cell].x - c.x, centers[cell].y - c.y)
                            return d <= inner ? 1 : max(0, (radius - d) / (radius - inner))
                        })
                    }
                }
            }
            return candidates
        }
    }
}
