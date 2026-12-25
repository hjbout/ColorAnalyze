import AppKit
import ColorCore
import SwiftUI

@main
struct ColorAnalyzeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @AppStorage(PaneTab.storageKey) private var paneTab: PaneTab = .prepare

    var body: some Scene {
        Window("ColorAnalyze", id: "main") {
            ContentView()
                .environment(delegate.model)
                .environment(delegate.series)
        }
        .commands {
            SeriesCommands(series: delegate.series)
            CommandGroup(replacing: .newItem) {
                Button("Open…") { delegate.model.presentOpenPanel() }
                    .keyboardShortcut("o")
                Button("Open Graded Version…") { delegate.model.presentOpenPanel(graded: true) }
                    .keyboardShortcut("o", modifiers: [.command, .shift])
                Divider()
                Text("Recents")
                ForEach(delegate.model.recentPhotos, id: \.path) { url in
                    Button(url.lastPathComponent) { delegate.model.open(url) }
                }
                Divider()
                Button("Show Photo in Finder") {
                    if let url = delegate.model.image?.fileURL { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(delegate.model.image?.fileURL == nil)
                Divider()
                Button("Previous Photo in Folder") { delegate.model.stepPhoto(-1) }
                    .keyboardShortcut("[")
                    .disabled(delegate.model.image?.fileURL == nil || delegate.model.isAnalyzing)
                Button("Next Photo in Folder") { delegate.model.stepPhoto(1) }
                    .keyboardShortcut("]")
                    .disabled(delegate.model.image?.fileURL == nil || delegate.model.isAnalyzing)
            }
            CommandGroup(replacing: .saveItem) {
                Button("Save Session") { delegate.model.saveSession() }
                    .keyboardShortcut("s")
                    .disabled(delegate.model.image != nil && delegate.model.image?.fileURL == nil)
                Button("Export Report as PNG…") { delegate.model.presentExportPanel(.reportPNG) }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                Button("Export Color List as CSV…") { delegate.model.presentExportPanel(.colorsCSV) }
                    .keyboardShortcut("e", modifiers: [.command, .option])
                Button("Export Color List as CSV for Excel (;)…") { delegate.model.presentExportPanel(.colorsCSVExcel) }
                    .keyboardShortcut("e", modifiers: [.command, .control])
                Button("Export Color List as JSON…") { delegate.model.presentExportPanel(.colorsJSON) }
                    .keyboardShortcut("e", modifiers: [.command, .option, .shift])
                Button("Export Color Palette as Swatches (.ase)…") { delegate.model.presentExportPanel(.swatches) }
                Button("Export Color Palette as PNG…") { delegate.model.presentExportPanel(.palettePNG) }
                Button("Export DxO Color Grading Preset…") { delegate.model.presentExportPanel(.dxoPreset) }
                Button("Export Graded Photo As…") { delegate.model.requestGradedPhotoExport() }
                    .disabled(delegate.model.image == nil)
            }
            CommandGroup(after: .toolbar) {
                Divider()
                Button("Zoom In") { delegate.model.zoomIn() }
                    .keyboardShortcut("=", modifiers: .command)
                Button("Zoom Out") { delegate.model.zoomOut() }
                    .keyboardShortcut("-", modifiers: .command)
                Button(delegate.model.workspaceLayout == .largeWheel ? "Standard Layout" : "Large Color Wheel") { delegate.model.toggleLayout(.largeWheel) }
                    .keyboardShortcut("w", modifiers: [])
                Button(delegate.model.previewFocus ? "Show Color Panels" : "Focus Preview") { delegate.model.toggleLayout(.previewFocus) }
                    .keyboardShortcut("p", modifiers: [.command, .option])
                Button("Fit Photo") { delegate.model.fitPhoto() }
                    .keyboardShortcut("0", modifiers: .command)
                Button("Actual Pixels") { delegate.model.zoomToActualPixels() }
                    .keyboardShortcut("1", modifiers: .command)
                Divider()
                Button("Show Prepare") { paneTab = .prepare }
                    .keyboardShortcut("1", modifiers: [.command, .option])
                Button("Show Look") { paneTab = .look }
                    .keyboardShortcut("2", modifiers: [.command, .option])
                Button("Show PhotoLab Settings") { paneTab = .photoLab }
                    .keyboardShortcut("3", modifiers: [.command, .option])
                Divider()
            }
            CommandMenu("Analysis") {
                Button("Suggest Marker for a Missing Color") { delegate.model.suggestMarker() }
                    .keyboardShortcut("m", modifiers: [.command, .option])
                Button("Deselect Color") { delegate.model.selectedMarkerID = nil }
                    .keyboardShortcut(.escape, modifiers: [])
                    .disabled(delegate.model.selectedMarkerID == nil)
                Button("Re-analyze") { delegate.model.analyze() }
                    .keyboardShortcut("r")
                    .disabled(delegate.model.image == nil)
                Divider()
                Toggle("Pick Grey for White Balance", isOn: Bindable(delegate.model).isPickingGrey)
                    .disabled(delegate.model.image == nil)
                Button("Reset White Balance") { delegate.model.resetBalance() }
                    .disabled(!delegate.model.isBalanced)
                Divider()
                Picker("Find Colors By", selection: Bindable(delegate.model).colorSelection) {
                    ForEach(ColorSelection.allCases) { Text($0.title).tag($0) }
                }
                Picker("Subject Weighting", selection: Bindable(delegate.model).weighting) {
                    ForEach(Weighting.allCases) { Text($0.title).tag($0) }
                }
                Toggle("Show Subject Map", isOn: Bindable(delegate.model).showSaliency)
                    .keyboardShortcut("m", modifiers: [])
                Toggle("Show Foreground", isOn: Bindable(delegate.model).showForeground)
                    .keyboardShortcut("f", modifiers: [])
                Toggle("Show Skin Tone Line", isOn: Bindable(delegate.model).showSkinTone)
                Toggle("Show Pixel Scope", isOn: Bindable(delegate.model).showPixelScope)
                    .keyboardShortcut("v", modifiers: [])
                Toggle("Show Hue Only on the Wheel", isOn: Bindable(delegate.model).pureHue)
                    .keyboardShortcut("h", modifiers: [])
                Toggle("Protect Skin Tones", isOn: Bindable(delegate.model).protectSkin)
                Toggle("Show Series Palette", isOn: Bindable(delegate.model).showSeriesReference)
                Picker("Color Wheel", selection: Bindable(delegate.model).hueSpace) {
                    ForEach(HueSpace.allCases) { Text($0.displayName).tag($0) }
                }
            }
            CommandMenu("Compare") {
                Button("Open Graded Version…") { delegate.model.presentOpenPanel(graded: true) }
                    .disabled(delegate.model.image == nil)
                Button("Open Reference Photo…") { delegate.model.presentOpenReferencePanel() }
                    .keyboardShortcut("r", modifiers: [.command, .option])
                Button("Remove Reference Photo") { delegate.model.clearReference() }
                    .disabled(delegate.model.referencePhoto == nil)
                Divider()
                Button("Toggle Before / After") { delegate.model.toggleBeforeAfter() }
                    .keyboardShortcut("\\", modifiers: [])
                Toggle("Show Regions", isOn: Bindable(delegate.model).showRegions)
                    .keyboardShortcut("g", modifiers: [])
                Button("Toggle Preview of the Suggestion") { delegate.model.togglePreview() }
                    .keyboardShortcut("p", modifiers: [])
                Button("Pin Current as Variant") { delegate.model.pinCurrentVariant() }
                    .disabled(!delegate.model.hasGrading)
                Toggle("Compare All Variants", isOn: Bindable(delegate.model).showVariantGrid)
                    .disabled(delegate.model.variants.isEmpty)
                Button("Previous Variant") { delegate.model.stepVariant(-1) }
                    .keyboardShortcut("[", modifiers: [.command, .option])
                    .disabled(delegate.model.variants.isEmpty)
                Button("Next Variant") { delegate.model.stepVariant(1) }
                    .keyboardShortcut("]", modifiers: [.command, .option])
                    .disabled(delegate.model.variants.isEmpty)
                Divider()
                Button("Preview Amount ×1") { delegate.model.previewAmount = 1 }
                    .keyboardShortcut("1", modifiers: .option)
                Button("Preview Amount ×2") { delegate.model.previewAmount = 2 }
                    .keyboardShortcut("2", modifiers: .option)
                Button("Preview Amount ×4") { delegate.model.previewAmount = 4 }
                    .keyboardShortcut("4", modifiers: .option)
                Picker("Preview Layout", selection: Bindable(delegate.model).previewLayout) {
                    Text("Divider").tag(AnalysisModel.PreviewLayout.split)
                    Text("Two Photos (beside or below the Original)").tag(AnalysisModel.PreviewLayout.stacked)
                    Text("Full Pane (hold D for the Original)").tag(AnalysisModel.PreviewLayout.full)
                }
                Divider()
                Button("Close Comparison") { delegate.model.clearGraded() }
                    .disabled(delegate.model.afterImage == nil)
            }
        }

        Window("Series", id: "series") {
            SeriesView()
                .environment(delegate.series)
                .environment(delegate.model)
        }
    }
}

/// Menu items that open the series window.
struct SeriesCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    let series: SeriesModel

    var body: some Commands {
        CommandMenu("Series") {
            Button("Show Series Window") { openWindow(id: "series") }
                .keyboardShortcut("s", modifiers: [.command, .shift])
            Button("Analyze Series…") {
                openWindow(id: "series")
                series.presentOpenPanel()
            }
            .keyboardShortcut("o", modifiers: [.command, .option])
            Button("Analyze Folder…") {
                openWindow(id: "series")
                series.presentOpenFolderPanel()
            }
            .keyboardShortcut("o", modifiers: [.command, .option, .shift])
            Divider()
            Button("Open Series…") {
                openWindow(id: "series")
                series.presentOpenSeriesPanel()
            }
            .keyboardShortcut("o", modifiers: [.command, .control])
            Button("Save Series") { series.save() }
                .keyboardShortcut("s", modifiers: [.command, .control])
            Button("Save Series As…") { series.presentSavePanel() }
                .keyboardShortcut("s", modifiers: [.command, .control, .shift])
            Divider()
            Button("Export Series Overview as PNG…") { series.presentExportPanel(.reportPNG) }
                .keyboardShortcut("e", modifiers: [.command, .shift, .control])
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    let model = AnalysisModel()
    let series = SeriesModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.series = series
        // Needed when started via `swift run` (no bundle).
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        // `ColorAnalyze photo.jpg [--graded graded.jpg] [--reference look.jpg] [--add-missing N] [--export-report report.png]
        //     [--export-colors list.csv|list.json] [--export-colors-excel list.csv]
        //     [--weighting off|moderate|strong] [--wheel rgb|ryb|dxo|oklch] [--intention "warm, calm"]
        //     [--export-dxo-preset grading.preset] [--grading-amount 0-3] [--grading-style neutral|warm-highlights|cool-highlights|teal-orange|warm-overall|cool-overall|faded]
        //     [--grading-target harmony|series|reference|separation|emphasize] [--steer-intention on|off] [--protect 2,5] [--harmony-sector exact|narrow|wide|0-30] [--protect-skin on|off]`
        // `ColorAnalyze --series a.jpg b.jpg … [--series-colors N] [--palette-size N]
        //     [--export-series palette.csv|series.json] [--export-series-photos photos.csv]
        //     [--export-series-report overview.png]`
        // `ColorAnalyze --open-series saved.json [--save-series new.json] …` opens a saved series.
        // Photos listed in --series are added to it.
        // With an export option the files are written and the app quits, which is handy for batch use.
        let argv = Array(CommandLine.arguments.dropFirst())
        var i = 0
        func value() -> String? {
            guard i < argv.count else { return nil }
            defer { i += 1 }
            return argv[i]
        }
        var photo: String?, graded: String?, report: String?, reference: String?
        var photoColors: Int?
        var photoAccents: Int?
        var photoSelection: ColorSelection?
        var protectedNumbers: [Int] = []
        var sector: Double?
        var protectSkin: Bool?
        var problems: [String] = []
        /// Parses an enum-like option value; a wrong one is reported instead of silently ignored.
        func choice<T>(_ option: String, _ parse: (String) -> T?) -> T? {
            guard let text = value() else { problems.append("\(option) needs a value"); return nil }
            if let result = parse(text) { return result }
            problems.append("\(option): unknown value “\(text)”")
            return nil
        }
        var addMissing = 0
        var weighting: Weighting?
        var wheel: HueSpace?
        var colors: [(path: String, format: ExportFormat?)] = []
        var seriesFiles: [String] = []
        var seriesExports: [(path: String, kind: SeriesExportKind)] = []
        var colorsPerPhoto: Int?, paletteSize: Int?
        var openSeriesPath: String?, saveSeriesPath: String?
        var intention: String?
        var gradingAmount: Double?
        var gradingStyle: GradingStyle?
        var gradingTarget: AnalysisModel.GradingTarget?
        var steer: Bool?
        while i < argv.count {
            let arg = argv[i]
            i += 1
            switch arg {
            case "--graded": graded = value()
            case "--reference": reference = value()
            case "--add-missing": addMissing = min(12, max(0, value().flatMap(Int.init) ?? 0))
            case "--protect":
                protectedNumbers = choice(arg) { text in
                    let numbers = text.split(separator: ",").compactMap { Int($0) }
                    return numbers.count == text.split(separator: ",").count ? numbers : nil
                } ?? []
            case "--protect-skin": protectSkin = choice(arg) { ["on": true, "off": false][$0.lowercased()] }
            case "--steer-intention": steer = choice(arg) { ["on": true, "off": false][$0.lowercased()] }
            case "--harmony-sector": sector = choice(arg) {
                switch $0.lowercased() {
                case "exact": 0
                case "narrow": 10
                case "wide": 20
                default: Double($0).flatMap { (0...30).contains($0) ? $0 : nil }
                }
            }
            case "--colors": photoColors = choice(arg) { Int($0).flatMap { (3...12).contains($0) ? $0 : nil } }
            case "--accents": photoAccents = choice(arg) { Int($0).flatMap { (0...3).contains($0) ? $0 : nil } }
            case "--selection": photoSelection = choice(arg) { ColorSelection(rawValue: $0.lowercased()) }
            case "--weighting": weighting = choice(arg) { Weighting(rawValue: $0.lowercased()) }
            case "--wheel": wheel = choice(arg) { HueSpace(rawValue: $0.lowercased()) }
            case "--export-report": report = value()
            case "--export-colors": if let path = value() { colors.append((path, nil)) }
            case "--export-colors-excel": if let path = value() { colors.append((path, .colorsCSVExcel)) }
            case "--export-dxo-preset": if let path = value() { colors.append((path, .dxoPreset)) }
            case "--grading-amount":
                gradingAmount = choice(arg) { Double($0).flatMap { (0...3).contains($0) ? $0 : nil } }
            case "--grading-style":
                gradingStyle = choice(arg) { text in
                    GradingStyle.allCases.first { $0.rawValue.lowercased() == text.lowercased().replacingOccurrences(of: "-", with: "") }
                }
            case "--grading-target":
                gradingTarget = choice(arg) { $0.lowercased() == "reference" ? .series : AnalysisModel.GradingTarget(rawValue: $0.lowercased()) }
            case "--series":
                while i < argv.count, !argv[i].hasPrefix("--") {
                    seriesFiles.append(argv[i])
                    i += 1
                }
            case "--intention": intention = value()
            case "--open-series": openSeriesPath = value()
            case "--save-series": saveSeriesPath = value()
            case "--series-colors": colorsPerPhoto = value().flatMap(Int.init)
            case "--palette-size": paletteSize = value().flatMap(Int.init)
            case "--export-series":
                if let path = value() { let lower = path.lowercased()
                    seriesExports.append((path, lower.hasSuffix(".json") ? .json
                                          : lower.hasSuffix("." + AdobeSwatchExchange.fileExtension) ? .paletteASE : .paletteCSV)) }
            case "--export-series-report":
                if let path = value() { seriesExports.append((path, .reportPNG)) }
            case "--export-series-photos":
                if let path = value() { seriesExports.append((path, .photosCSV)) }
            default:
                if arg.hasPrefix("-") { problems.append("unknown option \(arg)") }
                else if photo == nil { photo = arg }
                else { problems.append("unexpected argument \(arg)") }
            }
        }

        let exists = { (path: String) in FileManager.default.fileExists(atPath: path) }
        let hasExports = report != nil || !colors.isEmpty || !seriesExports.isEmpty || saveSeriesPath != nil
        var tasks: [Task<Void, Never>] = []
        // Batch runs must not depend on what was last chosen in the window: start from the defaults.
        if hasExports {
            model.withoutRemembering {
                model.colorCount = 6
                model.accentCount = 0
                model.colorSelection = .distinctive
                model.hueSpace = .rgb
                model.harmonySector = 10
                model.protectSkin = true
                model.weighting = .off
                model.gradingStyle = .neutral
                model.showPreview = false
                model.steerByIntention = false
            }
            model.withoutRemembering { model.gradingAmount = 1 }
        }
        for path in [photo, graded, reference].compactMap({ $0 }) + seriesFiles + [openSeriesPath].compactMap({ $0 })
        where !exists(path) { problems.append("file not found: \(path)") }
        if hasExports, !problems.isEmpty {
            for problem in problems { FileHandle.standardError.write(Data("ColorAnalyze: \(problem)\n".utf8)) }
            exit(2)
        }
        if let photoColors { model.withoutRemembering { model.colorCount = photoColors } }
        if let photoAccents { model.withoutRemembering { model.accentCount = photoAccents } }
        if let photoSelection { model.withoutRemembering { model.colorSelection = photoSelection } }
        if let sector { model.withoutRemembering { model.harmonySector = sector } }
        if let protectSkin { model.withoutRemembering { model.protectSkin = protectSkin } }
        let openedPhoto = photo.flatMap { exists($0) ? $0 : nil }
        if let openedPhoto {
            tasks.append(model.open(URL(fileURLWithPath: openedPhoto),
                                    graded: graded.flatMap { exists($0) ? URL(fileURLWithPath: $0) : nil },
                                    weighting: weighting))
            // After the photo is open, so the reference palette has the photo's number of colors.
            if let reference, exists(reference), let photoTask = tasks.last {
                tasks.append(Task {
                    await photoTask.value
                    await model.openReference(URL(fileURLWithPath: reference)).value
                })
            }
        }
        let seriesURLs = seriesFiles.filter(exists).map { URL(fileURLWithPath: $0) }
        let openedSeries = openSeriesPath.flatMap { exists($0) ? URL(fileURLWithPath: $0) : nil }
        let openTask = openedSeries.map { series.openSeries($0) }
        if let openTask { tasks.append(openTask) }
        if !seriesURLs.isEmpty {
            if let colorsPerPhoto { series.colorsPerPhoto = min(10, max(3, colorsPerPhoto)) }
            if let paletteSize { series.paletteSize = min(12, max(2, paletteSize)) }
            if let weighting { series.weighting = weighting }
            // After a saved series has been read, so its photos come first.
            tasks.append(Task {
                if let openTask { await openTask.value }
                await series.add(seriesURLs).value
            })
        }
        guard !tasks.isEmpty else { return }

        Task {
            for task in tasks { await task.value }
            // Settings given on the command line apply once everything is loaded.
            if let wheel {
                model.withoutRemembering { model.hueSpace = wheel }
                series.hueSpace = wheel
            }
            if let intention {
                model.intention = intention
                series.intention = intention
            }
            for _ in 0..<addMissing { await model.suggestMarker().value }
            for number in protectedNumbers where model.markers.indices.contains(number - 1) && !model.isProtected(model.markers[number - 1]) {
                model.toggleProtected(model.markers[number - 1].id)
            }
            if let gradingAmount { model.withoutRemembering { model.gradingAmount = gradingAmount } }
            if let gradingStyle { model.withoutRemembering { model.gradingStyle = gradingStyle } }
            if let gradingTarget { model.withoutRemembering { model.gradingTarget = gradingTarget } }
            // Again, because a saved session brings its own.
            if let sector { model.withoutRemembering { model.harmonySector = sector } }
            if let protectSkin { model.withoutRemembering { model.protectSkin = protectSkin } }
            if let steer { model.withoutRemembering { model.steerByIntention = steer } }
            // The subject map, for the separation check and the Separation aim; the window detects it by itself.
            if hasExports, openedPhoto != nil {
                await model.prepareSubject()
                await model.refreshSeparation()
                await model.refreshContrastProfile()
                await model.refreshToneCheck()
                await model.refreshSteering()
            }
            // Problems that the windows show in an alert (a subject that was not found, photos that could not be read)
            // go to stderr in a batch run, where nobody sees a window.
            if hasExports {
                for message in [model.errorMessage, series.errorMessage].compactMap({ $0 }) {
                    FileHandle.standardError.write(Data("ColorAnalyze: \(message)\n".utf8))
                }
            }
            guard hasExports else {
                if !seriesURLs.isEmpty || openedSeries != nil { series.requestWindow() }
                return
            }
            do {
                if openedPhoto != nil {
                    if let report { try model.exportReport(to: URL(fileURLWithPath: report)) }
                    for (path, format) in colors {
                        let url = URL(fileURLWithPath: path)
                        try model.exportColors(to: url, format: format ?? .forColorList(at: url))
                    }
                }
                for (path, kind) in seriesExports {
                    try series.export(to: URL(fileURLWithPath: path), kind: kind)
                }
                if let saveSeriesPath { try series.save(to: URL(fileURLWithPath: saveSeriesPath)) }
            } catch {
                FileHandle.standardError.write(Data("Export failed: \(error.localizedDescription)\n".utf8))
                exit(1)
            }
            NSApp.terminate(nil)
        }
    }

    /// Edit ▸ Paste (⌘V). A text field with the focus comes earlier in the responder chain and keeps its own paste.
    @objc func paste(_ sender: Any?) {
        model.pastePhoto()
    }

    /// Finder "Open With" and drops on the Dock icon.
    func application(_ application: NSApplication, open urls: [URL]) {
        if let url = urls.first { model.open(url) }
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        menuItem.action != #selector(paste(_:)) || AnalysisModel.canPastePhoto()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
