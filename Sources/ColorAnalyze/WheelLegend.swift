import ColorCore
import SwiftUI

/// The question mark under the wheel: a click opens what the marks on the wheel mean.
struct WheelLegendButton: View {
    @Environment(AnalysisModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Button {
            model.showWheelLegend.toggle()
        } label: {
            Image(systemName: "questionmark.circle")
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("What the marks on the wheel mean")
        .accessibilityLabel("Wheel legend")
        .popover(isPresented: $model.showWheelLegend, arrowEdge: .top) { WheelLegend() }
    }
}

/// A short explanation of every kind of marker and line on the wheel, each next to a sample of it.
private struct WheelLegend: View {
    private static let color = SRGBColor.fromHSB(h: 30, s: 0.65, b: 0.8)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("On the wheel")
                .font(.headline)
            row("Color", "A color of the photo. The further out, the more saturated; the bigger, the more of the photo it covers. With Pure Hue all colors move out, so only the hue counts.") {
                MarkerBadge(number: 1, color: Self.color, diameter: 24)
            }
            row("Weak hue", "Dotted ring, with Pure Hue: too little color for its hue to mean much. It does not count for the harmony.") {
                MarkerBadge(number: 1, color: Self.color, diameter: 24, isWeakHue: true)
            }
            row("Target", "The hue the grading aims this color at. Drag it: it snaps to the spokes and then turns with the harmony. Hold ⌥ to place it freely, double-click to reset. Click it to select the color for the Saturation slider under the wheel. A blue ring means you set it by hand.") {
                AimHandle(number: 1, hue: 30, isManual: true)
            }
            row("Prediction", "Dashed ring: where the grading really brings this color, or where it is in a loaded graded version. The other predictions can move along when you move a target. Pale inside, with Pure Hue, when its hue is weak.") {
                GhostBadge(number: 1, color: Self.color, diameter: 24)
            }
            row("Reference", "A color of the reference photo or the series.") {
                ReferenceDiamond(number: 1, color: Self.color, size: 26)
            }
            Divider()
            row("Rotation handle", "Drag it to turn the harmony; double-click to reset.") {
                Image(systemName: "diamond.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.6), radius: 2)
            }
            row("Spoke", "A hue of the harmony.") {
                line.stroke(.white.opacity(0.9), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
            }
            row("Sector", "The area around a spoke. A color inside it is on target and does not have to move.") {
                Path { path in
                    path.move(to: CGPoint(x: 3, y: 13))
                    path.addLine(to: CGPoint(x: 31, y: 3))
                    path.addLine(to: CGPoint(x: 31, y: 23))
                    path.closeSubpath()
                }
                .stroke(.white.opacity(0.95), lineWidth: 1)
            }
            row("Thin arc", "From a color to its target: how far it has to move.") {
                ZStack {
                    line.stroke(.black.opacity(0.55), lineWidth: 1.5)
                    Circle().stroke(.black.opacity(0.55), lineWidth: 1.5)
                        .frame(width: 6, height: 6)
                        .position(x: 30, y: 13)
                }
            }
            row("White arrow", "From a color to its prediction: where the grading takes it.") {
                Path { path in
                    path.move(to: CGPoint(x: 4, y: 13))
                    path.addLine(to: CGPoint(x: 30, y: 13))
                    path.move(to: CGPoint(x: 23, y: 9))
                    path.addLine(to: CGPoint(x: 30, y: 13))
                    path.addLine(to: CGPoint(x: 23, y: 17))
                }
                .stroke(.white, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            }
            row("Thin dashed line", "From a prediction to its target: what the grading does not reach.") {
                line.stroke(.white.opacity(0.85), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
        }
        .padding(14)
        .frame(width: 340)
    }

    private var line: Path {
        Path { path in
            path.move(to: CGPoint(x: 4, y: 13))
            path.addLine(to: CGPoint(x: 30, y: 13))
        }
    }

    /// A sample on a middle grey, so white and black marks both show, with its name and meaning.
    private func row<Sample: View>(_ name: String, _ text: String, @ViewBuilder sample: () -> Sample) -> some View {
        HStack(alignment: .top, spacing: 10) {
            ZStack { sample() }
                .frame(width: 34, height: 26)
                .background(Color(white: 0.55), in: RoundedRectangle(cornerRadius: 5))
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.caption.weight(.semibold))
                Text(text)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
