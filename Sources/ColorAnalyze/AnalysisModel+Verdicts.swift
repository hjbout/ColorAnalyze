import ColorCore
import Foundation

@MainActor
extension AnalysisModel {
    // MARK: The verdicts on the rows of the tabs

    /// The tab's name, with a warning sign when it holds a warning that is easy to miss.
    func title(of tab: PaneTab) -> String {
        let warns = switch tab {
        case .prepare: whiteBalance.direction != nil || toneVerdict == .slight || toneVerdict == .clear
        case .look: false
        case .photoLab: effectiveGradingTarget != .emphasize && hslSuggestions.contains(where: \.isMixed)
        }
        return warns ? tab.title + " ⚠︎" : tab.title
    }

    var whiteBalanceRowVerdict: RowVerdict {
        let check = whiteBalance
        // Without the "(orange)" and "(blue)" that the details do have.
        let cast = (check.direction ?? "off").replacingOccurrences(of: " (orange)", with: "").replacingOccurrences(of: " (blue)", with: "")
        return switch check.verdict {
        case .neutral: RowVerdict(.ok, "Good")
        case .slight: RowVerdict(.warning, "Slightly \(cast)")
        case .clear: RowVerdict(.problem, "Clearly \(cast)")
        case .unknown: RowVerdict(nil, "No grey found")
        }
    }

    /// The first finding is the most important one; the others are inside.
    var toneRowVerdict: RowVerdict {
        guard let toneCheck else { return RowVerdict(nil, "Measuring…") }
        let findings = toneCheck.findings(softTones: wantsSoftTones)
        guard let finding = findings.first(where: { $0.severity == .clear }) ?? findings.first else { return RowVerdict(.ok, "Good") }
        let text = switch finding.kind {
        case .blownHighlights: "Highlights blown"
        case .clippedChannel: "One color clipped"
        case .crushedShadows: "Shadows crushed"
        case .noBlack: "No real black"
        case .noWhite: "No real white"
        case .narrowRange: "Flat"
        }
        return RowVerdict(finding.severity == .clear ? .problem : .warning, text)
    }

    var subjectRowVerdict: RowVerdict {
        switch separation?.verdict {
        case .strong: RowVerdict(.ok, "Stands out")
        case .moderate: RowVerdict(nil, "Stands out a little")
        case .weak: RowVerdict(.warning, "Blends into background")
        case .unknown: RowVerdict(nil, "Not found")
        case nil: RowVerdict(nil, "Looking…")
        }
    }

    /// Whether the contrasts, after the grading when that is known, are what the intention asks for.
    var contrastsRowVerdict: RowVerdict {
        guard let profile = afterContrastProfile ?? contrastProfile else { return RowVerdict(nil, "Measuring…") }
        let statuses = contrastAims.map { ContrastProfile.status(of: profile.strength($0.key), toward: $0.value.aim) }
        if statuses.isEmpty { return RowVerdict(nil, "") }
        return statuses.allSatisfy { $0 == .met } ? RowVerdict(.ok, "As intended") : RowVerdict(.warning, "Not yet as intended")
    }

    var referenceRowVerdict: RowVerdict {
        RowVerdict(nil, referencePhoto?.name ?? (seriesPalette.isEmpty ? "None" : "Series palette"))
    }

    /// What the grading aims at, with a warning when that is not what was chosen.
    var fineTuneRowVerdict: RowVerdict {
        let aim = switch effectiveGradingTarget {
        case .harmony: "harmony"
        case .series: referenceTitle.lowercased()
        case .separation: "separation"
        case .emphasize: "tints"
        }
        return RowVerdict(aimNote == nil ? nil : .warning, "Aims at \(aim)")
    }

    /// Why the grading does not (fully) do what was chosen under Aim at; nil when it does.
    var aimNote: String? {
        if separationFallsBack {
            return separationSubjectMap == nil ? "No subject found (yet), so the grading aims at the harmony."
                : "The subject has no color of its own, so the grading aims at the harmony. A local adjustment in PhotoLab can still make it lighter or darker."
        }
        if gradingFallsBackToTints { return "The colors are nearly neutral, so the grading strengthens the tints they have." }
        let blocked = separationBlockedChannels
        if !blocked.isEmpty {
            return "\(blocked.map(\.displayName).joined(separator: ", ")) is not turned, because the subject has it too. A local adjustment in PhotoLab can turn the background alone."
        }
        return nil
    }
}
