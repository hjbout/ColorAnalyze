import AppKit
import ColorCore
import Observation
import UniformTypeIdentifiers

@MainActor
extension AnalysisModel {
    // MARK: Session

    func makeSession() -> Session? {
        guard let image else { return nil }
        return Session(
            photo: image.url.lastPathComponent,
            graded: afterImage?.url.path,
            colorCount: colorCount,
            weighting: weighting == .off ? nil : weighting.rawValue,
            markers: markers.map { .init(x: $0.location.x, y: $0.location.y, hex: $0.color.hex, isProtected: $0.protection, targetHue: $0.targetHue, referenceIndex: $0.referenceIndex, sampleRadius: $0.customSampleRadius, isAccent: $0.isAccent ? true : nil, targetSpoke: $0.targetSpoke, targetSaturation: $0.targetSaturation) },
            harmony: harmonyChoice?.rawValue,
            harmonyRotation: harmonyRotationOverride,
            hueSpace: hueSpace == .rgb ? nil : hueSpace.rawValue,
            compareMode: afterImage == nil ? nil : compareMode.rawValue,
            splitPosition: afterImage == nil ? nil : splitPosition,
            intention: intention,
            reference: referencePhoto?.url.path,
            variants: variants.isEmpty ? nil : variants.map(\.session),
            accents: accentCount == 0 ? nil : accentCount,
            selection: colorSelection.rawValue,
            style: gradingStyle.rawValue,
            amount: gradingAmount,
            target: gradingTarget.rawValue,
            protectSkin: protectSkin,
            harmonySector: harmonySector,
            steerByIntention: steerByIntention,
            temperature: isBalanced ? balance.adjustment.temperature : nil,
            tint: isBalanced ? balance.adjustment.tint : nil,
            greyX: (balance.greySpot?.x).map(Double.init),
            greyY: (balance.greySpot?.y).map(Double.init)
        )
    }

    /// Takes over the grading choices of a session. What an older session does not have stays as it is.
    private func restoreGradingChoices(_ session: Session) {
        let before = carriedChoices
        if let style = session.style.flatMap(GradingStyle.init(rawValue:)) { gradingStyle = style }
        if let amount = session.amount { gradingAmount = min(3, max(0, amount)) }
        if let target = session.target.flatMap(GradingTarget.init(rawValue:)) { gradingTarget = target }
        if let protect = session.protectSkin { protectSkin = protect }
        if let sector = session.harmonySector { harmonySector = min(30, max(0, sector)) }
        if let steer = session.steerByIntention { steerByIntention = steer }
        choicesBeforeSession = (before, carriedChoices)
    }

    /// The choices that stay when another photo is opened.
    private var carriedChoices: CarriedChoices {
        CarriedChoices(target: gradingTarget, protectSkin: protectSkin, harmonySector: harmonySector, steerByIntention: steerByIntention)
    }

    /// A session's choices are for its own photo: puts back the ones from before it, except what was changed since.
    func leaveSessionChoices() {
        guard let (before, restored) = choicesBeforeSession else { return }
        choicesBeforeSession = nil
        withoutRemembering {
            if gradingTarget == restored.target { gradingTarget = before.target }
            if protectSkin == restored.protectSkin { protectSkin = before.protectSkin }
            if harmonySector == restored.harmonySector { harmonySector = before.harmonySector }
            if steerByIntention == restored.steerByIntention { steerByIntention = before.steerByIntention }
        }
    }

    /// Writes the session as JSON next to the photo.
    func saveSession() {
        guard let url = image?.fileURL, let session = makeSession() else {
            if image != nil { showNotice("A pasted photo has no file, so there is no session to save") }
            return
        }
        let sidecar = Session.sidecarURL(for: url)
        do {
            try session.write(to: sidecar)
            isDirty = false
            showNotice("Saved session as \(sidecar.lastPathComponent)")
        } catch {
            report("Cannot Save Session", "Could not save the session next to the photo: \(error.localizedDescription)")
        }
    }

    func savedSession(for photo: URL) -> Session? {
        let sidecar = Session.sidecarURL(for: photo)
        guard FileManager.default.fileExists(atPath: sidecar.path) else { return nil }
        do {
            return try Session.read(from: sidecar)
        } catch {
            report("Cannot Restore Session", "Could not restore the saved session (\(error.localizedDescription)). The photo was analyzed again.")
            return nil
        }
    }

    /// Re-creates markers from a saved session. Colors are sampled from the photo again.
    func restore(_ session: Session, photo: URL, graded override: URL?) async {
        let opened = image?.id   // another photo can be opened while this one is still being restored
        suppressRemembering += 1
        defer { suppressRemembering -= 1 }
        isRestoring = true
        colorCount = min(12, max(3, session.colorCount))
        accentCount = min(3, max(0, session.accents ?? 0))
        colorSelection = session.selection.flatMap(ColorSelection.init(rawValue:)) ?? .area
        weighting = session.weighting.flatMap(Weighting.init(rawValue:)) ?? .off
        isRestoring = false
        await prepareWeights()
        guard image?.id == opened else { return }
        // Before the markers, which take their colors from the photo under this white balance.
        balance = BalanceState(adjustment: WhiteBalanceAdjustment(temperature: session.temperature ?? 0, tint: session.tint ?? 0))
        if isBalanced, let x = session.greyX, let y = session.greyY, (0...1).contains(x), (0...1).contains(y) {
            balance.greySpot = CGPoint(x: x, y: y)
        }
        await applyBalance()
        guard image?.id == opened else { return }
        hueSpace = session.hueSpace.flatMap(HueSpace.init(rawValue:)) ?? .rgb
        intention = session.intention ?? ""
        variants = (session.variants ?? []).compactMap(GradeVariant.init(session:))
        harmonyChoice = session.harmony.flatMap(HarmonyKind.init(rawValue:))
        harmonyRotationOverride = session.harmonyRotation
        restoreGradingChoices(session)
        markers = session.markers.map { saved in
            let location = CGPoint(x: min(1, max(0, saved.x)), y: min(1, max(0, saved.y)))
            let radius = saved.sampleRadius.map {
                min(Self.sampleRadiusRange.upperBound, max(Self.sampleRadiusRange.lowerBound, $0))
            }
            var marker = Marker(location: location, color: sample(at: location, radius: radius ?? Self.defaultSampleRadius))
            marker.customSampleRadius = radius
            marker.protection = saved.isProtected
            marker.targetHue = saved.targetHue
            marker.targetSpoke = saved.targetSpoke
            marker.targetSaturation = saved.targetSaturation
            marker.referenceIndex = saved.referenceIndex
            marker.isAccent = saved.isAccent ?? false
            return marker
        }
        selectedMarkerID = nil
        hoveredMarkerID = nil
        pressedMarkerID = nil
        ignoreHoverUntil = Date().addingTimeInterval(0.6)
        updateShares()
        isAnalyzing = false
        refreshPreview()

        if let gradedURL = override ?? session.gradedURL(photoFolder: photo.deletingLastPathComponent()) {
            await loadGraded(gradedURL, for: opened, markDirty: false)
            guard image?.id == opened else { return }
            if afterImage != nil {
                compareMode = session.compareMode.flatMap(CompareMode.init(rawValue:)) ?? .split
                splitPosition = session.splitPosition ?? 0.5
            }
        }
        // The reference the photo was aimed at; one that is missing leaves the current reference alone.
        var missingReference: String?
        if let reference = session.reference {
            if let referenceURL = session.referenceURL(photoFolder: photo.deletingLastPathComponent()) {
                await openReference(referenceURL, keepChoices: true).value
                guard image?.id == opened else { return }
            } else {
                missingReference = URL(fileURLWithPath: reference).lastPathComponent
            }
        }
        isDirty = false
        showNotice(missingReference.map { "Restored the saved session; the reference photo \($0) was not found" }
                   ?? "Restored the saved session")
    }

    func showNotice(_ text: String) {
        notice = text
        Task {
            try? await Task.sleep(for: .seconds(5))
            if notice == text { notice = nil }
        }
    }

    // MARK: Report export

    func reportData() -> ReportData? {
        guard let image else { return nil }
        return ReportData(
            title: image.url.lastPathComponent,
            date: Date(),
            before: image.display,
            after: afterImage?.display,
            markers: markers,
            afterColors: markers.map { afterImage == nil ? nil : afterColor(for: $0) },
            harmony: harmony,
            harmonyIsAutoDetected: harmonyChoice == nil,
            afterHarmony: afterImage == nil ? nil : afterHarmony,
            weighting: isWeighted ? weighting.title : nil,
            whiteBalance: isBalanced ? balance.adjustment.summary : nil,
            hueSpace: hueSpace,
            showSkinTone: showSkinTone,
            seriesPalette: isSeriesReferenceShown ? seriesPalette : [],
            referenceTitle: referenceTitle,
            seriesInfos: markers.map { seriesInfo(for: $0) },
            seriesFit: seriesFit,
            afterSeriesFit: afterImage == nil ? nil : afterSeriesFit,
            intention: Intention.cleaned(intention)
        )
    }

    func exportReport(to url: URL) throws {
        guard let data = reportData() else { throw ReportError.noPhoto }
        guard let png = ReportRenderer.pngData(for: data) else { throw ReportError.renderFailed }
        try png.write(to: url, options: .atomic)
    }

    /// The color list with the context needed to interpret it (harmony, graded version).
    func colorExport() -> ColorExport? {
        guard let image else { return nil }
        let fit = harmony
        let records = markers.enumerated().map { index, marker in
            ColorRecord(number: index + 1, location: marker.location, color: marker.color, share: marker.share,
                        areaShare: isWeighted ? marker.areaShare : nil,
                        after: afterImage == nil ? nil : afterColor(for: marker), harmony: fit, targetHue: marker.manualTargetHue(harmony: fit))
        }
        return ColorExport(
            photo: image.url.lastPathComponent,
            graded: afterImage?.url.path,
            weighting: isWeighted ? weighting.rawValue : nil,
            intention: intention,
            harmony: fit.map { .init(fit: $0, autoDetected: harmonyChoice == nil, fitAfter: afterImage == nil ? nil : afterHarmony) },
            whiteBalance: whiteBalance.verdict == .unknown ? nil : .init(whiteBalance),
            separation: separation.flatMap { $0.verdict == .unknown ? nil : .init($0, after: afterImage == nil ? nil : afterSeparation) },
            contrasts: contrastProfile.map { ColorExport.Contrast.entries($0, after: afterImage == nil ? nil : afterContrastProfile,
                                                                          aims: contrastAims.mapValues(\.aim)) },
            steering: activeSteering.map { ColorExport.Steering($0) },
            tone: toneCheck.map { ColorExport.Tone($0, softTones: wantsSoftTones) },
            whiteBalanceAdjustment: .init(image.whiteBalance),
            colors: records
        )
    }

    func exportColors(to url: URL, format: ExportFormat) throws {
        guard let export = colorExport() else { throw ReportError.noPhoto }
        switch format {
        case .colorsCSV: try Data(export.csv().utf8).write(to: url, options: .atomic)
        case .colorsCSVExcel: try Data(export.csv(style: .europeanExcel).utf8).write(to: url, options: .atomic)
        case .colorsJSON: try export.json().write(to: url, options: .atomic)
        case .reportPNG: try exportReport(to: url)
        case .swatches:
            let swatches = markers.enumerated().map { ("\($0.offset + 1) – \($0.element.color.hex)", $0.element.color) }
            let group = (image?.url.deletingPathExtension().lastPathComponent ?? "Photo") + " – ColorAnalyze"
            try AdobeSwatchExchange.data(groupName: group, swatches: swatches).write(to: url, options: .atomic)
        case .palettePNG:
            guard let image, let png = ReportRenderer.pngData(for: PaletteData(
                title: image.url.lastPathComponent,
                subtitle: "\(markers.count) dominant colors · " + Date().formatted(date: .long, time: .shortened),
                entries: markers.enumerated().map { .init(number: $0.offset + 1, color: $0.element.color, share: $0.element.share) }
            )) else { throw ReportError.renderFailed }
            try png.write(to: url, options: .atomic)
        case .dxoPreset:
            guard let grading = colorGrading else { throw ReportError.noGrading }
            try Data(grading.preset.luaText().utf8).write(to: url, options: .atomic)
        }
    }

    /// Opens the "Export Graded Photo As…" dialog to choose the format and its settings, then the save panel.
    func requestGradedPhotoExport() {
        guard image != nil else { return }
        showGradedPhotoExportSheet = true
    }

    /// Applies the grading as the preview shows it (style, amounts, hand-set targets, protected colors) to the photo at its
    /// full resolution and saves it in the photo's color space, with its metadata.
    func presentGradedPhotoPanel(_ format: GradedPhotoExport.Format, options: GradedPhotoExport.Options) {
        guard let image else { return }
        guard let settings = renderSettings else { report("Cannot Export Photo", ReportError.noGrading.localizedDescription); return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [format.type]
        panel.nameFieldStringValue = image.url.deletingPathExtension().lastPathComponent + " – graded." + format.fileExtension
        panel.directoryURL = image.fileURL?.deletingLastPathComponent()
        panel.message = "Save the graded photo as \(format.article) \(format.isLossy ? "" : "16-bit ")\(format.displayName)"
            + (format.isLossy ? ", quality \(Int((options.quality * 100).rounded()))" : "")
            + ", in the color space of the original and with its metadata."
            + (previewAmount == 1 ? "" : " The preview amount ×\(previewAmount.formatted()) is applied.")
            + (isBalanced ? " So is your white balance (\(balance.adjustment.summary))." : "")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let source = image.url, data = image.data, graded = settings
        showNotice("Rendering \(url.lastPathComponent)…")
        Task {
            do {
                try await Task.detached(priority: .userInitiated) {
                    try GradedPhotoExport.write(photo: source, data: data, settings: graded, format: format, options: options, to: url)
                }.value
                showNotice("Exported \(url.lastPathComponent)")
            } catch {
                report("Cannot Export Photo", "Could not export the graded photo: \(error.localizedDescription)")
            }
        }
    }

    func presentExportPanel(_ format: ExportFormat) {
        guard let image else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [format.contentType]
        panel.nameFieldStringValue = image.url.deletingPathExtension().lastPathComponent + format.fileNameSuffix + "." + format.fileExtension
        panel.directoryURL = (format == .dxoPreset ? DxOLocations.colorGradingPresetsFolder() : nil)
            ?? image.fileURL?.deletingLastPathComponent()
        panel.message = format.panelMessage
            + (format == .dxoPreset && isBalanced ? " It cannot carry your white balance: set that in PhotoLab first." : "")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try exportColors(to: url, format: format)
            showNotice("Exported \(url.lastPathComponent)")
        } catch {
            report("Cannot Export", "Could not export \(format.shortName): \(error.localizedDescription)")
        }
    }
}
