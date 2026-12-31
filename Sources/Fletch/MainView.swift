import FletchCore
import SwiftUI
import UniformTypeIdentifiers

struct MainView: View {
    @Bindable var model: AppModel
    @State private var isDropTarget = false
    @State private var showsWelcome: Bool

    init(model: AppModel) {
        self.model = model
        _showsWelcome = State(initialValue: model.stage != .ready)
    }

    var body: some View {
        CursorsView(model: model)
        .frame(minWidth: 640, minHeight: 540)
        .disabled(model.stage != .ready)
        .overlay { if showsWelcome { Welcome(model: model) { showsWelcome = false } } }
        .navigationTitle(showsWelcome ? "" : "Fletch")
        .toolbar {
            if !showsWelcome {
                ToolbarItem {
                    Menu("Sort Cursors", systemImage: "arrow.up.arrow.down") {
                        Picker("Sort By", selection: $model.galleryOrder) {
                            Text("Category").tag(AppModel.GalleryOrder.category)
                            Text("Name").tag(AppModel.GalleryOrder.name)
                            Text("Installed First").tag(AppModel.GalleryOrder.installed)
                        }
                        .pickerStyle(.inline)
                    }
                    .accessibilityLabel("Sort Cursors")
                    .disabled(model.isSearching)
                    .help(model.isSearching ? "Clear the search to sort all cursors" : "Sort cursors")
                }
                ToolbarItem {
                    Button("Settings", systemImage: "gearshape") { model.showsSettings.toggle() }
                        .symbolEffect(.rotate, value: model.showsSettings)
                        .help("Settings")
                        .popover(isPresented: $model.showsSettings, arrowEdge: .bottom) { SettingsView(model: model) }
                }
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            model.add(urls)
            return !urls.isEmpty
        } isTargeted: { isDropTarget = $0 }
        .overlay {
            ZStack {
                if isDropTarget {
                    Rectangle().fill(.background.opacity(0.7)).ignoresSafeArea().transition(.opacity)
                    RoundedRectangle(cornerRadius: 20).strokeBorder(.tint, style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [10, 10]))
                        .overlay { Label("Drop to add", systemImage: "cursorarrow.rays").font(.title2.weight(.semibold)) }
                        .padding(16)
                        .transition(.scale(1.04).combined(with: .opacity))
                }
            }
            .allowsHitTesting(false)
            .animation(Motion.settle, value: isDropTarget)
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
        panel.allowedContentTypes = [.image] + ["fletch", "cur", "ani", "cape", "zip"].compactMap { UTType(filenameExtension: $0) }
        panel.message = "Choose a picture, or cursor files from Windows or Mousecape. ZIP files work too."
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
