import ColorCore
import Foundation
import Testing
@testable import ColorAnalyze

@Suite(.serialized) @MainActor struct VerdictTests {
    private func tone(blown: Double = 0, black: Double = 0.02, white: Double = 0.98) -> ToneCheck {
        ToneCheck(clippedHigh: [blown, blown, blown], clippedLow: [0, 0, 0], blown: blown, crushed: 0,
                  blackPoint: black, whitePoint: white, meanLightness: 0.5)
    }

    @Test func theToneRowNamesTheMostSeriousFinding() {
        let model = AnalysisModel()
        #expect(model.toneRowVerdict == RowVerdict(nil, "Measuring…"))
        model.toneCheck = tone()
        #expect(model.toneRowVerdict == RowVerdict(.ok, "Good"))
        model.toneCheck = tone(blown: 0.2)
        #expect(model.toneRowVerdict == RowVerdict(.problem, "Highlights blown"))
        #expect(model.title(of: .prepare).contains("⚠︎") && !model.title(of: .look).contains("⚠︎"))
    }

    @Test func aCastShowsOnTheWhiteBalanceRow() async throws {
        let folder = try TestFolder(), model = AnalysisModel()
        await model.open(try folder.photo("warm.png", red: 1.1, blue: 0.88)).value
        #expect(model.whiteBalanceRowVerdict.level == .problem && model.whiteBalanceRowVerdict.text.hasPrefix("Clearly warm"))
        #expect(!model.whiteBalanceRowVerdict.text.contains("("))
        await model.open(try folder.photo("grey.png")).value
        #expect(model.whiteBalanceRowVerdict == RowVerdict(.ok, "Good"))
    }

    @Test func theContrastsRowFollowsTheIntention() throws {
        let model = AnalysisModel()
        model.contrastProfile = ContrastProfile(lab: (0..<400).map { SIMD3(Float($0 % 2), 0, 0) })
        model.intention = ""
        #expect(model.contrastsRowVerdict == RowVerdict(nil, ""))
        model.intention = "dramatic"
        let asked = try #require(model.contrastAims[.lightDark])
        #expect(asked.aim == .high)
        model.contrastProfile = ContrastProfile(lab: (0..<400).map { _ in SIMD3(0.5, 0, 0) })
        #expect(model.contrastsRowVerdict == RowVerdict(.warning, "Not yet as intended"))
    }

    @Test func aHarmonyIsRatedInWords() {
        #expect([0, 4.9, 5, 9.9, 10, 24.9, 25, 90].map { HarmonyMatch($0) } == [.veryGood, .veryGood, .good, .good, .fair, .fair, .poor, .poor])
    }

    @Test func aNewPhotoStartsOnPrepare() async throws {
        let folder = try TestFolder(), model = AnalysisModel()
        UserDefaults.standard.set(PaneTab.photoLab.rawValue, forKey: PaneTab.storageKey)
        await model.open(try folder.photo("new.png")).value
        #expect(UserDefaults.standard.string(forKey: PaneTab.storageKey) == PaneTab.prepare.rawValue)
        // The names of the tabs before this version are gone; the app then falls back to the first tab.
        #expect(PaneTab(rawValue: "harmony") == nil && PaneTab(rawValue: "grading") == nil)
    }
}
