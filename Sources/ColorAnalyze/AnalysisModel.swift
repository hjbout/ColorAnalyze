import AppKit
import ColorCore
import Observation
import UniformTypeIdentifiers

struct Marker: Identifiable, Equatable {
    let id = UUID()
    /// Normalized position in the photo, top-left origin.
    var location: CGPoint
    var color: SRGBColor
    /// Share of the photo closest to this color. With subject weighting on, pixels count by weight.
    var share: Double = 0
    /// Plain pixel share, without weighting.
    var areaShare: Double = 0
    /// Set by hand: true = leave this color as it is (the grading suggestions aim it at its own hue instead of at the
    /// harmony), false = never protect it; nil = decided automatically (skin tones, when that is switched on).
    var protection: Bool?
    /// Set by dragging its target on the wheel: the sRGB hue this color is aimed at, instead of the harmony's (or the
    /// reference's) nearest target. It also beats the protection. nil = the automatic target.
    var targetHue: Double?
    /// Set by snapping its target to a spoke of the harmony: the number (0-based) of that spoke, so the target turns with the
    /// harmony. `targetHue` beats it, and a spoke the current harmony does not have counts as no target.
    var targetSpoke: Int?
    /// Set by hand: how much more (+) or less (−) saturated this color should become, as a fraction of its OKLab chroma.
    /// nil = as it is.
    var targetSaturation: Double?
    /// Set by hand: the reference palette color (0-based) this color is matched with, instead of the nearest one.
    var referenceIndex: Int?
    /// Set by hand: the radius its color is averaged over, as a fraction of the photo's short side. nil = the default.
    var customSampleRadius: Double?

    /// Found by the accent search: a small, striking color rather than a large one.
    var isAccent = false

    var sampleRadius: Double { customSampleRadius ?? AnalysisModel.defaultSampleRadius }

    var hasManualTarget: Bool { targetHue != nil || targetSpoke != nil || targetSaturation != nil }

    /// The sRGB hue aimed at by hand, nil without one. Without a harmony a spoke has no hue.
    func manualTargetHue(harmony: HarmonyFit?) -> Double? {
        HarmonyFit.manualTarget(hue: targetHue, spoke: targetSpoke, harmony: harmony)
    }

    /// Signed hue shift (sRGB degrees) from `hue` (default: the color's own) to the target set by hand, nil without one.
    func manualShift(fromHue hue: Double? = nil, harmony: HarmonyFit?) -> Double? {
        manualTargetHue(harmony: harmony).map { ColorMath.signedAngle(from: hue ?? color.hsb.h, to: $0) }
    }

    /// Hue shift to the target: the one set by hand, else the harmony's.
    func targetShift(fromHue hue: Double? = nil, harmony: HarmonyFit?) -> Double? {
        manualShift(fromHue: hue, harmony: harmony) ?? harmony?.shift(for: hue ?? color.hsb.h)
    }
}

/// How much more the subject of the photo counts than the background.

enum Weighting: String, CaseIterable, Identifiable {
    case off, moderate, strong

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    /// Weight of the most salient pixel is `1 + strength`; the background stays near 1.
    var strength: Float {
        switch self {
        case .off: 0
        case .moderate: 4
        case .strong: 12
        }
    }
}

enum ExportFormat {
    case reportPNG, colorsCSV, colorsCSVExcel, colorsJSON, dxoPreset, swatches, palettePNG

    var contentType: UTType {
        switch self {
        case .reportPNG: .png
        case .colorsCSV, .colorsCSVExcel: .commaSeparatedText
        case .colorsJSON: .json
        case .dxoPreset: UTType(filenameExtension: ColorGradingPreset.fileExtension) ?? .data
        case .swatches: UTType(filenameExtension: AdobeSwatchExchange.fileExtension) ?? .data
        case .palettePNG: .png
        }
    }

    /// Appended to the photo's name in the save dialog.
    var fileNameSuffix: String {
        switch self {
        case .colorsCSVExcel: " colors (Excel)"
        case .dxoPreset: " – ColorAnalyze"
        case .swatches, .palettePNG: " palette"
        default: " colors"
        }
    }

    var fileExtension: String {
        switch self {
        case .reportPNG: "png"
        case .colorsCSV, .colorsCSVExcel: "csv"
        case .colorsJSON: "json"
        case .dxoPreset: ColorGradingPreset.fileExtension
        case .swatches: AdobeSwatchExchange.fileExtension
        case .palettePNG: "png"
        }
    }

    var shortName: String {
        switch self {
        case .reportPNG: "the report"
        case .colorsCSV: "the color list as CSV"
        case .colorsCSVExcel: "the color list as CSV for Excel"
        case .colorsJSON: "the color list as JSON"
        case .dxoPreset: "the DxO Color Grading preset"
        case .swatches: "the palette as swatches"
        case .palettePNG: "the palette image"
        }
    }

    var panelMessage: String {
        switch self {
        case .reportPNG: "Export a PNG report with the photo, color wheel and color list"
        case .colorsCSV: "Export the color list as CSV (comma separated, one row per color)"
        case .colorsCSVExcel: "Export the color list as CSV for Excel with a Dutch locale (semicolon separated, decimal comma)"
        case .colorsJSON: "Export the color list as JSON, including the harmony"
        case .dxoPreset: "Save a DxO PhotoLab Color Grading preset. In PhotoLab's Color Grading presets folder it shows up in the preset list."
        case .swatches: "Export the colors as an Adobe Swatch Exchange file (.ase) for Photoshop, Illustrator, Affinity and others"
        case .palettePNG: "Export the palette as an image: a bar as wide as each color's share, and a card per color"
        }
    }

    /// Colors go to CSV or JSON depending on the file extension (used by the command line).
    static func forColorList(at url: URL) -> ExportFormat {
        switch url.pathExtension.lowercased() {
        case "json": .colorsJSON
        case AdobeSwatchExchange.fileExtension: .swatches
        case "png": .palettePNG
        default: .colorsCSV
        }
    }
}

/// How one color of the current photo relates to the series palette.
enum SeriesRowInfo {
    case match(SeriesMatch, paletteHex: String, chosen: Bool)
    case unmatched
}

enum CompareMode: String, CaseIterable, Identifiable {
    case before = "Before"
    case split = "Split"
    case after = "After"

    var id: String { rawValue }
}

@Observable @MainActor
final class AnalysisModel {
    /// The open photo, under the white balance set by hand.
    var image: LoadedImage?
    /// The open photo as it was read (the same `id`).
    @ObservationIgnored var originalImage: LoadedImage?
    /// The white balance sliders; `image` follows them in the background.
    var balance = BalanceState()
    /// True while a click on the photo picks the grey for the white balance.
    var isPickingGrey = false
    @ObservationIgnored var balanceTask: Task<Void, Never>?
    @ObservationIgnored var lastBalanceChange: (slider: String, time: Date)?
    var isAnalyzing = false
    /// What went wrong, for the alert; its title says which action failed.
    var problem: (title: String, message: String)?
    var errorMessage: String? { problem?.message }
    func report(_ title: String, _ message: String) { problem = (title, message) }

    var markers: [Marker] = []
    var selectedMarkerID: Marker.ID? {
        didSet {
            guard selectedMarkerID != oldValue else { return }
            if shownMaskID != selectedMarkerID { shownMaskID = nil }
            refreshRegion()
        }
    }

    /// Ends text editing (the intention field keeps the keyboard otherwise), so arrow keys can nudge the
    /// selected marker. Called when the user picks or drags a marker.
    func releaseKeyboardFocus() {
        NSApp.keyWindow?.makeFirstResponder(nil)
    }
    /// Marker under the pointer in the color list; its region shows over the photo.
    var hoveredMarkerID: Marker.ID? {
        didSet { if hoveredMarkerID != oldValue { refreshRegion() } }
    }


    // MARK: State of the extensions (stored properties cannot live in an extension)

    /// A creative direction on top of the harmony: warm highlights over cool shadows, or the reverse. Remembered.
    var gradingStyle = (AnalysisModel.remembered("gradingStyle") as String?).flatMap(GradingStyle.init(rawValue:)) ?? .neutral {
        didSet { if gradingStyle != oldValue { remember(gradingStyle.rawValue, as: "gradingStyle"); noteChoice() } }
    }

    /// How strongly the whole grading is applied: 0 (none) to 3, 1 as found (Moderate). Remembered.
    var gradingAmount = AnalysisModel.remembered("gradingAmount") ?? 1.0 {
        didSet { if gradingAmount != oldValue { remember(gradingAmount, as: "gradingAmount"); noteChoice() } }
    }

    var gradingTarget = GradingTarget.harmony {
        didSet { if gradingTarget != oldValue { noteChoice() } }
    }

    /// The choices a session brings that would otherwise stay for the next photo.
    struct CarriedChoices {
        var target: GradingTarget
        var protectSkin: Bool
        var harmonySector: Double
        var steerByIntention: Bool
    }
    /// What the choices were before the open session, and what the session made of them.
    @ObservationIgnored var choicesBeforeSession: (before: CarriedChoices, restored: CarriedChoices)?

    /// A choice that the session saves was changed. One that is only shown for a moment (hovering over a menu) or that
    /// comes from a session or the command line is not an edit.
    private func noteChoice() {
        if suppressRemembering == 0 { isDirty = true }
    }

    /// True when there is a suggestion, for the menus: they would be rebuilt on every step of a drag if they asked `colorGrading`.
    var hasGrading = false

    /// Grading setups pinned to compare and come back to; saved in the session.
    var variants: [GradeVariant] = []

    /// What each pinned variant looks like on this photo; made in the background by the variant strip.
    var variantPreviews: [GradeVariant.ID: VariantPreview] = [:]

    /// Shows the variants side by side, instead of the photo with its markers.
    /// How the window is divided between the photo, the color list and the wheel. Remembered.
    var workspaceLayout = (AnalysisModel.remembered("workspaceLayout") as String?).flatMap(WorkspaceLayout.init(rawValue:)) ?? .standard {
        didSet { if workspaceLayout != oldValue { remember(workspaceLayout.rawValue, as: "workspaceLayout") } }
    }
    var previewFocus: Bool { workspaceLayout == .previewFocus }
    /// Goes to `layout`, or back to the standard layout when already there.
    func toggleLayout(_ layout: WorkspaceLayout) { workspaceLayout = workspaceLayout == layout ? .standard : layout }

    var showVariantGrid = false {
        didSet { if showVariantGrid && variants.isEmpty { showVariantGrid = false } }
    }

    @ObservationIgnored var variantSource: (image: CGImage, size: Int, buffer: PixelBuffer)?

    @ObservationIgnored var gradingCache: (key: Int, grading: ColorGradingSuggestion.Suggestion?)?

    @ObservationIgnored var predictionCache: (key: Int, settings: GradePreviewSettings?, plan: GradePreview.Plan?)?

    @ObservationIgnored var whiteBalanceCache: (version: LoadedImage.Version, check: WhiteBalanceCheck)?

    @ObservationIgnored var harmonyMemo = HarmonyMemo()

    @ObservationIgnored var contrastAimsCache: (text: String, aims: [ContrastProfile.Kind: (aim: Intention.ContrastAim, words: [String])])?

    /// Overrides the series palette while it is set. Stays when another photo is opened, so one reference can
    /// serve a whole batch; it is not part of the saved session.
    var referencePhoto: ReferencePhoto?

    /// The reference palette color under the pointer in the reference panel; its area is lit up in the reference photo.
    var hoveredReferenceIndex: Int?

    /// The color under the pointer on the photo, shown live as a small cross on the wheel; nil when the pointer is elsewhere.
    var hoveredPhotoColor: SRGBColor?

    /// Samples the photo under the pointer (`location` normalized to 0...1, nil = off the photo) for the cross on the wheel.
    func hoverPhoto(at location: CGPoint?) {
        guard let location, let image, (0...1).contains(location.x), (0...1).contains(location.y) else {
            if hoveredPhotoColor != nil { hoveredPhotoColor = nil }
            return
        }
        let color = image.sampling.sample(at: location, radius: 0.004)
        if color != hoveredPhotoColor { hoveredPhotoColor = color }
    }

    /// Shows the photo with the suggested Color Grading tints and HSL hue turns applied (right of the divider).
    /// Whether the two-photo layout currently puts the preview beside the original (set by the photo view, for the layout button).
    var previewBeside = false
    var showPreview = AnalysisModel.remembered("showPreview") ?? false {
        didSet {
            if showPreview != oldValue { remember(showPreview, as: "showPreview"); refreshPreview() }
        }
    }

    var previewLayout = (AnalysisModel.remembered("previewLayout") as String?).flatMap(PreviewLayout.init(rawValue:)) ?? .split {
        didSet { if previewLayout != oldValue { remember(previewLayout.rawValue, as: "previewLayout") } }
    }

    /// 1 = as suggested; 2 and 4 exaggerate, because a suggestion of a few points is hard to see.
    var previewAmount = AnalysisModel.remembered("previewAmount") ?? 1.0 {
        didSet { if previewAmount != oldValue { remember(previewAmount, as: "previewAmount"); refreshPreview() } }
    }

    /// True while the D key is held; shows the original in the full preview layout.
    var holdsOriginalKey = false
    var holdsOriginalMouse = false

    var previewImage: CGImage?

    /// The render loop of the preview, while it runs.
    @ObservationIgnored var previewTask: Task<Void, Never>?
    /// The newest settings the preview should show, waiting for the render loop.
    @ObservationIgnored var pendingPreview: (image: LoadedImage, settings: GradePreviewSettings)?
    /// The photo as it was read, decoded for the preview and the white balance (see `displayBuffer(of:)`).
    @ObservationIgnored var displaySource: (photo: UUID, buffer: PixelBuffer)?

    /// The window's undo manager (Edit ▸ Undo / Redo, ⌘Z / ⇧⌘Z); handed over by the main view.
    @ObservationIgnored weak var undoManager: UndoManager? {
        didSet { undoManager?.levelsOfUndo = 200 }
    }

    /// Marker state at the start of the current drag, recorded as one undo step once the marker really moves.
    @ObservationIgnored var pendingMoveUndo: (name: String, state: MarkerState)?

    /// Last arrow-key nudge: keys pressed one after the other on the same marker are one undo step.
    @ObservationIgnored var lastNudge: (id: Marker.ID, time: Date)?

    /// Skin-like colors are protected by themselves when this is on, unless protection was set by hand. Remembered.
    var protectSkin = AnalysisModel.remembered("protectSkin") ?? true {
        didSet {
            if protectSkin != oldValue { remember(protectSkin, as: "protectSkin"); isDirty = true; refreshPreview() }
        }
    }

    // MARK: Remembered settings
    //
    // Colors, wheel, subject weighting, skin tone line, Color Grading amount and preview are remembered between launches
    // (UserDefaults). A saved session of a photo overrides them for that photo, and a setting given on the command line
    // applies to that run only: neither changes what is remembered.

    @ObservationIgnored var suppressRemembering = 0
    /// Runs `body` with changes to the settings not remembered.
    func withoutRemembering(_ body: () -> Void) {
        suppressRemembering += 1
        body()
        suppressRemembering -= 1
    }
    func remember(_ value: Any, as key: String) {
        if suppressRemembering == 0 { UserDefaults.standard.set(value, forKey: "setting." + key) }
    }
    static func remembered<T>(_ key: String) -> T? { UserDefaults.standard.object(forKey: "setting." + key) as? T }

    var colorCount = AnalysisModel.remembered("colorCount").map { min(12, max(3, $0)) } ?? 6 {
        didSet {
            if colorCount != oldValue { remember(colorCount, as: "colorCount") }
            if colorCount != oldValue, !isRestoring { analyze() }
        }
    }

    /// How many of the colors are accents: small, striking colors that the share ranking would pass over. Remembered.
    var accentCount = AnalysisModel.remembered("accentCount").map { min(3, max(0, $0)) } ?? 0 {
        didSet {
            if accentCount != oldValue { remember(accentCount, as: "accentCount") }
            if accentCount != oldValue, !isRestoring { analyze() }
        }
    }

    /// What makes a color worth a marker: its area, or how outspoken it is. Remembered.
    var colorSelection = (AnalysisModel.remembered("colorSelection") as String?).flatMap(ColorSelection.init(rawValue:)) ?? .distinctive {
        didSet {
            if colorSelection != oldValue { remember(colorSelection.rawValue, as: "colorSelection") }
            if colorSelection != oldValue, !isRestoring { analyze() }
        }
    }

    /// nil = detect automatically.
    var harmonyChoice: HarmonyKind? {
        didSet {
            harmonyRotationOverride = nil
            isDirty = true
        }
    }
    /// The wheel the harmony is computed and drawn on: RGB or the artist's RYB wheel.
    /// How wide the harmony's targets are: a color inside the sector counts as on target. Remembered.
    /// Half-width of the sector in degrees (0 = exact hue).
    var harmonySector: Double = AnalysisModel.remembered("harmonySectorDegrees") ?? 10 {
        didSet { if harmonySector != oldValue { remember(harmonySector, as: "harmonySectorDegrees"); noteChoice() } }
    }

    var hueSpace = (AnalysisModel.remembered("hueSpace") as String?).flatMap(HueSpace.init(rawValue:)) ?? .rgb {
        didSet {
            if hueSpace != oldValue {
                remember(hueSpace.rawValue, as: "hueSpace")
                harmonyRotationOverride = nil // a rotation only makes sense on the wheel it was set on
                isDirty = true
            }
        }
    }
    /// Set when the user rotates the overlay on the wheel.
    var harmonyRotationOverride: Double? {
        didSet { isDirty = true }
    }

    /// Lets the subject of the photo count more than the background when finding colors,
    /// computing shares and placing markers. Changing it re-analyzes the photo.
    var weighting = (AnalysisModel.remembered("weighting") as String?).flatMap(Weighting.init(rawValue:)) ?? .off {
        didSet {
            if weighting != oldValue { remember(weighting.rawValue, as: "weighting") }
            if weighting != oldValue, !isRestoring { analyze() }
        }
    }
    /// The series window's model; its shared palette is shown as a reference on the wheel.
    @ObservationIgnored weak var series: SeriesModel?
    /// Shows the series palette on the wheel and compares the colors with it. A view preference.
    var showSeriesReference = UserDefaults.standard.object(forKey: "showSeriesPalette") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showSeriesReference, forKey: "showSeriesPalette") }
    }

    /// Draws the skin tone line and band on the wheel. A view preference, remembered between launches.
    var showSkinTone = UserDefaults.standard.object(forKey: "showSkinToneLine") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showSkinTone, forKey: "showSkinToneLine") }
    }
    /// Draws every pixel of the photo on the wheel as a density cloud under the markers. Remembered between launches.
    var showPixelScope = UserDefaults.standard.object(forKey: "showPixelScope") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showPixelScope, forKey: "showPixelScope") }
    }
    /// The pixel scope as last rendered, and what it was rendered from.
    var pixelScopeImage: CGImage?
    @ObservationIgnored var pixelScopeKey: Int?
    /// The render loop of the scope, while it runs, and the newest request waiting for it.
    @ObservationIgnored var pixelScopeTask: Task<Void, Never>?
    @ObservationIgnored var pendingPixelScope: PixelScopeRequest?
    /// Darkens everything but the detected subject, to show what the weighting is based on.
    var showSaliency = false {
        didSet {
            guard showSaliency != oldValue else { return }
            if showSaliency { showForeground = false }
            refreshSaliencyOverlay()
        }
    }
    /// Darkens everything but the foreground the separation check uses as the subject (one of the two maps at a time).
    var showForeground = false {
        didSet {
            guard showForeground != oldValue else { return }
            if showForeground { showSaliency = false }
            refreshForegroundOverlay()
        }
    }
    var foregroundOverlay: CGImage?
    var saliencyOverlay: CGImage?
    /// True when the current shares and markers were computed with subject weights.
    var isWeighted = false
    @ObservationIgnored var weights: [Float]?
    /// The attention map of the photo at the analysis size, once detected. Observed: the separation check waits for it.
    var saliency: [Float]?
    @ObservationIgnored var saliencyFailed = false
    /// Vision's foreground mask of the photo, when it has a foreground; the separation check prefers it to the attention map.
    var foregroundMask: [Float]?
    /// The same mask at the sampling size, sharp enough to show over the photo.
    @ObservationIgnored var foregroundDisplayMask: (values: [Float], width: Int, height: Int)?
    var foregroundMaskChecked = false
    @ObservationIgnored var foregroundMaskTask: (photo: UUID, task: Task<Void, Never>)?
    /// How well the subject stands apart from the background, and the same after grading (graded version or preview).
    var separation: SeparationCheck?
    var afterSeparation: SeparationCheck?
    @ObservationIgnored var separationKey: Int?
    /// The photo and white balance that the measurements of the photo itself belong to.
    @ObservationIgnored var separationVersion: LoadedImage.Version?
    @ObservationIgnored var contrastVersion: LoadedImage.Version?
    @ObservationIgnored var toneVersion: LoadedImage.Version?
    /// Itten's contrasts of the photo, and the same after grading (graded version or preview).
    var contrastProfile: ContrastProfile?
    /// Lets the grading follow the contrasts the intention asks for (style, HSL Saturation). Remembered.
    var steerByIntention = AnalysisModel.remembered("steerByIntention") ?? false {
        didSet { if steerByIntention != oldValue { remember(steerByIntention, as: "steerByIntention"); noteChoice() } }
    }
    /// The option chosen for the intention, and what it was chosen for.
    var steering: ContrastSteering.Result?
    @ObservationIgnored var steeringKey: Int?
    var afterContrastProfile: ContrastProfile?
    /// Clipping, black and white point of the photo, and the same after grading (graded version or preview).
    var toneCheck: ToneCheck?
    var afterToneCheck: ToneCheck?
    @ObservationIgnored var toneKey: Int?
    @ObservationIgnored var contrastKey: Int?
    /// True when `separation` was measured with the foreground mask.
    var separationUsesForeground = false
    @ObservationIgnored var subjectFractionCache: (key: Int, fractions: [Double])?

    /// What the photo should feel like, written down before choosing a harmony. Saved in the session.
    var intention = "" {
        didSet { if intention != oldValue { isDirty = true } }
    }

    /// True when the markers, harmony or comparison differ from what is saved next to the photo.
    var isDirty = false
    /// Short status message ("Saved …"), cleared after a few seconds.
    var notice: String?
    @ObservationIgnored var isRestoring = false

    // MARK: Zoom

    /// Zoom and pan of the photo in its pane. Reset when another photo is opened.
    var viewport = PhotoViewport()
    /// Pan offset when the current background drag started (view state).
    @ObservationIgnored var panStart: CGSize?
    /// Zoom at which one image pixel is one point on screen; kept up to date by the photo pane.
    @ObservationIgnored var actualPixelsZoom: CGFloat = 1

    func zoomIn() { viewport.zoom(by: PhotoViewport.step) }
    func zoomOut() { viewport.zoom(by: 1 / PhotoViewport.step) }
    func fitPhoto() { viewport.fit() }
    func zoomToActualPixels() { viewport.setZoom(actualPixelsZoom) }
    func setZoomLevel(_ zoom: CGFloat) { viewport.setZoom(zoom) }

    /// "Fit", "2×", "7.5×"
    var zoomLabel: String {
        viewport.isZoomed ? String(format: viewport.zoom >= 10 || viewport.zoom.rounded() == viewport.zoom ? "%.0f×" : "%.1f×", viewport.zoom) : "Fit"
    }

    /// Marker location when the current drag started (view state; SwiftUI's @State
    /// is a macro that the Command Line Tools cannot expand).
    @ObservationIgnored var dragStart: CGPoint?

    /// Selected color when the mouse last went down in the color list (view state, see `dragStart`).
    @ObservationIgnored var selectionAtMouseDown: Marker.ID?
    /// The color whose target is being dragged on the wheel, so the drag is one undo step.
    @ObservationIgnored var draggingTargetID: Marker.ID?

    /// When the sample size of a marker last changed (view state, see `dragStart`): a drag is one undo step.
    @ObservationIgnored var lastSampleRadiusChange: Date?
    @ObservationIgnored var lastTargetSaturationChange: Date?
    /// Marker sample radius as a fraction of the photo's short side, and the range it can be set to per marker.
    nonisolated static let defaultSampleRadius = 0.015
    nonisolated static let sampleRadiusRange = 0.003...0.05

    // MARK: Region overlay

    /// Shows every color on the rim of the wheel, whatever its saturation, so the hue of a pale color can be read. Only the
    /// wheel changes: the harmony and the grading do not.
    var pureHue = AnalysisModel.remembered("pureHue") ?? false {
        didSet { if pureHue != oldValue { remember(pureHue, as: "pureHue") } }
    }

    /// Shows the targets of all colors on the wheel; off, only that of the selected color. A view preference, remembered.
    var showAllTargets = AnalysisModel.remembered("showAllTargets") ?? false {
        didSet { if showAllTargets != oldValue { remember(showAllTargets, as: "showAllTargets") } }
    }

    /// The rows of the tabs that are folded open. A view preference, remembered; White balance is open until it is closed.
    var openRows = Set(((AnalysisModel.remembered("openRows") as [String]?) ?? [PaneRowID.whiteBalance.rawValue]).compactMap(PaneRowID.init(rawValue:))) {
        didSet { if openRows != oldValue { remember(openRows.map(\.rawValue).sorted(), as: "openRows") } }
    }

    /// The explanation of the marks on the wheel is open (view state; SwiftUI's @State cannot be used here, see the README).
    var showWheelLegend = false

    /// The "Export Graded Photo As…" dialog is open (view state; see `showWheelLegend`).
    var showGradedPhotoExportSheet = false
    /// The format and its settings, as last chosen in the "Export Graded Photo As…" dialog. Remembered between launches.
    var gradedExportFormat = (AnalysisModel.remembered("gradedExportFormat") as String?).flatMap(GradedPhotoExport.Format.init(rawValue:)) ?? .jpeg {
        didSet { if gradedExportFormat != oldValue { remember(gradedExportFormat.rawValue, as: "gradedExportFormat") } }
    }
    var gradedExportQuality = AnalysisModel.remembered("gradedExportQuality") ?? 0.95 {
        didSet { if gradedExportQuality != oldValue { remember(gradedExportQuality, as: "gradedExportQuality") } }
    }
    var gradedExportJPEGProgressive = AnalysisModel.remembered("gradedExportJPEGProgressive") ?? false {
        didSet { if gradedExportJPEGProgressive != oldValue { remember(gradedExportJPEGProgressive, as: "gradedExportJPEGProgressive") } }
    }
    var gradedExportTIFFCompression = (AnalysisModel.remembered("gradedExportTIFFCompression") as Int?)
        .flatMap(GradedPhotoExport.TIFFCompression.init(rawValue:)) ?? .lzw {
        didSet { if gradedExportTIFFCompression != oldValue { remember(gradedExportTIFFCompression.rawValue, as: "gradedExportTIFFCompression") } }
    }
    var gradedExportOptions: GradedPhotoExport.Options {
        .init(quality: gradedExportQuality, jpegProgressive: gradedExportJPEGProgressive, tiffCompression: gradedExportTIFFCompression)
    }

    var showRegions = AnalysisModel.remembered("showRegions") ?? true {
        didSet { if showRegions != oldValue { remember(showRegions, as: "showRegions"); refreshRegion() } }
    }
    /// Dims everything except the pixels that belong to the hovered/selected marker's color.
    var regionOverlay: CGImage?
    /// Share of the photo covered by the highlighted region (0...1).
    var regionCoverage: Double?
    /// Same region as a share of the subject-weighted photo; nil when weighting is off.
    var regionWeightedShare: Double?
    /// The PhotoLab mask for each color that needs a local adjustment, as found for `maskAdviceKey`.
    var maskAdvice: [Marker.ID: LocalMaskAdvice] = [:]
    @ObservationIgnored var maskAdviceKey: Int?
    /// The color whose mask shows over the photo instead of its plain region, while it is selected.
    var shownMaskID: Marker.ID? {
        didSet { if shownMaskID != oldValue { refreshRegion() } }
    }

    var ignoreHoverUntil = Date.distantPast

    var highlightedMarkerID: Marker.ID? { hoveredMarkerID ?? selectedMarkerID }

    /// Marker held on the photo, from the press until the release.
    var pressedMarkerID: Marker.ID? {
        didSet { if pressedMarkerID != oldValue { refreshRegion() } }
    }
    /// The color whose region covers the photo. A selection alone leaves the photo clear: with the region over it,
    /// what a change on the wheel does to the colors could not be judged.
    var regionMarkerID: Marker.ID? { hoveredMarkerID ?? pressedMarkerID ?? shownMaskID }

    /// Pointer entered or left a marker or list row.
    func hover(_ id: Marker.ID, inside: Bool) {
        if inside {
            // Rows rebuilt under a resting pointer after opening a photo report a hover that is not the user's.
            guard Date() >= ignoreHoverUntil else { return }
            hoveredMarkerID = id
        } else if hoveredMarkerID == id {
            hoveredMarkerID = nil
        }
    }

    // MARK: Before / after

    /// A graded version of the same photo (e.g. a DxO export), sampled at the marker positions.
    var afterImage: LoadedImage?
    var compareMode = CompareMode.split
    /// Position of the split divider, 0...1 across the photo.
    var splitPosition = 0.5

    /// True when the graded version is cropped or framed differently, so marker positions
    /// no longer point at the same content.
    var afterAspectMismatch: Bool {
        guard let image, let afterImage else { return false }
        let a = Double(image.display.width) / Double(image.display.height)
        let b = Double(afterImage.display.width) / Double(afterImage.display.height)
        return abs(a - b) / a > 0.01
    }

    /// Color of the graded version at the marker's position.
    func afterColor(for marker: Marker) -> SRGBColor? {
        if let afterImage { return afterImage.sampling.sample(at: marker.location, radius: marker.sampleRadius) }
        return predictedColor(for: marker)
    }

    /// Color the marker should show given the photo currently on screen.
    func displayColor(for marker: Marker) -> SRGBColor {
        compareMode == .after ? (afterColor(for: marker) ?? marker.color) : marker.color
    }

    // MARK: Loading & analysis

    /// Counts what was asked for, so that a slow file does not replace the one that was chosen after it.
    @ObservationIgnored private var openRequest = 0
    @ObservationIgnored private var gradedRequest = 0
    @ObservationIgnored var referenceRequest = 0

    func presentOpenPanel(graded: Bool = false) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.message = graded ? "Choose the graded version of this photo (same framing)" : "Choose a photo to analyze"
        if panel.runModal() == .OK, let url = panel.url {
            if graded {
                openGraded(url)
            } else {
                open(url)
            }
        }
    }

    /// The last photos opened, newest first, for File ▸ Recents.
    var recentPhotos: [URL] = (UserDefaults.standard.stringArray(forKey: "recentPhotos") ?? []).map { URL(fileURLWithPath: $0) }

    private func noteRecent(_ url: URL) {
        recentPhotos = Array(([url] + recentPhotos.filter { $0.path != url.path }).prefix(5))
        UserDefaults.standard.set(recentPhotos.map(\.path), forKey: "recentPhotos")
    }

    /// Opens a photo and restores its saved session if there is one, otherwise analyzes it.
    /// `graded` takes precedence over the graded version stored in a session.
    /// The returned task finishes when loading, analysis and restore are done.
    @discardableResult
    func open(_ url: URL, graded: URL? = nil, weighting weightingOverride: Weighting? = nil) -> Task<Void, Never> {
        open(graded: graded, weighting: weightingOverride) { try ImageLoader.load(url: url) }
    }

    /// Shows the photo that `load` reads. One without a file has no saved session and does not go into the recents.
    @discardableResult
    func open(graded: URL? = nil, weighting weightingOverride: Weighting? = nil,
              load: @escaping @Sendable () throws -> LoadedImage) -> Task<Void, Never> {
        isAnalyzing = true
        openRequest += 1
        let request = openRequest
        return Task {
            do {
                let loaded = try await Task.detached(priority: .userInitiated) {
                    try load()
                }.value
                guard request == openRequest else { return }
                image = loaded
                originalImage = loaded
                balance = BalanceState()
                lastBalanceChange = nil
                isPickingGrey = false
                if let url = loaded.fileURL { noteRecent(url) }
                undoManager?.removeAllActions(withTarget: self)
                afterImage = nil
                intention = ""
                variants = []
                showVariantGrid = false
                viewport.fit()
                saliency = nil
                saliencyFailed = false
                foregroundMask = nil
                foregroundDisplayMask = nil
                foregroundMaskChecked = false
                foregroundOverlay = nil
                separation = nil
                afterSeparation = nil
                contrastProfile = nil
                afterContrastProfile = nil
                toneCheck = nil
                afterToneCheck = nil
                toneKey = nil
                steering = nil
                steeringKey = nil
                contrastKey = nil
                separationKey = nil
                saliencyOverlay = nil
                setWeights(nil)
                compareMode = .split
                leaveSessionChoices()
                gradingAmount = 1   // every new photo starts with the grading as found
                // Every new photo starts on the Prepare tab, whatever tab was open before.
                UserDefaults.standard.set(PaneTab.prepare.rawValue, forKey: PaneTab.storageKey)
                if let url = loaded.fileURL { NSDocumentController.shared.noteNewRecentDocumentURL(url) }
                if showSaliency { refreshSaliencyOverlay() }
                if showForeground { refreshForegroundOverlay() }
                if let url = loaded.fileURL, let session = savedSession(for: url) {
                    await restore(session, photo: url, graded: graded)
                    guard image?.id == loaded.id else { return }
                    if let weightingOverride, weightingOverride != weighting {
                        setWeighting(weightingOverride)
                        await runAnalysis(markDirty: true)
                    }
                } else {
                    // A photo without a saved session starts neutral; a restored session brings its own style.
                    gradingStyle = .neutral
                    if let weightingOverride { setWeighting(weightingOverride) }
                    await runAnalysis(markDirty: false)
                    if let graded { await loadGraded(graded, for: loaded.id, markDirty: false) }
                }
                guard image?.id == loaded.id else { return }
                // The markers of the previous photo must not come back on this one.
                undoManager?.removeAllActions(withTarget: self)
            } catch {
                guard request == openRequest else { return }
                isAnalyzing = false
                report("Cannot Open Photo", error.localizedDescription)
            }
        }
    }

    @discardableResult
    func openGraded(_ url: URL, load: @escaping @Sendable (URL) throws -> LoadedImage = { try ImageLoader.load(url: $0) }) -> Task<Void, Never> {
        guard let image else { return Task {} }
        return Task { await loadGraded(url, for: image.id, markDirty: true, load: load) }
    }

    /// Loads the graded version of `photo` (the `id` of the open photo). When another photo or another graded version was
    /// chosen by the time it is read, it is dropped.
    func loadGraded(_ url: URL, for photo: UUID?, markDirty: Bool,
                    load: @escaping @Sendable (URL) throws -> LoadedImage = { try ImageLoader.load(url: $0) }) async {
        gradedRequest += 1
        let request = gradedRequest
        do {
            let graded = try await Task.detached(priority: .userInitiated) { try load(url) }.value
            guard image?.id == photo, request == gradedRequest else { return }
            afterImage = graded
            compareMode = .split
            splitPosition = 0.5
            showPreview = false   // the graded version is the real thing; the divider is theirs now
            if markDirty { isDirty = true }
        } catch {
            guard image?.id == photo, request == gradedRequest else { return }
            report("Cannot Open Graded Version", error.localizedDescription)
        }
    }

    /// Flips between the original and the graded version (split → after → before → after …).
    func toggleBeforeAfter() {
        guard afterImage != nil else { return }
        compareMode = compareMode == .after ? .before : .after
    }

    func clearGraded() {
        guard afterImage != nil else { return }
        afterImage = nil
        compareMode = .before
        isDirty = true
    }

    /// Re-runs the analysis, replacing all markers.
    func analyze() {
        Task { await runAnalysis(markDirty: true) }
    }

    func runAnalysis(markDirty: Bool) async {
        guard let image else { return }
        isAnalyzing = true
        let count = colorCount
        let accents = accentCount
        let selection = colorSelection
        await prepareWeights()
        guard self.image?.id == image.id else { return }
        let pixelWeights = weights
        let found = await Task.detached(priority: .userInitiated) {
            DominantColorAnalyzer.analyze(image.analysis, count: count, accents: accents, weights: pixelWeights, selection: selection)
        }.value
        guard self.image?.id == image.id else { return }
        // A new analysis replaces hand-placed markers; Undo brings them back. Opening a photo is not undoable.
        if markDirty, !markers.isEmpty { registerMarkerUndo("Re-analyze") }
        markers = found.map {
            var marker = Marker(location: $0.location, color: sample(at: $0.location))
            marker.isAccent = $0.isAccent
            return marker
        }
        selectedMarkerID = nil
        hoveredMarkerID = nil
        pressedMarkerID = nil
        ignoreHoverUntil = Date().addingTimeInterval(0.6)
        harmonyRotationOverride = nil
        updateShares()
        isAnalyzing = false
        isDirty = markDirty
        refreshPreview()   // a preview remembered from the last run
    }

    // MARK: Subject weighting

    /// Changes the weighting without re-analyzing (the caller does that).
    func setWeighting(_ value: Weighting) {
        isRestoring = true
        withoutRemembering { weighting = value }   // a weighting given for one photo (command line, session) is not a preference
        isRestoring = false
    }

    func setWeights(_ value: [Float]?) {
        weights = value
        isWeighted = value != nil
    }

    /// Computes the pixel weights for the current weighting (detecting the subject if needed).
    func prepareWeights() async {
        let photo = image?.id
        let map = weighting == .off ? nil : await ensureSaliency()
        guard image?.id == photo else { return }   // the weights belong to another photo now
        guard weighting != .off, let map else {
            setWeights(nil)
            return
        }
        setWeights(Saliency.weights(for: map, strength: weighting.strength))
    }

    /// Detects the subject once per photo, at the resolution used for analysis.
    /// `reportsFailure` false keeps quiet about a subject that cannot be found (for the separation check, which then
    /// just says nothing); the weighting reports it.
    func ensureSaliency(reportsFailure: Bool = true) async -> [Float]? {
        if let saliency { return saliency }
        guard let image, let display = originalImage?.display else { return nil }
        guard !saliencyFailed else {
            if reportsFailure { report("No Subject Found", Self.saliencyFailureMessage) }
            return nil
        }
        let (width, height) = (image.analysis.width, image.analysis.height)
        let map = await Task.detached(priority: .userInitiated) {
            try? Saliency.attentionMap(for: display, width: width, height: height)
        }.value
        guard self.image?.id == image.id else { return nil }
        if let map {
            saliency = map
        } else {
            saliencyFailed = true
            if reportsFailure { report("No Subject Found", Self.saliencyFailureMessage) }
        }
        return map
    }

    static let saliencyFailureMessage = "The subject of the photo could not be detected, so the colors are not weighted."

    func refreshSaliencyOverlay() {
        guard showSaliency else {
            saliencyOverlay = nil
            return
        }
        Task {
            guard let map = await ensureSaliency(), let image, showSaliency else { return }
            saliencyOverlay = Saliency.spotlightImage(map: map, width: image.analysis.width, height: image.analysis.height)
        }
    }

}
