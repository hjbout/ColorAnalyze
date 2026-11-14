import CoreGraphics
import Foundation

public struct DominantColor: Sendable {
    /// Cluster centroid in OKLab.
    public var centroid: SIMD3<Float>
    /// Fraction of the image assigned to this cluster (0...1).
    public var share: Double
    /// Center of the largest homogeneous patch, normalized with a top-left origin.
    public var location: CGPoint
    /// Found by the accent search (a small, striking color) and not by share.
    public var isAccent = false
}

/// What makes a color worth a marker.
public enum ColorSelection: String, CaseIterable, Identifiable, Sendable {
    /// The colors that cover the most of the photo.
    case area
    /// The outspoken colors of the photo, as far apart in hue as it has them.
    case distinctive

    public var id: Self { self }
    public var title: String {
        switch self {
        case .area: "Area"
        case .distinctive: "Distinctive"
        }
    }
}

public enum DominantColorAnalyzer {
    /// OKLab distance below which over-clustered colors are merged.
    public static let mergeThreshold: Float = 0.05
    /// Patch-search window, as a fraction of the short side.
    public static let windowFraction = 0.06
    /// Patches scoring at least this fraction of the best one count as equally good.
    public static let nearBestFraction = 0.97
    /// Independent k-means runs per analysis; the tightest one is kept.
    public static let restarts = 5

    /// Finds up to `count` dominant colors, sorted by share (largest first).
    /// `weights` (one per pixel, e.g. 1 + strength × saliency) make the subject count
    /// more: they steer the clusters, the shares and where the markers land.
    /// With `.distinctive` the colors are the outspoken ones instead, and `accents` has no meaning.
    public static func analyze(_ buffer: PixelBuffer, count: Int, accents: Int = 0, weights: [Float]? = nil,
                               selection: ColorSelection = .area) -> [DominantColor] {
        let n = buffer.lab.count
        guard n > 0, count > 0 else { return [] }
        guard selection == .area else { return distinctive(buffer, count: count, weights: weights) }
        guard accents > 0 else { return dominant(buffer, count: count, weights: weights) }

        // The accents come out of the same number of colors: the dominant ones are found first, then each accent is the
        // most striking color they leave out. An accent that is not there (a photo without one) is left to a dominant color;
        // the search then runs again for the number that was there, so asking for more accents never changes which are found.
        let patches = accentPatches(in: buffer, weights: weights)
        var wanted = min(accents, count - 1)
        while wanted > 0 {
            let colors = dominant(buffer, count: count - wanted, weights: weights)
            let found = pickAccents(wanted, from: patches, existing: colors.map(\.centroid), buffer: buffer)
            if found.count == wanted { return colors + found }
            wanted = found.count
        }
        return dominant(buffer, count: count, weights: weights)
    }

    static func dominant(_ buffer: PixelBuffer, count: Int, weights: [Float]?) -> [DominantColor] {
        let n = buffer.lab.count

        // Over-cluster, then merge near-duplicates so a large gradient (sky) does not
        // take several slots at the expense of a small accent color.
        let km = KMeans.clusterBest(buffer.lab, weights: weights, k: min(count * 2, n), restarts: restarts)
        let totalMass = km.mass.reduce(0, +)
        let merged = mergeClose(centroids: km.centroids, mass: km.mass, threshold: mergeThreshold)
        let centroids = merged.centroids, mass = merged.mass
        let label = merged.label
        let kept = merged.ranked.prefix(count)
        let assignments = km.assignments.map { label[$0] }

        return kept.map { c in
            DominantColor(centroid: centroids[c],
                          share: mass[c] / totalMass,
                          location: bestLocation(of: c, assignments: assignments, weights: weights,
                                                 centroid: centroids[c], buffer: buffer))
        }
    }

    /// Assigns every pixel to its nearest color and returns each color's share (sums to 1).
    /// With `weights`, pixels count by weight instead of one each.
    public static func shares(of colors: [SIMD3<Float>], in buffer: PixelBuffer, weights: [Float]? = nil) -> [Double] {
        guard !colors.isEmpty, !buffer.lab.isEmpty else { return colors.map { _ in 0 } }
        var mass = [Double](repeating: 0, count: colors.count)
        for (i, p) in buffer.lab.enumerated() {
            mass[KMeans.nearest(p, in: colors)] += Double(weights?[i] ?? 1)
        }
        let total = mass.reduce(0, +)
        return mass.map { $0 / total }
    }

    /// Repeatedly merges the two closest clusters while they are closer than `threshold`
    /// (OKLab), averaging by mass. Returns the merged clusters, the merged index of every
    /// original cluster, and the survivors ranked by mass (largest first).
    static func mergeClose(centroids input: [SIMD3<Float>], mass inputMass: [Double], threshold: Float)
        -> (centroids: [SIMD3<Float>], mass: [Double], label: [Int], ranked: [Int]) {
        var centroids = input
        var mass = inputMass
        var label = Array(centroids.indices) // cluster → merged cluster
        var alive = Array(repeating: true, count: centroids.count)
        while let (a, b) = closestPair(centroids, alive: alive),
              ColorMath.distanceSquared(centroids[a], centroids[b]) < threshold * threshold {
            let total = Float(mass[a] + mass[b])
            centroids[a] = (centroids[a] * Float(mass[a]) + centroids[b] * Float(mass[b])) / total
            mass[a] += mass[b]
            alive[b] = false
            for i in label.indices where label[i] == b { label[i] = a }
        }
        let ranked = centroids.indices.filter { alive[$0] }.sorted { mass[$0] > mass[$1] }
        return (centroids, mass, label, ranked)
    }

    private static func closestPair(_ centroids: [SIMD3<Float>], alive: [Bool]) -> (Int, Int)? {
        var best: (Int, Int)?
        var bestD = Float.infinity
        for i in centroids.indices where alive[i] {
            for j in centroids.indices where j > i && alive[j] {
                let d = ColorMath.distanceSquared(centroids[i], centroids[j])
                if d < bestD {
                    bestD = d
                    best = (i, j)
                }
            }
        }
        return best
    }

    /// Pixel of cluster `c` whose surrounding window holds the most weight of `c`
    /// (pixels count one each without weights, so this is the largest homogeneous patch;
    /// with weights, patches on the subject win). Ties go to the pixel closest to the
    /// centroid. Parts of the window outside the image count as empty, so markers stay
    /// away from the edges.
    fileprivate static func bestLocation(of c: Int, assignments: [Int], weights: [Float]?, centroid: SIMD3<Float>,
                                     buffer: PixelBuffer) -> CGPoint {
        bestPatch(of: c, assignments: assignments, weights: weights, centroid: centroid, buffer: buffer).location
    }

    /// `bestLocation`, with the score of that spot: how much of the window around it the color holds (0...1 without weights).
    private static func bestPatch(of c: Int, assignments: [Int], weights: [Float]?, centroid: SIMD3<Float>,
                                  buffer: PixelBuffer) -> (location: CGPoint, fill: Double) {
        let w = buffer.width, h = buffer.height
        // Summed-area table with a zero border row/column.
        var sat = [Double](repeating: 0, count: (w + 1) * (h + 1))
        for y in 0..<h {
            var row = 0.0
            for x in 0..<w {
                if assignments[y * w + x] == c { row += Double(weights?[y * w + x] ?? 1) }
                sat[(y + 1) * (w + 1) + x + 1] = sat[y * (w + 1) + x + 1] + row
            }
        }
        let half = max(1, Int((Double(min(w, h)) * windowFraction / 2).rounded()))
        let windowArea = Double((2 * half + 1) * (2 * half + 1))

        // Score every pixel of the cluster by how much of the cluster surrounds it.
        var scores = [Double](repeating: -1, count: w * h)
        var maxScore = 0.0
        var sumX = 0.0, sumY = 0.0, sumWeight = 0.0
        for y in 0..<h {
            let y0 = max(0, y - half), y1 = min(h, y + half + 1)
            for x in 0..<w where assignments[y * w + x] == c {
                let x0 = max(0, x - half), x1 = min(w, x + half + 1)
                let inside = sat[y1 * (w + 1) + x1] - sat[y0 * (w + 1) + x1]
                    - sat[y1 * (w + 1) + x0] + sat[y0 * (w + 1) + x0]
                let score = inside / windowArea
                scores[y * w + x] = score
                maxScore = max(maxScore, score)
                let weight = Double(weights?[y * w + x] ?? 1)
                sumX += weight * Double(x)
                sumY += weight * Double(y)
                sumWeight += weight
            }
        }

        // Among the (nearly) best patches take the one closest to the middle of the color's pixels:
        // on a flat backdrop every pixel scores the same, and the corner is a poor place for a marker.
        let cx = sumWeight > 0 ? sumX / sumWeight : Double(w) / 2, cy = sumWeight > 0 ? sumY / sumWeight : Double(h) / 2
        var best = (x: 0, y: 0)
        var bestDistance = Double.infinity
        var bestColorDistance = Float.infinity
        for y in 0..<h {
            for x in 0..<w where scores[y * w + x] >= maxScore * nearBestFraction && scores[y * w + x] >= 0 {
                let d = (Double(x) - cx) * (Double(x) - cx) + (Double(y) - cy) * (Double(y) - cy)
                let colorDistance = ColorMath.distanceSquared(buffer.lab[y * w + x], centroid)
                if d < bestDistance || (d == bestDistance && colorDistance < bestColorDistance) {
                    bestDistance = d
                    bestColorDistance = colorDistance
                    best = (x, y)
                }
            }
        }
        return (CGPoint(x: (Double(best.x) + 0.5) / Double(w), y: (Double(best.y) + 0.5) / Double(h)), maxScore)
    }
}

// MARK: Accents

extension DominantColorAnalyzer {
    /// OKLab distance from the colors already chosen beyond which a patch counts as something else. It compares a patch's
    /// color as a whole, so it can be as small as what makes two colors the same (`mergeThreshold`).
    public static let accentDistance: Float = mergeThreshold
    /// OKLab chroma below which a color is too grey to be an accent.
    public static let accentMinimumChroma: Float = 0.06
    /// Share of the photo (pixels) an accent must cover at least: below it a color is a speck, grain or a glint.
    public static let accentMinimumShare = 0.0015
    /// How much of the patch window the color must fill around its best spot: a coherent patch, not scattered pixels.
    public static let accentMinimumFill = 0.35

    /// Number of clusters the accent candidates are split into.
    static let accentClusters = 8
    /// Distance in the hue space within which clusters are one accent: a rusty pipe has a band of hues and lightnesses, and
    /// in pieces it would not form a patch. It spans some 25° for a muted color and 15° for a vivid one.
    static let accentMergeDistance: Float = 0.12

    /// The most striking color the `existing` colors leave out: far from all of them, saturated, and a coherent patch of
    /// at least 0.15 % of the photo. nil when the photo has no such color.
    public static func findAccent(in buffer: PixelBuffer, existing: [SIMD3<Float>],
                                  weights: [Float]? = nil) -> DominantColor? {
        guard !buffer.lab.isEmpty, !existing.isEmpty else { return nil }
        return pickAccents(1, from: accentPatches(in: buffer, weights: weights), existing: existing, buffer: buffer).first
    }

    /// The patches an accent can come from. They do not depend on the colors chosen so far: a color next to a dominant one
    /// would otherwise lose the pixels closest to it, and with them the patch it forms.
    private static func accentPatches(in buffer: PixelBuffer, weights: [Float]?) -> ColorPatches {
        coherentPatches(in: buffer, minimumChroma: accentMinimumChroma, clusters: accentClusters,
                        mergeDistance: accentMergeDistance, weights: weights)
    }

    /// Up to `count` accents, the most striking first. Patches score by chroma² × distance from the colors chosen × how well
    /// they fill their window: size only has to clear the minimum, so a small vivid patch beats a big, milder one (a sunset glow).
    private static func pickAccents(_ count: Int, from patches: ColorPatches, existing: [SIMD3<Float>],
                                    buffer: PixelBuffer) -> [DominantColor] {
        guard !existing.isEmpty else { return [] }
        var chosen = existing
        var found: [DominantColor] = []
        var candidates = patches.candidates
        func distance(_ candidate: ColorPatch) -> Double {
            Double(ColorMath.distanceSquared(candidate.centroid, chosen[KMeans.nearest(candidate.centroid, in: chosen)]).squareRoot())
        }
        func score(_ candidate: ColorPatch) -> Double { candidate.chroma * candidate.chroma * distance(candidate) * candidate.fill }
        while found.count < count,
              let best = candidates.filter({ distance($0) > Double(accentDistance) }).max(by: { score($0) < score($1) }) {
            found.append(patches.color(of: best, buffer: buffer, isAccent: true))
            chosen.append(best.centroid)
            candidates.removeAll { $0.cluster == best.cluster }
        }
        return found
    }
}

// MARK: Distinctive colors

extension DominantColorAnalyzer {
    /// OKLab lightness outside which a pixel has no hue to go by: it is mostly noise there.
    public static let distinctiveLightness: ClosedRange<Float> = 0.15...0.97
    /// The chroma a pixel must have at least, which follows the photo: from what counts for a harmony to what counts as an accent.
    public static let distinctiveChroma: ClosedRange<Float> = 0.03...0.06
    /// Degrees of OKLab hue between two distinctive colors, as long as the photo has other hues.
    public static let distinctiveHueGap = 20.0
    /// Degrees of hue from which a color counts as fully different.
    public static let distinctiveFullHueGap = 60.0
    /// OKLab lightness between two colors of about the same hue, once the photo has no other hues.
    public static let distinctiveLightnessGap: Float = 0.2

    /// The chroma a pixel of this photo must have to be a candidate: half of what the upper quarter of its pixels reach.
    static func distinctiveChromaFloor(_ chromas: [Float]) -> Float {
        guard !chromas.isEmpty else { return distinctiveChroma.lowerBound }
        let upperQuarter = chromas.sorted()[chromas.count * 3 / 4]
        return min(distinctiveChroma.upperBound, max(distinctiveChroma.lowerBound, upperQuarter / 2))
    }

    /// The hue of a color with the chroma drawn in toward the wheel's rim, so pale colors of different hues stay apart while
    /// clustering, and with little of the lightness: a lighter version of a hue is not another color.
    fileprivate static func hueSpacePoint(_ p: SIMD3<Float>, chroma: Float) -> SIMD3<Float> {
        let scale = 1 / max(chroma, 1e-4).squareRoot()
        return SIMD3(p.x * 0.3, p.y * scale, p.z * scale)
    }

    private static func hueAngle(_ p: SIMD3<Float>) -> Double { Double(atan2(p.z, p.y)) * 180 / .pi }

    /// A cluster of candidates that can be a color of its own.
    fileprivate struct ColorPatch {
        var cluster: Int
        var centroid: SIMD3<Float>
        var share: Double
        var fill: Double
        var chroma: Double { Double((centroid.y * centroid.y + centroid.z * centroid.z).squareRoot()) }
    }

    /// The coherent patches of a photo, with what it takes to put a marker on one.
    fileprivate struct ColorPatches {
        var candidates: [ColorPatch] = []
        var assignments: [Int] = []
        var vividness: [Float] = []

        func color(of patch: ColorPatch, buffer: PixelBuffer, isAccent: Bool = false) -> DominantColor {
            DominantColor(centroid: patch.centroid, share: patch.share,
                          location: bestLocation(of: patch.cluster, assignments: assignments, weights: vividness,
                                                 centroid: patch.centroid, buffer: buffer),
                          isAccent: isAccent)
        }
    }

    /// Clusters the pixels of at least `minimumChroma` by hue and keeps the clusters that are large and coherent enough.
    fileprivate static func coherentPatches(in buffer: PixelBuffer, minimumChroma: Float, clusters: Int,
                                            mergeDistance: Float = mergeThreshold, weights: [Float]?) -> ColorPatches {
        let n = buffer.lab.count
        var points: [SIMD3<Float>] = []
        var pointWeights: [Float] = []
        var pointIndex: [Int] = []
        for (i, p) in buffer.lab.enumerated() where distinctiveLightness.contains(p.x) {
            let chroma = (p.y * p.y + p.z * p.z).squareRoot()
            guard chroma >= minimumChroma else { continue }
            points.append(hueSpacePoint(p, chroma: chroma))
            pointWeights.append(chroma * (weights?[i] ?? 1))
            pointIndex.append(i)
        }
        guard points.count >= max(4, Int(Double(n) * accentMinimumShare)) else { return ColorPatches() }

        let km = KMeans.clusterBest(points, weights: pointWeights, k: min(clusters, points.count), restarts: restarts)
        let merged = mergeClose(centroids: km.centroids, mass: km.mass, threshold: mergeDistance)
        // A color is what its cluster is at its most vivid: vivid pixels count most for its value and for the marker's spot.
        var patches = ColorPatches(assignments: [Int](repeating: -1, count: n), vividness: [Float](repeating: 0, count: n))
        var sums = [Int: SIMD3<Float>](), masses = [Int: Float](), counts = [Int: Int]()
        for (k, i) in pointIndex.enumerated() {
            let cluster = merged.label[km.assignments[k]]
            let p = buffer.lab[i]
            let weight = p.y * p.y + p.z * p.z
            patches.assignments[i] = cluster
            patches.vividness[i] = weight * (weights?[i] ?? 1)
            sums[cluster, default: .zero] += p * weight
            masses[cluster, default: 0] += weight
            counts[cluster, default: 0] += 1
        }

        for cluster in merged.ranked {
            guard let pixels = counts[cluster], Double(pixels) >= Double(n) * accentMinimumShare,
                  let sum = sums[cluster], let mass = masses[cluster] else { continue }
            let centroid = sum / mass
            // Coherence is judged on plain pixels, whatever the weights say.
            let fill = bestPatch(of: cluster, assignments: patches.assignments, weights: nil, centroid: centroid, buffer: buffer).fill
            guard fill >= accentMinimumFill else { continue }
            patches.candidates.append(.init(cluster: cluster, centroid: centroid, share: Double(pixels) / Double(n), fill: fill))
        }
        return patches
    }

    /// Up to `count` outspoken colors. The strongest comes first; each next one is the most vivid coherent patch that lies
    /// furthest in hue from those chosen, so colors that matter to the eye and to a harmony get a marker whatever their area.
    /// What the photo does not have is left to the dominant colors.
    static func distinctive(_ buffer: PixelBuffer, count: Int, weights: [Float]?) -> [DominantColor] {
        var picks: [DominantColor] = []
        let inRange = buffer.lab.filter { distinctiveLightness.contains($0.x) }.map { ($0.y * $0.y + $0.z * $0.z).squareRoot() }
        let patches = coherentPatches(in: buffer, minimumChroma: distinctiveChromaFloor(inRange), clusters: count * 3, weights: weights)

        var candidates = patches.candidates
        var chosen: [ColorPatch] = []
        while chosen.count < count, let next = nextDistinctive(among: candidates, chosen: chosen) {
            chosen.append(next)
            candidates.removeAll { $0.cluster == next.cluster }
        }
        picks = chosen.map { patches.color(of: $0, buffer: buffer) }

        // A photo with few colors keeps the number asked for: the rest are its dominant colors, as far as they are others.
        if picks.count < count {
            for color in dominant(buffer, count: count, weights: weights) where picks.count < count {
                guard color.share >= accentMinimumShare,
                      picks.allSatisfy({ ColorMath.distanceSquared($0.centroid, color.centroid) >= mergeThreshold * mergeThreshold }) else { continue }
                picks.append(color)
            }
        }
        return picks
    }

    /// The candidate that adds the most to those chosen; nil when the rest repeat them.
    private static func nextDistinctive(among candidates: [ColorPatch], chosen: [ColorPatch]) -> ColorPatch? {
        guard !chosen.isEmpty else {
            return candidates.max { $0.chroma * $0.share.squareRoot() * $0.fill < $1.chroma * $1.share.squareRoot() * $1.fill }
        }
        func hueGap(_ candidate: ColorPatch) -> Double {
            chosen.map { abs(ColorMath.signedAngle(from: hueAngle($0.centroid), to: hueAngle(candidate.centroid))) }.min() ?? 180
        }
        // Vividness counts most, then being another hue, up to where a hue is simply different; area counts a little, so
        // that a large muted color (a blue sky) still gets a place next to the small vivid ones.
        func score(_ candidate: ColorPatch) -> Double {
            pow(candidate.chroma, 1.5) * min(hueGap(candidate), distinctiveFullHueGap) * candidate.fill * pow(candidate.share, 0.25)
        }
        let otherHues = candidates.filter { hueGap($0) >= distinctiveHueGap }
        if let best = otherHues.max(by: { score($0) < score($1) }) { return best }

        // No other hues left: the same hue counts when it is clearly lighter or darker, which is a contrast too.
        func lightnessGap(_ candidate: ColorPatch) -> Float {
            chosen.map { abs($0.centroid.x - candidate.centroid.x) }.min() ?? 1
        }
        return candidates.filter { lightnessGap($0) >= distinctiveLightnessGap }
            .max { $0.chroma * Double(lightnessGap($0)) * $0.fill < $1.chroma * Double(lightnessGap($1)) * $1.fill }
    }
}

// MARK: Missing colors

extension DominantColorAnalyzer {
    /// OKLab distance from every existing color beyond which a pixel counts as "not represented yet".
    public static let missingDistance: Float = 0.08

    /// The color that the `existing` colors represent worst, with a place to put a marker on it.
    ///
    /// Every pixel further than `missingDistance` from all existing colors counts with its squared distance
    /// (times its weight, if any), so a large patch of a slightly different color and a small patch of a
    /// very different one — a red boat on blue water — both can win. The pixels are clustered and the
    /// heaviest cluster is returned; nil when everything is already close to a marker color.
    public static func findMissingColor(in buffer: PixelBuffer, existing: [SIMD3<Float>],
                                        weights: [Float]? = nil) -> DominantColor? {
        let n = buffer.lab.count
        guard n > 0 else { return nil }
        guard !existing.isEmpty else { return analyze(buffer, count: 1, weights: weights).first }

        var residual = [Float](repeating: 0, count: n)
        var points: [SIMD3<Float>] = []
        var pointWeights: [Float] = []
        var pointIndex: [Int] = []
        var total = 0.0
        for (i, p) in buffer.lab.enumerated() {
            let d = ColorMath.distanceSquared(p, existing[KMeans.nearest(p, in: existing)]).squareRoot()
            guard d > missingDistance else { continue }
            let weight = d * d * (weights?[i] ?? 1)
            residual[i] = weight
            points.append(p)
            pointWeights.append(weight)
            pointIndex.append(i)
            total += Double(weight)
        }
        // Nothing noteworthy left: less than a speck of the photo is off.
        guard points.count >= max(4, n / 2000) else { return nil }

        let km = KMeans.cluster(points, weights: pointWeights, k: min(6, points.count))
        let merged = mergeClose(centroids: km.centroids, mass: km.mass, threshold: mergeThreshold)
        guard let best = merged.ranked.first else { return nil }

        var assignments = [Int](repeating: -1, count: n)
        for (k, i) in pointIndex.enumerated() { assignments[i] = merged.label[km.assignments[k]] }
        let location = bestLocation(of: best, assignments: assignments, weights: residual,
                                    centroid: merged.centroids[best], buffer: buffer)
        let pixels = assignments.reduce(0) { $0 + ($1 == best ? 1 : 0) }
        return DominantColor(centroid: merged.centroids[best], share: Double(pixels) / Double(n), location: location)
    }
}
