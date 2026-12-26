import FletchCore
import SwiftUI

struct CursorsView: View {
    let model: AppModel
    /// The one under the pointer. It takes over the top of the window until the pointer leaves.
    @State private var tried: Choice?

    var body: some View {
        VStack(spacing: 0) {
            Stage(choice: tried ?? model.activeChoice)
            OptionsBar(model: model)
            Divider()
            ScrollView {
                LazyVGrid(columns: Tile.columns, spacing: 20) {
                    ForEach(model.choices) { choice in
                        Tile(choice: choice, isSelected: model.isActive(choice)) {
                            tried = nil
                            model.use(choice)
                        }
                            .onHover { inside in
                                if inside { tried = choice } else if tried?.id == choice.id { tried = nil }
                            }
                            .contextMenu {
                                Button("Use") { model.use(choice) }
                                if case .installed(let pack) = choice { PackActions(model: model, pack: pack) }
                            }
                    }
                    AddTile { FilePicker.choose(for: model) }
                }
                .padding(24)
            }
        }
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
    }
}

private struct PackActions: View {
    let model: AppModel
    let pack: Pack

    var body: some View {
        Button("Export…") { FilePicker.export(pack, from: model) }
        if model.canRemove(pack.folder) {
            Divider()
            Button("Move to Trash", role: .destructive) { model.remove(pack) }
        }
    }
}

/// One pack, large. Pointing at any of its cursors puts it on the real pointer.
struct Stage: View {
    let choice: Choice
    @Environment(\.colorScheme) private var scheme

    private let columns = [GridItem(.adaptive(minimum: 46), spacing: 4)]

    var body: some View {
        HStack(spacing: 28) {
            VStack(alignment: .leading, spacing: 4) {
                Text(choice.name)
                    .font(.largeTitle.bold())
                    .lineLimit(2)
                if let summary = choice.summary {
                    Text(summary).fixedSize(horizontal: false, vertical: true)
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
    }
}

private struct OptionsBar: View {
    let model: AppModel

    var body: some View {
        HStack {
            SizeSlider(model: model).frame(width: 220)
            Spacer(minLength: 0)
            Hint()
        }
        .padding(.horizontal, 28)
        .frame(height: 52)
    }
}

struct SizeSlider: View {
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
struct Tile: View {
    static let columns = [GridItem(.adaptive(minimum: 124, maximum: 180), spacing: 18)]

    let choice: Choice
    var isSelected = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Swatch(choice: choice)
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

struct Swatch: View {
    let choice: Choice
    var height = 96.0
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        CursorImage(choice: choice, role: .arrow, scale: .longestSide(height * 0.42))
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(choice.backdrop.color(scheme), in: .rect(cornerRadius: 10))
    }
}

private struct AddTile: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: "plus")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 96)
                    .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
                Text("Add Your Own").lineLimit(1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .help("Any picture, Windows cursors or a Mousecape cape. You can also drop it on this window.")
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
