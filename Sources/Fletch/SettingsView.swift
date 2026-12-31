import FletchCore
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Pointer size").font(.headline)
            SizeSlider(model: model)
            Button("Use System Size") { model.useSystemSize() }
                .disabled(!model.hasOwnSize)
                .help("The size from System Settings, Accessibility, Display")
            Divider().padding(.vertical, 4)
            AppCursors(model: model)
        }
        .padding(20)
        .frame(width: 338)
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

private struct AppCursors: View {
    let model: AppModel

    var body: some View {
        HStack {
            Text("App cursors").font(.headline)
            Spacer()
            Menu("Add App", systemImage: "plus") {
                ForEach(runningApps, id: \.self) { url in
                    Button(url.deletingPathExtension().lastPathComponent) { add(url) }
                }
                Divider()
                Button("Other…", action: choose)
            }
            .fixedSize()
        }
        if !model.rules.isEmpty {
            let packs = model.packs.sorted { $0.manifest.name.localizedStandardCompare($1.manifest.name) == .orderedAscending }
            let rules = model.rules.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(rules) { rule in
                        HStack(spacing: 8) {
                            Text(rule.name).lineLimit(1).help(rule.id)
                            Spacer()
                            Picker("Cursor for \(rule.name)", selection: Binding {
                                rule.packID
                            } set: { id in
                                var updated = rule
                                updated.packID = id
                                model.setRule(updated)
                            }) {
                                Text("macOS").tag(String?.none)
                                Divider()
                                ForEach(packs) { pack in
                                    Text(pack.manifest.name).tag(Optional(pack.id))
                                }
                            }
                            .labelsHidden()
                            .frame(width: 144)
                            Button("Remove \(rule.name)", systemImage: "minus.circle") { model.removeRule(rule) }
                                .labelStyle(.iconOnly)
                                .buttonStyle(.borderless)
                                .help("Use the global cursor in \(rule.name)")
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(height: min(196, CGFloat(model.rules.count) * 34))
        }
        Text(model.rules.isEmpty
             ? "Pick an app, then choose from your installed cursors."
             : "Fletch keeps switching cursors when you close the window. Quit Fletch to pause switching.")
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var runningApps: [URL] {
        let apps = NSWorkspace.shared.runningApplications.compactMap { app -> URL? in
            guard app.activationPolicy == .regular, let id = app.bundleIdentifier,
                  id != Bundle.main.bundleIdentifier, !model.rules.contains(where: { $0.id == id }) else { return nil }
            return app.bundleURL
        }
        return Set(apps).sorted {
            $0.deletingPathExtension().lastPathComponent.localizedStandardCompare($1.deletingPathExtension().lastPathComponent) == .orderedAscending
        }
    }

    private func add(_ url: URL) {
        do {
            let rule = try AppRule(application: url, packID: model.activePackID)
            if !model.rules.contains(where: { $0.id == rule.id }) { model.setRule(rule) }
            model.showsSettings = true
        } catch {
            model.problem = error.localizedDescription
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL.applicationDirectory
        panel.prompt = "Add App"
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            add(url)
        }
    }
}
