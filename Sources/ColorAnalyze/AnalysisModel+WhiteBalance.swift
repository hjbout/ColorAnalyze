import AppKit
import ColorCore
import Foundation

@MainActor
extension AnalysisModel {
    // MARK: White balance by hand
    //
    // `image` is the open photo under the white balance set by hand; `originalImage` is the photo as it was read. Everything
    // that looks at the photo (colors, harmony, checks, scope, grading) uses `image` and so follows the sliders. Only what
    // reads the photo from the start applies the white balance itself: the preview and the export of the graded photo.

    /// The sliders, and the spot the eyedropper took them from.
    struct BalanceState: Equatable {
        var adjustment = WhiteBalanceAdjustment()
        /// Where the grey was picked (0...1, top-left origin); nil once a slider was moved.
        var greySpot: CGPoint?
    }

    var isBalanced: Bool { !balance.adjustment.isNeutral }

    /// What the photo beside the preview is called.
    var originalLabel: String { isBalanced ? "White balance only" : "Original" }

    /// + = warmer, in whole steps.
    var temperature: Double {
        get { balance.adjustment.temperature }
        set { moveSlider("Temperature") { $0.temperature = newValue.rounded() } }
    }

    /// + = toward magenta, in whole steps.
    var tint: Double {
        get { balance.adjustment.tint }
        set { moveSlider("Tint") { $0.tint = newValue.rounded() } }
    }

    private func moveSlider(_ name: String, _ change: (inout WhiteBalanceAdjustment) -> Void) {
        var adjustment = balance.adjustment
        change(&adjustment)
        guard image != nil, adjustment != balance.adjustment else { return }
        // A drag on the slider is one undo step: only the first change after a pause registers one.
        let now = Date()
        if lastBalanceChange.map({ $0.slider != name || now.timeIntervalSince($0.time) > 1 }) ?? true { registerBalanceUndo(name) }
        lastBalanceChange = (name, now)
        changeBalance(to: BalanceState(adjustment: adjustment))
    }

    func resetBalance() {
        guard isBalanced else { return }
        registerBalanceUndo("Reset White Balance")
        lastBalanceChange = nil
        changeBalance(to: BalanceState())
    }

    /// The eyedropper: sets both sliders so that the photo is grey around `location` (0...1, top-left origin). It looks at the
    /// photo as it was read, so a second try does not build on the first.
    func pickGrey(at location: CGPoint) {
        guard let originalImage else { return }
        isPickingGrey = false
        do {
            let color = originalImage.sampling.sample(at: location, radius: Self.greySpotRadius)
            let adjustment = try WhiteBalanceAdjustment.neutralizing(color.linear)
            registerBalanceUndo("Pick Grey")
            lastBalanceChange = nil
            changeBalance(to: BalanceState(adjustment: adjustment, greySpot: location))
            // Otherwise the label on the photo says what it became.
            if adjustment.isNeutral { showNotice("That spot is grey already") }
        } catch {
            showNotice(error.localizedDescription)
        }
    }

    /// As a fraction of the photo's short side: enough pixels to average out noise, small enough for a small grey thing.
    static let greySpotRadius = 0.008

    private func registerBalanceUndo(_ name: String) {
        let state = balance
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated {
                model.registerBalanceUndo(name)
                model.lastBalanceChange = nil
                model.changeBalance(to: state)
                model.showNotice(model.undoManager?.isRedoing == true ? "Redid \(name)" : "Undid \(name)")
            }
        }
        undoManager?.setActionName(name)
    }

    private func changeBalance(to state: BalanceState) {
        balance = state
        isDirty = true
        startBalancing()
    }

    // MARK: Applying it

    /// Waits until the photo has the white balance of the sliders.
    func applyBalance() async {
        startBalancing()
        await balanceTask?.value
    }

    /// Makes the photo follow the sliders, in the background. While one version is being made, newer settings wait and only the
    /// newest is made next, so a drag shows a stream of photos that keeps up with it.
    private func startBalancing() {
        guard balanceTask == nil else { return }   // the running loop picks it up
        balanceTask = Task {
            while let original = originalImage, let image, image.id == original.id, image.whiteBalance != balance.adjustment {
                let wanted = balance.adjustment
                var adjusted = original
                if !wanted.isNeutral {
                    let buffer = await displayBuffer(of: original)
                    adjusted = await Task.detached(priority: .userInitiated) { original.adjusted(by: wanted, displayBuffer: buffer) }.value
                }
                guard self.image?.id == original.id else { continue }   // another photo was opened
                self.image = adjusted
                recolorMarkers()
                updateShares()
                refreshPreview()
                await Task.yield()
            }
            balanceTask = nil
        }
    }

    /// Takes the color of every marker from the photo again.
    func recolorMarkers() {
        for i in markers.indices {
            markers[i].color = sample(at: markers[i].location, radius: markers[i].sampleRadius)
        }
    }

    /// The photo as it was read, decoded at the size it is shown at. Kept while the photo is open: decoding costs more than
    /// a new white balance or a new grading.
    func displayBuffer(of original: LoadedImage) async -> PixelBuffer {
        if let source = displaySource, source.photo == original.id { return source.buffer }
        let buffer = await Task.detached(priority: .userInitiated) {
            PixelBuffer(image: original.display, maxDimension: max(original.display.width, original.display.height))
        }.value
        if originalImage?.id == original.id { displaySource = (original.id, buffer) }
        return buffer
    }
}
