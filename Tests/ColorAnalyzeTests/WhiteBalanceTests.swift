import ColorCore
import CoreGraphics
import Foundation
import simd
import Testing
@testable import ColorAnalyze

@Suite(.serialized) @MainActor struct WhiteBalanceTests {
    /// In the grey column of the test photo, and in its orange one.
    static let grey = CGPoint(x: 0.1, y: 0.5), orange = CGPoint(x: 0.375, y: 0.5)

    /// A photo of the test chart in warm light.
    static func warmModel(_ folder: TestFolder, name: String = "warm.png") async throws -> AnalysisModel {
        let model = AnalysisModel()
        await model.open(try folder.photo(name, red: 1.1, blue: 0.88)).value
        return model
    }

    private func undoManager() -> UndoManager {
        let undo = UndoManager()
        undo.groupsByEvent = false   // there is no event loop here
        return undo
    }

    @Test func theEyedropperMakesTheSpotGreyAndEverythingFollows() async throws {
        let folder = try TestFolder()
        let model = try await Self.warmModel(folder)
        let before = try #require(model.image), places = model.markers.map(\.location), harmonyKey = model.suggestionKey
        #expect(model.whiteBalance.verdict == .clear && !model.isDirty)
        model.isPickingGrey = true
        model.pickGrey(at: Self.grey)
        await model.applyBalance()
        #expect(!model.isPickingGrey && model.temperature < 0 && model.balance.greySpot == Self.grey && model.isDirty)
        let after = try #require(model.image)
        #expect(after.id == before.id && after.whiteBalance == model.balance.adjustment)
        #expect(model.whiteBalance.verdict == .neutral)
        #expect(after.sampling.sample(at: Self.grey, radius: 0.01).chroma < 0.004)
        // The shown photo has it too, and every marker stayed in place and took its color from the corrected photo.
        #expect(PixelBuffer(image: after.display, maxDimension: 48).sample(at: Self.grey, radius: 0.01).chroma < 0.008)
        #expect(model.markers.map(\.location) == places && model.suggestionKey != harmonyKey)
        for marker in model.markers {
            #expect(marker.color == after.sampling.sample(at: marker.location, radius: marker.sampleRadius))
        }
        // A second try looks at the photo as it was read, so it finds the same.
        let first = model.balance
        model.pickGrey(at: Self.grey)
        #expect(model.balance == first)
        model.resetBalance()
        await model.applyBalance()
        #expect(!model.isBalanced && model.balance.greySpot == nil && model.image?.display === before.display)
        #expect(model.whiteBalance.verdict == .clear)
    }

    @Test func aSpotThatIsNoGreyChangesNothing() async throws {
        let folder = try TestFolder()
        let model = try await Self.warmModel(folder)
        model.temperature = 7
        let before = model.balance
        model.pickGrey(at: Self.orange)
        #expect(model.balance == before && !model.isPickingGrey)
        #expect(model.notice == WhiteBalanceAdjustment.SpotProblem.tooColorful.localizedDescription)
    }

    @Test func aDragEndsOnItsLastValueAndIsOneUndoStep() async throws {
        let folder = try TestFolder(), undo = undoManager()
        let model = try await Self.warmModel(folder)
        model.undoManager = undo
        let colors = model.markers.map(\.color)
        undo.beginUndoGrouping()
        for step in 1...20 { model.temperature = Double(-step) + 0.3 }
        undo.endUndoGrouping()
        undo.beginUndoGrouping()
        model.tint = 5
        undo.endUndoGrouping()
        await model.applyBalance()
        #expect(model.image?.whiteBalance == WhiteBalanceAdjustment(temperature: -20, tint: 5))
        undo.undo()
        #expect(model.balance.adjustment == WhiteBalanceAdjustment(temperature: -20))
        undo.undo()
        await model.applyBalance()
        #expect(!model.isBalanced && !undo.canUndo && model.markers.map(\.color) == colors)
        undo.redo()
        await model.applyBalance()
        #expect(model.image?.whiteBalance == WhiteBalanceAdjustment(temperature: -20))
    }

    @Test func undoingAMarkerKeepsTheWhiteBalance() async throws {
        let folder = try TestFolder(), undo = undoManager()
        let model = try await Self.warmModel(folder)
        model.undoManager = undo
        undo.beginUndoGrouping()
        model.removeMarker(model.markers[0].id)
        undo.endUndoGrouping()
        model.undoManager = nil
        model.temperature = -30
        await model.applyBalance()
        undo.undo()
        for marker in model.markers {
            #expect(marker.color == model.image?.sampling.sample(at: marker.location, radius: marker.sampleRadius))
        }
    }

    @Test func aSessionKeepsItAndTheNextPhotoStartsWithoutIt() async throws {
        let folder = try TestFolder()
        let model = try await Self.warmModel(folder)
        let photo = try #require(model.image?.url)
        model.pickGrey(at: Self.grey)
        await model.applyBalance()
        let balance = model.balance, colors = model.markers.map(\.color.hex)
        model.saveSession()
        #expect(model.problem == nil && !model.isDirty)

        let next = AnalysisModel()
        await next.open(photo).value
        #expect(next.balance == balance && next.image?.whiteBalance == balance.adjustment && !next.isDirty)
        #expect(next.markers.map(\.color.hex) == colors)
        await next.open(try folder.photo("other.png")).value
        #expect(next.balance == .init() && next.image?.whiteBalance.isNeutral == true && !next.isDirty)
    }

    /// The colors of the markers have the white balance already; the preview and the export start from the photo as it was
    /// read. All three must come to the same color.
    @Test func thePreviewAndTheExportApplyItOnce() async throws {
        let folder = try TestFolder()
        let model = try await Self.warmModel(folder)
        model.temperature = -25
        model.tint = 8
        await model.applyBalance()
        let marker = try #require(model.markers.max { $0.color.chroma < $1.color.chroma })
        model.withoutRemembering { model.showPreview = true; model.previewAmount = 1; model.gradingStyle = .tealOrange }
        defer { model.withoutRemembering { model.showPreview = false } }
        let predicted = try #require(model.predictedColor(for: marker))
        let settings = try #require(model.renderSettings), original = try #require(model.originalImage)
        #expect(settings.whiteBalance == model.balance.adjustment && !settings.isIdentity)
        let exported = try #require(GradedPhotoExport.render(original.display, settings: settings))
        model.refreshPreview()
        await model.previewTask?.value
        for image in [exported, try #require(model.previewImage)] {
            let color = PixelBuffer(image: image, maxDimension: 48).sample(at: marker.location, radius: marker.sampleRadius)
            #expect(simd_distance(color.oklab, predicted.oklab) < 0.012)
        }
    }

    @Test func movingASliderWhileAnotherPhotoOpensLeavesThatPhotoAlone() async throws {
        let folder = try TestFolder(), gate = Gate()
        let model = try await Self.warmModel(folder)
        let other = try folder.photo("other.png")
        let opening = model.open { gate.wait(); return try ImageLoader.load(url: other) }
        model.temperature = 40
        gate.open()
        await opening.value
        await model.applyBalance()
        #expect(model.image?.url == other && !model.isBalanced && model.image?.whiteBalance.isNeutral == true)
    }

    @Test func theColorListSaysSo() async throws {
        let folder = try TestFolder()
        let model = try await Self.warmModel(folder)
        #expect(model.colorExport()?.whiteBalanceAdjustment == nil && model.reportData()?.whiteBalance == nil)
        model.temperature = -12
        await model.applyBalance()
        #expect(model.colorExport()?.whiteBalanceAdjustment?.temperature == -12)
        #expect(model.reportData()?.whiteBalance == "Temperature −12")
    }
}
