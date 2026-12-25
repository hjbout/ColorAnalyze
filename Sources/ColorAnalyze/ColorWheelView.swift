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

    /// `aimHues` are the targets on the wheel now. `leavesRoomForAims` keeps the rim free for them with Pure Hue, also while
    /// none is shown, so the colors do not jump when one is selected and its target appears.
    init(markers: [Marker], afterColors: [SRGBColor?], aimHues: [Double?], leavesRoomForAims: Bool, space: HueSpace, pureHue: Bool,
         radius: CGFloat, showColors: Bool, showTargets: Bool) {
        self.pureHue = pureHue
        func degrees(_ size: CGFloat, reach: Double) -> Double { Double(size / (radius * reach)) * 180 / .pi }
        let firstLane = leavesRoomForAims ? WheelGeometry.pureHueReach : WheelGeometry.pureHueRimReach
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

struct ColorWheelView: View {
    @Environment(AnalysisModel.self) private var model
    @AppStorage(WheelMarkerMode.storageKey) private var markerMode: WheelMarkerMode = .both
    @AppStorage(PaneTab.storageKey) private var tab: PaneTab = .prepare

    /// How strongly the other colors show while one is selected.
    private static let unselectedOpacity = 0.6

    var body: some View {
        @Bindable var model = model
        let fit = model.harmony
        // While D shows the original photo, the wheel shows only the markers the user placed.
        let original = model.isShowingOriginal
        let showColors = original || !model.hasAfterColors || markerMode.showsColors
        let showTargets = !original && model.hasAfterColors && markerMode.showsAfter
        let scopeRequest = model.pixelScopeRequest(after: showTargets)
        let afterColors = model.markers.map { model.afterColor(for: $0) }
        let canEditTargets = model.canEditTargets
        let allAimHues = model.markers.map { canEditTargets && !original ? model.aimHue(for: $0) : nil }
        // The target of a color shows once the color is selected; the others step back then.
        let aimHues = zip(model.markers, allAimHues).map { model.showsTarget(of: $0) ? $1 : nil }
        let selectedIndex = model.markers.firstIndex { $0.id == model.selectedMarkerID }
        let fade = { (index: Int) in selectedIndex == nil || selectedIndex == index ? 1.0 : Self.unselectedOpacity }
        let isLarge = model.workspaceLayout == .largeWheel
        VStack(spacing: 16) {
            GeometryReader { geo in
                // Leave room for the rotation handle, which sits 7% outside the rim at any angle, and for the label of the skin tone line.
                let side = min(geo.size.width - 68, geo.size.height - 44)
                let radius = side / 2
                let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
                let dots = WheelDots(markers: model.markers, afterColors: afterColors, aimHues: aimHues,
                                     leavesRoomForAims: allAimHues.contains { $0 != nil }, space: model.hueSpace, pureHue: model.pureHue, radius: radius,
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
                        HarmonyOverlay(fit: fit, markers: model.markers, center: center, radius: radius,
                                       shiftsOf: showColors && !original ? Set(model.markers.filter(model.showsTarget).map(\.id)) : [],
                                       reaches: model.pureHue ? dots.colors : nil)
                            .allowsHitTesting(false)
                        rotationHandle(fit: fit, center: center, radius: radius)
                    }

                    if showColors && showTargets {
                        ForEach([true, false], id: \.self) { isFront in
                            let trails = afterColors.enumerated().map { (fade($0) == 1) == isFront ? $1 : nil }
                            AfterTrails(markers: model.markers, afterColors: trails,
                                        space: model.hueSpace, center: center, radius: radius, dots: model.pureHue ? dots : nil)
                                .opacity(isFront ? 1 : Self.unselectedOpacity)
                                .allowsHitTesting(false)
                        }
                    }

                    if showTargets {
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
                            .opacity(fade(index))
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
                                    .opacity(fade(index))
                                    .position(WheelGeometry.point(rgbHue: after.hsb.h, space: model.hueSpace,
                                                                  saturation: dots.after[index] ?? after.hsb.s,
                                                                  center: center, radius: radius))
                                    .allowsHitTesting(false)
                            }
                        }
                    }

                    ForEach(Array(model.markers.enumerated()), id: \.element.id) { index, marker in
                        if let aim = aimHues[index], let reach = dots.aims[index] {
                            aimHandle(marker, number: index + 1, hue: aim, reach: reach, center: center, radius: radius)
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
            .aspectRatio(isLarge ? 1 : 360 / 336, contentMode: .fit)
            .frame(maxWidth: .infinity)   // the menu stays at the edge of the pane when a low window makes the wheel smaller
            .overlay(alignment: .topTrailing) { WheelViewMenu().padding(.trailing, 20) }
            // Beside the wheel, so it can be read with the wheel in sight.
            .popover(isPresented: $model.showWheelLegend, arrowEdge: .leading) { WheelLegend() }

            // One place for two things, of one height so the wheel stays put: a color is chosen to change it.
            Group {
                if let index = model.saturationTargetIndex {
                    targetSaturationRow(index)
                } else {
                    LightnessStrip(markers: model.markers, selectedID: model.selectedMarkerID, afterColors: afterColors)
                }
            }
            .frame(height: Self.underWheelHeight)
            .padding(.horizontal, 20)

            if !isLarge {
                Picker("Panel", selection: $tab) {
                    ForEach(PaneTab.allCases) { Text(model.title(of: $0)).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, 20)
                .help("Prepare: is the photo ready for color? Look: what should it become? PhotoLab: what to set there. (⌥⌘1, ⌥⌘2, ⌥⌘3)")

                ScrollView {
                    Group {
                        switch tab {
                        case .prepare: PrepareTab()
                        case .look: LookTab()
                        case .photoLab: PhotoLabTab()
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                }
            }
        }
        .padding(.top, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if isLarge {
                AmountRow()
                    .disabled(!model.hasGrading)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .background(.bar)
                    .overlay(alignment: .top) { Divider() }
            }
        }
        // Here, and not in the Look tab: the steering changes the preview, also while that tab is not on screen.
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

    /// The height of what stands under the wheel: the lightness strip, or the Saturation slider of the selected color.
    static let underWheelHeight: CGFloat = 44

    /// How much more or less saturated the selected color should become.
    private func targetSaturationRow(_ index: Int) -> some View {
        let marker = model.markers[index]
        let percent = ((marker.targetSaturation ?? 0) * 100).rounded()
        let isProtected = model.isProtected(marker)
        return HStack(spacing: 6) {
            MarkerBadge(number: index + 1, color: marker.color, diameter: 20)
            Text("Saturation")
            ResettableSlider(value: Binding(get: { percent }, set: { value in
                model.setTargetSaturation(value.rounded() / 100, for: marker.id)
            }), range: -100...100, resetValue: 0)
                .accessibilityLabel("Saturation of color \(index + 1)")
            Text("\(percent > 0 ? "+" : "")\(Int(percent)) %")
                .monospacedDigit()
                .frame(width: 38, alignment: .trailing)
            SideStepper(canLower: percent > -100, canRaise: percent < 100) { step in
                model.setTargetSaturation((percent + step) / 100, for: marker.id)
            }
            Button {
                model.toggleProtected(marker.id)
            } label: {
                Image(systemName: isProtected ? "lock.fill" : "lock.open")
                    .foregroundStyle(isProtected ? Color.orange : Color.secondary)
                    .frame(width: 16)
            }
            .buttonStyle(.borderless)
            .help(isProtected ? "Protected: the grading leaves the hue of this color alone. Click to lift the protection."
                              : "Protect this color: the grading then leaves its hue alone")
            .accessibilityLabel(isProtected ? "Unprotect color \(index + 1)" : "Protect color \(index + 1)")
        }
        .font(.caption)
        .help("Target saturation of color \(index + 1): how much more or less saturated it should become. PhotoLab's HSL Saturation of its channel does this, so other colors in that channel go along. Drag, or use the triangles for steps of 1; double-click the slider to reset. Click the wheel beside the colors to let go of the color.")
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
            .help("Target of color \(number). Drag to aim it at another hue: it snaps to the spokes, and turns with the harmony there (hold ⌥ to place it freely). Click to select the color, double-click to reset.")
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
    /// The colors to draw the arc to their target for; nil is all of them.
    var shiftsOf: Set<Marker.ID>?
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

            Path { path in
                for (index, marker) in markers.enumerated()
                where shiftsOf?.contains(marker.id) ?? true && DxOMapping.harmonyWeight(color: marker.color, share: 1) > 0 {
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
