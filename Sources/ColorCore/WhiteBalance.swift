import Foundation

/// A check for a color cast in the parts of a photo that look neutral (greys, whites, concrete, shadows).
///
/// Grading starts after white balance: a cast shifts every color, so a harmony or a grade built on it aims at the wrong
/// hues. Under one light every grey thing, dark or light, gets the same ratio between red, green and blue. So the check
/// looks for a ratio, not far from neutral, that many pixels of different lightness share, and takes that for the grey of
/// the photo; its (a, b) in OKLab is the cast. Averaging everything of low chroma instead would miss a real cast: tinted
/// greys drop out while faded colors that the cast pulled toward grey come in. It cannot know whether those areas *should*
/// be neutral (a white wall at sunset is orange for a reason), so the result is a hint to look at, not a verdict. It gives no Temperature or Tint values and corrects nothing by itself: PhotoLab sets White Balance on the
/// raw data, before its camera profile, which a correction of the rendered pixels cannot match. A correction to try out is
/// set by hand (`WhiteBalanceAdjustment`).
public struct WhiteBalanceCheck: Sendable, Equatable {
    public enum Verdict: String, Sendable { case neutral, slight, clear, unknown }

    /// OKLab chroma (at medium lightness) up to which a tint can still be a cast on grey, and the lightness range that is
    /// considered. Beyond it, a colored wall is the better explanation.
    public static let maximumCast = 0.045
    public static let lightnessRange: ClosedRange<Float> = 0.25...0.92
    /// How much less likely a grey is the further it lies from neutral: the width of a bell curve over the cast.
    static let expectedCast = 0.04
    /// Share of the photo that must have the same grey for the check to say anything.
    public static let minimumShare = 0.03
    /// Mean chroma of the grey pixels from which the cast is slight / clear.
    public static let slightCast = 0.010, clearCast = 0.020

    /// Share of the photo (0...1) that was taken for grey.
    public var neutralShare: Double
    /// Mean OKLab chroma of those pixels (0 = perfectly neutral).
    public var cast: Double
    /// Mean OKLab a (+ = magenta, − = green) and b (+ = yellow/orange, − = blue).
    public var a: Double
    public var b: Double
    /// Mean OKLab lightness of those pixels: the same (a, b) is a stronger tint on a dark grey than on a light one.
    public var lightness: Double

    public init(neutralShare: Double, cast: Double, a: Double, b: Double, lightness: Double = 0.65) {
        self.neutralShare = neutralShare
        self.cast = cast
        self.a = a
        self.b = b
        self.lightness = lightness
    }

    public var verdict: Verdict {
        guard neutralShare >= Self.minimumShare else { return .unknown }
        return cast < Self.slightCast ? .neutral : cast < Self.clearCast ? .slight : .clear
    }

    /// The direction of the cast in words, e.g. "warm", "cool and green"; nil when neutral or unknown.
    public var direction: String? {
        guard verdict == .slight || verdict == .clear else { return nil }
        let threshold = 0.006
        var parts: [String] = []
        if abs(b) >= threshold { parts.append(b > 0 ? "warm (orange)" : "cool (blue)") }
        if abs(a) >= threshold { parts.append(a > 0 ? "magenta" : "green") }
        if parts.isEmpty { parts.append(abs(b) >= abs(a) ? (b > 0 ? "warm (orange)" : "cool (blue)") : (a > 0 ? "magenta" : "green")) }
        return parts.joined(separator: " and ")
    }

    /// What to try in PhotoLab's White Balance (the opposite of the cast), nil when neutral or unknown.
    public var advice: String? {
        guard verdict == .slight || verdict == .clear else { return nil }
        let threshold = 0.006
        var parts: [String] = []
        if abs(b) >= threshold { parts.append(b > 0 ? "a cooler Temperature" : "a warmer Temperature") }
        if abs(a) >= threshold { parts.append(a > 0 ? "less magenta (Tint toward green)" : "more magenta (Tint toward magenta)") }
        if parts.isEmpty { parts.append(abs(b) >= abs(a) ? (b > 0 ? "a cooler Temperature" : "a warmer Temperature") : (a > 0 ? "Tint toward green" : "Tint toward magenta")) }
        return parts.joined(separator: " and ")
    }

    /// Looks for the grey in `buffer`; `weights` (one per pixel) make the subject count more.
    public static func check(_ buffer: PixelBuffer, weights: [Float]? = nil) -> WhiteBalanceCheck {
        // A histogram of log(red/green) and log(blue/green), one per band of lightness. A cast only moves it.
        let step = 0.02, half = 30, side = 2 * half + 1, bands = 4
        func bin(_ ratio: Float) -> Int? {
            let k = (Double(log(ratio)) / step).rounded()
            return abs(k) <= Double(half) ? Int(k) + half : nil
        }
        var mass = [Double](repeating: 0, count: side * side * bands)
        var bins = [Int32](repeating: -1, count: buffer.lab.count)
        var total = 0.0
        let span = lightnessRange.upperBound - lightnessRange.lowerBound
        for (i, p) in buffer.lab.enumerated() {
            let w = Double(weights?[i] ?? 1)
            total += w
            guard lightnessRange.contains(p.x) else { continue }
            let c = buffer.linear[i]
            guard min(c.x, c.y, c.z) > 0, let u = bin(c.x / c.y), let v = bin(c.z / c.y) else { continue }
            let band = min(bands - 1, Int((p.x - lightnessRange.lowerBound) / span * Float(bands)))
            mass[(v * side + u) * bands + band] += w
            bins[i] = Int32(v * side + u)
        }
        let none = WhiteBalanceCheck(neutralShare: 0, cast: 0, a: 0, b: 0)
        guard total > 0 else { return none }

        // The neighborhood that counts as the same grey: about ±6 % in a ratio, less toward its edge.
        let reach = 3
        var disc: [(u: Int, v: Int, weight: Double)] = []
        for v in -reach...reach {
            for u in -reach...reach where u * u + v * v <= reach * reach {
                disc.append((u, v, 1 - Double(u * u + v * v) / Double((reach + 1) * (reach + 1))))
            }
        }
        var best = (u: 0, v: 0, score: 0.0)
        for v in reach..<(side - reach) {
            for u in reach..<(side - reach) {
                // Roots per band: a grey that runs from dark to light beats one flat area of the same size.
                var roots = 0.0
                for band in 0..<bands {
                    var sum = 0.0
                    for d in disc { sum += d.weight * mass[((v + d.v) * side + u + d.u) * bands + band] }
                    roots += (sum / total).squareRoot()
                }
                guard roots > 0 else { continue }
                let chroma = greyChroma(redToGreen: exp(Double(u - half) * step), blueToGreen: exp(Double(v - half) * step))
                guard chroma <= maximumCast else { continue }
                let score = roots * roots * exp(-chroma * chroma / (2 * expectedCast * expectedCast))
                if score > best.score { best = (u, v, score) }
            }
        }
        guard best.score > 0 else { return none }

        var sumA = 0.0, sumB = 0.0, sumL = 0.0, found = 0.0
        for (i, k) in bins.enumerated() where k >= 0 {
            let du = Int(k) % side - best.u, dv = Int(k) / side - best.v
            guard du * du + dv * dv <= reach * reach else { continue }
            let w = Double(weights?[i] ?? 1), p = buffer.lab[i]
            sumA += w * Double(p.y)
            sumB += w * Double(p.z)
            sumL += w * Double(p.x)
            found += w
        }
        guard found > 0 else { return none }
        let a = sumA / found, b = sumB / found
        return WhiteBalanceCheck(neutralShare: found / total, cast: (a * a + b * b).squareRoot(), a: a, b: b,
                                 lightness: sumL / found)
    }

    /// OKLab chroma of a grey of medium lightness that got this ratio between its channels.
    private static func greyChroma(redToGreen r: Double, blueToGreen b: Double) -> Double {
        let luminance = 0.2126 * r + 0.7152 + 0.0722 * b
        let lab = ColorMath.linearToOKLab(SIMD3(Float(r), 1, Float(b)) * Float(0.27 / luminance))
        return Double((lab.y * lab.y + lab.z * lab.z).squareRoot())
    }
}
