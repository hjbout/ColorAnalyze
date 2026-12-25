import ColorCore
import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import ColorAnalyze

/// Photos in a folder of their own, removed with it.
final class TestFolder {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("ColorAnalyzeTests-\(UUID().uuidString)")
    init() throws { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: url) }

    /// Four grey-to-colored columns under a light with these gains.
    @discardableResult
    func photo(_ name: String, red: Double = 1, blue: Double = 1) throws -> URL {
        let width = 48, height = 36
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let light = 0.3 + 0.4 * Double(y) / Double(height)
                let color = [(light, light, light), (0.7, 0.3, 0.2), (0.2, 0.4, 0.7), (light, light, light)][x * 4 / width]
                let i = (y * width + x) * 4
                bytes[i] = UInt8(min(255, color.0 * red * 255))
                bytes[i + 1] = UInt8(color.1 * 255)
                bytes[i + 2] = UInt8(min(255, color.2 * blue * 255))
            }
        }
        let context = try #require(CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                             space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                             bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let file = url.appendingPathComponent(name)
        let destination = try #require(CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(context.makeImage()), nil)
        try #require(CGImageDestinationFinalize(destination))
        return file
    }
}

/// Holds a load back until it is let go, so a test decides which of two files is read first.
final class Gate: Sendable {
    private let semaphore = DispatchSemaphore(value: 0)
    func open() { semaphore.signal() }
    func wait() { semaphore.wait() }
}

// One at a time: the models share the remembered settings.
@Suite(.serialized) @MainActor struct OpeningTests {
    @Test func theLastPhotoAskedForWinsWhenAnEarlierOneIsSlower() async throws {
        let folder = try TestFolder(), gate = Gate()
        let slow = try folder.photo("slow.png"), quick = try folder.photo("quick.png")
        let model = AnalysisModel()
        let first = model.open { gate.wait(); return try ImageLoader.load(url: slow) }
        await model.open(quick).value
        #expect(model.image?.url == quick)
        gate.open()
        await first.value
        #expect(model.image?.url == quick && !model.isAnalyzing && !model.markers.isEmpty)
    }

    @Test func anEarlierPhotoThatFailsSaysNothingAboutTheOneOnScreen() async throws {
        let folder = try TestFolder(), gate = Gate()
        let quick = try folder.photo("quick.png"), missing = folder.url.appendingPathComponent("missing.png")
        let model = AnalysisModel()
        let first = model.open { gate.wait(); return try ImageLoader.load(url: missing) }
        await model.open(quick).value
        gate.open()
        await first.value
        #expect(model.image?.url == quick && model.problem == nil)
    }

    @Test func aGradedVersionStaysWithThePhotoItWasChosenFor() async throws {
        let folder = try TestFolder(), gate = Gate()
        let photo = try folder.photo("a.png"), other = try folder.photo("b.png"), graded = try folder.photo("a-graded.png", red: 1.2)
        let model = AnalysisModel()
        await model.open(photo).value
        let loading = model.openGraded(graded) { gate.wait(); return try ImageLoader.load(url: $0) }
        await model.open(other).value
        gate.open()
        await loading.value
        #expect(model.image?.url == other && model.afterImage == nil && !model.isDirty)
        await model.openGraded(graded).value
        #expect(model.afterImage?.url == graded)
    }

    @Test func aPhotoExportedAgainUnderTheSameNameIsMeasuredAgain() async throws {
        let folder = try TestFolder()
        let photo = try folder.photo("a.png", red: 1.15, blue: 0.85)
        let model = AnalysisModel()
        await model.open(photo).value
        await model.prepareSubject()
        let first = try #require(model.image?.id)
        #expect(model.whiteBalance.direction?.contains("warm") == true)
        try folder.photo("a.png")
        await model.open(photo).value
        #expect(model.image?.id != first)   // what the window's own search for the subject starts on
        #expect(model.whiteBalance.verdict == .neutral)
        #expect(!model.foregroundMaskChecked)
        await model.prepareSubject()
        #expect(model.foregroundMaskChecked)
    }

    @Test func theSubjectIsFoundWhenTheSearchInTheLastPhotoStillRuns() async throws {
        let folder = try TestFolder()
        let model = AnalysisModel()
        await model.open(try folder.photo("a.png")).value
        let (stream, search) = AsyncStream.makeStream(of: Void.self)
        model.foregroundMaskTask = (try #require(model.image?.id), Task { for await _ in stream {} })
        await model.open(try folder.photo("b.png")).value
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            search.finish()
        }
        await model.ensureForegroundMask()
        #expect(model.foregroundMaskChecked)
    }

    @Test func theAlertNamesWhatFailed() async throws {
        let folder = try TestFolder()
        let missing = folder.url.appendingPathComponent("missing.png")
        let model = AnalysisModel()
        await model.open(missing).value
        #expect(model.problem?.title == "Cannot Open Photo")
        await model.open(try folder.photo("a.png")).value
        await model.openGraded(missing).value
        #expect(model.problem?.title == "Cannot Open Graded Version")
        await model.openReference(missing).value
        #expect(model.problem?.title == "Cannot Open Reference Photo")
        // A folder in the way of the session file.
        let sidecar = Session.sidecarURL(for: folder.url.appendingPathComponent("a.png"))
        try FileManager.default.createDirectory(at: sidecar.appendingPathComponent("x"), withIntermediateDirectories: true)
        model.saveSession()
        #expect(model.problem?.title == "Cannot Save Session")
    }
}

@Suite(.serialized) @MainActor struct SessionChoiceTests {
    @Test func aSessionBringsBackItsGradingChoicesForItsOwnPhotoOnly() async throws {
        let folder = try TestFolder()
        let photo = try folder.photo("a.png"), other = try folder.photo("b.png")
        let model = AnalysisModel()
        await model.open(photo).value
        model.withoutRemembering {
            model.gradingStyle = .tealOrange
            model.gradingAmount = 2
            model.gradingTarget = .separation
            model.protectSkin = false
            model.harmonySector = 25
            model.steerByIntention = true
        }
        model.saveSession()
        #expect(model.problem == nil)

        let next = AnalysisModel()
        next.withoutRemembering {
            next.protectSkin = true
            next.harmonySector = 10
            next.steerByIntention = false
        }
        await next.open(photo).value
        #expect(next.gradingStyle == .tealOrange && next.gradingAmount == 2 && next.gradingTarget == .separation)
        #expect(!next.protectSkin && next.harmonySector == 25 && next.steerByIntention && !next.isDirty)

        await next.open(other).value
        #expect(next.gradingStyle == .neutral && next.gradingAmount == 1 && next.gradingTarget == .harmony)
        #expect(next.protectSkin && next.harmonySector == 10 && !next.steerByIntention && !next.isDirty)
    }

    @Test func aChoiceMadeAfterTheSessionWasRestoredIsKept() async throws {
        let folder = try TestFolder()
        let photo = try folder.photo("a.png"), other = try folder.photo("b.png")
        let model = AnalysisModel()
        await model.open(photo).value
        model.withoutRemembering { model.harmonySector = 25 }
        model.saveSession()
        await model.open(photo).value
        model.withoutRemembering { model.harmonySector = 5 }
        await model.open(other).value
        #expect(model.harmonySector == 5)
    }

    @Test func changingAGradingChoiceCountsAsAnEditAndAPreviewOfItDoesNot() async throws {
        let folder = try TestFolder()
        let model = AnalysisModel()
        let photo = try folder.photo("a.png")
        await model.open(photo).value
        #expect(!model.isDirty)
        model.withoutRemembering {   // hovering over the style menu
            model.gradingStyle = .faded
            model.gradingStyle = .neutral
        }
        #expect(!model.isDirty)
        model.gradingTarget = .separation
        #expect(model.isDirty)
        model.saveSession()
        #expect(!model.isDirty)
    }
}

@Suite(.serialized) @MainActor struct SeriesLoadingTests {
    static func photos(_ folder: TestFolder, _ names: [String]) throws -> [URL] { try names.map { try folder.photo($0) } }

    @Test func photosStillBeingReadAreNotAddedAgain() async throws {
        let folder = try TestFolder()
        let photos = try Self.photos(folder, ["1.png", "2.png", "3.png", "4.png"])
        let series = SeriesModel()
        let one = series.add(photos), two = series.add(photos), three = series.add([folder.url])
        await one.value
        await two.value
        await three.value
        #expect(series.items.map(\.url.lastPathComponent) == ["1.png", "2.png", "3.png", "4.png"])
        #expect(!series.isBusy)
    }

    @Test func aPhotoThatCouldNotBeReadCanBeAddedLater() async throws {
        let folder = try TestFolder()
        let file = folder.url.appendingPathComponent("late.png")
        let series = SeriesModel()
        await series.add([file]).value
        #expect(series.items.isEmpty && series.errorMessage != nil)
        try folder.photo("late.png")
        await series.add([file]).value
        #expect(series.items.count == 1)
    }

    @Test func photosAddedOrRemovedDuringARecomputeStayThatWay() async throws {
        let folder = try TestFolder()
        let photos = try Self.photos(folder, ["1.png", "2.png", "3.png"])
        let series = SeriesModel()
        await series.add(Array(photos.prefix(2))).value
        series.colorsPerPhoto = 4
        while series.progressDone == 0 { await Task.yield() }
        series.remove(series.items[0].id)
        await series.add([photos[2]]).value
        #expect(series.items.map(\.url.lastPathComponent) == ["2.png", "3.png"])
        #expect(Set(series.consistency.keys) == Set(series.items.map(\.id)))
    }

    @Test func aSeriesThatIsOpenedDropsPhotosStillBeingReadForTheOldOne() async throws {
        let folder = try TestFolder()
        let photos = try Self.photos(folder, ["1.png", "2.png", "3.png"])
        let file = folder.url.appendingPathComponent("s.coloranalyze-series.json")
        let saved = SeriesModel()
        await saved.add([photos[0]]).value
        try saved.save(to: file)
        let series = SeriesModel()
        let old = series.add([photos[1], photos[2]])
        await series.openSeries(file).value
        await old.value
        #expect(series.items.map(\.url.lastPathComponent) == ["1.png"])
        #expect(!series.isDirty && !series.isBusy)
    }
}
