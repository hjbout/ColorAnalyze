import AppKit
import ColorCore
import SwiftUI

/// Maps hue/saturation to positions on the wheel. Hue 0° (red) sits at 3 o'clock and
/// hues run counter-clockwise, like the color grading wheels in Lightroom and DxO.
enum WheelGeometry {
    static let hueZeroAngle = 0.0
    static let counterClockwise = true
    /// Below this chroma a color has no hue worth reading: with Pure Hue it stays in the middle of the wheel.
    static let huelessChroma = 0.006
    /// With Pure Hue the colors run in lanes: from the rim, or just inside the targets when those are on the wheel.
    static let pureHueRimReach = 0.9, pureHueReach = 0.68, pureHueLaneStep = 0.17, pureHueLanes = 4
    static let aimReach = 0.97, aimLanes = 3
    static let aimDiameter: CGFloat = 18
    /// Targets in one lane overlap a little: their numbers stay readable and the lanes stay clear of the colors.
    static let aimLaneGap: CGFloat = 14
    /// How close to a spoke, in degrees on the wheel, a target snaps to it.
    static let spokeSnap = 4.0
    /// The gap in degrees between target and prediction from which it is drawn.
    static let shownAimGap = 5.0

    static func point(hue: Double, saturation: Double, center: CGPoint, radius: CGFloat) -> CGPoint {
        let a = (hueZeroAngle + (counterClockwise ? hue : -hue)) * .pi / 180
        return CGPoint(x: center.x + cos(a) * saturation * radius,
                       y: center.y - sin(a) * saturation * radius)
    }

    static func hue(at point: CGPoint, center: CGPoint) -> Double {
        let a = atan2(-(point.y - center.y), point.x - center.x) * 180 / .pi
        return ColorMath.normalizeDegrees(counterClockwise ? a - hueZeroAngle : hueZeroAngle - a)
    }

    /// Shared wheel bitmap for the window and the exported report.
    @MainActor private static let rgbWheel = renderWheel(size: 720, space: .rgb)
    @MainActor private static let rybWheel = renderWheel(size: 720, space: .ryb)
    @MainActor private static let dxoWheel = renderWheel(size: 720, space: .dxo)
    @MainActor private static let oklchWheel = renderWheel(size: 720, space: .oklch)
    @MainActor private static let labWheel = renderWheel(size: 720, space: .lab)
    @MainActor private static let munsellWheel = renderWheel(size: 720, space: .munsell)
    @MainActor private static let ittenWheel = renderWheel(size: 720, space: .itten)

    @MainActor static func wheelImage(for space: HueSpace) -> CGImage {
        switch space {
        case .rgb: rgbWheel
        case .ryb: rybWheel
        case .dxo: dxoWheel
        case .oklch: oklchWheel
        case .lab: labWheel
        case .munsell: munsellWheel
        case .itten: ittenWheel
        }
    }

    /// For the Large Wheel layout, where the shared bitmap goes soft on a Retina display. Made the first time a wheel is shown that large.
    @MainActor private static var sharpWheels: [HueSpace: CGImage] = [:]

    @MainActor static func sharpWheelImage(for space: HueSpace) -> CGImage {
        if let image = sharpWheels[space] { return image }
        let image = renderWheel(size: 1440, space: space)
        sharpWheels[space] = image
        return image
    }

    /// Position of a color's sRGB hue on the wheel of `space`.
    static func point(rgbHue: Double, space: HueSpace, saturation: Double, center: CGPoint, radius: CGFloat) -> CGPoint {
        // Colors outside the sRGB gamut have a saturation above 1: they sit just beyond the rim.
        point(hue: space.position(ofRGBHue: rgbHue), saturation: min(saturation, 1.1), center: center, radius: radius)
    }

    /// HSB disc at full brightness: angle = position on the wheel of `space`, saturation = radius.
    static func renderWheel(size: Int, space: HueSpace) -> CGImage {
        var bytes = [UInt8](repeating: 0, count: size * size * 4)
        let c = Double(size) / 2
        let center = CGPoint(x: c, y: c)
        for y in 0..<size {
            for x in 0..<size {
                let p = CGPoint(x: Double(x) + 0.5, y: Double(y) + 0.5)
                let r = hypot(p.x - c, p.y - c)
                let alpha = min(1, max(0, c - r + 0.5))
                guard alpha > 0 else { continue }
                let rgb = SRGBColor.fromHSB(h: space.rgbHue(atPosition: hue(at: p, center: center)), s: min(1, r / c), b: 1)
                let i = (y * size + x) * 4
                bytes[i] = UInt8(rgb.r * alpha * 255)
                bytes[i + 1] = UInt8(rgb.g * alpha * 255)
                bytes[i + 2] = UInt8(rgb.b * alpha * 255)
                bytes[i + 3] = UInt8(alpha * 255)
            }
        }
        return bytes.withUnsafeMutableBytes { raw in
            CGContext(data: raw.baseAddress, width: size, height: size, bitsPerComponent: 8,
                      bytesPerRow: size * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
        }
    }
}

/// The tabs under the wheel, in working order: choose the harmony, steer the grading, set it in PhotoLab.
enum PaneTab: String, CaseIterable, Identifiable {
    case harmony, grading, photoLab
    var id: Self { self }
    static let storageKey = "rightPaneTab"
}

/// How far from the center each dot of the wheel sits (1 = the rim), one entry per marker.
struct WheelDots {
    var colors: [Double]
    var after: [Double?]
    var aims: [Double?]
    var pureHue: Bool

    /// The size of a color's dot. With Pure Hue the dots are smaller: they share a ring, and size is all that is left to
    /// tell them apart by share.
    static func diameter(_ marker: Marker, pureHue: Bool) -> CGFloat {
        pureHue ? 14 + 16 * sqrt(marker.share) : 16 + 30 * sqrt(marker.share)
    }

    init(markers: [Marker], afterColors: [SRGBColor?], aimHues: [Double?], space: HueSpace, pureHue: Bool,
         radius: CGFloat, showColors: Bool, showTargets: Bool) {
        self.pureHue = pureHue
        func degrees(_ size: CGFloat, reach: Double) -> Double { Double(size / (radius * reach)) * 180 / .pi }
        let firstLane = aimHues.contains { $0 != nil } ? WheelGeometry.pureHueReach : WheelGeometry.pureHueRimReach
        func reach(_ color: SRGBColor) -> Double { color.chroma < WheelGeometry.huelessChroma ? 0 : firstLane }
        colors = markers.map { pureHue ? reach($0.color) : $0.color.hsb.s }
        after = afterColors.map { color in color.map { pureHue ? reach($0) : $0.hsb.s } }
        aims = [Double?](repeating: nil, count: markers.count)

        if pureHue {
            // Colors and predictions share the lanes: a prediction close to its color must not hide it.
            var dots: [(position: Double, width: Double, set: (inout WheelDots, Double) -> Void)] = []
            for (index, marker) in markers.enumerated() {
                if showColors, colors[index] > 0 {
                    dots.append((space.position(ofRGBHue: marker.color.hsb.h),
                                 degrees(Self.diameter(marker, pureHue: true) + 3, reach: firstLane), { $0.colors[index] = $1 }))
                }
                if showTargets, let color = afterColors[index], after[index] != 0 {
                    dots.append((space.position(ofRGBHue: color.hsb.h),
                                 degrees(Self.diameter(marker, pureHue: true) + 3, reach: firstLane), { $0.after[index] = $1 }))
                }
            }
            let lanes = WheelLanes.assign(positions: dots.map(\.position), widths: dots.map(\.width), count: WheelGeometry.pureHueLanes)
            for (dot, lane) in zip(dots, lanes) { dot.set(&self, firstLane - WheelGeometry.pureHueLaneStep * Double(lane)) }
        }

        let aimed = aimHues.indices.filter { aimHues[$0] != nil }
        let width = degrees(WheelGeometry.aimDiameter + 2, reach: WheelGeometry.aimReach)
        let lanes = WheelLanes.assign(positions: aimed.map { space.position(ofRGBHue: aimHues[$0] ?? 0) },
                                      widths: aimed.map { _ in width }, count: WheelGeometry.aimLanes)
        for (index, lane) in zip(aimed, lanes) { aims[index] = WheelGeometry.aimReach - Double(WheelGeometry.aimLaneGap / radius) * Double(lane) }
    }
}

/// A small cross on the wheel at the color under the pointer on the photo; it follows the pointer live.
/// Its own view, so only the cross is redrawn while the pointer moves.
struct HoverCross: View {
    @Environment(AnalysisModel.self) private var model
    var center: CGPoint
    var radius: CGFloat

    var body: some View {
        if let color = model.hoveredPhotoColor {
            let hsb = color.hsb
            // With Pure Hue the colors sit in a ring: the cross goes to the outer lane, or the middle for a color without hue.
            let reach = model.pureHue ? (color.chroma < WheelGeometry.huelessChroma ? 0 : WheelGeometry.pureHueRimReach) : hsb.s
            let point = WheelGeometry.point(rgbHue: hsb.h, space: model.hueSpace, saturation: reach, center: center, radius: radius)
            ZStack {
                cross.stroke(.black.opacity(0.7), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                cross.stroke(.white, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            }
            .frame(width: 14, height: 14)
            .position(point)
            .allowsHitTesting(false)
        }
    }

    private var cross: Path {
        Path { path in
            path.move(to: CGPoint(x: 7, y: 1)); path.addLine(to: CGPoint(x: 7, y: 13))
            path.move(to: CGPoint(x: 1, y: 7)); path.addLine(to: CGPoint(x: 13, y: 7))
        }
    }
}

/// Which markers the wheel shows once a graded version (or its prediction) exists.
enum WheelMarkerMode: String, CaseIterable, Identifiable {
    case colors, targets, both
    var id: Self { self }
    var title: String {
        switch self {
        case .colors: "Colors"
        case .targets: "Targets"
        case .both: "Both"
        }
    }
    var symbol: String {
        switch self {
        case .colors: "circle.fill"
        case .targets: "scope"
        case .both: "circle.circle"
        }
    }
    static let storageKey = "wheelMarkerMode"
}

struct ColorWheelView: View {
    @Environment(AnalysisModel.self) private var model
    @AppStorage(WheelMarkerMode.storageKey) private var markerMode: WheelMarkerMode = .both
    @AppStorage(PaneTab.storageKey) private var tab: PaneTab = .harmony
    /// Off hides the target grips (and their gaps to the predictions), for a clean view of the markers.
    @AppStorage("showTargetHandles") private var showHandles = true

    /// The tab's name, with a warning sign when it holds a warning that is easy to miss.
    private func tabTitle(_ tab: PaneTab) -> String {
        switch tab {
        case .harmony: "Harmony"
        case .grading: model.whiteBalance.direction != nil || model.toneVerdict == .slight || model.toneVerdict == .clear
            ? "Grading ⚠︎" : "Grading"
        case .photoLab: model.effectiveGradingTarget != .emphasize && model.hslSuggestions.contains(where: \.isMixed)
            ? "PhotoLab ⚠︎" : "PhotoLab"
        }
    }

    var body: some View {
        @Bindable var model = model
        let fit = model.harmony
        // While D shows the original photo, the wheel shows only the markers the user placed.
        let original = model.isShowingOriginal
        let showColors = original || !model.hasAfterColors || markerMode != .targets
        let showTargets = !original && model.hasAfterColors && markerMode != .colors
        let scopeRequest = model.pixelScopeRequest(after: showTargets)
        let afterColors = model.markers.map { model.afterColor(for: $0) }
        let canEditTargets = model.canEditTargets
        let aimHues = model.markers.map { canEditTargets ? model.aimHue(for: $0) : nil }
        let showAims = showHandles && canEditTargets && !original && (!model.hasAfterColors || markerMode != .colors)
        let isLarge = model.workspaceLayout == .largeWheel
        VStack(spacing: 16) {
            GeometryReader { geo in
                // Leave room for the rotation handle, which sits 7% outside the rim at any angle.
                let side = min(geo.size.width, geo.size.height) - 68
                let radius = side / 2
                let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                let dots = WheelDots(markers: model.markers, afterColors: afterColors, aimHues: showAims ? aimHues : [],
                                     space: model.hueSpace, pureHue: model.pureHue, radius: radius,
                                     showColors: showColors, showTargets: showTargets)
                ZStack {
                    Image(decorative: isLarge ? WheelGeometry.sharpWheelImage(for: model.hueSpace) : WheelGeometry.wheelImage(for: model.hueSpace), scale: 1)
                        .resizable()
                        .frame(width: side, height: side)
                        .shadow(color: .black.opacity(0.25), radius: 6)
                        .position(center)
                        .onTapGesture { model.selectedMarkerID = nil }

                    // The wheel is darkened so the cloud of pixels stands out in the wheel's own colors.
                    if scopeRequest != nil, let scope = model.pixelScopeImage {
                        Circle()
                            .fill(.black.opacity(0.55))
                            .frame(width: side, height: side)
                            .position(center)
                            .allowsHitTesting(false)
                        Image(decorative: scope, scale: 1)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: side * PixelScope.reach, height: side * PixelScope.reach)
                            .position(center)
                            .allowsHitTesting(false)
                    }

                    if model.showSkinTone {
                        SkinToneOverlay(space: model.hueSpace, center: center, radius: radius)
                            .allowsHitTesting(false)
                    }

                    if model.isSeriesReferenceShown {
                        SeriesReferenceOverlay(palette: model.seriesPalette, space: model.hueSpace,
                                               center: center, radius: radius, pureHue: model.pureHue)
                    }

                    if let fit {
                        HarmonyOverlay(fit: fit, markers: model.markers, center: center, radius: radius, showsShifts: showColors && !original,
                                       reaches: model.pureHue ? dots.colors : nil)
                            .allowsHitTesting(false)
                        rotationHandle(fit: fit, center: center, radius: radius)
                    }

                    if showColors && showTargets {
                        AfterTrails(markers: model.markers, afterColors: afterColors,
                                    space: model.hueSpace, center: center, radius: radius, dots: model.pureHue ? dots : nil)
                            .allowsHitTesting(false)
                    }

                    if showAims && showTargets {
                        AimGaps(afterColors: afterColors, aimHues: aimHues, dots: dots, space: model.hueSpace, center: center, radius: radius)
                            .allowsHitTesting(false)
                    }

                    // The selected marker is linked to the series palette color it is closest to.
                    if let id = model.selectedMarkerID, let index = model.markers.firstIndex(where: { $0.id == id }),
                       let match = model.seriesMatch(for: model.markers[index]) {
                        let from = model.markers[index].color.hsb, shared = model.seriesPalette[match.index].color
                        Path { path in
                            path.move(to: WheelGeometry.point(rgbHue: from.h, space: model.hueSpace, saturation: dots.colors[index],
                                                              center: center, radius: radius))
                            path.addLine(to: WheelGeometry.point(rgbHue: shared.hsb.h, space: model.hueSpace,
                                                                 saturation: SeriesReferenceOverlay.reach(of: shared, pureHue: model.pureHue),
                                                                 center: center, radius: radius))
                        }
                        .stroke(.white, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        .shadow(color: .black.opacity(0.6), radius: 1)
                        .allowsHitTesting(false)
                    }

                    ForEach(Array(model.markers.enumerated()), id: \.element.id) { index, marker in
                        let hsb = marker.color.hsb
                        if showColors {
                        let weakHue = model.pureHue && marker.color.chroma < DxOMapping.neutralChroma
                        MarkerBadge(number: index + 1, color: marker.color,
                                    diameter: WheelDots.diameter(marker, pureHue: model.pureHue),
                                    isSelected: marker.id == model.selectedMarkerID, isAccent: marker.isAccent, isWeakHue: weakHue)
                            .position(WheelGeometry.point(rgbHue: hsb.h, space: model.hueSpace, saturation: dots.colors[index],
                                                          center: center, radius: radius))
                            // No .onHover here: it makes the rotation handle's drag stop working. Tapping a
                            // marker selects it, which shows its region; the list rows do support hover.
                            .onTapGesture {
                                model.selectedMarkerID = marker.id
                                model.releaseKeyboardFocus()
                            }
                            .help(String(format: "%@ · hue %.0f° · sat %.0f%%", marker.color.hex, hsb.h, hsb.s * 100)
                                  + (weakHue ? " · weak hue: does not count for the harmony" : ""))
                        }
                    }

                    if showTargets {
                        ForEach(Array(model.markers.enumerated()), id: \.element.id) { index, marker in
                            if let after = afterColors[index] {
                                GhostBadge(number: index + 1, color: after, diameter: WheelDots.diameter(marker, pureHue: model.pureHue),
                                           isWeakHue: model.pureHue && min(marker.color.chroma, after.chroma) < DxOMapping.neutralChroma)
                                    .position(WheelGeometry.point(rgbHue: after.hsb.h, space: model.hueSpace,
                                                                  saturation: dots.after[index] ?? after.hsb.s,
                                                                  center: center, radius: radius))
                                    .allowsHitTesting(false)
                            }
                        }
                    }

                    if showAims {
                        ForEach(Array(model.markers.enumerated()), id: \.element.id) { index, marker in
                            if let aim = aimHues[index], let reach = dots.aims[index] {
                                aimHandle(marker, number: index + 1, hue: aim, reach: reach, center: center, radius: radius)
                            }
                        }
                    }

                    HoverCross(center: center, radius: radius)
                }
                .coordinateSpace(.named("wheel"))
                .contentShape(Rectangle())
                .onTapGesture { model.selectedMarkerID = nil }
                .task(id: scopeRequest?.key) {
                    if let scopeRequest { model.renderPixelScope(scopeRequest) }
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .overlay(alignment: .topLeading) { projectionPicker }
            .overlay(alignment: .bottomLeading) {
                Toggle("Grips", isOn: $showHandles)
                    .toggleStyle(.checkbox)
                    .font(.caption)
                    .disabled(!canEditTargets)
                    .padding(.leading, 20)
                    .help("Show the grips of the targets, to drag them to another hue. Off gives a clean view of the markers on the wheel.")
            }
            .overlay(alignment: .bottomTrailing) {
                WheelLegendButton().padding(.trailing, 20)
            }
            .overlay(alignment: .topTrailing) {
                if model.hasAfterColors {
                    HStack(spacing: 2) {
                        ForEach(WheelMarkerMode.allCases) { mode in
                            let selected = markerMode == mode
                            Button {
                                markerMode = mode
                            } label: {
                                Image(systemName: mode.symbol)
                                    .font(.system(size: 12, weight: .semibold))
                                    .frame(width: 30, height: 22)
                                    .foregroundStyle(selected ? Color.white : Color.primary)
                                    .background(selected ? Color.accentColor : Color.clear, in: Capsule())
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .help(mode.title)
                            .accessibilityLabel(mode.title)
                        }
                    }
                    .padding(3)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(.primary.opacity(0.12)))
                    .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
                    .padding(.trailing, 20)
                    .help("Colors: the markers of the chosen colors. Targets: where grading moves them to. Both: the two, joined by trails.")
                }
            }

            targetSaturationRow
                .padding(.horizontal, 20)

            if !isLarge {
                LightnessStrip(markers: model.markers, selectedID: model.selectedMarkerID, afterColors: afterColors)
                    .padding(.horizontal, 20)

                Picker("Panel", selection: $tab) {
                    ForEach(PaneTab.allCases) { Text(tabTitle($0)).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, 20)
                .help("Harmony: choose the harmony. Grading: steer the suggestion. PhotoLab: everything to set in PhotoLab (⌥⌘1, ⌥⌘2, ⌥⌘3).")

                ScrollView {
                    Group {
                        switch tab {
                        case .harmony: harmonyTab(fit: fit)
                        case .grading: gradingTab
                        case .photoLab: photoLabTab
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if tab == .grading { amountBar }
                }
            }
        }
        .padding(.top, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if isLarge { amountBar.disabled(!model.hasGrading) }
        }
        // Here, and not in the Grading tab: the steering changes the preview, also while that tab is not on screen.
        .task(id: model.steeringRequestKey) { if await model.settled() { await model.refreshSteering() } }
        // The subject map is detected for the separation check whether or not the colors are weighted.
        .task(id: model.image?.id) { await model.prepareSubject() }
        .task(id: model.separationRequestKey) { if await model.settled() { await model.refreshSeparation() } }
        .task(id: model.contrastRequestKey) {
            guard await model.settled() else { return }
            await model.refreshContrastProfile()
            await model.refreshToneCheck()
        }
    }

    /// Natural shows saturation as the distance from the center; Pure Hue puts every color on the rim.
    private var projectionPicker: some View {
        HStack(spacing: 2) {
            ForEach([false, true], id: \.self) { pure in
                let selected = model.pureHue == pure
                Button {
                    model.pureHue = pure
                } label: {
                    Text(pure ? "Pure Hue" : "Natural")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 8)
                        .frame(height: 22)
                        .foregroundStyle(selected ? Color.white : Color.primary)
                        .background(selected ? Color.accentColor : Color.clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.primary.opacity(0.12)))
        .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
        .padding(.leading, 20)
        .help("Natural: the further from the center, the more saturated. Pure Hue: every color on the rim, so the hue of a pale color can be read (H). Dots with a dotted ring have too little color to count for the harmony.")
    }

    /// How much more or less saturated the selected color should become. The row stays in place, also without a selection,
    /// so the wheel does not jump.
    private var targetSaturationRow: some View {
        let index = model.markers.firstIndex { $0.id == model.selectedMarkerID }
        let marker = index.map { model.markers[$0] }
        let enabled = model.canEditTargets && (marker?.color.chroma ?? 0) >= DxOMapping.neutralChroma
        let percent = ((marker?.targetSaturation ?? 0) * 100).rounded()
        return HStack(spacing: 6) {
            Text("Saturation")
                .foregroundStyle(enabled ? .primary : .secondary)
            // Which color the slider is for; the place is kept without one, so the slider does not jump.
            ZStack {
                if enabled, let index, let marker {
                    MarkerBadge(number: index + 1, color: marker.color, diameter: 16)
                }
            }
            .frame(width: 16, height: 16)
            ResettableSlider(value: Binding(get: { percent }, set: { value in
                if let id = marker?.id { model.setTargetSaturation(value.rounded() / 100, for: id) }
            }), range: -100...100, resetValue: 0)
            Text("\(percent > 0 ? "+" : "")\(Int(percent)) %")
                .monospacedDigit()
                .foregroundStyle(enabled ? .primary : .secondary)
                .frame(width: 38, alignment: .trailing)
            SideStepper(canLower: percent > -100, canRaise: percent < 100) { step in
                if let id = marker?.id { model.setTargetSaturation((percent + step) / 100, for: id) }
            }
        }
        .font(.caption)
        .frame(height: 20)
        .disabled(!enabled)
        .help(enabled ? "Target saturation of color \((index ?? 0) + 1): how much more or less saturated it should become. PhotoLab's HSL Saturation of its channel does this, so other colors in that channel go along. Drag, or use the triangles for steps of 1; double-click the slider to reset."
                      : "Target saturation: select a color with a target to aim it at more or less saturation")
    }

    /// The grip of a color's target: it stays under the cursor, wherever the grading can bring the color.
    private func aimHandle(_ marker: Marker, number: Int, hue: Double, reach: Double, center: CGPoint, radius: CGFloat) -> some View {
        AimHandle(number: number, hue: hue, diameter: WheelGeometry.aimDiameter, isManual: marker.hasManualTarget)
            .position(WheelGeometry.point(rgbHue: hue, space: model.hueSpace, saturation: reach, center: center, radius: radius))
            .onTapGesture(count: 2) {
                guard marker.hasManualTarget else { return }
                model.registerMarkerUndo("Reset Target \(number)")
                model.resetTarget(marker.id)
            }
            .onTapGesture {
                model.selectedMarkerID = marker.id
                model.releaseKeyboardFocus()
            }
            .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .named("wheel"))
                .onChanged { value in
                    if model.draggingTargetID != marker.id {
                        model.draggingTargetID = marker.id
                        model.selectedMarkerID = marker.id
                        model.registerMarkerUndo("Move Target \(number)")
                    }
                    let position = WheelGeometry.hue(at: value.location, center: center)
                    if !NSEvent.modifierFlags.contains(.option), model.effectiveGradingTarget == .harmony,
                       let spoke = model.harmony?.spoke(near: position, within: WheelGeometry.spokeSnap) {
                        model.setTargetSpoke(spoke, for: marker.id)
                    } else {
                        model.setTargetHue(model.hueSpace.rgbHue(atPosition: position).rounded(), for: marker.id)
                    }
                }
                .onEnded { _ in model.draggingTargetID = nil })
            .help("Target of color \(number). Drag to aim it at another hue: it snaps to the spokes, and turns with the harmony there (hold ⌥ to place it freely). Click to select it for the Saturation slider under the wheel, double-click to reset.")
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

    private func fitColor(_ deviation: Double) -> Color {
        deviation < 10 ? .green : deviation < 25 ? .orange : .red
    }

    private func rotationHandle(fit: HarmonyFit, center: CGPoint, radius: CGFloat) -> some View {
        let offset = fit.kind.offsets[0]
        let position = WheelGeometry.point(hue: fit.rotation + offset, saturation: 1.07, center: center, radius: radius)
        return Image(systemName: "diamond.fill")
            .font(.system(size: 14))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.6), radius: 2)
            .frame(width: 24, height: 24)
            .contentShape(Rectangle())
            .position(position)
            .onTapGesture(count: 2) { model.harmonyRotationOverride = nil }
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("wheel")).onChanged { value in
                let hue = WheelGeometry.hue(at: value.location, center: center)
                model.harmonyRotationOverride = (hue - offset).rounded()
            })
            .help("Drag to rotate the harmony; double-click to reset")
    }

    /// Choosing the harmony: what the photo should become.
    @ViewBuilder
    private func harmonyTab(fit: HarmonyFit?) -> some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 22) {
            IntentionField(title: "Intention", placeholder: "What should this photo feel like?",
                           text: $model.intention)
            if let profile = model.contrastProfile {
                ContrastProfileView(profile: profile, after: model.afterContrastProfile, afterLabel: model.afterLabel,
                                    fit: fit, afterFit: model.afterHarmony, aims: model.contrastAims)
            }
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Text("Wheel").font(.subheadline).help("RGB is the ordinary sRGB hue circle. RYB is the artist's red–yellow–blue wheel, where the classic complements are red–green, orange–blue and yellow–violet. DxO is PhotoLab's own hue axis: the angles are the Hue numbers of its Color Grading and HSL wheels. OKLCH is a perceptual wheel: equal angles look like equal color steps.\n\nOn the DxO, RYB and OKLCH wheels the harmonies are computed in that wheel's terms, but hue shifts and target hues in the list stay in sRGB degrees.")
                    WheelSwatchPicker(selection: model.hueSpace) { space, remember in
                        model.chooseWheel(space, remember: remember)
                    }
                    .frame(maxWidth: .infinity)
                }
                HStack(spacing: 8) {
                    Text("Targets").font(.subheadline).help("Targets: a color inside the sector around a target counts as on target and is not shifted.")
                    ResettableSlider(value: $model.harmonySector, range: 0...30, resetValue: 10)
                        .frame(maxWidth: .infinity)
                        .help("Double-click to return to ±10°")
                    Text(model.harmonySector < 0.5 ? "exact" : "±\(Int(model.harmonySector.rounded()))°")
                        .monospacedDigit()
                        .frame(width: 40, alignment: .trailing)
                }
                HStack(spacing: 12) {
                    Toggle("Skin tone line", isOn: $model.showSkinTone)
                        .help("Reference band for skin tones (sRGB hue ≈ 13°–37°). Skin-like colors in the list are marked whether or not the line is shown.")
                    Toggle("Pixel scope", isOn: $model.showPixelScope)
                        .help("Shows every pixel of the photo on the wheel as a cloud, like a vectorscope: bright where much of the photo has that hue and saturation. With a graded version or the preview it shows the photo after grading (V).")
                    Spacer(minLength: 0)
                }
                .toggleStyle(.checkbox)
                .controlSize(.small)
            }
            VStack(alignment: .leading, spacing: 10) {
                Picker("Harmony", selection: $model.harmonyChoice) {
                    Text("Auto-detect").tag(HarmonyKind?.none)
                    Divider()
                    ForEach(HarmonyKind.allCases) { kind in
                        Text(kind.displayName).tag(HarmonyKind?.some(kind))
                    }
                }
                harmonyRanking(current: fit)
                if let fit {
                    HStack {
                        Text("\(fit.kind.displayName)\(model.harmonyChoice == nil ? " (detected)" : "")")
                            .font(.headline)
                        Spacer()
                        Text(String(format: "fit ±%.0f°", fit.deviation))
                            .monospacedDigit()
                            .foregroundStyle(fitColor(fit.deviation))
                    }
                    if let after = model.afterHarmony {
                        HStack {
                            Text(model.afterImage == nil ? "Predicted after grading" : "After grading")
                                .font(.subheadline)
                            Spacer()
                            Text("fit ±\(Int(after.deviation.rounded()))° (\(signedRounded(after.deviation - fit.deviation, unit: "°")))")
                                .monospacedDigit()
                                .foregroundStyle(fitColor(after.deviation))
                        }
                    }
                    HStack {
                        Text("Target hues (RGB): " + fit.targetRGBHues.map { String(format: "%.0f°", $0) }.joined(separator: " · ")
                             + (fit.tolerance > 0 ? String(format: " · sector ±%.0f°", fit.tolerance) : " · exact hue"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if model.harmonyRotationOverride != nil {
                            Button("Reset Rotation") { model.harmonyRotationOverride = nil }
                                .controlSize(.small)
                        }
                    }
                } else if !model.markers.isEmpty {
                    Text("All colors are neutral — no harmony to detect.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    if !model.seriesPalette.isEmpty {
                        Toggle("\(model.referenceTitle) palette", isOn: $model.showSeriesReference)
                            .toggleStyle(.checkbox)
                            .controlSize(.small)
                            .help(model.referencePhoto == nil
                                  ? "Show the shared palette of the series window as diamonds on the wheel and compare this photo's colors with it."
                                  : "Show the palette of the reference photo as diamonds on the wheel and compare this photo's colors with it.")
                    }
                    Spacer(minLength: 0)
                    Menu {
                        Button("Open Reference Photo…") { model.presentOpenReferencePanel() }
                        if let reference = model.referencePhoto {
                            Button("Remove Reference (\(reference.name))") { model.clearReference() }
                        }
                    } label: {
                        Label(model.referencePhoto?.name ?? "Reference photo", systemImage: "photo.on.rectangle")
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .menuStyle(.borderlessButton)
                    .controlSize(.small)
                    .fixedSize()
                    .disabled(model.image == nil)
                    .help("Load a photo whose look you want to match: its colors become the reference palette on the wheel, in the list and for the Color Grading suggestion.")
                }
                if model.isSeriesReferenceShown, let seriesFit = model.seriesFit {
                    seriesFitView(seriesFit, after: model.afterSeriesFit)
                }
                ReferencePanelView()
            }
        }
    }

    /// The grading as a list of steps in the order a colorist works: white balance and tone first, then balance and skin, the
    /// harmony the colors aim at, and the style on top.
    @ViewBuilder
    private var gradingTab: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 18) {
            GradingStep(number: 1, title: "White balance", status: whiteBalanceStatus) {
                // The sliders come first: the note below changes its height while they move.
                whiteBalanceSliders
                whiteBalanceNote()
            }
            GradingStep(number: 2, title: "Tone", status: toneStatus) {
                toneNote()
            }
            GradingStep(number: 3, title: "Balance and skin", status: separationStatus) {
                separationNote()
                Toggle("Protect skin tones", isOn: $model.protectSkin)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                    .help("Skin-like colors keep their hue: the grading suggestions do not aim them at the harmony. Right-click a color to override this for one color. Sand, wood or a red wall can look like skin to this rule of thumb.")
            }
            GradingStep(number: 4, title: "Harmony", status: nil) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Aim at").help("Harmony: tint toward the harmony's hues. Series / Reference: toward that palette. Separation: turn the background's colors away from the subject's, so the subject stands apart. Tints: strengthen the faint tint each tonal range already has.")
                        Picker("Aim at", selection: $model.gradingTarget) {
                            Text("Harmony").tag(AnalysisModel.GradingTarget.harmony)
                            if model.isSeriesReferenceShown {
                                Text(model.referenceTitle).tag(AnalysisModel.GradingTarget.series)
                            }
                            Text("Separation").tag(AnalysisModel.GradingTarget.separation)
                            Text("Tints").tag(AnalysisModel.GradingTarget.emphasize)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                    if model.separationFallsBack {
                        Text(model.separationSubjectMap == nil
                             ? "Separation needs the subject, which has not been found (yet): the grading aims at the harmony."
                             : "The subject has no color of its own to stand apart with: the grading aims at the harmony. Lightness can still separate it (a local adjustment in PhotoLab).")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    let blocked = model.separationBlockedChannels
                    if !blocked.isEmpty {
                        Text("\(blocked.map(\.displayName).joined(separator: ", ")) is not turned: the subject has colors there too, and a handle turns the whole channel. A local adjustment in PhotoLab can turn the background alone.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if model.gradingFallsBackToTints {
                        Text("The colors are nearly neutral, so there is nothing to aim at: the grading strengthens the tints the photo already has.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if let grading = model.colorGrading {
                    if let fit = grading.fit {
                        let asFound = fit.afterAsFound.flatMap { model.gradingAmount > 1 && fit.after > $0 + 0.5 ? $0 : nil }
                        Text(asFound.map { "Predicted: the colors are \(Int(fit.before.rounded()))° from their target hues now, \(Int(fit.after.rounded()))° after this grading (\(Int($0.rounded()))° at amount 1): the stronger tint costs hue accuracy." }
                             ?? (fit.after < fit.before - 0.5
                             ? "Predicted: the colors are \(Int(fit.before.rounded()))° from their target hues now, \(Int(fit.after.rounded()))° after this grading."
                             : model.gradingStyle != .neutral && fit.after > fit.before + 0.5
                             ? "Predicted: the colors are \(Int(fit.before.rounded()))° from their target hues now, \(Int(fit.after.rounded()))° with this style: the cast costs hue accuracy."
                             : "Predicted: no grading brings the colors closer to their target hues."))
                            .font(.caption)
                            .foregroundStyle(asFound == nil && fit.after < fit.before - 0.5 ? Color.green : Color.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .help("Weighted mean distance in sRGB hue, from the calibrated model of PhotoLab's Color Grading (see the README).")
                    }
                } else {
                    Text("Needs colors with a harmony.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            GradingStep(number: 5, title: "Style", status: nil) {
                if let profile = model.contrastProfile {
                    VStack(alignment: .leading, spacing: 10) {
                        IntentionContrastSummary(profile: profile, after: model.afterContrastProfile, aims: model.contrastAims)
                        if !model.contrastAims.isEmpty {
                            steeringControls
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Style").help("A creative direction on top of the harmony: the greys of the shadows and highlights take on a cast of their own, such as warm highlights over cool shadows.")
                        LivePreviewPicker(selection: model.effectiveStyle,
                                          items: GradingStyle.allCases.map { ($0, $0.displayName) }) { style, remember in
                            if remember { model.gradingStyle = style } else { model.withoutRemembering { model.gradingStyle = style } }
                        }
                        .frame(maxWidth: .infinity)
                        .disabled(model.activeSteering != nil)
                        .help(model.activeSteering != nil ? "Chosen for your intention. Switch off “Steer the grading toward the contrasts of your intention” to choose the style yourself." : "")
                    }
                    if model.activeSteering == nil, let hint = model.intentionStyle {
                        HStack(spacing: 6) {
                            Image(systemName: "lightbulb")
                                .foregroundStyle(.secondary)
                            Text("Your intention says “\(hint.words.joined(separator: ", "))”: \(hint.style.displayName.lowercased())?")
                                .lineLimit(2)
                            Spacer(minLength: 0)
                            Button("Use") { model.gradingStyle = hint.style }
                                .controlSize(.small)
                        }
                        .font(.caption)
                        .help("Suggested from the words of your Intention; nothing changes until you click Use.")
                    }
                }
                previewControls
            }
        }
    }

    /// The amount of the grading. It stays under the scrolling steps: moving it changes the notes in those steps, and with
    /// them the height of everything above, so a slider among them would slide away from under the mouse.
    private var amountBar: some View {
        @Bindable var model = model
        return HStack(spacing: 8) {
            Text("Amount:").help("How strongly the grading is applied: 1 as found, 0 none, 3 about twice the Strong of earlier versions. It scales the tints, the style and what the steering chose; the HSL hue turns follow below 1 but never turn a color past its target. At 1 the colors come as close to their targets as the grading can bring them: more makes the tint stronger, at the cost of hue accuracy. The suggested tints, the target markers and the PhotoLab values follow.")
            ResettableSlider(value: $model.gradingAmount, range: 0...3, resetValue: 1)
                .help("Double-click to return to 1")
            Text(model.gradingAmount.formatted(.number.precision(.fractionLength(2))))
                .monospacedDigit()
                .frame(width: 40, alignment: .trailing)
                .onTapGesture(count: 2) { model.gradingAmount = 1 }
                .help("Double-click to return to 1")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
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
                Text("This changes the photo in ColorAnalyze only. Set the white balance in PhotoLab too, before the grading.")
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

    private var whiteBalanceStatus: GradingStepStatus? {
        switch model.whiteBalance.verdict {
        case .neutral: .ok
        case .slight: .warning
        case .clear: .problem
        case .unknown: nil
        }
    }

    private var toneStatus: GradingStepStatus? {
        switch model.toneVerdict {
        case .ok: .ok
        case .slight: .warning
        case .clear: .problem
        case .unknown: nil
        }
    }

    private var separationStatus: GradingStepStatus? {
        switch model.separation?.verdict {
        case .strong: .ok
        case .weak: .warning
        default: nil
        }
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
                    Text("Nothing clipped, a real black and white: the tones are ready for color.")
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

    /// Where the preview is less exact than on the measured chart; its switches sit under the photo (VariantStrip).
    @ViewBuilder
    private var previewControls: some View {
        VStack(alignment: .leading, spacing: 6) {
        if let caveats = model.previewSettings?.modelCaveats, !caveats.isEmpty {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("The preview is less exact here than on the measured chart:")
                    ForEach(caveats, id: \.self) { Text("• " + $0).foregroundStyle(.secondary) }
                }
            }
            .font(.caption)
            .fixedSize(horizontal: false, vertical: true)
            .help("The preview follows a model of PhotoLab measured on a chart (see the README). These parts of this suggestion lie outside what was measured or were only roughly fitted. Check them in PhotoLab.")
        }
        }
    }

    /// Everything to set in PhotoLab, in the order of its palettes: Color Grading, Selective Tone, HSL.
    @ViewBuilder
    private var photoLabTab: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 22) {
            if let direction = model.balance.adjustment.directionInPhotoLab {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Set the white balance first", systemImage: "eyedropper")
                        .font(.subheadline.weight(.semibold))
                    Text(model.balance.greySpot != nil
                         ? "Click PhotoLab's White Balance eyedropper on the same grey spot, marked with an eyedropper on the photo here. That gives \(direction)."
                         : "You chose \(direction) here. Set that by eye in PhotoLab, or use its White Balance eyedropper on something grey.")
                    Text("Do this before the grading: the values below are for the corrected photo, and a preset cannot carry the white balance.")
                        .foregroundStyle(.secondary)
                }
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
                .help("The steps of the sliders here are no PhotoLab values: PhotoLab corrects the raw data, ColorAnalyze the finished pixels, so the two match by eye and not by number.")
                Divider()
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Color Grading")
                        .font(.subheadline.weight(.semibold))
                        .help("A starting point, not a recipe: Hue and Saturation of the three wheels are chosen with a model of PhotoLab's Color Grading, measured on a chart (see the README), so that the dominant colors end up as close as possible to their target hues. The Amount in the Grading tab scales the Saturation. Check it in PhotoLab.")
                    Spacer()
                    Button("Export Preset…") { model.presentExportPanel(.dxoPreset) }
                        .controlSize(.small)
                        .disabled(model.colorGrading == nil)
                        .help("Save the suggested Color Grading as a DxO PhotoLab preset")
                }
                if let grading = model.colorGrading {
                    ForEach(grading.details, id: \.range) { detail in
                        gradingRow(detail.range.displayName, hue: detail.tintHue) {
                            if detail.reason == .tinted {
                                Text(detail.wheel.saturation > 0
                                     ? "Hue \(detail.wheel.hue) · Sat \(detail.wheel.saturation)"
                                         + (detail.wheel.luminance != 0 ? " · Lum \(detail.wheel.luminance)" : "")
                                     : "Lum \(detail.wheel.luminance)")
                                    .monospacedDigit()
                            } else {
                                Text(reasonText(detail.reason))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    let master = grading.preset.master
                    gradingRow("Master", hue: master.saturation > 0 ? DxOHue.toSRGB(Double(master.hue)) : nil) {
                        if master.saturation > 0 {
                            Text("Hue \(master.hue) · Sat \(master.saturation)")
                                .monospacedDigit()
                        } else {
                            Text("—").foregroundStyle(.secondary)
                        }
                    }
                    gradingRow("Balance", hue: nil) {
                        Text("\(grading.preset.balance)")
                            .monospacedDigit()
                            .foregroundStyle(grading.preset.balance == 0 ? .secondary : .primary)
                    }
                } else {
                    Text("Needs colors with a harmony.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            if model.colorGrading != nil {
                let light = model.lightPalette
                if !light.isEmpty {
                    Divider()
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Light palette")
                            .font(.subheadline.weight(.semibold))
                        Text(light.map { "\($0.name) \(signedRounded($0.value, unit: ""))" }.joined(separator: " · "))
                            .font(.caption)
                            .monospacedDigit()
                        Text("Selective Tone and Contrast, set by hand: a Color Grading preset cannot carry them.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Divider()
                hslSection
                let needs = model.localNeeds
                if !needs.isEmpty {
                    Divider()
                    localSection(needs)
                }
            }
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

    /// The colors the photo-wide grading leaves short of their targets, what a local adjustment still has to do, and the
    /// simplest mask for it.
    private func localSection(_ needs: [LocalNeed]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Local adjustments")
                .font(.subheadline.weight(.semibold))
                .help("The Color Grading wheels and HSL handles serve every color they touch, so these colors cannot get to their targets on their own. A local adjustment in PhotoLab can turn them alone.")
            ForEach(needs) { need in
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        channelLabel(need.channel)
                        Text(localValues(need))
                            .monospacedDigit()
                        Text("color \(need.number)")
                            .foregroundStyle(.secondary)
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
                        Text(maskText(advice, channel: need.channel))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.leading, 20)
                    }
                }
                .font(.caption)
            }
            Text("In the local adjustment, choose this channel in the HSL wheel (not the white one) and set these values, after this grading. That channel already picks the color: the mask only has to keep out the red areas, so it needs no color or hue selection.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .task(id: model.maskAdviceInputs(for: needs)) { await model.updateMaskAdvice(for: needs) }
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

    /// All harmonies by how well they fit the colors as they are, to choose from.
    @ViewBuilder
    private func harmonyRanking(current fit: HarmonyFit?) -> some View {
        let ranking = model.harmonyRanking(space: model.hueSpace)
        if !ranking.isEmpty {
            VStack(alignment: .leading, spacing: 1) {
                ForEach(ranking, id: \.kind) { option in
                    let selected = option.kind == fit?.kind
                    Button {
                        model.harmonyChoice = option.kind
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark")
                                .font(.caption2.weight(.bold))
                                .opacity(selected ? 1 : 0)
                            Text(option.kind.displayName)
                            Spacer()
                            Text(String(format: "±%.0f°", option.deviation))
                                .monospacedDigit()
                                .foregroundStyle(fitColor(option.deviation))
                        }
                        .font(.caption)
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .help("Every harmony at its best rotation, with how far the colors are from it now. The best one is first, simpler harmonies winning a close call, but the choice is yours.")
        }
    }

    /// One line of the Color Grading values: a swatch of the tint, the name, the values.
    private func gradingRow<Value: View>(_ name: String, hue: Double?, @ViewBuilder value: () -> Value) -> some View {
        HStack(spacing: 8) {
            Circle()
                .fill(hue.map { SRGBColor.fromHSB(h: $0, s: 0.65, b: 0.95).swiftUIColor } ?? Color.clear)
                .overlay(Circle().strokeBorder(.secondary.opacity(0.5)))
                .frame(width: 12, height: 12)
            Text(name)
                .frame(width: 78, alignment: .leading)
            value()
            Spacer()
        }
        .font(.caption)
    }

    /// The HSL palette of PhotoLab, one row per channel: the Hue handle (in degrees on PhotoLab's own ring)
    /// and, when the intention is steered, the Saturation.
    @ViewBuilder
    private var hslSection: some View {
        let hue = model.effectiveGradingTarget == .emphasize ? [] : model.hslSuggestions
        let saturation = model.hslSaturations
        let channels = DxOChannel.allCases.filter { channel in
            hue.contains { $0.channel == channel } || saturation[channel] != nil
        }
        VStack(alignment: .leading, spacing: 8) {
            Text("HSL: Hue and Saturation per channel")
                .font(.subheadline.weight(.semibold))
                .help("Hue: degrees on PhotoLab's own hue ring, converted from the sRGB hue shifts in the list; accurate to a few degrees.\n\nTurn the Hue handle on the outer ring of PhotoLab's HSL wheel by this many degrees, toward the color named after the arrow (red → orange → yellow → green → cyan → blue → purple → magenta is a + turn, counter-clockwise on the ring). Saturation is chosen for the contrasts your intention asks for; Luminance you set by eye.")
            if model.effectiveGradingTarget == .emphasize {
                Text("Aim at Harmony" + (model.isSeriesReferenceShown ? " or \(model.referenceTitle)" : "") + " in the Grading tab: there is no hue to turn toward while only the existing tints are strengthened.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if hue.isEmpty {
                Text("No channel needs a hue shift.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ForEach(channels, id: \.self) { channel in
                let suggestion = hue.first { $0.channel == channel }
                HStack(spacing: 8) {
                    channelLabel(channel)
                    if let suggestion {
                        Text("Hue \(signedRounded(suggestion.hueShift, unit: "°"))"
                             + (channel.direction(of: suggestion.hueShift).map { " → \($0.displayName.lowercased())" } ?? ""))
                            .monospacedDigit()
                    }
                    if let value = saturation[channel] {
                        Text("Saturation \(signedRounded(value, unit: ""))")
                            .monospacedDigit()
                    }
                    if let suggestion {
                        Text("colors " + suggestion.colors.map(String.init).joined(separator: ", "))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .font(.caption)
                if let suggestion, suggestion.isMixed {
                    Text("\(channel.displayName): these colors want shifts from \(signedRounded(suggestion.range.lowerBound, unit: "°")) to \(signedRounded(suggestion.range.upperBound, unit: "°")); one handle cannot serve all of them.")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !saturation.isEmpty {
                Text("Saturation comes from your target saturations and the contrasts your intention asks for. Set it in PhotoLab's HSL palette; a Color Grading preset cannot carry it.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func reasonText(_ reason: ColorGradingSuggestion.Reason) -> String {
        switch reason {
        case .tinted: ""
        case .noColors: "no colors here"
        case .onTarget: "already on target"
        case .tooNeutral: "too neutral to tint"
        }
    }

    /// The switch that lets the grading follow the intention's contrasts, and what it chose.
    @ViewBuilder
    private var steeringControls: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 4) {
            Toggle("Steer the grading toward the contrasts of your intention", isOn: $model.steerByIntention)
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
                Text("Chosen for your intention: " + parts.joined(separator: " · ") + ".")
                    .foregroundStyle(.secondary)
                let kinds = ContrastProfile.Kind.allCases.filter { steering.after[$0] != nil }
                let unmet = kinds.filter { kind in
                    model.contrastAims[kind].map { ContrastProfile.status(of: steering.after[kind] ?? 0, toward: $0.aim) != .met } ?? false
                }
                Text((model.gradingAmount == 1 ? "Predicted: " : "Predicted at amount 1: ") + kinds.map { "\($0.displayName) \(Int(((steering.before[$0] ?? 0) * 100).rounded())) → \(Int(((steering.after[$0] ?? 0) * 100).rounded()))" }.joined(separator: " · "))
                    .foregroundStyle(.secondary)
                if !unmet.isEmpty {
                    Text(unmet.map(\.displayName).joined(separator: ", ") + (unmet.count == 1 ? " is" : " are")
                         + " not fully reachable with Color Grading, HSL Saturation and the Light palette"
                         + (unmet.contains(.lightDark) ? ": for light–dark, a stronger Tone Curve in PhotoLab goes further." : "."))
                        .foregroundStyle(.orange)
                }
            } else if model.steerByIntention {
                Text("Finding the grading for your intention…").foregroundStyle(.secondary)
            }
        }
        .font(.caption)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// How well the subject stands apart from the background, and what the grading does to it.
    @ViewBuilder
    private func separationNote() -> some View {
        if let check = model.separation, check.verdict != .unknown {
            let (symbol, tint): (String, Color) = switch check.verdict {
            case .strong: ("checkmark.circle", .green)
            case .weak: ("exclamationmark.triangle", .orange)
            default: ("circle.lefthalf.filled", .secondary)
            }
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: symbol)
                    .foregroundStyle(tint)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("Separation: \(check.verdict.rawValue)")
                        Spacer(minLength: 0)
                        SeparationSwatch(color: check.subjectColor, label: "Subject")
                        SeparationSwatch(color: check.backgroundColor, label: "Background")
                    }
                    Text(Self.separationSummary(check))
                        .foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(model.separationUsesForeground
                             ? "Subject: the outlined foreground (\(Self.percent(check.subjectShare)) of the photo)."
                             : "Subject: where a viewer looks (\(Self.percent(check.subjectShare)) of the photo); no foreground was found to outline.")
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
            }
            .font(.caption)
            .fixedSize(horizontal: false, vertical: true)
            .help("Subject and background from Vision's foreground mask (people, animals, objects), or from the attention map when there is no foreground (show it with the Subject Map, M), compared in OKLab: Δ is the difference of their mean colors × 100, apart from lightness (color) and in lightness. “Blends in” is the share of the subject whose color is common in the background. Colorists set separation, with skin, first; Aim at ▸ Separation turns the background's colors away from the subject's.")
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
                    Text("If they should be neutral, correct white balance first: \(advice). Try it with Pick Grey or the sliders.")
                        .foregroundStyle(.secondary)
                }
            }
            .font(.caption)
            .fixedSize(horizontal: false, vertical: true)
            .help("Measured on the largest group of dark to light pixels that share one near-neutral tint. A white wall at sunset is orange for a reason: this is a hint, not a verdict.")
        } else {
            Text(check.verdict == .neutral
                 ? "The grey areas are neutral (\(Int((check.neutralShare * 100).rounded())) % of the photo)."
                 : "No clear grey area to judge the white balance by. Check something that should be grey yourself.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

/// The skin tone reference: a line at the reference hue inside a faint wedge covering the band
/// in which colors read as skin. Positions follow the active wheel (RGB or RYB).
struct SkinToneOverlay: View {
    let space: HueSpace
    let center: CGPoint
    let radius: CGFloat

    private let lineColor = Color(red: 1.0, green: 0.86, blue: 0.72)

    var body: some View {
        let range = SkinTone.hueRange
        let start = space.position(ofRGBHue: range.lowerBound)
        let span = ColorMath.signedAngle(from: start, to: space.position(ofRGBHue: range.upperBound))
        let rim = { (angle: Double) in WheelGeometry.point(hue: angle, saturation: 1, center: center, radius: radius) }
        let wedge = Path { path in
            path.move(to: center)
            for step in 0...12 {
                path.addLine(to: rim(start + span * Double(step) / 12))
            }
            path.closeSubpath()
        }
        ZStack {
            wedge.fill(lineColor.opacity(0.32))
            wedge.stroke(.white.opacity(0.55), lineWidth: 1)
            Path { path in
                path.move(to: center)
                path.addLine(to: WheelGeometry.point(rgbHue: SkinTone.referenceHue, space: space, saturation: 1,
                                                     center: center, radius: radius))
            }
            .stroke(lineColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            .shadow(color: .black.opacity(0.65), radius: 1.5)
            Text("skin")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.black.opacity(0.75))
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(lineColor, in: Capsule())
                .position(WheelGeometry.point(rgbHue: SkinTone.referenceHue, space: space, saturation: 1.1,
                                              center: center, radius: radius))
        }
    }
}

/// The shared palette of the series as diamonds on the wheel: where this photo should land.
struct SeriesReferenceOverlay: View {
    let palette: [SharedColor]
    let space: HueSpace
    let center: CGPoint
    let radius: CGFloat
    var pureHue = false

    /// Where the diamond of a color sits: with Pure Hue on its own ring, between the targets and the colors.
    static func reach(of color: SRGBColor, pureHue: Bool) -> Double {
        guard pureHue else { return color.hsb.s }
        return color.chroma < WheelGeometry.huelessChroma ? 0 : 0.88
    }

    var body: some View {
        ZStack {
            ForEach(Array(palette.enumerated()), id: \.offset) { index, shared in
                let hsb = shared.color.hsb
                ReferenceDiamond(number: index + 1, color: shared.color, size: 20 + 24 * sqrt(shared.share))
                    .position(WheelGeometry.point(rgbHue: hsb.h, space: space, saturation: Self.reach(of: shared.color, pureHue: pureHue),
                                                  center: center, radius: radius))
            }
        }
        .allowsHitTesting(false)
    }
}

/// A rotated square with a dashed rim, so it cannot be mistaken for a round marker.
struct ReferenceDiamond: View {
    let number: Int
    let color: SRGBColor
    var size: CGFloat = 28

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3)
                .fill(color.swiftUIColor)
                .frame(width: size * 0.72, height: size * 0.72)
                .rotationEffect(.degrees(45))
                .overlay {
                    RoundedRectangle(cornerRadius: 3)
                        .strokeBorder(.white, style: StrokeStyle(lineWidth: 2, dash: [4, 2]))
                        .frame(width: size * 0.72, height: size * 0.72)
                        .rotationEffect(.degrees(45))
                }
                .shadow(color: .black.opacity(0.5), radius: 2.5, y: 1)
            Text(verbatim: "\(number)")
                .font(.system(size: max(8, size * 0.32), weight: .bold, design: .rounded))
                .foregroundStyle(color.contrastingText)
        }
        .frame(width: size, height: size)
    }
}

/// Spokes at the harmony's target hues, plus an arc from each color to its nearest target.
struct HarmonyOverlay: View {
    let fit: HarmonyFit
    let markers: [Marker]
    let center: CGPoint
    let radius: CGFloat
    /// Draws the arc from each color to its target; off when the color markers are hidden, which the arcs start from.
    var showsShifts = true
    /// Where each marker sits on the wheel when that is not its saturation.
    var reaches: [Double]?

    var body: some View {
        ZStack {
            Path { path in
                for hue in fit.targets {
                    path.move(to: center)
                    path.addLine(to: WheelGeometry.point(hue: hue, saturation: 1, center: center, radius: radius))
                }
            }
            .stroke(.white.opacity(0.9), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
            .shadow(color: .black.opacity(0.6), radius: 1.5)

            if fit.tolerance > 0 {
                // The sector around each target: colors inside it are on target. Drawn as a light fill with an edge in a dark and
                // a light line, so it shows on the pale middle and on the saturated rim alike.
                let wedges = Path { path in
                    for hue in fit.targets {
                        path.move(to: center)
                        let steps = max(2, Int(fit.tolerance))
                        for step in 0...steps {
                            let h = hue - fit.tolerance + 2 * fit.tolerance * Double(step) / Double(steps)
                            path.addLine(to: WheelGeometry.point(hue: h, saturation: 1, center: center, radius: radius))
                        }
                        path.closeSubpath()
                    }
                }
                wedges.fill(.white.opacity(0.30))
                wedges.stroke(.black.opacity(0.45), lineWidth: 2.5)
                wedges.stroke(.white.opacity(0.95), lineWidth: 1)
            }

            if showsShifts {
            Path { path in
                for (index, marker) in markers.enumerated() where DxOMapping.harmonyWeight(color: marker.color, share: 1) > 0 {
                    let hsb = marker.color.hsb
                    let reach = reaches?[index] ?? min(hsb.s, 1.1)
                    // From the color's position to its target's position, along the wheel the harmony lives on.
                    let start = fit.space.position(ofRGBHue: hsb.h)
                    let shift = marker.targetShift(harmony: fit) ?? 0
                    let delta = ColorMath.signedAngle(from: start, to: fit.space.position(ofRGBHue: hsb.h + shift))
                    guard abs(delta) >= 2 else { continue }
                    let steps = max(2, Int(abs(delta) / 2))
                    for step in 0...steps {
                        let p = WheelGeometry.point(hue: start + delta * Double(step) / Double(steps),
                                                    saturation: reach, center: center, radius: radius)
                        step == 0 ? path.move(to: p) : path.addLine(to: p)
                    }
                    let end = WheelGeometry.point(hue: start + delta, saturation: reach, center: center, radius: radius)
                    path.addEllipse(in: CGRect(x: end.x - 3, y: end.y - 3, width: 6, height: 6))
                }
            }
            .stroke(.black.opacity(0.55), lineWidth: 1.5)
            }
        }
    }
}

/// CIE L* of each color on a black→white bar, split into DxO's tonal ranges.
struct LightnessStrip: View {
    let markers: [Marker]
    let selectedID: Marker.ID?
    /// Color at each marker's position in the graded version, if one is loaded (same order as `markers`).
    let afterColors: [SRGBColor?]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    LinearGradient(colors: [.black, .white], startPoint: .leading, endPoint: .trailing)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .frame(height: 10)
                        .position(x: geo.size.width / 2, y: geo.size.height / 2)
                    ForEach([33.0, 66.0], id: \.self) { l in
                        Rectangle().fill(.red.opacity(0.7))
                            .frame(width: 1, height: geo.size.height)
                            .position(x: geo.size.width * l / 100, y: geo.size.height / 2)
                    }
                    ForEach(Array(markers.enumerated()), id: \.element.id) { index, marker in
                        MarkerBadge(number: index + 1, color: marker.color, diameter: 18,
                                    isSelected: marker.id == selectedID)
                            .position(x: geo.size.width * min(100, max(0, marker.color.lightness)) / 100,
                                      y: geo.size.height / 2)
                        if index < afterColors.count, let after = afterColors[index] {
                            GhostBadge(number: index + 1, color: after, diameter: 14)
                                .position(x: geo.size.width * min(100, max(0, after.lightness)) / 100,
                                          y: geo.size.height / 2 + 9)
                        }
                    }
                }
            }
            .frame(height: 26)
            HStack {
                Text("Shadows")
                Spacer()
                Text("Midtones")
                Spacer()
                Text("Highlights")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
    }
}

/// Arrows from each color's original position on the wheel to where it ended up after grading.
struct AfterTrails: View {
    let markers: [Marker]
    /// Color at each marker's position in the graded version (same order as `markers`).
    let afterColors: [SRGBColor?]
    let space: HueSpace
    let center: CGPoint
    let radius: CGFloat
    /// With Pure Hue: where the dots sit. The trails then run along the wheel, as a straight line would cut across it.
    var dots: WheelDots?

    var body: some View {
        Path { path in
            for (index, pair) in zip(markers, afterColors).enumerated() {
                guard let after = pair.1 else { continue }
                let b = pair.0.color.hsb, a = after.hsb
                let fromReach = dots?.colors[index] ?? b.s, toReach = dots?.after[index] ?? a.s
                let from = WheelGeometry.point(rgbHue: b.h, space: space, saturation: fromReach, center: center, radius: radius)
                let to = WheelGeometry.point(rgbHue: a.h, space: space, saturation: toReach, center: center, radius: radius)
                let length = hypot(to.x - from.x, to.y - from.y)
                guard length > 6 else { continue }
                path.move(to: from)
                var last = from
                // A color in the middle has no hue to run along the wheel from.
                if dots != nil, fromReach > 0, toReach > 0 {
                    let start = space.position(ofRGBHue: b.h)
                    let delta = ColorMath.signedAngle(from: start, to: space.position(ofRGBHue: a.h))
                    let steps = max(2, Int(abs(delta) / 3))
                    for step in 1..<steps {
                        let t = Double(step) / Double(steps)
                        last = WheelGeometry.point(hue: start + delta * t, saturation: fromReach + (toReach - fromReach) * t,
                                                   center: center, radius: radius)
                        path.addLine(to: last)
                    }
                }
                path.addLine(to: to)
                // Arrow head.
                let angle = atan2(to.y - last.y, to.x - last.x)
                for side in [-1.0, 1.0] {
                    path.move(to: to)
                    path.addLine(to: CGPoint(x: to.x - 9 * cos(angle + side * 0.45),
                                             y: to.y - 9 * sin(angle + side * 0.45)))
                }
            }
        }
        .stroke(.white, style: StrokeStyle(lineWidth: 2, lineCap: .round))
        .shadow(color: .black.opacity(0.7), radius: 1.5)
    }
}

/// What the grading does not reach: a thin line from each prediction to its target, where the two are clearly apart.
struct AimGaps: View {
    let afterColors: [SRGBColor?]
    let aimHues: [Double?]
    let dots: WheelDots
    let space: HueSpace
    let center: CGPoint
    let radius: CGFloat

    var body: some View {
        Path { path in
            for (index, after) in afterColors.enumerated() {
                guard let after, let aim = aimHues[index], let reach = dots.aims[index], after.chroma >= DxOMapping.neutralChroma else { continue }
                let gap = ColorMath.signedAngle(from: space.position(ofRGBHue: after.hsb.h), to: space.position(ofRGBHue: aim))
                guard abs(gap) > WheelGeometry.shownAimGap else { continue }
                path.move(to: WheelGeometry.point(rgbHue: after.hsb.h, space: space, saturation: dots.after[index] ?? after.hsb.s,
                                                  center: center, radius: radius))
                path.addLine(to: WheelGeometry.point(rgbHue: aim, space: space, saturation: reach, center: center, radius: radius))
            }
        }
        .stroke(.white.opacity(0.85), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        .shadow(color: .black.opacity(0.7), radius: 1)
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

/// Itten's contrasts of the photo as bars, with the harmony template's fit as one signal among them: how the hues are
/// ordered on the wheel says little about how light against dark, warm against cool or vivid against muted the photo is.
struct ContrastProfileView: View {
    let profile: ContrastProfile
    let after: ContrastProfile?
    let afterLabel: String
    let fit: HarmonyFit?
    let afterFit: HarmonyFit?
    /// What the intention asks of each contrast.
    var aims: [ContrastProfile.Kind: (aim: Intention.ContrastAim, words: [String])] = [:]

    /// The template fit as a strength: 1 on target, 0 at 30° or more off.
    private static func order(_ fit: HarmonyFit) -> Double { max(0, 1 - fit.deviation / 30) }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("Contrasts").font(.subheadline)
                Spacer()
                if after != nil {
                    Text("now → \(afterLabel.lowercased())").font(.caption2).foregroundStyle(.secondary)
                }
            }
            .help("Itten's contrasts, measured on all pixels of the photo. None is better high or low: they describe the photo, and what suits it depends on what it should feel like. The template fit of the harmony is one of them (Hue order).")
            if !aims.isEmpty {
                Text("↑ ↓ what your intention asks for: green there, orange half way, red the other way.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            ForEach(ContrastProfile.Kind.allCases) { kind in
                row(kind.displayName, strength: profile.strength(kind), after: after?.strength(kind),
                    reading: profile.reading(kind), help: kind.explanation, aim: aims[kind])
            }
            if let fit {
                row("Hue order", strength: Self.order(fit), after: afterFit.map(Self.order),
                    reading: String(format: "%@, fit ±%.0f°", fit.kind.displayName.lowercased(), fit.deviation),
                    help: "How closely the colors follow the harmony template above (the weighted distance to its sectors). One signal among the others: a photo can fit a template well and still be flat, or fit none and work.")
            }
        }
    }

    private func row(_ name: String, strength: Double, after: Double?, reading: String, help: String,
                     aim: (aim: Intention.ContrastAim, words: [String])? = nil) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 8) {
                HStack(spacing: 3) {
                    Text(name)
                    if let aim {
                        let status = ContrastProfile.status(of: after ?? strength, toward: aim.aim)
                        Image(systemName: aim.aim == .high ? "arrow.up" : "arrow.down")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Self.color(status))
                            .help("Your intention (“\(aim.words.joined(separator: ", "))”) asks for a \(aim.aim.rawValue) \(name.lowercased()) contrast: \(Self.statusText(status)).")
                    }
                }
                .font(.caption)
                .frame(width: 96, alignment: .leading)
                ContrastBar(value: strength, after: after)
                    .frame(height: 6)
                HStack(spacing: 0) {
                    Text(verbatim: "\(Int((strength * 100).rounded()))")
                    if let after {
                        let progress = aim.map { ContrastProfile.progress(from: strength, to: after, toward: $0.aim) } ?? 0
                        Text(verbatim: " → \(Int((after * 100).rounded()))")
                            .foregroundStyle(progress > 0 ? Color.green : progress < 0 ? Color.red : Color.primary)
                    }
                }
                .font(.caption)
                .monospacedDigit()
                .frame(width: 58, alignment: .trailing)
            }
            Text(reading)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 104)
        }
        .help(help)
    }
}

extension ContrastProfileView {
    static func color(_ status: ContrastProfile.AimStatus) -> Color {
        switch status {
        case .met: .green
        case .partly: .orange
        case .opposite: .red
        }
    }

    static func statusText(_ status: ContrastProfile.AimStatus) -> String {
        switch status {
        case .met: "it is there"
        case .partly: "it is half way"
        case .opposite: "it is the other way"
        }
    }
}

/// What the intention asks of the contrasts, in one line under it: the asked contrasts with their arrows and values.
struct IntentionContrastSummary: View {
    let profile: ContrastProfile
    let after: ContrastProfile?
    let aims: [ContrastProfile.Kind: (aim: Intention.ContrastAim, words: [String])]

    var body: some View {
        let kinds = ContrastProfile.Kind.allCases.filter { aims[$0] != nil }
        if !kinds.isEmpty {
            VStack(alignment: .leading, spacing: 3) {
                Text("Contrasts for your intention").foregroundStyle(.secondary)
                FlowingItems(kinds.map { kind in
                    let aim = aims[kind]!.aim
                    let now = profile.strength(kind), then = after?.strength(kind)
                    let status = ContrastProfile.status(of: then ?? now, toward: aim)
                    return (kind.displayName + (aim == .high ? " ↑ " : " ↓ ")
                            + "\(Int((now * 100).rounded()))" + (then.map { " → \(Int(($0 * 100).rounded()))" } ?? ""),
                            ContrastProfileView.color(status))
                })
            }
            .font(.caption)
            .help("What the words of your intention ask of Itten's contrasts (see Contrasts in the Harmony tab), and where the photo stands: green there, orange half way, red the other way. With the preview on, the second number is the prediction.")
        }
    }
}

/// Short colored items in lines that wrap.
private struct FlowingItems: View {
    let items: [(text: String, color: Color)]
    init(_ items: [(String, Color)]) { self.items = items.map { (text: $0.0, color: $0.1) } }

    var body: some View {
        Text(items.enumerated().reduce(AttributedString()) { result, element in
            var piece = AttributedString(element.element.text)
            piece.foregroundColor = element.element.color
            var separator = AttributedString(element.offset == 0 ? "" : "  ·  ")
            separator.foregroundColor = .secondary
            return result + separator + piece
        })
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A strength from 0 to 1 as a filled track, with the strength after grading as a tick.
private struct ContrastBar: View {
    let value: Double
    let after: Double?

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.1))
                Capsule().fill(Color.accentColor.opacity(0.75))
                    .frame(width: max(3, geo.size.width * value))
                if let after {
                    RoundedRectangle(cornerRadius: 1)
                        .fill(.primary)
                        .frame(width: 2, height: geo.size.height + 6)
                        .offset(x: min(geo.size.width - 2, max(0, geo.size.width * after - 1)))
                }
            }
        }
    }
}

/// One step of the Grading tab: a number, a title, how it stands, and what belongs to it.
struct GradingStep<Content: View>: View {
    typealias Status = GradingStepStatus

    let number: Int
    let title: String
    let status: Status?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(verbatim: "\(number)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 18, height: 18)
                    .background(Circle().fill(Color.accentColor))
                Text(title).font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
                switch status {
                case .ok: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                case .warning: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                case .problem: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                case nil: EmptyView()
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                content
            }
            .padding(.leading, 26)
        }
    }
}

/// How a step of the Grading tab stands.
enum GradingStepStatus { case ok, warning, problem }
