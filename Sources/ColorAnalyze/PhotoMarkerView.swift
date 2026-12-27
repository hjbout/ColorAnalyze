import AppKit
import ColorCore
import SwiftUI

/// The photo with draggable markers. Double-click adds a marker. With a graded version
/// loaded, shows before / after / split; hovering or selecting a marker dims everything
/// outside the region of that color. The photo can be zoomed (pinch, ⌘-scroll, buttons, menu)
/// and moved (scroll or drag) so markers can be placed precisely.
struct PhotoMarkerView: View {
    @Environment(AnalysisModel.self) private var model

    var body: some View {
        GeometryReader { geo in
            if let image = model.image {
                // With the preview below the original, each of the two photos gets half of the pane and the same view of the photo.
                let stacked = model.isStackedPreview
                let gap: CGFloat = 8
                let imageSize = CGSize(width: image.display.width, height: image.display.height)
                // Two photos: beside each other when that makes them larger (a portrait photo), else below.
                let belowPane = CGSize(width: geo.size.width, height: max(1, (geo.size.height - gap) / 2))
                let besidePane = CGSize(width: max(1, (geo.size.width - gap) / 2), height: geo.size.height)
                let beside = stacked && fittedRect(imageSize, in: besidePane).width * fittedRect(imageSize, in: besidePane).height
                    > fittedRect(imageSize, in: belowPane).width * fittedRect(imageSize, in: belowPane).height
                let pane = stacked ? (beside ? besidePane : belowPane) : geo.size
                let twoPhotos = beside ? AnyLayout(HStackLayout(spacing: gap)) : AnyLayout(VStackLayout(spacing: gap))
                let fit = fittedRect(imageSize, in: pane)
                let viewport = model.viewport.clamped(photoFit: fit.size, pane: pane)
                let rect = viewport.photoRect(photoFit: fit.size, pane: pane)
                let visible = rect.intersection(CGRect(origin: .zero, size: pane))
                let zoomed = viewport.isZoomed
                let previewActive = model.showPreview && model.previewImage != nil && model.afterImage == nil
                twoPhotos {
                ZStack(alignment: .topLeading) {
                    photo(image: image, size: rect.size, pixelScale: rect.width / imageSize.width,
                          fit: fit.size, pane: pane)
                        .position(x: rect.midX, y: rect.midY)

                    comparisonTags(visible: visible, previewActive: previewActive, stacked: stacked)

                    if (model.afterImage != nil && model.compareMode == .split) || (previewActive && model.previewLayout == .split) {
                        splitDivider(in: rect, visible: visible)
                    }

                    ForEach(Array(model.markers.enumerated()), id: \.element.id) { index, marker in
                        MarkerBadge(number: index + 1, color: model.displayColor(for: marker),
                                    diameter: zoomed ? 20 : 26, isSelected: marker.id == model.selectedMarkerID,
                                    isAccent: marker.isAccent)
                            .position(x: rect.minX + marker.location.x * rect.width,
                                      y: rect.minY + marker.location.y * rect.height)
                            // No .onHover here: with it, marker and divider drags stop working.
                            // The region shows while the marker is held instead.
                            .gesture(dragGesture(for: marker, in: rect))
                            .contextMenu {
                                ReferenceMatchMenu(markerID: marker.id)
                                AnchorHarmonyButton(marker: marker)
                                Button(model.isProtected(marker) ? "Unprotect Color \(index + 1)" : "Protect Color \(index + 1) (keep its hue)") { model.toggleProtected(marker.id) }
                                Button("Remove Marker \(index + 1)") { model.removeMarker(marker.id) }
                            }
                            .help("Drag to sample another part of the photo")
                    }

                    sampleAid(rect: rect)
                    if let spot = model.balance.greySpot {
                        GreySpot()
                            .position(x: rect.minX + spot.x * rect.width, y: rect.minY + spot.y * rect.height)
                    }
                    if model.isPickingGrey { greyPicker(rect: rect) }
                }
                .coordinateSpace(.named("photoPane"))
                .frame(width: pane.width, height: pane.height)
                // A click anywhere on the pane that is not a marker (also beside the photo) lets go of the selection.
                .contentShape(Rectangle())
                .onTapGesture { model.selectedMarkerID = nil }
                .clipped()
                .overlay(alignment: .bottom) { captions }
                .overlay(alignment: .bottomTrailing) { zoomHUD }

                if stacked, let preview = model.previewImage {
                    previewPane(preview, rect: rect, imageSize: imageSize, fit: fit.size, pane: pane)
                }
                }
                .frame(width: geo.size.width, height: geo.size.height)
                .overlay(alignment: .bottomLeading) { if previewActive { layoutSwitch } }
                .background(PaneEventCatcher(
                    // The lower photo shows the same view as the upper one: a pointer there counts as at the same place above.
                    onScroll: { scroll, location in
                        handleScroll(scroll, at: upperLocation(location, pane: pane, gap: gap, stacked: stacked, beside: beside), fit: fit.size, pane: pane)
                    },
                    onMagnify: { magnification, location in
                        handleMagnify(magnification, at: upperLocation(location, pane: pane, gap: gap, stacked: stacked, beside: beside), fit: fit.size, pane: pane)
                    },
                    onArrow: { dx, dy in
                        let moved = model.nudgeSelectedMarker(dx: dx, dy: dy)
                        if moved { revealSelectedMarker(fit: fit.size, pane: pane) }
                        return moved
                    },
                    onEscape: { isEditingText in
                        if model.isPickingGrey { model.isPickingGrey = false; return true }
                        guard !isEditingText, model.selectedMarkerID != nil else { return false }
                        model.selectedMarkerID = nil
                        return true
                    },
                    onPress: { down in
                        // Mouse down shows the original too, but only in the full layout.
                        model.holdsOriginalMouse = down && model.showPreview && model.previewLayout == .full
                    },
                    onHover: { location in
                        // The color under the pointer shows as a small cross on the wheel.
                        guard let location else { model.hoverPhoto(at: nil); return }
                        let p = upperLocation(location, pane: pane, gap: gap, stacked: stacked, beside: beside)
                        guard visible.contains(p) else { model.hoverPhoto(at: nil); return }
                        model.hoverPhoto(at: CGPoint(x: (p.x - rect.minX) / rect.width, y: (p.y - rect.minY) / rect.height))
                    }
                ))
                .onDisappear { model.hoverPhoto(at: nil) }
                .onAppear {
                    HoldOriginalMonitor.shared.start(model)
                    keepViewportValid(image: image, fit: fit.size, pane: pane)
                }
                .onChange(of: beside, initial: true) { model.previewBeside = beside }
                .onChange(of: pane) { keepViewportValid(image: image, fit: fit.size, pane: pane) }
                .onChange(of: model.viewport) { keepViewportValid(image: image, fit: fit.size, pane: pane) }
                .onChange(of: model.previewSettings) { model.refreshPreview() }
                // Picking a marker in the list or on the wheel, or adding one, brings it into view when zoomed in.
                .onChange(of: model.selectedMarkerID) { revealSelectedMarker(fit: fit.size, pane: pane) }
            } else {
                emptyState.frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .padding(12)
        .background(Color(nsColor: .underPageBackgroundColor))
    }

    // MARK: Photo layers

    private func photo(image: LoadedImage, size: CGSize, pixelScale: CGFloat, fit: CGSize, pane: CGSize) -> some View {
        // Beyond ~1.5 screen points per image pixel show the pixels themselves, like an editor at high zoom.
        let interpolation: Image.Interpolation = pixelScale > 1.5 ? .none : .high
        return ZStack {
            Image(decorative: image.display, scale: 1)
                .resizable()
                .interpolation(interpolation)
            if let after = model.afterImage, model.compareMode != .before {
                Image(decorative: after.display, scale: 1)
                    .resizable()
                    .interpolation(interpolation)
                    .clipShape(RightPart(fraction: model.compareMode == .split ? model.splitPosition : 0))
            } else if model.afterImage == nil, model.showPreview, model.previewLayout != .stacked, let preview = model.previewImage {
                // Full: the preview alone, until D is held.
                if model.previewLayout == .split || !model.isShowingOriginal {
                    Image(decorative: preview, scale: 1)
                        .resizable()
                        .interpolation(interpolation)
                        .clipShape(RightPart(fraction: model.previewLayout == .split ? model.splitPosition : 0))
                }
            }
            if let saliency = model.saliencyOverlay {
                Image(decorative: saliency, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .allowsHitTesting(false)
            }
            if model.showForeground, let foreground = model.foregroundOverlay {
                Image(decorative: foreground, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .allowsHitTesting(false)
            }
            if let overlay = model.regionOverlay {
                Image(decorative: overlay, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .allowsHitTesting(false)
            }
            if let advice = model.shownMaskAdvice {
                MaskGuide(kind: advice.kind)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: size.width, height: size.height)
        .onTapGesture(count: 2) { location in
            model.addMarker(at: CGPoint(x: location.x / size.width, y: location.y / size.height))
        }
        .onTapGesture { model.selectedMarkerID = nil }
        .gesture(panGesture(fit: fit, pane: pane))
    }

    /// "Before" / "After" labels in the corners of the visible part of the photo.
    @ViewBuilder
    private func comparisonTags(visible: CGRect, previewActive: Bool, stacked: Bool) -> some View {
        if (model.afterImage != nil || previewActive), !visible.isNull, visible.width > 0, visible.height > 0 {
            Color.clear
                .frame(width: visible.width, height: visible.height)
                .overlay(alignment: .topLeading) {
                    if previewActive && model.previewLayout == .full {
                        tag(model.isShowingOriginal ? model.originalLabel : "Preview (hold D for the original)")
                    } else {
                        tag(previewActive ? model.originalLabel : model.compareMode == .after ? "After" : "Before")
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if previewActive { if model.previewLayout == .split { tag("Preview") } } else if model.compareMode == .split { tag("After") }
                }
                .position(x: visible.midX, y: visible.midY)
                .allowsHitTesting(false)
        }
    }

    /// Switch between the preview right of a divider, below the original and alone in the pane: three icons in a small capsule in the lower left corner of the photo pane.
    private var layoutSwitch: some View {
        HStack(spacing: 2) {
            ForEach(AnalysisModel.PreviewLayout.allCases) { layout in
                let selected = model.previewLayout == layout
                Button {
                    model.previewLayout = layout
                } label: {
                    LayoutIcon(layout: layout, beside: model.previewBeside)
                        .frame(width: 30, height: 22)
                        .foregroundStyle(selected ? Color.white : Color.primary)
                        .background(selected ? Color.accentColor : Color.clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(layout.helpText(beside: model.previewBeside))
                .accessibilityLabel(layout.helpText(beside: model.previewBeside))
            }
        }
        .padding(3)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.primary.opacity(0.12)))
        .shadow(color: .black.opacity(0.2), radius: 2, y: 1)
        .padding(10)
    }

    /// The preview under the original: the same part of the photo at the same zoom, with its own label. Dragging it moves both.
    private func previewPane(_ preview: CGImage, rect: CGRect, imageSize: CGSize, fit: CGSize, pane: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            Image(decorative: preview, scale: 1)
                .resizable()
                .interpolation(rect.width / imageSize.width > 1.5 ? .none : .high)
                .frame(width: rect.width, height: rect.height)
                .position(x: rect.midX, y: rect.midY)
            if let visible = Optional(rect.intersection(CGRect(origin: .zero, size: pane))), !visible.isNull, visible.width > 0 {
                Color.clear
                    .frame(width: visible.width, height: visible.height)
                    .overlay(alignment: .topLeading) { tag("Preview") }
                    .position(x: visible.midX, y: visible.midY)
                    .allowsHitTesting(false)
            }
            if model.isPickingGrey { greyPicker(rect: rect) }
        }
        .coordinateSpace(.named("photoPane"))
        .frame(width: pane.width, height: pane.height)
        .contentShape(Rectangle())
        .gesture(panGesture(fit: fit, pane: pane))
        .clipped()
    }

    /// A pointer in the lower photo, as a place in the upper one.
    private func upperLocation(_ location: CGPoint, pane: CGSize, gap: CGFloat, stacked: Bool, beside: Bool) -> CGPoint {
        guard stacked else { return location }
        if beside {
            guard location.x > pane.width + gap / 2 else { return location }
            return CGPoint(x: location.x - pane.width - gap, y: location.y)
        }
        guard location.y > pane.height + gap / 2 else { return location }
        return CGPoint(x: location.x, y: location.y - pane.height - gap)
    }

    /// Lies over the photo and its markers while the white balance eyedropper is on: the next click picks the grey.
    private func greyPicker(rect: CGRect) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .frame(width: rect.width, height: rect.height)
            .onTapGesture { location in
                model.pickGrey(at: CGPoint(x: location.x / rect.width, y: location.y / rect.height))
            }
            .onContinuousHover { phase in
                switch phase {
                case .active: NSCursor.crosshair.set()
                case .ended: NSCursor.arrow.set()
                }
            }
            .onDisappear { NSCursor.arrow.set() }
            .position(x: rect.midX, y: rect.midY)
            .accessibilityLabel("Click something that should be grey")
    }

    private func tag(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(.regularMaterial, in: Capsule())
            .padding(8)
            .allowsHitTesting(false)
    }

    private func splitDivider(in rect: CGRect, visible: CGRect) -> some View {
        ZStack {
            Rectangle()
                .fill(.white)
                .frame(width: 2, height: visible.height)
                .shadow(color: .black.opacity(0.5), radius: 2)
            Circle()
                .fill(.white)
                .frame(width: 28, height: 28)
                .overlay {
                    Image(systemName: "arrow.left.and.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.black.opacity(0.7))
                }
                .shadow(color: .black.opacity(0.5), radius: 3)
        }
        .frame(width: 44, height: max(visible.height, 1))
        .contentShape(Rectangle())
        .position(x: rect.minX + model.splitPosition * rect.width, y: visible.midY)
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named("photoPane"))
                .onChanged { value in
                    model.splitPosition = min(0.98, max(0.02, (value.location.x - rect.minX) / rect.width))
                }
        )
        .help("Drag to compare before and after")
    }

    /// For the selected marker, when zoomed in: the area its color is averaged over, with ticks and a dot
    /// at the exact spot, so it can be placed precisely under a marker badge.
    @ViewBuilder
    private func sampleAid(rect: CGRect) -> some View {
        if let id = model.selectedMarkerID, let marker = model.markers.first(where: { $0.id == id }) {
            let r = marker.sampleRadius * min(rect.width, rect.height)
            if r >= 4 {
                ZStack {
                    Circle()
                        .strokeBorder(.black.opacity(0.55), lineWidth: 3.5)
                        .frame(width: 2 * r, height: 2 * r)
                    Circle()
                        .strokeBorder(.white, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        .frame(width: 2 * r, height: 2 * r)
                    ForEach([0.0, 90, 180, 270], id: \.self) { angle in
                        Capsule()
                            .fill(.white)
                            .frame(width: 2, height: 9)
                            .shadow(color: .black.opacity(0.8), radius: 1)
                            .offset(y: -(r + 9))
                            .rotationEffect(.degrees(angle))
                    }
                    Circle()
                        .fill(.white)
                        .frame(width: 6, height: 6)
                        .overlay(Circle().strokeBorder(.black, lineWidth: 1))
                }
                .frame(width: 2 * r + 40, height: 2 * r + 40)
                .position(x: rect.minX + marker.location.x * rect.width,
                          y: rect.minY + marker.location.y * rect.height)
                .allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder
    private var captions: some View {
        VStack(spacing: 6) {
            if model.isPickingGrey {
                Label("Click something that should be grey · Esc to stop", systemImage: "eyedropper")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.regularMaterial, in: Capsule())
            } else if model.isBalanced {
                Label("White balance on: \(model.balance.adjustment.summary)", systemImage: "eyedropper")
                    .font(.caption)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.regularMaterial, in: Capsule())
            }
            if let notice = model.notice {
                Label(notice, systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.regularMaterial, in: Capsule())
            }
            if model.afterAspectMismatch {
                Label("The graded version has a different aspect ratio — markers may not line up.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.regularMaterial, in: Capsule())
            }
            if model.showSaliency, model.saliencyOverlay != nil {
                Label("Subject map — the darker the area, the less it counts", systemImage: "viewfinder")
                    .font(.caption)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.regularMaterial, in: Capsule())
            }
            if model.showForeground, model.foregroundMaskChecked {
                Label(model.foregroundOverlay != nil
                      ? "Foreground — what the separation check takes as the subject"
                      : "No foreground found — the separation check uses where a viewer looks (Subject Map, M)",
                      systemImage: "person.crop.rectangle")
                    .font(.caption)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.regularMaterial, in: Capsule())
            }
            if let id = model.regionMarkerID, let coverage = model.regionCoverage {
                Text(String(format: "Region of color %d · %.1f%% of the photo", model.number(of: id), coverage * 100)
                     + (model.regionWeightedShare.map { String(format: " · %.1f%% weighted", $0 * 100) } ?? ""))
                    .font(.caption)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.regularMaterial, in: Capsule())
            }
        }
        .padding(8)
        .allowsHitTesting(false)
    }

    /// Zoom level and a way back to the whole photo, shown while zoomed in.
    @ViewBuilder
    private var zoomHUD: some View {
        if model.viewport.isZoomed {
            HStack(spacing: 8) {
                Text(model.zoomLabel)
                    .font(.caption.monospacedDigit().weight(.semibold))
                Button("Fit") { model.fitPhoto() }
                    .buttonStyle(.borderless)
                    .font(.caption)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(.regularMaterial, in: Capsule())
            .padding(8)
            .help("Scroll or drag to move the photo · ⌘-scroll or pinch to zoom · ⌘0 shows the whole photo")
        }
    }

    // MARK: Interaction

    private func dragGesture(for marker: Marker, in rect: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if model.dragStart == nil {
                    model.dragStart = marker.location
                    model.beginMarkerMove(marker.id)
                    model.selectedMarkerID = marker.id
                }
                model.pressedMarkerID = marker.id
                guard let start = model.dragStart, value.translation != .zero else { return }
                model.moveMarker(marker.id, to: CGPoint(x: start.x + value.translation.width / rect.width,
                                                        y: start.y + value.translation.height / rect.height))
            }
            .onEnded { _ in
                model.dragStart = nil
                model.pressedMarkerID = nil
                model.endMarkerMove()
            }
    }

    /// Dragging the photo itself moves it while zoomed in.
    private func panGesture(fit: CGSize, pane: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named("photoPane"))
            .onChanged { value in
                guard model.viewport.isZoomed else { return }
                if model.panStart == nil { model.panStart = model.viewport.pan }
                guard let start = model.panStart else { return }
                model.viewport.pan = CGSize(width: start.width + value.translation.width,
                                            height: start.height + value.translation.height)
                model.viewport = model.viewport.clamped(photoFit: fit, pane: pane)
            }
            .onEnded { _ in model.panStart = nil }
    }

    /// ⌘- or ⌥-scroll zooms around the pointer; plain scrolling moves the photo while zoomed in.
    private func handleScroll(_ scroll: PaneEventCatcher.Scroll, at location: CGPoint, fit: CGSize, pane: CGSize) -> Bool {
        guard model.image != nil else { return false }
        if scroll.modifiers.contains(.command) || scroll.modifiers.contains(.option) {
            let factor = exp(scroll.delta.height * (scroll.precise ? 0.01 : 0.08))
            model.viewport.zoom(by: factor, anchor: anchorOffset(location, pane: pane))
        } else if model.viewport.isZoomed {
            let unit: CGFloat = scroll.precise ? 1 : 10
            model.viewport.pan.width += scroll.delta.width * unit
            model.viewport.pan.height += scroll.delta.height * unit
        } else {
            return false
        }
        model.viewport = model.viewport.clamped(photoFit: fit, pane: pane)
        return true
    }

    /// Pinch on the trackpad zooms around the pointer.
    private func handleMagnify(_ magnification: CGFloat, at location: CGPoint, fit: CGSize, pane: CGSize) -> Bool {
        guard model.image != nil else { return false }
        model.viewport.zoom(by: max(0.2, 1 + magnification), anchor: anchorOffset(location, pane: pane))
        model.viewport = model.viewport.clamped(photoFit: fit, pane: pane)
        return true
    }

    private func anchorOffset(_ location: CGPoint, pane: CGSize) -> CGPoint {
        CGPoint(x: location.x - pane.width / 2, y: location.y - pane.height / 2)
    }

    /// Moves the zoomed photo just far enough that the selected marker is inside the pane, with a margin.
    private func revealSelectedMarker(fit: CGSize, pane: CGSize) {
        guard model.viewport.isZoomed, let id = model.selectedMarkerID,
              let marker = model.markers.first(where: { $0.id == id }) else { return }
        var viewport = model.viewport.clamped(photoFit: fit, pane: pane)
        let rect = viewport.photoRect(photoFit: fit, pane: pane)
        let margin: CGFloat = 32
        let x = rect.minX + marker.location.x * rect.width
        let y = rect.minY + marker.location.y * rect.height
        var pan = viewport.pan
        if x < margin { pan.width += margin - x } else if x > pane.width - margin { pan.width -= x - (pane.width - margin) }
        if y < margin { pan.height += margin - y } else if y > pane.height - margin { pan.height -= y - (pane.height - margin) }
        guard pan != viewport.pan else { return }
        viewport.pan = pan
        model.viewport = viewport.clamped(photoFit: fit, pane: pane)
    }

    /// Keeps the stored viewport inside the pane after a resize or a zoom from outside (toolbar, menu).
    private func keepViewportValid(image: LoadedImage, fit: CGSize, pane: CGSize) {
        let valid = model.viewport.clamped(photoFit: fit, pane: pane)
        if valid != model.viewport { model.viewport = valid }
        model.actualPixelsZoom = PhotoViewport.actualPixelsZoom(imagePixels: CGFloat(image.display.width),
                                                                photoFitWidth: fit.width)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("Drop a photo here, paste one (⌘V) or press ⌘O")
                .font(.title3)
                .foregroundStyle(.secondary)
            Button("Open Photo…") { model.presentOpenPanel() }
            if !model.recentPhotos.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Recents").font(.caption).foregroundStyle(.secondary)
                    ForEach(model.recentPhotos, id: \.path) { url in
                        Button(url.lastPathComponent) { model.open(url) }
                            .buttonStyle(.link)
                            .lineLimit(1)
                            .help(url.path)
                    }
                }
                .padding(.top, 8)
            }
        }
    }

    private func fittedRect(_ imageSize: CGSize, in bounds: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let scale = min(bounds.width / imageSize.width, bounds.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2,
                      width: size.width, height: size.height)
    }
}

/// Everything to the right of `fraction` (0...1) of the width.
private struct RightPart: Shape {
    var fraction: Double

    var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.width * fraction, y: 0, width: rect.width * (1 - fraction), height: rect.height))
    }
}

extension AnalysisModel.PreviewLayout {
    func helpText(beside: Bool) -> String {
        switch self {
        case .split: "Preview right of a divider you can drag"
        case .stacked: beside ? "Preview in a second photo beside the original" : "Preview in a second photo below the original"
        case .full: "Preview in the whole pane; hold D to see the original"
        }
    }
}

/// The icons of the three preview layouts, drawn so the middle one turns with the arrangement it has at that moment.
private struct LayoutIcon: View {
    let layout: AnalysisModel.PreviewLayout
    let beside: Bool

    var body: some View {
        Canvas { context, size in
            let w: CGFloat = 16, h: CGFloat = 11
            let box = CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
            let ink = GraphicsContext.Shading.foreground
            let line: CGFloat = 1.4
            func outline(_ r: CGRect) { context.stroke(Path(roundedRect: r, cornerRadius: 1.5), with: ink, lineWidth: line) }
            switch layout {
            case .split:
                outline(box)
                context.fill(Path(CGRect(x: box.midX + 1, y: box.minY + 1.5, width: box.width / 2 - 2.5, height: box.height - 3)), with: ink)
                context.fill(Path(CGRect(x: box.midX - 0.75, y: box.minY - 1.5, width: 1.5, height: box.height + 3)), with: ink)
                context.fill(Path(ellipseIn: CGRect(x: box.midX - 2, y: box.midY - 2, width: 4, height: 4)), with: ink)
            case .stacked:
                let gap: CGFloat = 2
                if beside {
                    let half = (w - gap) / 2
                    outline(CGRect(x: box.minX, y: box.minY, width: half, height: h))
                    context.fill(Path(roundedRect: CGRect(x: box.minX + half + gap, y: box.minY, width: half, height: h), cornerRadius: 1.5), with: ink)
                } else {
                    let half = (h - gap) / 2
                    outline(CGRect(x: box.minX, y: box.minY, width: w, height: half))
                    context.fill(Path(roundedRect: CGRect(x: box.minX, y: box.minY + half + gap, width: w, height: half), cornerRadius: 1.5), with: ink)
                }
            case .full:
                context.fill(Path(roundedRect: box, cornerRadius: 1.5), with: ink)
            }
        }
    }
}

/// Where the grey for the white balance was picked.
private struct GreySpot: View {
    var body: some View {
        Image(systemName: "eyedropper")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(.black)
            .frame(width: 18, height: 18)
            .background(Circle().fill(.white.opacity(0.85)))
            .overlay(Circle().stroke(.black.opacity(0.6), lineWidth: 1))
            .allowsHitTesting(false)
            .accessibilityLabel("Grey picked for the white balance")
    }
}

/// Holding D shows the original in the full preview layout, as in PhotoLab. A monitor takes the key, as it must see the release too.
@MainActor private final class HoldOriginalMonitor {
    static let shared = HoldOriginalMonitor()
    private var monitors: [Any] = []

    func start(_ model: AnalysisModel) {
        guard monitors.isEmpty else { return }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp], handler: { event in
            let used = MainActor.assumeIsolated { Self.handle(event, model) }
            return used ? nil : event
        }) { monitors.append(monitor) }
        // A release that happens elsewhere must not leave the original showing.
        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { model.holdsOriginalKey = false; model.holdsOriginalMouse = false }
        }
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { model.holdsOriginalKey = false; model.holdsOriginalMouse = false }
        }
    }

    private static func handle(_ event: NSEvent, _ model: AnalysisModel) -> Bool {
        guard event.keyCode == 2 else { return false }   // D
        if event.type == .keyUp {
            let wasHeld = model.holdsOriginalKey
            model.holdsOriginalKey = false
            return wasHeld
        }
        guard event.window != nil, event.window === NSApp.keyWindow,
              !(event.window?.firstResponder is NSText),
              event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
              model.showPreview, model.previewLayout == .full else { return false }
        model.holdsOriginalKey = true
        return true
    }
}

/// Where to put the suggested PhotoLab mask over the photo: a graduated filter as a wash over the side it works on and its
/// three lines (full, middle, gone), or the circle of a Control Point.
private struct MaskGuide: View {
    let kind: LocalMaskAdvice.Kind

    var body: some View {
        Canvas { context, size in
            func point(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * size.width, y: p.y * size.height) }
            func stroke(_ path: Path, width: CGFloat, dash: [CGFloat] = []) {
                context.stroke(path, with: .color(.black.opacity(0.55)), style: StrokeStyle(lineWidth: width + 2, dash: dash))
                context.stroke(path, with: .color(.white), style: StrokeStyle(lineWidth: width, dash: dash))
            }
            switch kind {
            case let .gradient(start, end):
                let s = point(start), e = point(end)
                let dx = e.x - s.x, dy = e.y - s.y, length = max(0.001, hypot(dx, dy))
                // Long enough to cross the whole photo in any direction; the canvas clips it.
                let reach = hypot(size.width, size.height)
                let across = CGPoint(x: -dy / length * reach, y: dx / length * reach)
                func line(through p: CGPoint) -> Path {
                    Path { $0.move(to: CGPoint(x: p.x - across.x, y: p.y - across.y)); $0.addLine(to: CGPoint(x: p.x + across.x, y: p.y + across.y)) }
                }
                // The wash shows which side the filter works on: the shading keeps its end colors beyond both lines.
                context.fill(Path(CGRect(origin: .zero, size: size)),
                             with: .linearGradient(Gradient(colors: [.yellow.opacity(0.28), .yellow.opacity(0)]),
                                                   startPoint: s, endPoint: e))
                stroke(line(through: s), width: 2.5)
                stroke(line(through: CGPoint(x: (s.x + e.x) / 2, y: (s.y + e.y) / 2)), width: 1.5, dash: [6, 4])
                stroke(line(through: e), width: 1.5)
                // Each label sits on the outer side of its line, so they stay apart however narrow the transition is.
                let normal = CGVector(dx: dx / length, dy: dy / length)
                label("100%", on: s, along: across, toward: CGVector(dx: -normal.dx, dy: -normal.dy), in: size, context: context)
                label("0%", on: e, along: across, toward: normal, in: size, context: context)
            case let .controlPoint(center, radius):
                let c = point(center), r = radius * max(size.width, size.height)
                stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), width: 2)
                stroke(Path(ellipseIn: CGRect(x: c.x - r * 0.6, y: c.y - r * 0.6, width: 1.2 * r, height: 1.2 * r)), width: 1, dash: [5, 4])
                context.fill(Path(ellipseIn: CGRect(x: c.x - 5, y: c.y - 5, width: 10, height: 10)), with: .color(.black.opacity(0.55)))
                context.fill(Path(ellipseIn: CGRect(x: c.x - 4, y: c.y - 4, width: 8, height: 8)), with: .color(.white))
            case .wholePhoto, .subject, .background:
                break
            }
        }
    }
    /// A tag beside the line through `p`, near the right (or lower) end of the part of the line inside the photo.
    private func label(_ string: String, on p: CGPoint, along: CGPoint, toward side: CGVector, in size: CGSize,
                       context: GraphicsContext) {
        let reach = max(0.001, hypot(along.x, along.y))
        var ux = along.x / reach, uy = along.y / reach
        if ux < -0.001 || (abs(ux) <= 0.001 && uy < 0) { ux = -ux; uy = -uy }
        // The stretch of p + t·u that lies inside the photo.
        var low = -CGFloat.infinity, high = CGFloat.infinity
        for (origin, direction, limit) in [(p.x, ux, size.width), (p.y, uy, size.height)] where abs(direction) > 0.001 {
            let a = -origin / direction, b = (limit - origin) / direction
            low = max(low, min(a, b))
            high = min(high, max(a, b))
        }
        guard low <= high else { return }
        let t = low + (high - low) * 0.86
        let text = context.resolve(Text(string).font(.caption.weight(.semibold)).foregroundStyle(.white))
        let measured = text.measure(in: size)
        let box = CGSize(width: measured.width + 10, height: measured.height + 4)
        // Far enough from the line that the box clears it at any angle.
        let offset = abs(side.dx) * box.width / 2 + abs(side.dy) * box.height / 2 + 4
        // A line along the photo's edge has no room outside it: keep the tag inside the photo.
        let x = min(max(p.x + t * ux + side.dx * offset, box.width / 2), size.width - box.width / 2)
        let y = min(max(p.y + t * uy + side.dy * offset, box.height / 2), size.height - box.height / 2)
        let frame = CGRect(x: x - box.width / 2, y: y - box.height / 2, width: box.width, height: box.height)
        context.fill(Path(roundedRect: frame, cornerRadius: 4), with: .color(.black.opacity(0.65)))
        context.draw(text, at: CGPoint(x: x, y: y))
    }
}
