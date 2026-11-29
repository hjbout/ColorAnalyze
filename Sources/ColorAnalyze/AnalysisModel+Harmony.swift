import AppKit
import ColorCore
import Observation
import UniformTypeIdentifiers

/// A color that only a local adjustment can bring to its target.
struct LocalNeed: Identifiable, Equatable {
    /// From this many degrees short of its target (sRGB degrees) a color is worth a local adjustment.
    static let shownGap = 8.0
    /// From this share of its chroma off its target saturation a color is worth a local adjustment.
    static let shownSaturationGap = 0.1

    let id: Marker.ID
    let number: Int
    /// How far the predicted color stays from its target, sRGB degrees.
    let gap: Double
    /// The same on PhotoLab's hue ring: what a local adjustment should still turn.
    let turn: Double
    /// The channel of PhotoLab's HSL wheel to turn in the local adjustment: the one the color is in after the grading.
    let channel: DxOChannel
    /// The HSL Saturation a local adjustment should still add; nil when the saturation is fine.
    let saturation: Double?

    var isShort: Bool { abs(gap) > Self.shownGap }
}

/// The harmonies found for one set of colors and one sector width.
struct HarmonyMemo {
    struct Key: Hashable {
        var choice: HarmonyKind?
        var rotation: Double?
        var space: HueSpace
    }
    var inputs: [HarmonyInput] = []
    var tolerance = 0.0
    var ranking: [HueSpace: [HarmonyFit]] = [:]
    var fits: [Key: HarmonyFit?] = [:]
}

@MainActor
extension AnalysisModel {
    // MARK: White balance

    /// Color cast of the nearly neutral parts of the whole photo (not subject-weighted: a cast is a property of the light).
    var whiteBalance: WhiteBalanceCheck {
        guard let image else { return WhiteBalanceCheck(neutralShare: 0, cast: 0, a: 0, b: 0) }
        let key = "\(image.url.path)|\(image.analysis.width)x\(image.analysis.height)"
        if let cache = whiteBalanceCache, cache.key == key { return cache.check }
        let check = WhiteBalanceCheck.check(image.analysis)
        whiteBalanceCache = (key, check)
        return check
    }

    // MARK: Harmony

    var harmonyInputs: [HarmonyInput] {
        markers.map {
            HarmonyInput(hue: $0.color.hsb.h, weight: DxOMapping.harmonyWeight(color: $0.color, share: $0.share))
        }
    }

    var harmony: HarmonyFit? { harmonyFit(choice: harmonyChoice, rotation: harmonyRotationOverride, space: hueSpace) }

    /// The harmony of the markers for a chosen kind (nil = detect), rotation (nil = the best fit) and color wheel.
    /// Remembered for the current colors: the views ask for it many times per frame, and detecting tries every rotation of
    /// every kind.
    func harmonyFit(choice: HarmonyKind?, rotation rotationOverride: Double?, space hueSpace: HueSpace) -> HarmonyFit? {
        let (inputs, tolerance) = currentHarmonyMemoInputs()
        let key = HarmonyMemo.Key(choice: choice, rotation: rotationOverride, space: hueSpace)
        if let known = harmonyMemo.fits[key] { return known }
        let fit = findHarmony(choice: choice, rotation: rotationOverride, space: hueSpace, inputs: inputs, tolerance: tolerance)
        harmonyMemo.fits[key] = .some(fit)
        return fit
    }

    /// Every harmony at its best rotation for the current colors, the one that explains them best first.
    func harmonyRanking(space: HueSpace) -> [HarmonyFit] {
        let (inputs, tolerance) = currentHarmonyMemoInputs()
        if let known = harmonyMemo.ranking[space] { return known }
        let ranking = HarmonyDetector.ranked(inputs, space: space, tolerance: tolerance)
        harmonyMemo.ranking[space] = ranking
        return ranking
    }

    /// What the harmonies depend on. The memo forgets what it knows when that has changed.
    private func currentHarmonyMemoInputs() -> (inputs: [HarmonyInput], tolerance: Double) {
        let inputs = harmonyInputs
        let tolerance = harmonySector
        if harmonyMemo.inputs != inputs || harmonyMemo.tolerance != tolerance {
            harmonyMemo = HarmonyMemo(inputs: inputs, tolerance: tolerance)
        }
        return (inputs, tolerance)
    }

    private func findHarmony(choice: HarmonyKind?, rotation rotationOverride: Double?, space hueSpace: HueSpace,
                             inputs: [HarmonyInput], tolerance: Double) -> HarmonyFit? {
        guard let kind = choice ?? harmonyRanking(space: hueSpace).first?.kind else { return nil }
        if let rotation = rotationOverride {
            return HarmonyDetector.evaluate(kind, rotation: rotation, inputs: inputs, space: hueSpace, tolerance: tolerance)
                ?? HarmonyFit(kind: kind, rotation: rotation, deviation: 0, space: hueSpace, tolerance: tolerance)
        }
        return HarmonyDetector.fit(kind, to: inputs, space: hueSpace, tolerance: tolerance)
            ?? HarmonyFit(kind: kind, rotation: 0, deviation: 0, space: hueSpace, tolerance: tolerance)
    }

    /// Turns the harmony so that its nearest spoke lies on this color, and keeps the color as it is: the rest of the photo
    /// then moves around it.
    func anchorHarmony(on id: Marker.ID) {
        guard let i = markers.firstIndex(where: { $0.id == id }), let fit = harmony,
              markers[i].color.chroma >= DxOMapping.neutralChroma else { return }
        registerRotationUndo()
        registerMarkerUndo("Anchor Harmony")
        let position = fit.space.position(ofRGBHue: markers[i].color.hsb.h)
        let spoke = fit.spoke(near: position, within: 180) ?? 0
        harmonyRotationOverride = ColorMath.normalizeDegrees(position - fit.kind.offsets[spoke])
        markers[i].targetHue = nil
        markers[i].targetSpoke = nil
        markers[i].protection = isAutomaticallyProtected(markers[i]) ? nil : true
        refreshPreview()
    }

    /// Lets Undo put the rotation back along with the markers registered right after this.
    private func registerRotationUndo() {
        let rotation = harmonyRotationOverride
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated {
                model.registerRotationUndo()
                model.harmonyRotationOverride = rotation
                model.refreshPreview()
            }
        }
    }

    /// How well the graded version matches the same harmony targets as the original.
    var afterHarmony: HarmonyFit? {
        guard hasAfterColors, let fit = harmony else { return nil }
        let inputs = markers.compactMap { marker in
            afterColor(for: marker).map {
                HarmonyInput(hue: $0.hsb.h, weight: DxOMapping.harmonyWeight(color: $0, share: marker.share))
            }
        }
        return HarmonyDetector.evaluate(fit.kind, rotation: fit.rotation, inputs: inputs, space: fit.space, tolerance: fit.tolerance)
    }
}
