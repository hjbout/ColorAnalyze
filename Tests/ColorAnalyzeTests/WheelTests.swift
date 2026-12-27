import ColorCore
import Foundation
import Testing
@testable import ColorAnalyze

@Suite(.serialized) @MainActor struct WheelTests {
    private func opened(_ folder: TestFolder) async throws -> AnalysisModel {
        let model = AnalysisModel()
        model.withoutRemembering { model.showAllTargets = false; model.gradingTarget = .harmony }
        await model.open(try folder.photo("wheel.png")).value
        return model
    }

    @Test func aTargetShowsOnlyWhileItsColorIsSelected() async throws {
        let model = try await opened(TestFolder())
        try #require(model.markers.count > 1)
        model.selectedMarkerID = nil
        #expect(!model.markers.contains(where: model.showsTarget))
        model.selectedMarkerID = model.markers[1].id
        #expect(model.markers.filter(model.showsTarget).map(\.id) == [model.markers[1].id])
        model.withoutRemembering { model.showAllTargets = true }
        #expect(model.markers.allSatisfy(model.showsTarget))
    }

    @Test func aSelectionAloneLeavesThePhotoClear() async throws {
        let model = try await opened(TestFolder())
        model.withoutRemembering { model.showRegions = true }
        let id = try #require(model.markers.first).id
        model.selectedMarkerID = id
        #expect(model.regionOverlay == nil)
        model.pressedMarkerID = id
        #expect(model.regionOverlay != nil)
        model.pressedMarkerID = nil
        #expect(model.regionOverlay == nil)
    }

    @Test func theSaturationSliderNeedsASelectedColorWithAHue() async throws {
        let model = try await opened(TestFolder())
        let colored = try #require(model.markers.firstIndex { $0.color.chroma >= DxOMapping.neutralChroma })
        #expect(model.saturationTargetIndex == nil)
        model.selectedMarkerID = model.markers[colored].id
        #expect(model.saturationTargetIndex == colored)
        // The strengthening of tints aims at no hue: no target, so no slider either.
        model.withoutRemembering { model.gradingTarget = .emphasize }
        #expect(model.saturationTargetIndex == nil)
        model.withoutRemembering { model.gradingTarget = .harmony }
        model.markers[colored].color = SRGBColor(r: 0.5, g: 0.5, b: 0.5)
        #expect(model.saturationTargetIndex == nil)
    }

    /// With Hue Only the rim is kept free for the targets, so selecting a color does not move the colors.
    @Test func selectingAColorDoesNotMoveTheColorsWithHueOnly() async throws {
        let model = try await opened(TestFolder())
        let aims = model.markers.map(model.aimHue)
        try #require(aims.contains { $0 != nil })
        func dots(_ aimHues: [Double?], room: Bool) -> WheelDots {
            WheelDots(markers: model.markers, afterColors: model.markers.map { _ in nil }, aimHues: aimHues, leavesRoomForAims: room,
                      space: .rgb, pureHue: true, radius: 146, showColors: true, showTargets: false)
        }
        let none = dots(aims.map { _ in nil }, room: true), all = dots(aims, room: true)
        #expect(none.colors == all.colors)
        #expect(none.aims.allSatisfy { $0 == nil } && all.aims.contains { $0 != nil })
        // Without any target to come, the colors use the rim.
        #expect(dots(aims.map { _ in nil }, room: false).colors.max() ?? 0 > none.colors.max() ?? 0)
    }

    @Test func theWheelAlwaysShowsColorsOfOneKind() {
        #expect(WheelMarkerMode(colors: true, after: true) == .both)
        #expect(WheelMarkerMode(colors: true, after: false) == .colors)
        #expect(WheelMarkerMode(colors: false, after: true) == .targets)
        for mode in [WheelMarkerMode.colors, .targets, .both] {
            #expect(mode.showsColors || mode.showsAfter)
            #expect(WheelMarkerMode(colors: mode.showsColors, after: mode.showsAfter) == mode)
        }
    }
}
