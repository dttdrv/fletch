import FletchCore
import SwiftUI

struct SettingsView: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Pointer size").font(.headline)
            SizeSlider(model: model)
            Button("Use System Size") { model.useSystemSize() }
                .disabled(!model.hasOwnSize)
                .help("The size from System Settings, Accessibility, Display")
        }
        .padding(20)
        .frame(width: 280)
    }
}

private struct SizeSlider: View {
    let model: AppModel

    var body: some View {
        // as the slider's own end labels, macOS 27 turns the arrows into buttons that jump to the smallest and largest size
        HStack(spacing: 6) {
            Image(systemName: "cursorarrow").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
            Slider(value: Binding { min(max(model.pointerSize, 1), 4) } set: { model.setPointerSize($0) }, in: SystemPointer.sizes) {
                Text("Pointer size")
            } onEditingChanged: { editing in
                if !editing { model.finishPointerSize() }
            }
            .labelsHidden()
            Image(systemName: "cursorarrow").font(.title2).foregroundStyle(.secondary).accessibilityHidden(true)
        }
    }
}
