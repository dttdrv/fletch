import FletchCore
import SwiftUI

/// The gallery on GitHub: packs and plugins that did not come with the app.
struct DiscoverView: View {
    private static let packColumns = Array(repeating: GridItem(.flexible(), spacing: 18), count: 4)

    @Bindable var model: AppModel
    @State private var search = ""
    @State private var opened: [String] = []
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        NavigationStack(path: $opened) {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    HStack {
                        Picker("Show", selection: $model.shelf) {
                            ForEach(Shelf.allCases, id: \.self) { Text($0.rawValue.capitalized) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                        .disabled(!search.isEmpty)
                        Spacer()
                        TextField("Search", text: $search)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 200)
                            .focused($isSearchFocused)
                            .onExitCommand { search = "" }
                    }
                    content
                }
                .padding(24)
            }
            .overlay { if model.online.isEmpty { emptyState } }
            .navigationDestination(for: String.self) { id in
                if let item = model.online.first(where: { $0.id == id }) { PackDetail(model: model, item: item) }
            }
        }
        .onChange(of: model.isSearching, initial: true) {
            guard model.isSearching else { return }
            model.isSearching = false
            opened = []
            isSearchFocused = true
        }
    }

    @ViewBuilder
    private var content: some View {
        let items = model.newOnline
        if !search.isEmpty {
            let found = items.filter { item in
                [item.name, item.author, item.summary ?? "", item.category ?? ""].contains { $0.localizedCaseInsensitiveContains(search) }
            }
            if found.isEmpty { ContentUnavailableView.search(text: search).frame(maxWidth: .infinity) } else { results(found) }
        } else if model.shelf != .all {
            results(items.filter(model.shelf.holds))
        } else {
            let featured = items.filter { $0.isFeatured == true }
            if !featured.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 18), count: 3)) {
                    ForEach(featured) { PackTile(model: model, item: $0, height: 190) }
                }
            }
            section(.plugins, items, showing: 3)
            ForEach([Shelf.minimal, .playful, .classic], id: \.self) { section($0, items.filter { $0.isFeatured != true }, showing: 4) }
        }
    }

    /// One row of a shelf. The rest is one click away.
    @ViewBuilder
    private func section(_ shelf: Shelf, _ items: [Gallery.Item], showing count: Int) -> some View {
        let items = items.filter(shelf.holds)
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text(shelf.rawValue.capitalized).font(.title2.bold())
                    Spacer()
                    if items.count > count { Button("See All") { model.shelf = shelf }.buttonStyle(.link) }
                }
                results(Array(items.prefix(count)))
            }
        }
    }

    @ViewBuilder
    private func results(_ items: [Gallery.Item]) -> some View {
        let packs = items.filter { $0.kind == .pack }
        let plugins = items.filter { $0.kind == .plugin }
        if !packs.isEmpty {
            LazyVGrid(columns: Self.packColumns, spacing: 24) { ForEach(packs) { PackTile(model: model, item: $0) } }
        }
        if !plugins.isEmpty {
            LazyVGrid(columns: PluginCard.columns, spacing: 24) {
                ForEach(plugins) { item in
                    if let manifest = item.plugin { PluginCard(model: model, manifest: manifest, item: item) }
                }
            }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if let problem = model.galleryProblem {
            ContentUnavailableView {
                Label("The gallery is not available", systemImage: "wifi.slash")
            } description: {
                Text(problem)
            } actions: {
                Button("Try Again") { Task { await model.refreshGallery() } }
            }
        } else {
            ProgressView()
        }
    }
}

private struct PackTile: View {
    let model: AppModel
    let item: Gallery.Item
    var height = 120.0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            NavigationLink(value: item.id) { Swatch(choice: .online(item), height: height) }
                .buttonStyle(PressStyle())
                .tryCursor(.online(item), .arrow)
                .accessibilityLabel(item.name)
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.name).font(.headline).lineLimit(1)
                    Text(item.author).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                UseButton(model: model, item: item)
            }
        }
        .help(item.summary ?? "")
    }
}

/// Downloads the pack if it has to, and puts it on the pointer.
private struct UseButton: View {
    let model: AppModel
    let item: Gallery.Item

    var body: some View {
        if model.busy.contains(item.id) {
            ProgressView().controlSize(.small)
        } else {
            switch model.availability(of: item) {
            case .missing:
                Button("Use") { model.use(.online(item)) }
            case .outdated:
                Button("Update") { Task { await model.download(item) } }
            case .installed:
                if let pack = model.packs.first(where: { $0.id == item.id }) {
                    let isActive = pack.id == model.activePackID
                    Button(isActive ? "In Use" : "Use") { model.use(.installed(pack)) }.disabled(isActive)
                }
            }
        }
    }
}

private struct PackDetail: View {
    let model: AppModel
    let item: Gallery.Item
    /// Every cursor of the pack. The list only carries a few.
    @State private var sample: Pack?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Stage(choice: sample.map(Choice.installed) ?? .online(item))
            HStack(alignment: .firstTextBaseline, spacing: 32) {
                fact("Made by", item.author)
                if let license = item.license { fact("License", license) }
                if let sample { fact("Cursors", "\(sample.manifest.cursors.count)") }
                fact("Download", item.bytes.formatted(.byteCount(style: .file)))
                Spacer()
                UseButton(model: model, item: item).controlSize(.large).buttonStyle(.borderedProminent)
            }
            .padding(28)
            if let source = item.source.flatMap(URL.init(string:)), source.scheme == "https" {
                Link("See the original artwork", destination: source).padding(.horizontal, 28)
            }
            Spacer()
        }
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .task { sample = await model.sample(of: item) }
    }

    private func fact(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value)
        }
        .accessibilityElement(children: .combine)
    }
}
