import FletchCore
import SwiftUI

struct PluginsView: View {
    let model: AppModel

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                HStack {
                    Hint()
                    Spacer()
                    Button("Find More Plugins") { model.discover(.plugins) }
                }
                LazyVGrid(columns: PluginCard.columns, spacing: 24) {
                    ForEach(model.plugins) { plugin in
                        PluginCard(model: model, manifest: plugin.manifest)
                            .contextMenu {
                                if model.canRemove(plugin.folder) {
                                    Button("Move to Trash", role: .destructive) { model.remove(plugin) }
                                }
                            }
                    }
                }
            }
            .padding(24)
        }
    }
}

/// Cursors and plugins work the same way, and this is it.
struct Hint: View {
    var body: some View {
        Text("Point at one to try it. Click to keep it.").foregroundStyle(.secondary)
    }
}

/// A plugin to try inside its own picture, with its switch right below.
struct PluginCard: View {
    static let columns = [GridItem(.adaptive(minimum: 250), spacing: 20)]

    let model: AppModel
    let manifest: Plugin.Manifest
    /// Set for a plugin from the gallery, which is downloaded when it is switched on.
    var item: Gallery.Item?
    @State private var isAdjusting = false

    var body: some View {
        let isOn = model.enabledPlugins.contains(manifest.id)
        VStack(alignment: .leading, spacing: 10) {
            Pad(model: model, manifest: manifest, isOn: isOn) { setOn(true) }
                .frame(height: 150)
                .clipShape(.rect(cornerRadius: 12))
                .overlay {
                    if isOn { RoundedRectangle(cornerRadius: 16).strokeBorder(.tint, lineWidth: 3).padding(-5) }
                }
                .accessibilityHidden(true)
                .overlay(alignment: .topTrailing) {
                    if isOn, manifest.settings?.isEmpty == false {
                        Button("Adjust \(manifest.name)", systemImage: "slider.horizontal.3") { isAdjusting = true }
                            .labelStyle(.iconOnly)
                            .buttonBorderShape(.circle)
                            .controlSize(.large)
                            .help("Color, size and more")
                            .popover(isPresented: $isAdjusting, arrowEdge: .bottom) { PluginSettings(model: model, manifest: manifest) }
                            .padding(10)
                    }
                }
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(manifest.name).font(.headline)
                    if let summary = manifest.summary {
                        Text(summary).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                if model.busy.contains(manifest.id) {
                    ProgressView().controlSize(.small)
                } else {
                    Toggle(manifest.name, isOn: Binding(get: { isOn }, set: setOn))
                        .toggleStyle(.switch)
                        .labelsHidden()
                }
            }
        }
        .help(manifest.summary ?? "")
    }

    private func setOn(_ isOn: Bool) {
        if let item { model.setPlugin(item, enabled: isOn) } else { model.setPlugin(manifest.id, enabled: isOn) }
    }
}

private struct Pad: View {
    let model: AppModel
    let manifest: Plugin.Manifest
    let isOn: Bool
    let turnOn: () -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var arrow: ArtCache.Drawing?

    var body: some View {
        let choice = model.activeChoice
        let request = ArtCache.Request(artID: choice.artID, role: .arrow, scale: .times(1.5), density: 2)
        PadView(content: .init(manifest: manifest, settings: model.settings(for: manifest), isRunning: isOn,
                               arrow: (ArtCache.cached(request) ?? arrow).map(\.pointer)), turnOn: turnOn)
            .background((manifest.backdrop ?? Pack.Backdrop(light: "#D9DCE1", dark: "#3A3D43")).color(scheme))
            .task(id: request) { arrow = await ArtCache.draw(request, of: choice) }
    }
}

private struct PadView: NSViewRepresentable {
    let content: PluginPad.Content
    let turnOn: () -> Void

    func makeNSView(context: Context) -> PluginPad { PluginPad() }

    func updateNSView(_ pad: PluginPad, context: Context) {
        pad.onClick = turnOn
        if pad.content != content { pad.content = content }
    }
}

private struct PluginSettings: View {
    private static let swatches = ["#FF5A36", "#FFC400", "#34C759", "#2F7DF6", "#A65CF0", "#FF5FA2", "#FFFFFF", "#101114"]

    let model: AppModel
    let manifest: Plugin.Manifest

    var body: some View {
        let values = model.settings(for: manifest)
        VStack(alignment: .leading, spacing: 16) {
            ForEach(manifest.settings ?? []) { setting in
                VStack(alignment: .leading, spacing: 6) {
                    switch (setting, values[setting.key]) {
                    case (.color(let key, let label, _), .color(let chosen)):
                        Text(label)
                        HStack(spacing: 8) {
                            ForEach(Self.swatches, id: \.self) { hex in
                                swatch(hex, isChosen: hex == chosen.uppercased()) { model.set(.color(hex), for: key, in: manifest) }
                            }
                        }
                    case (.number(let key, let label, _, let range), .number(let chosen)):
                        Text(label)
                        Slider(value: Binding { min(max(chosen, range.lowerBound), range.upperBound) } set: { model.set(.number($0), for: key, in: manifest) },
                               in: range) { Text(label) }
                            .labelsHidden()
                    default:
                        EmptyView()
                    }
                }
            }
            Button("Reset") { model.resetSettings(of: manifest) }
                .disabled(values == manifest.defaults)
        }
        .padding(18)
        .frame(width: 270)
    }

    private func swatch(_ hex: String, isChosen: Bool, choose: @escaping () -> Void) -> some View {
        Button(action: choose) {
            Circle()
                .fill(Color(cgColor: CGColor.hex(hex) ?? CGColor(gray: 0, alpha: 1)))
                .strokeBorder(.primary.opacity(0.15))
                .frame(width: 20, height: 20)
                // a ring would look like keyboard focus
                .overlay {
                    if isChosen {
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .blendMode(.difference)
                    }
                }
                .compositingGroup()
                .contentShape(.circle)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(CGColor.hex(hex).map { AXNameFromColor($0) } ?? hex)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
