import ColorCore
import SwiftUI

/// "Export Graded Photo As…": choose the format and its settings, then opens the save panel.
struct GradedPhotoExportSheet: View {
    @Environment(AnalysisModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 16) {
            Text("Export Graded Photo As")
                .font(.headline)

            Picker("Format", selection: $model.gradedExportFormat) {
                ForEach(GradedPhotoExport.Format.allCases) { format in
                    Text(format.displayName).tag(format)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if model.gradedExportFormat.isLossy {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Quality")
                        Spacer()
                        Text("\(Int((model.gradedExportQuality * 100).rounded()))")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $model.gradedExportQuality, in: 0.1...1)
                }
                if model.gradedExportFormat == .jpeg {
                    Toggle("Progressive (loads coarse-to-fine)", isOn: $model.gradedExportJPEGProgressive)
                }
            } else {
                Picker("Compression", selection: $model.gradedExportTIFFCompression) {
                    ForEach(GradedPhotoExport.TIFFCompression.allCases) { compression in
                        Text(compression.displayName).tag(compression)
                    }
                }
            }

            Text(formatNote)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Export As…") {
                    dismiss()
                    model.presentGradedPhotoPanel(model.gradedExportFormat, options: model.gradedExportOptions)
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 340)
    }

    private var formatNote: String {
        switch model.gradedExportFormat {
        case .tiff: "Lossless, 16-bit. LZW is the most widely compatible; ZIP usually compresses photographic detail a little tighter."
        case .jpeg: "The most widely compatible choice. Lower quality trades fine detail for a smaller file."
        case .heic: "Apple's modern format: typically half the size of a JPEG at the same quality, but less supported outside Apple's own apps."
        case .avif: "Open, royalty-free, with strong compression; growing but still uneven support outside Apple's own apps and current browsers."
        }
    }
}
