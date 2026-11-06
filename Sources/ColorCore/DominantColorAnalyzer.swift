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
        // most striking color they leave out. An accent that is not there (a photo without one) is left to a dominant color.
        var colors = dominant(buffer, count: max(1, count - accents), weights: weights)
        var found: [DominantColor] = []
        while found.count < min(accents, count - 1),
              let accent = findAccent(in: buffer, existing: (colors + found).map(\.centroid), weights: weights) {
            found.append(accent)
        }
        if found.count < accents {
            colors = dominant(buffer, count: count - found.count, weights: weights)
        }
        return colors + found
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
    private static func bestLocation(of c: Int, assignments: [Int], weights: [Float]?, centroid: SIMD3<Float>,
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
    /// OKLab distance from the colors already chosen beyond which a color counts as something else.
    public static let accentDistance: Float = 0.07
    /// OKLab chroma below which a color is too grey to be an accent.
    public static let accentMinimumChroma: Float = 0.06
    /// Share of the photo (pixels) an accent must cover at least: below it a color is a speck, grain or a glint.
    public static let accentMinimumShare = 0.0015
    /// How much of the patch window the color must fill around its best spot: a coherent patch, not scattered pixels.
    public static let accentMinimumFill = 0.35

    /// The most striking color the `existing` colors leave out: far from all of them, saturated, and a coherent patch of
    /// at least 0.15 % of the photo. Candidates are clusters of such pixels, scored by chroma² × distance × how well they
    /// fill their patch: size only has to clear the minimum, so a small vivid patch beats a big, milder one. nil when
    /// the photo has no such color.
    public static func findAccent(in buffer: PixelBuffer, existing: [SIMD3<Float>],
                                  weights: [Float]? = nil) -> DominantColor? {
        let n = buffer.lab.count
        guard n > 0, !existing.isEmpty else { return nil }

        var points: [SIMD3<Float>] = []
        var pointWeights: [Float] = []
        var pointIndex: [Int] = []
        var residual = [Float](repeating: 0, count: n)
        for (i, p) in buffer.lab.enumerated() {
            let chroma = (p.y * p.y + p.z * p.z).squareRoot()
            guard chroma > accentMinimumChroma else { continue }
            let d = ColorMath.distanceSquared(p, existing[KMeans.nearest(p, in: existing)]).squareRoot()
            guard d > accentDistance else { continue }
            let weight = chroma * chroma * d * (weights?[i] ?? 1)
            residual[i] = weight
            points.append(p)
            pointWeights.append(weight)
            pointIndex.append(i)
        }
        guard points.count >= max(4, Int(Double(n) * accentMinimumShare)) else { return nil }

        let km = KMeans.cluster(points, weights: pointWeights, k: min(8, points.count))
        let merged = mergeClose(centroids: km.centroids, mass: km.mass, threshold: mergeThreshold)
        var assignments = [Int](repeating: -1, count: n)
        for (k, i) in pointIndex.enumerated() { assignments[i] = merged.label[km.assignments[k]] }

        var counts = [Int: Int]()
        for a in assignments where a >= 0 { counts[a, default: 0] += 1 }

        var best: (cluster: Int, score: Double, location: CGPoint)?
        for cluster in merged.ranked.prefix(6) {
            guard Double(counts[cluster] ?? 0) >= Double(n) * accentMinimumShare else { continue }
            // Coherence is judged on plain pixels, whatever the weights say.
            let patch = bestPatch(of: cluster, assignments: assignments, weights: nil,
                                  centroid: merged.centroids[cluster], buffer: buffer)
            guard patch.fill >= accentMinimumFill else { continue }
            // Size only has to clear the minimums: a small vivid patch must beat a big, milder one (a sunset glow).
            let centroid = merged.centroids[cluster]
            let chroma = Double((centroid.y * centroid.y + centroid.z * centroid.z).squareRoot())
            let distance = Double(ColorMath.distanceSquared(centroid, existing[KMeans.nearest(centroid, in: existing)]).squareRoot())
            let score = chroma * chroma * distance * patch.fill
            if best == nil || score > best!.score {
                let location = bestLocation(of: cluster, assignments: assignments, weights: residual,
                                            centroid: merged.centroids[cluster], buffer: buffer)
                best = (cluster, score, location)
            }
        }
        guard let best else { return nil }
        return DominantColor(centroid: merged.centroids[best.cluster],
                             share: Double(counts[best.cluster] ?? 0) / Double(n),
                             location: best.location, isAccent: true)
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
    private static func hueSpacePoint(_ p: SIMD3<Float>, chroma: Float) -> SIMD3<Float> {
        let scale = 1 / max(chroma, 1e-4).squareRoot()
        return SIMD3(p.x * 0.3, p.y * scale, p.z * scale)
    }

    private static func hueAngle(_ p: SIMD3<Float>) -> Double { Double(atan2(p.z, p.y)) * 180 / .pi }

    /// A cluster of candidates that can be a color of its own.
    private struct DistinctiveCandidate {
        var cluster: Int
        var centroid: SIMD3<Float>
        var share: Double
        var fill: Double
        var chroma: Double { Double((centroid.y * centroid.y + centroid.z * centroid.z).squareRoot()) }
    }

    /// Up to `count` outspoken colors. The strongest comes first; each next one is the most vivid coherent patch that lies
    /// furthest in hue from those chosen, so colors that matter to the eye and to a harmony get a marker whatever their area.
    /// What the photo does not have is left to the dominant colors.
    static func distinctive(_ buffer: PixelBuffer, count: Int, weights: [Float]?) -> [DominantColor] {
        let n = buffer.lab.count
        var picks: [DominantColor] = []
        var chromas = [Float](repeating: 0, count: n)
        var inRange: [Float] = []
        for (i, p) in buffer.lab.enumerated() {
            chromas[i] = (p.y * p.y + p.z * p.z).squareRoot()
            if distinctiveLightness.contains(p.x) { inRange.append(chromas[i]) }
        }
        let floor = distinctiveChromaFloor(inRange)

        var points: [SIMD3<Float>] = []
        var pointWeights: [Float] = []
        var pointIndex: [Int] = []
        for (i, p) in buffer.lab.enumerated() where distinctiveLightness.contains(p.x) && chromas[i] >= floor {
            points.append(hueSpacePoint(p, chroma: chromas[i]))
            pointWeights.append(chromas[i] * (weights?[i] ?? 1))
            pointIndex.append(i)
        }

        if points.count >= max(4, Int(Double(n) * accentMinimumShare)) {
            let km = KMeans.clusterBest(points, weights: pointWeights, k: min(count * 3, points.count), restarts: restarts)
            let merged = mergeClose(centroids: km.centroids, mass: km.mass, threshold: mergeThreshold)
            // A color is what its cluster is at its most vivid: vivid pixels count most for its value and for the marker's spot.
            var assignments = [Int](repeating: -1, count: n)
            var vividness = [Float](repeating: 0, count: n)
            var sums = [Int: SIMD3<Float>](), masses = [Int: Float](), counts = [Int: Int]()
            for (k, i) in pointIndex.enumerated() {
                let cluster = merged.label[km.assignments[k]]
                let weight = chromas[i] * chromas[i]
                assignments[i] = cluster
                vividness[i] = weight * (weights?[i] ?? 1)
                sums[cluster, default: .zero] += buffer.lab[i] * weight
                masses[cluster, default: 0] += weight
                counts[cluster, default: 0] += 1
            }

            var candidates: [DistinctiveCandidate] = []
            for cluster in merged.ranked {
                guard let pixels = counts[cluster], Double(pixels) >= Double(n) * accentMinimumShare,
                      let sum = sums[cluster], let mass = masses[cluster] else { continue }
                let centroid = sum / mass
                // Coherence is judged on plain pixels, whatever the weights say.
                let fill = bestPatch(of: cluster, assignments: assignments, weights: nil, centroid: centroid, buffer: buffer).fill
                guard fill >= accentMinimumFill else { continue }
                candidates.append(.init(cluster: cluster, centroid: centroid, share: Double(pixels) / Double(n), fill: fill))
            }

            var chosen: [DistinctiveCandidate] = []
            while chosen.count < count, let next = nextDistinctive(among: candidates, chosen: chosen) {
                chosen.append(next)
                candidates.removeAll { $0.cluster == next.cluster }
            }
            picks = chosen.map {
                DominantColor(centroid: $0.centroid, share: $0.share,
                              location: bestLocation(of: $0.cluster, assignments: assignments, weights: vividness,
                                                     centroid: $0.centroid, buffer: buffer))
            }
        }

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
    private static func nextDistinctive(among candidates: [DistinctiveCandidate], chosen: [DistinctiveCandidate]) -> DistinctiveCandidate? {
        guard !chosen.isEmpty else {
            return candidates.max { $0.chroma * $0.share.squareRoot() * $0.fill < $1.chroma * $1.share.squareRoot() * $1.fill }
        }
        func hueGap(_ candidate: DistinctiveCandidate) -> Double {
            chosen.map { abs(ColorMath.signedAngle(from: hueAngle($0.centroid), to: hueAngle(candidate.centroid))) }.min() ?? 180
        }
        // Vividness counts most, then being another hue, up to where a hue is simply different; area counts a little, so
        // that a large muted color (a blue sky) still gets a place next to the small vivid ones.
        func score(_ candidate: DistinctiveCandidate) -> Double {
            pow(candidate.chroma, 1.5) * min(hueGap(candidate), distinctiveFullHueGap) * candidate.fill * pow(candidate.share, 0.25)
        }
        let otherHues = candidates.filter { hueGap($0) >= distinctiveHueGap }
        if let best = otherHues.max(by: { score($0) < score($1) }) { return best }

        // No other hues left: the same hue counts when it is clearly lighter or darker, which is a contrast too.
        func lightnessGap(_ candidate: DistinctiveCandidate) -> Float {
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
