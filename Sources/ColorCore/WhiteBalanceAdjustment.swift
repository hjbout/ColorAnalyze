import Foundation

/// A change of white balance by hand, relative to the photo as it is: how its colors would look under another setting.
///
/// The steps are no Kelvin values and not to be typed into PhotoLab: it sets White Balance on the raw data, before its camera
/// profile, while this scales the red and blue of the rendered pixels. The scale follows what PhotoLab's sliders did to the
/// grey of one raw photo (see `calibration/whitebalance`), so a step feels about as large and goes about the same way.
public struct WhiteBalanceAdjustment: Sendable, Hashable {
    public static let range = -100.0...100.0

    /// + = warmer, − = cooler. A step is about 1.5 mired (50 K around 5700 K).
    public var temperature: Double { didSet { temperature = Self.clamped(temperature) } }
    /// + = toward magenta, − = toward green. A step is about one step of PhotoLab's Tint.
    public var tint: Double { didSet { tint = Self.clamped(tint) } }

    public init(temperature: Double = 0, tint: Double = 0) {
        self.temperature = Self.clamped(temperature)
        self.tint = Self.clamped(tint)
    }

    private static func clamped(_ value: Double) -> Double {
        value.isFinite ? min(range.upperBound, max(range.lowerBound, value)) : 0
    }

    public var isNeutral: Bool { temperature == 0 && tint == 0 }

    /// What a step does to the logarithm of red and blue, green staying as it is. Measured in PhotoLab 10.1: 5694 → 4500 K
    /// (−41.1 mired) gave red × 0.768 and blue × 1.215, 5694 → 7000 K (+27.6 mired) red × 1.140 and blue × 0.858. These are the
    /// means of both, times 1.5 mired. 43 steps of Tint gave red × 1.232 and blue × 1.230.
    static let redPerTemperature = 0.0084, bluePerTemperature = -0.0077, perTint = 0.0048

    /// The factors for linear red, green and blue. A grey keeps its luminance.
    public var gains: SIMD3<Float> {
        guard !isNeutral else { return SIMD3(repeating: 1) }
        let red = exp(Self.redPerTemperature * temperature + Self.perTint * tint)
        let blue = exp(Self.bluePerTemperature * temperature + Self.perTint * tint)
        let luminance = 0.2126 * red + 0.7152 + 0.0722 * blue
        return SIMD3(Float(red / luminance), Float(1 / luminance), Float(blue / luminance))
    }

    // MARK: Eyedropper

    /// Why a spot cannot tell the white balance.
    public enum SpotProblem: LocalizedError, Equatable {
        case tooDark, clipped, tooColorful

        public var errorDescription: String? {
            switch self {
            case .tooDark: "That spot is too dark to judge its color. Pick a lighter grey."
            case .clipped: "That spot is blown out, so its color is lost. Pick a darker grey."
            case .tooColorful: "That spot is too colorful to be a grey. Pick something that should be neutral."
            }
        }
    }

    /// The adjustment, in whole steps, that turns this color (linear sRGB, of the photo as it is) into a grey.
    public static func neutralizing(_ color: SIMD3<Float>) throws(SpotProblem) -> WhiteBalanceAdjustment {
        guard color.max() < 0.98 else { throw .clipped }
        guard color.max() > 0.004 else { throw .tooDark }
        guard color.min() > 0 else { throw .tooColorful }
        let red = log(Double(color.y / color.x)), blue = log(Double(color.y / color.z))
        let temperature = (red - blue) / (redPerTemperature - bluePerTemperature)
        let tint = (red - redPerTemperature * temperature) / perTint
        guard range.contains(temperature), range.contains(tint) else { throw .tooColorful }
        return WhiteBalanceAdjustment(temperature: temperature.rounded(), tint: tint.rounded())
    }

    // MARK: Words

    /// "Temperature +12 · Tint −3", leaving out what is not moved; empty when neutral.
    public var summary: String {
        [("Temperature", temperature), ("Tint", tint)].filter { $0.1.rounded() != 0 }
            .map { "\($0.0) \(Self.signed($0.1))" }.joined(separator: " · ")
    }

    /// "+12", "−3" or "0".
    public static func signed(_ value: Double) -> String {
        let whole = Int(value.rounded())
        return whole == 0 ? "0" : whole > 0 ? "+\(whole)" : "−\(-whole)"
    }

    /// What to do in PhotoLab, in its own terms: "a warmer Temperature and more magenta (Tint)"; nil when neutral.
    public var directionInPhotoLab: String? {
        var parts: [String] = []
        if temperature.rounded() != 0 { parts.append(temperature > 0 ? "a warmer Temperature" : "a cooler Temperature") }
        if tint.rounded() != 0 { parts.append(tint > 0 ? "Tint toward magenta" : "Tint toward green") }
        return parts.isEmpty ? nil : parts.joined(separator: " and ")
    }
}

extension PixelBuffer {
    /// The same pixels under another white balance.
    public func adjusted(by adjustment: WhiteBalanceAdjustment) -> PixelBuffer {
        guard !adjustment.isNeutral, !linear.isEmpty else { return self }
        let gains = adjustment.gains, count = linear.count, source = linear, bands = min(count, 64)
        var newLinear = [SIMD3<Float>](repeating: .zero, count: count), newLab = newLinear
        newLinear.withUnsafeMutableBufferPointer { linearOut in
            newLab.withUnsafeMutableBufferPointer { labOut in
                nonisolated(unsafe) let linearOut = linearOut.baseAddress!, labOut = labOut.baseAddress!   // every band writes its own part
                DispatchQueue.concurrentPerform(iterations: bands) { band in
                    for i in (band * count / bands)..<((band + 1) * count / bands) {
                        let color = source[i] * gains
                        linearOut[i] = color
                        labOut[i] = ColorMath.linearToOKLab(color)
                    }
                }
            }
        }
        return PixelBuffer(width: width, height: height, linear: newLinear, lab: newLab)
    }
}

extension LoadedImage {
    /// The photo under another white balance, still the same photo (`id`). `self` must be the photo as it was read, and
    /// `displayBuffer` its `display`, decoded at its own size.
    public func adjusted(by adjustment: WhiteBalanceAdjustment, displayBuffer: PixelBuffer) -> LoadedImage {
        guard !adjustment.isNeutral else { return self }
        var settings = GradePreviewSettings()
        settings.whiteBalance = adjustment
        return replacing(display: GradePreview.render(displayBuffer, settings: settings) ?? display,
                         analysis: analysis.adjusted(by: adjustment), sampling: sampling.adjusted(by: adjustment),
                         whiteBalance: adjustment)
    }
}
