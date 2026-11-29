import ColorCore
import Foundation

@MainActor
extension AnalysisModel {
    // MARK: Masks for local adjustments

    /// What the mask advice depends on: the grading, the photo, its subject and the colors that need a local adjustment.
    func maskAdviceInputs(for needs: [LocalNeed]) -> Int {
        var hasher = Hasher()
        hasher.combine(suggestionKey)
        hasher.combine(image?.url.path)
        hasher.combine(foregroundMask != nil)
        for need in needs {
            hasher.combine(need.id)
            hasher.combine(need.channel)
        }
        return hasher.finalize()
    }

    /// The mask advice shown over the photo: the selected color's, once "Show Mask" asked for it.
    var shownMaskAdvice: LocalMaskAdvice? {
        guard let id = shownMaskID, id == highlightedMarkerID else { return nil }
        return maskAdvice[id]
    }

    /// Finds the simplest PhotoLab mask for each color that needs a local adjustment, off the main thread.
    func updateMaskAdvice(for needs: [LocalNeed]) async {
        await ensureForegroundMask()
        let key = maskAdviceInputs(for: needs)
        guard key != maskAdviceKey else { return }
        guard let image, !needs.isEmpty, let plan = prediction()?.plan else {
            maskAdvice = [:]
            maskAdviceKey = key
            refreshRegion()
            return
        }
        let buffer = image.analysis, colors = markers.map(\.color.oklab), foreground = foregroundMask
        let jobs = needs.compactMap { need in
            markers.firstIndex { $0.id == need.id }.map { (id: need.id, index: $0, channel: need.channel) }
        }
        let found = await Task.detached(priority: .userInitiated) {
            var found: [Marker.ID: LocalMaskAdvice] = [:]
            for job in jobs {
                let weights = LocalMaskAdvice.weights(in: buffer, colors: colors, index: job.index, channel: job.channel) {
                    plan.applyLinear(linear: $0, lab: $1)
                }
                found[job.id] = LocalMaskAdvice.advise(width: buffer.width, height: buffer.height, target: weights.target,
                                                       conflict: weights.conflict, foreground: foreground)
            }
            return found
        }.value
        // The colors or grading changed while searching: the newer search will tell.
        guard !Task.isCancelled, key == maskAdviceInputs(for: localNeeds) else { return }
        maskAdvice = found
        maskAdviceKey = key
        refreshRegion()
    }
}
