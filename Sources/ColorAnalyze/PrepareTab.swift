import ColorCore
import SwiftUI

/// The first tab: is the photo ready for color? White balance and tone come before any grading, and the subject should stand
/// apart. Each check is one row with a verdict; what it measured is inside.
struct PrepareTab: View {
    @Environment(AnalysisModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneRow(.whiteBalance, verdict: model.whiteBalanceRowVerdict, isFirst: true) {
                // The sliders come first: the note below changes its height while they move.
                whiteBalanceSliders
                whiteBalanceNote()
            }
            PaneRow(.tone, verdict: model.toneRowVerdict) { toneNote() }
            PaneRow(.subject, verdict: model.subjectRowVerdict) { separationNote() }
        }
    }

    /// Try out another white balance: everything below, the wheel and the preview follow it.
    private var whiteBalanceSliders: some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: 6) {
            balanceRow("Temperature", value: $model.temperature,
                       help: "Right is warmer, left is cooler. Steps relative to the photo as it is, no Kelvin values.")
            balanceRow("Tint", value: $model.tint,
                       help: "Right is toward magenta, left toward green. Steps relative to the photo as it is, not PhotoLab's values.")
            HStack(spacing: 8) {
                Toggle(isOn: $model.isPickingGrey) { Label("Pick Grey", systemImage: "eyedropper") }
                    .toggleStyle(.button)
                    .help("Then click something in the photo that should be grey: both sliders are set so that it is")
                Spacer(minLength: 0)
                Button("Reset") { model.resetBalance() }
                    .disabled(!model.isBalanced)
                    .help("Back to the photo as it is")
            }
            .controlSize(.small)
            if model.isBalanced {
                Text("Only in ColorAnalyze: set it in PhotoLab too.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .disabled(model.image == nil)
    }

    private func balanceRow(_ name: String, value: Binding<Double>, help: String) -> some View {
        HStack(spacing: 8) {
            Text(name)
                .frame(width: 82, alignment: .leading)
            ResettableSlider(value: value, range: WhiteBalanceAdjustment.range, resetValue: 0)
                .accessibilityLabel(name)
            Text(WhiteBalanceAdjustment.signed(value.wrappedValue))
                .monospacedDigit()
                .frame(width: 34, alignment: .trailing)
                .onTapGesture(count: 2) { value.wrappedValue = 0 }
        }
        .help(help + " Double-click to return to 0.")
    }

    /// Clipping, black and white point, and what the grading does to them.
    @ViewBuilder
    private func toneNote() -> some View {
        if let check = model.toneCheck {
            let soft = model.wantsSoftTones
            VStack(alignment: .leading, spacing: 6) {
                Text(check.summary.prefix(1).uppercased() + check.summary.dropFirst()
                     + (soft ? " · soft tones fit your intention" : ""))
                    .foregroundStyle(.secondary)
                ForEach(check.findings(softTones: soft), id: \.kind) { finding in
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle")
                            .foregroundStyle(finding.severity == .clear ? .red : .orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(finding.text)
                            Text(finding.advice).foregroundStyle(.secondary)
                        }
                    }
                }
                if check.findings(softTones: soft).isEmpty {
                    Text(soft ? "Nothing clipped." : "Nothing clipped, and a real black and white.")
                        .foregroundStyle(.secondary)
                }
                if let after = model.afterToneCheck,
                   abs(after.blackPoint - check.blackPoint) >= 0.005 || abs(after.whitePoint - check.whitePoint) >= 0.005
                    || abs(after.blown - check.blown) >= 0.0005 || abs(after.crushed - check.crushed) >= 0.0005 {
                    let worse = after.verdict(softTones: soft) == .clear && check.verdict(softTones: soft) != .clear
                        || after.blown > check.blown + 0.005 || after.crushed > check.crushed + 0.01
                    Text(String(format: "%@: black %.0f → %.0f · white %.0f → %.0f · blown %.1f %% → %.1f %% · crushed %.1f %% → %.1f %%",
                                model.afterLabel, check.blackPoint * 100, after.blackPoint * 100, check.whitePoint * 100,
                                after.whitePoint * 100, check.blown * 100, after.blown * 100, check.crushed * 100, after.crushed * 100))
                        .foregroundStyle(worse ? Color.red : Color.secondary)
                }
            }
            .font(.caption)
            .fixedSize(horizontal: false, vertical: true)
            .help("Measured on every other pixel of the photo: a channel at 254.5 of 255 or more is clipped at white, at 0.5 or less at black; black and white point are the OKLab lightness of the darkest and lightest 0.5 %. A grade cannot bring back what is clipped, so tone comes before color. A misty or low-key photo has no black or white for a reason: these are hints.")
        } else {
            Text("Measuring…").font(.caption).foregroundStyle(.secondary)
        }
    }

    /// How well the subject stands apart from the background, and what the grading does to it.
    @ViewBuilder
    private func separationNote() -> some View {
        if let check = model.separation, check.verdict != .unknown {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 12) {
                    SeparationSwatch(color: check.subjectColor, label: "Subject")
                    SeparationSwatch(color: check.backgroundColor, label: "Background")
                }
                Text((check.relation.map { "The subject is \($0) than the background" } ?? "The subject is much like the background")
                     + "; \(Self.percent(check.blendShare)) of it blends in.")
                    .foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(model.separationUsesForeground
                         ? "Subject: the foreground, \(Self.percent(check.subjectShare)) of the photo."
                         : "Subject: where a viewer looks, \(Self.percent(check.subjectShare)) of the photo.")
                        .foregroundStyle(.tertiary)
                    Spacer(minLength: 0)
                    Button(model.separationUsesForeground ? (model.showForeground ? "Hide" : "Show") : (model.showSaliency ? "Hide" : "Show")) {
                        if model.separationUsesForeground { model.showForeground.toggle() } else { model.showSaliency.toggle() }
                    }
                    .buttonStyle(.link)
                    .help(model.separationUsesForeground ? "Show the foreground on the photo (F)" : "Show the Subject Map on the photo (M)")
                }
                if let after = model.afterSeparation {
                    let better = after.colorContrast > check.colorContrast + 0.005 || abs(after.lightnessContrast) > abs(check.lightnessContrast) + 0.005
                    let worse = after.colorContrast < check.colorContrast - 0.005 || abs(after.lightnessContrast) < abs(check.lightnessContrast) - 0.005
                    Text("\(model.afterLabel): color Δ \(Self.points(check.colorContrast)) → \(Self.points(after.colorContrast)) · lightness Δ \(Self.points(abs(check.lightnessContrast))) → \(Self.points(abs(after.lightnessContrast))) · blends in \(Self.percent(check.blendShare)) → \(Self.percent(after.blendShare))")
                        .foregroundStyle(better && !worse ? Color.green : worse && !better ? Color.red : Color.secondary)
                }
            }
            .font(.caption)
            .fixedSize(horizontal: false, vertical: true)
            .help("\(Self.separationSummary(check))\n\nSubject and background from Vision's foreground mask (people, animals, objects), or from the attention map when there is no foreground (show it with the Subject Map, M), compared in OKLab: Δ is the difference of their mean colors × 100, apart from lightness (color) and in lightness. “Blends in” is the share of the subject whose color is common in the background. Colorists set separation, with skin, first; Aim at ▸ Separation turns the background's colors away from the subject's.")
        } else {
            Text(model.separation == nil ? "Looking for the subject…" : "No clear subject to compare with the background.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    static func points(_ value: Double) -> String { String(format: "%.1f", value * 100) }
    static func percent(_ value: Double) -> String { "\(Int((value * 100).rounded())) %" }

    static func separationSummary(_ check: SeparationCheck) -> String {
        let relation = check.relation.map { "The subject is \($0) than the background" } ?? "The subject is much like the background"
        return "\(relation) (color Δ \(points(check.colorContrast)), lightness Δ \(points(abs(check.lightnessContrast)))); \(percent(check.blendShare)) of it has colors that are common in the background."
    }

    /// A hint when the nearly neutral parts of the photo lean to a color: grading comes after white balance.
    @ViewBuilder
    private func whiteBalanceNote() -> some View {
        let check = model.whiteBalance
        if let direction = check.direction, let advice = check.advice {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(check.verdict == .clear ? .red : .orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(check.verdict == .clear ? "Clear" : "Slight") \(direction) cast in the grey areas (\(Int((check.neutralShare * 100).rounded())) % of the photo).")
                    Text("Should they be grey? Try \(advice).")
                        .foregroundStyle(.secondary)
                }
            }
            .font(.caption)
            .fixedSize(horizontal: false, vertical: true)
            .help("Measured on the largest group of dark to light pixels that share one near-neutral tint. A white wall at sunset is orange for a reason: this is a hint, not a verdict.")
        } else {
            Text(check.verdict == .neutral
                 ? "The grey areas are neutral (\(Int((check.neutralShare * 100).rounded())) % of the photo)."
                 : "Click Pick Grey, then something in the photo that should be grey.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

/// A small swatch with a label, for the mean colors of subject and background.
private struct SeparationSwatch: View {
    let color: SRGBColor
    let label: String

    var body: some View {
        HStack(spacing: 3) {
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(.sRGB, red: color.r, green: color.g, blue: color.b))
                .frame(width: 14, height: 14)
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(.primary.opacity(0.2)))
            Text(label).foregroundStyle(.secondary)
        }
        .help("Mean color of the \(label.lowercased()): \(color.hex)")
    }
}
