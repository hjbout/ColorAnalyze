import ColorCore
import SwiftUI

/// The third tab: what to set in PhotoLab, in the order of its palettes. Only what there is to set, with the why in the help tags.
struct PhotoLabTab: View {
    @Environment(AnalysisModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let direction = model.balance.adjustment.directionInPhotoLab {
                section("White balance, first") {
                    Text(model.balance.greySpot != nil
                         ? "Click PhotoLab's eyedropper on the marked grey spot (\(direction))."
                         : "Set \(direction), by eye or with PhotoLab's eyedropper on something grey.")
                        .font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .help("Do this before the grading: the values below are for the corrected photo, and a preset cannot carry the white balance. The steps of the sliders here are no PhotoLab values: PhotoLab corrects the raw data, ColorAnalyze the finished pixels, so the two match by eye and not by number.")
                Divider()
            }
            colorGrading
            if model.colorGrading != nil {
                let light = model.lightPalette
                if !light.isEmpty {
                    Divider()
                    section("Light palette, by hand") {
                        ForEach(light, id: \.name) { item in
                            HStack(spacing: 8) {
                                Text(item.name).frame(width: 98, alignment: .leading)
                                Text(signedRounded(item.value, unit: "")).monospacedDigit()
                            }
                            .font(.caption)
                        }
                    }
                    .help("Selective Tone and Contrast. A Color Grading preset cannot carry them.")
                }
                Divider()
                hslSection
                let needs = model.localNeeds
                if !needs.isEmpty {
                    localSection(needs)
                        .task(id: model.maskAdviceInputs(for: needs)) { await model.updateMaskAdvice(for: needs) }
                }
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.semibold))
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var colorGrading: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Color Grading")
                    .font(.subheadline.weight(.semibold))
                    .help("A starting point, not a recipe: Hue and Saturation of the three wheels are chosen with a model of PhotoLab's Color Grading, measured on a chart (see the README), so that the dominant colors end up as close as possible to their target hues. The Amount in the Look tab scales the Saturation. Check it in PhotoLab.")
                Spacer()
                Button("Export Preset…") { model.presentExportPanel(.dxoPreset) }
                    .controlSize(.small)
                    .disabled(model.colorGrading == nil)
                    .help("Save the suggested Color Grading as a DxO PhotoLab preset")
            }
            if let grading = model.colorGrading {
                let master = grading.preset.master, balance = grading.preset.balance
                let set = grading.details.filter { $0.reason == .tinted }
                let left = grading.details.filter { $0.reason != .tinted }
                ForEach(set, id: \.range) { detail in
                    gradingRow(detail.range.displayName, hue: detail.tintHue,
                               (detail.wheel.saturation > 0 ? ["Hue \(detail.wheel.hue)", "Sat \(detail.wheel.saturation)"] : [])
                               + (detail.wheel.luminance != 0 ? ["Lum \(detail.wheel.luminance)"] : []))
                }
                if master.saturation > 0 {
                    gradingRow("Master", hue: DxOHue.toSRGB(Double(master.hue)), ["Hue \(master.hue)", "Sat \(master.saturation)"])
                }
                if balance != 0 { gradingRow("Balance", hue: nil, ["\(balance)"]) }
                if set.isEmpty && master.saturation == 0 && balance == 0 {
                    note("Nothing to set for this look.").help(reasons(left))
                } else if !left.isEmpty {
                    note("Leave \(left.map { $0.range.displayName.lowercased() }.formatted(.list(type: .and).locale(Locale(identifier: "en")))) as they are.")
                        .help(reasons(left))
                }
            } else {
                note("Needs colors with a harmony.")
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func reasons(_ details: [ColorGradingSuggestion.RangeDetail]) -> String {
        details.map { "\($0.range.displayName): \(reasonText($0.reason))" }.joined(separator: "\n")
    }

    /// One line of the Color Grading values: a swatch of the tint, the name, the values.
    private func gradingRow(_ name: String, hue: Double?, _ values: [String]) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(hue.map { SRGBColor.fromHSB(h: $0, s: 0.65, b: 0.95).swiftUIColor } ?? Color.clear)
                .overlay(Circle().strokeBorder(.secondary.opacity(0.5)))
                .frame(width: 12, height: 12)
            Text(name)
                .frame(width: 78, alignment: .leading)
            Text(values.joined(separator: " · ")).monospacedDigit()
            Spacer()
        }
        .font(.caption)
    }

    private func reasonText(_ reason: ColorGradingSuggestion.Reason) -> String {
        switch reason {
        case .tinted: ""
        case .noColors: "no colors here"
        case .onTarget: "already on target"
        case .tooNeutral: "too neutral to tint"
        }
    }

    /// The dot and name of an HSL channel, at the start of a row.
    @ViewBuilder
    private func channelLabel(_ channel: DxOChannel) -> some View {
        Circle()
            .fill(SRGBColor.fromHSB(h: channel.centerHue ?? 0, s: 0.75, b: 0.95).swiftUIColor)
            .frame(width: 12, height: 12)
        Text(channel.displayName)
            .frame(width: 62, alignment: .leading)
    }

    /// The HSL palette of PhotoLab, one row per channel: the Hue handle (in degrees on PhotoLab's own ring) and the Saturation.
    private var hslSection: some View {
        let onlyTints = model.effectiveGradingTarget == .emphasize
        let hue = onlyTints ? [] : model.hslSuggestions
        let saturation = model.hslSaturations
        let channels = DxOChannel.allCases.filter { channel in
            hue.contains { $0.channel == channel } || saturation[channel] != nil
        }
        return section("HSL, by hand") {
            if channels.isEmpty {
                note(onlyTints ? "Nothing to turn: the grading aims at Tints (Look ▸ Fine-tune)." : "Nothing to set for this look.")
            }
            ForEach(channels, id: \.self) { channel in
                let suggestion = hue.first { $0.channel == channel }
                HStack(spacing: 8) {
                    channelLabel(channel)
                    if let suggestion {
                        Text("Hue \(signedRounded(suggestion.hueShift, unit: "°"))"
                             + (channel.direction(of: suggestion.hueShift).map { " → \($0.displayName.lowercased())" } ?? ""))
                    }
                    if let value = saturation[channel] {
                        Text("Sat \(signedRounded(value, unit: ""))")
                    }
                    Spacer(minLength: 0)
                }
                .font(.caption)
                .monospacedDigit()
                .help(suggestion.map { "For \($0.colors.count == 1 ? "color" : "colors") " + $0.colors.map(String.init).joined(separator: ", ") }
                      ?? "From your target saturations and the contrasts your intention asks for")
                if let suggestion, suggestion.isMixed {
                    Label("Colors \(suggestion.colors.map(String.init).joined(separator: ", ")) want different turns", systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .help("They want shifts from \(signedRounded(suggestion.range.lowerBound, unit: "°")) to \(signedRounded(suggestion.range.upperBound, unit: "°")); one handle cannot serve all of them.")
                }
            }
        }
        .help("Turn the Hue handle on the outer ring of PhotoLab's HSL wheel by this many degrees, toward the color named after the arrow (red → orange → yellow → green → cyan → blue → purple → magenta is a + turn, counter-clockwise on the ring). The degrees are PhotoLab's own, accurate to a few. A Color Grading preset cannot carry these values.")
    }

    /// The colors the photo-wide grading leaves short of their targets, what a local adjustment still has to do, and the
    /// simplest mask for it.
    private func localSection(_ needs: [LocalNeed]) -> some View {
        PaneRow(.local, verdict: RowVerdict(nil, needs.count == 1 ? "1 color" : "\(needs.count) colors")) {
            ForEach(needs) { need in
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        channelLabel(need.channel)
                        Text(localValues(need))
                            .monospacedDigit()
                        Spacer(minLength: 0)
                        Button("Show Mask") {
                            model.showRegions = true
                            model.selectedMarkerID = need.id
                            model.shownMaskID = need.id
                        }
                        .controlSize(.small)
                        .help("Shows the mask on the photo: the color itself stays clear, red is what the mask must keep out, the lines are where to put the mask. A graduated filter also gets a yellow wash on the side it works on, from 100% to 0%.")
                    }
                    if let advice = model.maskAdvice[need.id] {
                        Text("Color \(need.number). " + maskText(advice, channel: need.channel))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.leading, 20)
                    }
                }
                .font(.caption)
            }
            note("Do this after the grading, in the local HSL wheel: choose the channel, not the white one. The mask only has to keep out the red areas.")
        }
        .help("The Color Grading wheels and HSL handles serve every color they touch, so these colors cannot get to their targets on their own. A local adjustment in PhotoLab can turn them alone.")
    }

    /// The mask to draw in PhotoLab for a local adjustment, in words.
    private func maskText(_ advice: LocalMaskAdvice, channel: DxOChannel) -> String {
        let others = "other \(channel.displayName.lowercased()) pixels"
        let mask: String
        switch advice.kind {
        case .wholePhoto:
            return "Mask: none needed. Hardly anything else in the photo falls in \(channel.displayName): let the adjustment cover the whole photo (a graduated filter dragged outside the frame, or brush everything)."
        case .subject:
            mask = "AI mask on the subject"
        case .background:
            mask = "AI mask on the subject, inverted (the background)"
        case let .gradient(start, end):
            mask = gradientText(start: start, end: end, aspect: Double(advice.width) / Double(max(1, advice.height)))
        case let .controlPoint(_, radius):
            mask = "one Control Point on the marked spot, radius about \(Int((radius * 100).rounded()))% of the long side"
        }
        var text = "Mask: \(mask) · covers \(percent(advice.coverage)) of the color, catches \(percent(advice.leak)) of the \(others)"
        if advice.needsBrush { text += ". No simple mask keeps them out: brush out the red areas still in it" }
        return text
    }

    /// A graduated filter in words: the edge it starts from and where it fades out.
    private func gradientText(start: CGPoint, end: CGPoint, aspect: Double) -> String {
        // The direction the filter fades toward, true to the photo's shape; y grows downward.
        let angle = atan2(Double(end.y - start.y), Double(end.x - start.x) * aspect) * 180 / .pi
        let step = (Int((angle / 45).rounded()) % 8 + 8) % 8
        let names = ["left edge", "top-left corner", "top", "top-right corner", "right edge", "bottom-right corner", "bottom", "bottom-left corner"]
        let from = names[step]
        let fades: String
        switch step {
        case 0: fades = "full to \(percent(start.x)), gone at \(percent(end.x)) of the width"
        case 2: fades = "full to \(percent(start.y)), gone at \(percent(end.y)) of the height"
        case 4: fades = "full to \(percent(1 - start.x)), gone at \(percent(1 - end.x)) of the width from the right"
        case 6: fades = "full to \(percent(1 - start.y)), gone at \(percent(1 - end.y)) of the height from the bottom"
        default: fades = "fading out between the marked lines"
        }
        return "graduated filter from the \(from), \(fades)"
    }

    private func percent(_ value: Double) -> String { "\(Int((min(1, max(0, value)) * 100).rounded()))%" }
    private func percent(_ value: CGFloat) -> String { percent(Double(value)) }

    /// What a local adjustment should still do for a color.
    private func localValues(_ need: LocalNeed) -> String {
        var parts: [String] = []
        if need.isShort || (need.saturation == nil && abs(need.turn) >= 0.5) { parts.append("Hue \(signedRounded(need.turn, unit: "°"))") }
        if let saturation = need.saturation { parts.append("Saturation \(signedRounded(saturation, unit: ""))") }
        return parts.isEmpty ? "shares a handle" : parts.joined(separator: " · ")
    }
}
