import FletchCore
import SwiftUI

struct CursorsView: View {
    let model: AppModel
    /// The one under the pointer. It takes over the top of the window until the pointer leaves.
    @State private var tried: Choice?

    var body: some View {
        VStack(spacing: 0) {
            Stage(model: model, shown: tried ?? model.activeChoice)
            OptionsBar(model: model)
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 32) {
                    ForEach(Array(model.shelves.enumerated()), id: \.element.id) { index, shelf in
                        VStack(alignment: .leading, spacing: 14) {
                            Text(shelf.id.capitalized).font(.title2.bold())
                            LazyVGrid(columns: Tile.columns, spacing: 20) {
                                if index == 0 { tile(.system) }
                                ForEach(shelf.choices, content: tile)
                            }
                        }
                    }
                    if let problem = model.galleryProblem { GalleryProblem(model: model, problem: problem) }
                }
                .padding(24)
            }
        }
    }

    private func tile(_ choice: Choice) -> some View {
        Tile(choice: choice, isSelected: model.isActive(choice), isBusy: model.isBusy(choice)) {
            tried = nil
            model.use(choice)
        }
        .onHover { inside in
            if inside { tried = choice } else if tried?.id == choice.id { tried = nil }
        }
        .contextMenu { TileActions(model: model, choice: choice) }
    }
}

/// The packs on this Mac still work without a connection.
private struct GalleryProblem: View {
    let model: AppModel
    let problem: String

    var body: some View {
        HStack(spacing: 12) {
            Text(problem).foregroundStyle(.secondary)
            Button("Try Again") { Task { await model.refreshGallery() } }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct TileActions: View {
    let model: AppModel
    let choice: Choice

    var body: some View {
        Button("Use") { model.use(choice) }
        if let source = choice.source { Link("See the Original Artwork", destination: source) }
        if case .installed(let pack) = choice {
            Button("Export…") { FilePicker.export(pack, from: model) }
            if model.canRemove(pack.folder) {
                Divider()
                Button("Move to Trash", role: .destructive) { model.remove(pack) }
            }
        }
    }
}

/// One pack, large. Pointing at any of its cursors puts it on the real pointer.
private struct Stage: View {
    let model: AppModel
    let shown: Choice
    /// Every cursor of an online pack. The gallery's list only carries three.
    @State private var sample: Pack?
    @Environment(\.colorScheme) private var scheme

    private let columns = [GridItem(.adaptive(minimum: 46), spacing: 4)]

    private var choice: Choice {
        if case .online(let item) = shown, let sample, sample.id == item.id { .installed(sample) } else { shown }
    }

    var body: some View {
        HStack(spacing: 28) {
            VStack(alignment: .leading, spacing: 4) {
                Text(choice.name)
                    .font(.largeTitle.bold())
                    .lineLimit(2)
                if let summary = choice.summary {
                    Text(summary).fixedSize(horizontal: false, vertical: true)
                }
                if let credit = choice.credit {
                    Text(credit).font(.caption).opacity(0.75).lineLimit(2).padding(.top, 4)
                }
            }
            .frame(width: 190, alignment: .leading)
            CursorImage(choice: choice, role: .arrow, scale: .longestSide(84))
                .frame(width: 112, height: 150)
                .tryCursor(choice, .arrow)
                .accessibilityHidden(true)
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(choice.roles.filter { $0 != .arrow }, id: \.self) { role in
                    CursorImage(choice: choice, role: role)
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .contentShape(.rect)
                        .tryCursor(choice, role)
                        .help(role.title)
                        .accessibilityLabel(role.title)
                }
            }
        }
        .foregroundStyle(choice.backdrop.ink(scheme))
        .padding(.horizontal, 28)
        .padding(.bottom, 20)
        .frame(height: 220)
        .background {
            choice.backdrop.color(scheme)
                .ignoresSafeArea(edges: .top)
                .animation(.easeOut(duration: 0.2), value: choice.id)
        }
        .task(id: shown.id) {
            // only for a pack someone stops at
            guard (try? await Task.sleep(for: .milliseconds(150))) != nil else { return }
            if let pack = await model.sample(of: shown), !Task.isCancelled { sample = pack }
        }
    }
}

private struct OptionsBar: View {
    let model: AppModel

    var body: some View {
        HStack(spacing: 16) {
            SizeSlider(model: model).frame(width: 200)
            Spacer(minLength: 0)
            if model.hasChosenColors {
                Text("The pointer colors of your Mac can hide these cursors.").foregroundStyle(.secondary)
                Link("Reset Them", destination: SystemPointer.settingsPage).help("Opens System Settings. Click Reset Colors there.")
            } else {
                Text("Point at one to try it. Click to keep it.").foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button("Add Your Own…") { FilePicker.choose(for: model) }
                .help("Any picture, Windows cursors or a Mousecape cape. You can also drop it on this window.")
        }
        .padding(.horizontal, 28)
        .frame(height: 52)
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
        .help("The pointer size of your Mac")
    }
}

/// One arrow on its colour, with the name under it.
private struct Tile: View {
    static let columns = [GridItem(.adaptive(minimum: 124, maximum: 180), spacing: 18)]

    let choice: Choice
    let isSelected: Bool
    let isBusy: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Swatch(choice: choice)
                    .overlay(alignment: .bottomTrailing) { if isBusy { ProgressView().controlSize(.small).padding(8) } }
                    .overlay {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 14).strokeBorder(.tint, lineWidth: 3).padding(-5)
                        }
                    }
                Text(choice.name).lineLimit(1)
            }
            .contentShape(.rect)
            .contentShape(.focusEffect, .rect(cornerRadius: 10))
        }
        .buttonStyle(PressStyle())
        .tryCursor(choice, .arrow)
        .accessibilityLabel(choice.name)
        .accessibilityHint(choice.summary ?? "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct Swatch: View {
    let choice: Choice
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        CursorImage(choice: choice, role: .arrow, scale: .longestSide(40))
            .frame(maxWidth: .infinity)
            .frame(height: 96)
            .background(choice.backdrop.color(scheme), in: .rect(cornerRadius: 10))
    }
}

private struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
