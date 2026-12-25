import ColorCore
import SwiftUI

/// Which colors the wheel shows once a graded version (or its prediction) exists: those of the photo, those after grading, or both.
enum WheelMarkerMode: String {
    case colors, targets, both
    static let storageKey = "wheelMarkerMode"

    init(colors: Bool, after: Bool) { self = colors && after ? .both : after ? .targets : .colors }
    var showsColors: Bool { self != .targets }
    var showsAfter: Bool { self != .colors }
}

/// Everything about how the wheel looks, in one menu at its corner. None of it changes the grading, except the type of wheel,
/// which the harmony is computed on.
struct WheelViewMenu: View {
    @Environment(AnalysisModel.self) private var model
    @AppStorage(WheelMarkerMode.storageKey) private var mode: WheelMarkerMode = .both

    /// Switching off the only colors on the wheel would leave it empty, so that one cannot be switched off.
    private var photoColors: Binding<Bool> {
        Binding(get: { !model.hasAfterColors || mode.showsColors }, set: { mode = WheelMarkerMode(colors: $0, after: mode.showsAfter) })
    }
    private var afterColors: Binding<Bool> {
        Binding(get: { model.hasAfterColors && mode.showsAfter }, set: { mode = WheelMarkerMode(colors: mode.showsColors, after: $0) })
    }
    private var afterTitle: String {
        model.afterImage != nil ? "Graded Colors" : model.hasAfterColors ? "Predicted Colors" : "Predicted Colors (Preview Is Off)"
    }

    var body: some View {
        @Bindable var model = model
        Menu {
            Section("Show") {
                Toggle("Colors", isOn: photoColors)
                    .disabled(!model.hasAfterColors || !mode.showsAfter)
                Toggle(afterTitle, isOn: afterColors)
                    .disabled(!model.hasAfterColors || !mode.showsColors)
                Toggle("Targets of All Colors", isOn: $model.showAllTargets)
                Toggle("Skin Tone Line", isOn: $model.showSkinTone)
                Toggle("Pixel Scope", isOn: $model.showPixelScope)
            }
            // The name of an inline picker is a header in the menu.
            Picker("Wheel", selection: $model.pureHue) {
                Text("By Saturation").tag(false)
                Text("Hue Only").tag(true)
            }
            .pickerStyle(.inline)
            Picker("Type: \(model.hueSpace.displayName)", selection: $model.hueSpace) {
                ForEach(HueSpace.allCases) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.menu)
            Divider()
            Button("Explain the Wheel") { model.showWheelLegend = true }
        } label: {
            Label("View", systemImage: "eye")
                .labelStyle(.titleAndIcon)
        }
        .menuStyle(.button)
        .buttonStyle(.bordered)
        .controlSize(.small)
        .fixedSize()
        .help("What the wheel shows, and what its marks mean. Click a color to see its target.")
        .accessibilityLabel("Wheel view")
    }
}
