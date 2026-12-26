import FletchCore
import SwiftUI
import UniformTypeIdentifiers

struct MainView: View {
    @Bindable var model: AppModel
    @State private var isDropTarget = false

    var body: some View {
        Group {
            switch model.page {
            case .cursors: CursorsView(model: model)
            case .plugins: PluginsView(model: model)
            case .discover: DiscoverView(model: model)
            }
        }
        .frame(minWidth: 860, minHeight: 600)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Page", selection: $model.page) {
                    ForEach(Page.allCases) { Text($0.title) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            model.add(urls)
            return !urls.isEmpty
        } isTargeted: { isDropTarget = $0 }
        .overlay {
            if isDropTarget {
                RoundedRectangle(cornerRadius: 10).strokeBorder(.tint, lineWidth: 4).ignoresSafeArea().allowsHitTesting(false)
            }
        }
        .sheet(item: $model.picture) { PictureSheet(model: model, draft: $0) }
        .alert("That did not work", isPresented: Binding { model.problem != nil } set: { if !$0 { model.problem = nil } }) {
            Button("OK") {}
        } message: {
            Text(model.problem ?? "")
        }
        .task { await model.refreshGallery() }
    }
}

@MainActor
enum FilePicker {
    /// Anything that can become a cursor. The model works out what it is.
    static func choose(for model: AppModel) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image] + ["fletch", "cur", "ani", "cape"].compactMap { UTType(filenameExtension: $0) }
        panel.message = "Choose a picture, or cursor files from Windows or Mousecape."
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK { model.add(panel.urls) }
    }

    static func export(_ pack: Pack, from model: AppModel) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = pack.manifest.name
        panel.allowedContentTypes = [UTType(filenameExtension: "fletch")].compactMap(\.self)
        if panel.runModal() == .OK, let url = panel.url { model.export(pack, to: url) }
    }
}
