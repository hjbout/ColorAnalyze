import ColorCore
import SwiftUI

/// The second tab: what should the photo become? The four choices that matter most are on top; what they lead to and the
/// finer settings are rows below them.
struct LookTab: View {
    @Environment(AnalysisModel.self) private var model
    private static let labelWidth: CGFloat = 66

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                IntentionField(title: "Intention", placeholder: "What should this photo feel like?", text: $model.intention)
                harmonyChoice
                styleChoice
                AmountRow(labelWidth: Self.labelWidth).disabled(!model.hasGrading)
            }
            .padding(.bottom, 14)
            PaneRow(.contrasts, verdict: model.contrastsRowVerdict) { contrasts }
            PaneRow(.reference, verdict: model.referenceRowVerdict) { reference }
            PaneRow(.fineTune, verdict: model.fineTuneRowVerdict) { fineTune }
            if let caveats = model.previewSettings?.modelCaveats, !caveats.isEmpty {
                PaneRow(.preview, verdict: RowVerdict(.warning, "Less exact here")) { previewNote(caveats) }
            }
        }
    }

    /// Every harmony with how well it fits, the best first.
    private var harmonyChoice: some View {
        @Bindable var model = model
        let ranking = model.harmonyRanking(space: model.hueSpace)
        return HStack(spacing: 8) {
            Text("Harmony").frame(width: Self.labelWidth, alignment: .leading)
            Picker("Harmony", selection: $model.harmonyChoice) {
                Text(model.harmonyChoice == nil ? autoTitle(ranking) : "Auto")
                    .tag(HarmonyKind?.none)
                Divider()
                ForEach(ranking, id: \.kind) { option in
                    Text("\(option.kind.displayName) · \(HarmonyMatch(option.deviation).rawValue)").tag(HarmonyKind?.some(option.kind))
                }
                // Without colors there is no ranking, but the choice stays.
                ForEach(HarmonyKind.allCases.filter { kind in !ranking.contains { $0.kind == kind } }) { kind in
                    Text(kind.displayName).tag(HarmonyKind?.some(kind))
                }
            }
            .labelsHidden()
            .frame(maxWidth: .infinity)
            if model.harmonyRotationOverride != nil {
                Button("Reset Rotation", systemImage: "arrow.counterclockwise") { model.harmonyRotationOverride = nil }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("You turned the harmony on the wheel. Click to turn it back.")
            }
        }
        .help("How the hues are ordered on the wheel. The best match is first, but the choice is yours. The exact numbers are under Fine-tune.")
    }

    private func autoTitle(_ ranking: [HarmonyFit]) -> String {
        guard let fit = model.harmony else { return "Auto" }
        let match = ranking.first { $0.kind == fit.kind }.map { " · \(HarmonyMatch($0.deviation).rawValue)" } ?? ""
        return "Auto: \(fit.kind.displayName)\(match)"
    }

    @ViewBuilder
    private var styleChoice: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("Style").frame(width: Self.labelWidth, alignment: .leading)
                LivePreviewPicker(selection: model.effectiveStyle,
                                  items: GradingStyle.allCases.map { ($0, $0.displayName) }) { style, remember in
                    if remember { model.gradingStyle = style } else { model.withoutRemembering { model.gradingStyle = style } }
                }
                .frame(maxWidth: .infinity)
                .disabled(model.activeSteering != nil)
            }
            .help("A creative direction on top of the harmony: the greys of the shadows and highlights take on a cast of their own, such as warm highlights over cool shadows.")
            Group {
                if model.activeSteering != nil {
                    Text("Chosen for your intention, see Contrasts.").foregroundStyle(.secondary)
                } else if let hint = model.intentionStyle {
                    HStack(spacing: 6) {
                        Text("Fits “\(hint.words.joined(separator: ", "))”: \(hint.style.displayName.lowercased())")
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                        Spacer(minLength: 0)
                        Button("Use") { model.gradingStyle = hint.style }
                            .controlSize(.small)
                    }
                    .help("Suggested from the words of your Intention; nothing changes until you click Use.")
                }
            }
            .font(.caption)
            .padding(.leading, Self.labelWidth + 8)
        }
    }

    @ViewBuilder
    private var contrasts: some View {
        if let profile = model.contrastProfile {
            if !model.contrastAims.isEmpty { steeringControls }
            ContrastProfileView(profile: profile, after: model.afterContrastProfile, afterLabel: model.afterLabel,
                                fit: model.harmony, afterFit: model.afterHarmony, aims: model.contrastAims)
        } else {
            Text("Measuring…").font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var reference: some View {
        @Bindable var model = model
        HStack(spacing: 8) {
            Button(model.referencePhoto == nil ? "Open…" : "Change…") { model.presentOpenReferencePanel() }
            if model.referencePhoto != nil {
                Button("Remove") { model.clearReference() }
            }
            Spacer(minLength: 0)
            if !model.seriesPalette.isEmpty {
                Toggle("Show on wheel", isOn: $model.showSeriesReference)
                    .toggleStyle(.checkbox)
                    .help("Show the palette of the \(model.referenceNoun) as diamonds on the wheel and compare this photo's colors with it.")
            }
        }
        .controlSize(.small)
        .disabled(model.image == nil)
        .help("Load a photo whose look you want to match: its colors become the reference palette on the wheel, in the list and for the Color Grading suggestion.")
        if model.isSeriesReferenceShown, let seriesFit = model.seriesFit {
            seriesFitView(seriesFit, after: model.afterSeriesFit)
        }
        ReferencePanelView()
    }

    /// What the grading aims at and how strictly, with the numbers behind the harmony.
    @ViewBuilder
    private var fineTune: some View {
        @Bindable var model = model
        HStack(spacing: 8) {
            Text("Aim at").frame(width: Self.labelWidth - 12, alignment: .leading)
            Picker("Aim at", selection: $model.gradingTarget) {
                Text("Harmony").tag(AnalysisModel.GradingTarget.harmony)
                if model.isSeriesReferenceShown {
                    Text(model.referenceTitle).tag(AnalysisModel.GradingTarget.series)
                }
                Text("Separation").tag(AnalysisModel.GradingTarget.separation)
                Text("Tints").tag(AnalysisModel.GradingTarget.emphasize)
            }
            .labelsHidden()
            .frame(maxWidth: .infinity)
        }
        .help("Harmony: tint toward the harmony's hues. Series / Reference: toward that palette. Separation: turn the background's colors away from the subject's, so the subject stands apart. Tints: strengthen the faint tint each tonal range already has.")
        if let note = model.aimNote {
            Text(note)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        HStack(spacing: 8) {
            Text("Sector").frame(width: Self.labelWidth - 12, alignment: .leading)
            ResettableSlider(value: $model.harmonySector, range: 0...30, resetValue: 10)
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Sector")
            Text(model.harmonySector < 0.5 ? "exact" : "±\(Int(model.harmonySector.rounded()))°")
                .monospacedDigit()
                .frame(width: 40, alignment: .trailing)
        }
        .help("A color inside the sector around a target counts as on target and is not shifted. Double-click to return to ±10°.")
        Toggle("Protect skin tones", isOn: $model.protectSkin)
            .toggleStyle(.checkbox)
            .help("Skin-like colors keep their hue: the grading suggestions do not aim them at the harmony. Right-click a color to override this for one color. Sand, wood or a red wall can look like skin to this rule of thumb.")
        numbers
    }

    @ViewBuilder
    private var numbers: some View {
        if let fit = model.harmony {
            let after = model.afterHarmony
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 4) {
                GridRow {
                    Text("Distance").foregroundStyle(.secondary)
                    Text("±\(Int(fit.deviation.rounded()))°" + (after.map { " → ±\(Int($0.deviation.rounded()))° \(model.afterLabel.lowercased())" } ?? ""))
                }
                .help("How far the colors are from the harmony, outside its sectors")
                GridRow {
                    Text("Hues").foregroundStyle(.secondary)
                    Text(fit.targetRGBHues.map { String(format: "%.0f°", $0) }.joined(separator: " · "))
                }
                .help("The hues of the harmony, in sRGB degrees")
                if let grading = model.colorGrading?.fit {
                    GridRow {
                        Text("Grading").foregroundStyle(.secondary)
                        Text("\(Int(grading.before.rounded()))° → \(Int(grading.after.rounded()))° from the targets")
                            .foregroundStyle(grading.after < grading.before - 0.5 ? Color.green : Color.primary)
                    }
                    .help("Weighted mean distance of the colors to their target hues, before and after the Color Grading, from the calibrated model of PhotoLab (see the README). A style or an Amount above 1 can cost hue accuracy.")
                }
            }
            .font(.caption)
            .monospacedDigit()
        } else if !model.markers.isEmpty {
            Text("All colors are neutral: there is no harmony to detect.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func previewNote(_ caveats: [String]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(caveats, id: \.self) { Text("• " + $0) }
            Text("Check this in PhotoLab.")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .help("The preview follows a model of PhotoLab measured on a chart (see the README). These parts of this suggestion lie outside what was measured or were only roughly fitted.")
    }

    private func seriesFitView(_ fit: PhotoConsistency, after: PhotoConsistency?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Label("\(model.referenceTitle) fit", systemImage: "diamond")
                    .font(.subheadline)
                ScoreBadge(score: fit.score)
                if let after {
                    Image(systemName: "arrow.right")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ScoreBadge(score: after.score)
                        .help("Fit of the graded version")
                }
                Spacer()
            }
            Text(fit.hasSuggestion ? "To match: " + (seriesSuggestion(fit) ?? "already matches the \(model.referenceNoun)")
                                   : "Too different from the \(model.referenceNoun) to suggest an alignment")
                .font(.caption)
                .foregroundStyle(.secondary)
            if let after {
                Text(after.hasSuggestion ? (model.afterImage == nil ? "Predicted after grading, still: " : "After grading, still: ") + (seriesSuggestion(after) ?? "matches the \(model.referenceNoun)")
                                         : (model.afterImage == nil ? "Predicted after grading: still too different from the \(model.referenceNoun)"
                                                                    : "After grading: still too different from the \(model.referenceNoun)"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .help("How well this photo's colors fit the palette of the \(model.referenceNoun), and a starting point for aligning it (hue in sRGB degrees).")
    }

    /// The switch that lets the grading follow the intention's contrasts, and what it chose.
    @ViewBuilder
    private var steeringControls: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 4) {
            Toggle("Steer toward your intention", isOn: $model.steerByIntention)
                .toggleStyle(.checkbox)
                .controlSize(.small)
                .help("Chooses the style, an HSL Saturation per channel and, for light–dark, an S-curve or Contrast in the Light palette so that the predicted contrasts come as close as possible to what your intention asks, with the least change. Off: you choose the style yourself and the contrasts are only shown.")
            if let steering = model.activeSteering {
                let option = steering.option
                let saturation = option.saturation.sorted { $0.key.rawValue < $1.key.rawValue }
                let tone = option.tone
                let toneParts = [("Blacks", tone.blacks), ("Shadows", tone.shadows), ("Highlights", tone.highlights),
                                 ("Whites", tone.whites), ("Contrast", tone.contrast)].filter { $0.1 != 0 }
                let parts = ["style \(option.style.displayName)"]
                    + (saturation.isEmpty ? [] : ["HSL Saturation " + saturation.map { "\($0.key.displayName) \(signedRounded($0.value, unit: ""))" }.joined(separator: ", ")])
                    + (toneParts.isEmpty ? [] : [toneParts.map { "\($0.0) \(signedRounded($0.1, unit: ""))" }.joined(separator: ", ")])
                Text("Chosen: " + parts.joined(separator: " · ") + ".")
                    .foregroundStyle(.secondary)
                let kinds = ContrastProfile.Kind.allCases.filter { steering.after[$0] != nil }
                let unmet = kinds.filter { kind in
                    model.contrastAims[kind].map { ContrastProfile.status(of: steering.after[kind] ?? 0, toward: $0.aim) != .met } ?? false
                }
                Text((model.gradingAmount == 1 ? "Predicted: " : "Predicted at amount 1: ") + kinds.map { "\($0.displayName) \(Int(((steering.before[$0] ?? 0) * 100).rounded())) → \(Int(((steering.after[$0] ?? 0) * 100).rounded()))" }.joined(separator: " · "))
                    .foregroundStyle(.secondary)
                if !unmet.isEmpty {
                    Text(unmet.map(\.displayName).joined(separator: ", ") + (unmet.count == 1 ? " is" : " are")
                         + " not fully reachable."
                         + (unmet.contains(.lightDark) ? " A stronger Tone Curve in PhotoLab goes further." : ""))
                        .foregroundStyle(.orange)
                }
            } else if model.steerByIntention {
                Text("Finding the grading for your intention…").foregroundStyle(.secondary)
            }
        }
        .font(.caption)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// How strongly the grading is applied: in the Look tab, and under the wheel in the Large Wheel layout.
struct AmountRow: View {
    @Environment(AnalysisModel.self) private var model
    var labelWidth: CGFloat?

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 8) {
            Text("Amount").frame(width: labelWidth, alignment: .leading)
            ResettableSlider(value: $model.gradingAmount, range: 0...3, resetValue: 1)
                .accessibilityLabel("Amount")
            Text(model.gradingAmount.formatted(.number.precision(.fractionLength(2))))
                .monospacedDigit()
                .frame(width: 40, alignment: .trailing)
                .onTapGesture(count: 2) { model.gradingAmount = 1 }
        }
        .help("How strongly the grading is applied: 1 as found, 0 none, 3 about twice the Strong of earlier versions. More makes the tint stronger, at the cost of hue accuracy; the HSL hue turns never pass their target. Double-click to return to 1.")
    }
}
