import ColorCore
import SwiftUI

/// The tabs under the wheel, in working order: is the photo ready, what should it become, what to set in PhotoLab.
enum PaneTab: String, CaseIterable, Identifiable {
    case prepare, look, photoLab
    var id: Self { self }
    static let storageKey = "rightPaneTab"
    var title: String {
        switch self {
        case .prepare: "Prepare"
        case .look: "Look"
        case .photoLab: "PhotoLab"
        }
    }
}

/// The rows of the tabs that fold open.
enum PaneRowID: String, CaseIterable {
    case whiteBalance, tone, subject, contrasts, reference, fineTune, preview, local
    var title: String {
        switch self {
        case .whiteBalance: "White balance"
        case .tone: "Tone"
        case .subject: "Subject"
        case .contrasts: "Contrasts"
        case .reference: "Reference"
        case .fineTune: "Fine-tune"
        case .preview: "Preview"
        case .local: "Local adjustments"
        }
    }
}

/// How a part of the photo stands, in a few words.
struct RowVerdict: Equatable {
    enum Level { case ok, warning, problem }
    var level: Level?
    var text: String
    init(_ level: Level?, _ text: String) { self.level = level; self.text = text }
}

/// How well a harmony fits, in words, from the weighted distance of the colors to it in degrees.
enum HarmonyMatch: String {
    case veryGood = "very good", good, fair, poor
    init(_ deviation: Double) { self = deviation < 5 ? .veryGood : deviation < 10 ? .good : deviation < 25 ? .fair : .poor }
}

/// One line with a name and a verdict; a click anywhere on it folds the details open.
struct PaneRow<Content: View>: View {
    @Environment(AnalysisModel.self) private var model
    private let row: PaneRowID, verdict: RowVerdict, isFirst: Bool
    private let content: Content

    init(_ row: PaneRowID, verdict: RowVerdict, isFirst: Bool = false, @ViewBuilder content: () -> Content) {
        self.row = row
        self.verdict = verdict
        self.isFirst = isFirst
        self.content = content()
    }

    var body: some View {
        let isOpen = model.openRows.contains(row)
        VStack(alignment: .leading, spacing: 0) {
            if !isFirst { Divider() }
            Button {
                model.openRows.formSymmetricDifference([row])
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                        .frame(width: 12)
                    Text(row.title).fontWeight(.semibold).fixedSize()
                    Spacer(minLength: 8)
                    symbol
                    Text(verdict.text)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .font(.subheadline)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(row.title): \(verdict.text)")
            .accessibilityValue(isOpen ? "expanded" : "collapsed")
            if isOpen {
                VStack(alignment: .leading, spacing: 10) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 18)
                    .padding(.bottom, 14)
            }
        }
    }

    @ViewBuilder
    private var symbol: some View {
        switch verdict.level {
        case .ok: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .warning: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        case .problem: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
        case nil: EmptyView()
        }
    }
}
