import FletchCore
import ImagePlayground
import ServiceManagement
import SwiftUI

/// The pack in use, everything there is to choose from, and one field that finds and makes cursors.
struct CursorsView: View {
    let model: AppModel
    @FocusState private var focus: Focus?
    /// Where the arrow keys are.
    @State private var marked: Choice.ID?

    enum Focus { case field, packs }

    static let margin = 20.0

    var body: some View {
        VStack(spacing: 0) {
            Show(model: model, choice: model.activeChoice)
                .padding(.horizontal, Self.margin)
                .padding(.top, 4)
            Packs(model: model, focus: $focus, marked: $marked)
                .safeAreaInset(edge: .bottom, spacing: 0) { bar.padding(16) }
        }
        .onChange(of: model.stage, initial: true) { if model.stage == .ready { focus = .field } }
        .onKeyPress(.escape) {
            guard model.isAdding || model.isSearching else { return .ignored }
            if model.isAdding { model.stopAdding() } else { model.query = "" }
            return .handled
        }
    }

    @ViewBuilder private var bar: some View {
        let bar = FinderBar(model: model, focus: $focus, marked: $marked)
        if #available(macOS 26, *) {
            bar.glassEffect(.regular.interactive(), in: .capsule)
        } else {
            bar.background(.regularMaterial, in: .capsule).shadow(color: .black.opacity(0.2), radius: 12, y: 4)
        }
    }
}

/// Lets the list melt away at the top and under the bar. The system's own effect ends in a visible line.
private enum SoftEdge {
    static let top = 28.0, bottom = 96.0, bar = 76.0

    static var mask: some View {
        VStack(spacing: 0) {
            fade(from: .top).frame(height: top)
            Color.black
            fade(from: .bottom).frame(height: bottom)
        }
        .ignoresSafeArea()
    }

    private static func fade(from edge: UnitPoint) -> LinearGradient {
        // eased at both ends, a straight ramp shows where it starts
        let stops = stride(from: 0.0, through: 1, by: 0.125).map { Gradient.Stop(color: .black.opacity($0 * $0 * (3 - 2 * $0)), location: $0) }
        return LinearGradient(stops: stops, startPoint: edge, endPoint: edge == .top ? .bottom : .top)
    }

    /// Starts where a tile is half gone, so one that can still be picked stays sharp. `height` ends above the bar.
    static func blur(at y: Double, in height: Double) -> Double {
        let depth = max(1 - y / (1.5 * top), 1 - (height + bar - y) / bottom, 0)
        return 8 * depth * depth
    }
}

/// Finds a cursor, or makes one from a color, a picture or a link.
private struct FinderBar: View {
    @Bindable var model: AppModel
    @FocusState.Binding var focus: CursorsView.Focus?
    @Binding var marked: Choice.ID?

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                if model.isAdding {
                    ProgressView().controlSize(.small).transition(.scale(0.6).combined(with: .opacity))
                } else {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary).transition(.scale(0.6).combined(with: .opacity))
                }
            }
            .frame(width: 20)
            .animation(Motion.settle, value: model.isAdding)
            TextField("Type “pizza” or “pink”, or paste a picture or link", text: $model.query)
                .textFieldStyle(.plain)
                .font(.title3)
                .focused($focus, equals: .field)
                .onSubmit { submit() }
                .onChange(of: focus) {
                    // a field that gets the focus selects its text, and the second letter someone types would replace the first
                    if focus == .field { (NSApp.keyWindow?.firstResponder as? NSText)?.moveToEndOfDocument(nil) }
                }
                .onKeyPress(.downArrow) {
                    marked = model.shown.first?.choices.first?.id
                    focus = .packs
                    return .handled
                }
            if model.isAdding {
                Button("Stop", systemImage: "xmark.circle.fill") { model.stopAdding() }
                    .foregroundStyle(.secondary)
                    .help("Stop")
            } else if model.isSearching {
                Button("Clear", systemImage: "xmark.circle.fill") { model.query = "" }
                    .foregroundStyle(.secondary)
            }
            Button("Choose a File", systemImage: "plus") { FilePicker.choose(for: model) }
                .font(.title3)
                .help("A picture, Windows cursors, a Mousecape cape or a ZIP file. You can also drop it on this window.")
        }
        .buttonStyle(.borderless)
        .labelStyle(.iconOnly)
        .padding(.horizontal, 18)
        .frame(height: 48)
        .frame(maxWidth: 520)
        .contentShape(.capsule)
        .onTapGesture { focus = .field }
    }

    private func submit() {
        if model.isLink { model.addLink() } else if let first = model.found.first?.choices.first { model.use(first) }
        focus = .field
    }
}

private struct Packs: View {
    let model: AppModel
    @FocusState.Binding var focus: CursorsView.Focus?
    @Binding var marked: Choice.ID?
    @State private var position = ScrollPosition(edge: .top)
    /// The first tiles come in one after the other. The ones made later, by scrolling, are simply there.
    @State private var hasArrived = false
    @Namespace private var selection

    private static let spacing = 16.0, narrowestTile = 136.0

    var body: some View {
        let shelves = model.shown
        GeometryReader { proxy in
            let columns = max(1, Int((proxy.size.width - 2 * CursorsView.margin + Self.spacing) / (Self.narrowestTile + Self.spacing)))
            ScrollViewReader { scroller in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 28) {
                        if model.hasChosenColors {
                            Notice("The pointer colors in System Settings cover these cursors.") {
                                Link("Open Settings", destination: SystemPointer.settingsPage).help("Click Reset Colors there")
                            }
                        }
                        if model.isBlockedAtLogin {
                            Notice("Fletch is off in Login Items, so a restart brings the old pointer back.") {
                                Button("Turn On") { SMAppService.openSystemSettingsLoginItems() }
                            }
                        }
                        if model.isSearching { Making(model: model, foundNothing: shelves.isEmpty) }
                        ForEach(shelves) { shelf in
                            VStack(alignment: .leading, spacing: 12) {
                                Text(shelf.id.prefix(1).uppercased() + shelf.id.dropFirst()).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Self.spacing), count: columns), spacing: 18) {
                                    ForEach(Array(shelf.choices.enumerated()), id: \.element.id) { place, choice in
                                        tile(choice, wait: 0.03 * Double(min(place / columns * 2 + place % columns, 14)))
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, CursorsView.margin)
                    .padding(.top, 20)
                    .padding(.bottom, 20)
                    .animation(Motion.settle, value: model.activePackID)
                    .animation(Motion.settle, value: model.packs.map(\.id))
                }
                .task(id: model.stage) {
                    guard model.stage == .ready else { return }
                    try? await Task.sleep(for: .seconds(1))
                    hasArrived = true
                }
                .scrollPosition($position)
                // the best results come first
                .onChange(of: model.query) { position.scrollTo(edge: .top) }
                .mask { SoftEdge.mask }
                .focusable()
                .focused($focus, equals: .packs)
                .focusEffectDisabled()
                .onMoveCommand { direction in
                    let place = marked.flatMap { mark in shelves.contains { $0.choices.contains { $0.id == mark } } ? mark : nil }
                    guard let next = shelves.neighbor(of: place ?? model.activeChoice.id, direction, columns: columns) else { return }
                    marked = next
                    scroller.scrollTo(next)
                }
                .onKeyPress(keys: [.return, .space]) { _ in
                    guard let choice = shelves.lazy.flatMap(\.choices).first(where: { $0.id == marked }) else { return .ignored }
                    model.use(choice)
                    return .handled
                }
                // typing anywhere is a search
                .onKeyPress(characters: .alphanumerics.union(.symbols).union(.punctuationCharacters), phases: .down) { press in
                    guard press.modifiers.isSubset(of: .shift) else { return .ignored }
                    model.query += press.characters
                    focus = .field
                    return .handled
                }
            }
        }
    }

    private func tile(_ choice: Choice, wait: Double) -> some View {
        Tile(choice: choice, isSelected: model.isActive(choice), isMarked: focus == .packs && marked == choice.id, isBusy: model.isBusy(choice), selection: selection) {
            marked = nil
            model.use(choice)
        }
        .modifier(Arrival(isOpen: model.stage == .ready, wait: wait, isHere: hasArrived))
        .transition(.scale(0.9).combined(with: .opacity))
        .contextMenu { TileActions(model: model, choice: choice) }
        .visualEffect { tile, proxy in
            let list = proxy.bounds(of: .scrollView(axis: .vertical)) ?? .zero
            return tile.blur(radius: SoftEdge.blur(at: proxy.size.height / 2 - list.minY, in: list.height))
        }
    }
}

private struct Arrival: ViewModifier {
    let isOpen: Bool
    let wait: Double
    @State var isHere: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(isHere ? 1 : 0)
            .offset(y: isHere || reduceMotion ? 0 : 16)
            .onChange(of: isOpen, initial: true) {
                if isOpen, !isHere { withAnimation(Motion.arrive.delay(wait)) { isHere = true } }
            }
    }
}

/// What a search can still lead to when the cursor does not exist yet.
private struct Making: View {
    let model: AppModel
    let foundNothing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if model.isLink {
                Button("Get the Cursor from This Link") { model.addLink() }
            } else {
                if foundNothing { Text("No cursor matches “\(model.queryLabel)”.").foregroundStyle(.secondary) }
                if #available(macOS 15.1, *) { DrawButton(model: model) }
            }
        }
        .controlSize(.large)
    }
}

/// macOS draws what someone describes.
@available(macOS 15.1, *)
private struct DrawButton: View {
    let model: AppModel
    @State private var isDrawing = false
    @Environment(\.supportsImagePlayground) private var canDraw

    var body: some View {
        if canDraw {
            Button("Draw “\(model.queryLabel)” with Image Playground", systemImage: "sparkles") { isDrawing = true }
                .imagePlaygroundSheet(isPresented: $isDrawing, concept: model.query) { model.add([$0]) }
        }
    }
}

private extension [Shelf] {
    /// The next tile in a direction. Up and down keep the column, also from one shelf to the next.
    func neighbor(of id: Choice.ID, _ direction: MoveCommandDirection, columns: Int) -> Choice.ID? {
        let rows = flatMap { shelf in
            stride(from: 0, to: shelf.choices.count, by: columns).map { shelf.choices[$0..<Swift.min($0 + columns, shelf.choices.count)].map(\.id) }
        }
        guard let row = rows.firstIndex(where: { $0.contains(id) }), let column = rows[row].firstIndex(of: id) else { return first?.choices.first?.id }
        let all = rows.flatMap(\.self), place = all.firstIndex(of: id)!
        switch direction {
        case .left: return all[Swift.max(place - 1, 0)]
        case .right: return all[Swift.min(place + 1, all.count - 1)]
        case .up, .down:
            let next = rows[Swift.min(Swift.max(row + (direction == .up ? -1 : 1), 0), rows.count - 1)]
            return next[Swift.min(column, next.count - 1)]
        @unknown default: return id
        }
    }
}

/// Something outside Fletch that keeps the cursors from working.
private struct Notice<Remedy: View>: View {
    let text: String
    let remedy: Remedy

    init(_ text: String, @ViewBuilder remedy: () -> Remedy) {
        self.text = text
        self.remedy = remedy()
    }

    var body: some View {
        HStack {
            Label(text, systemImage: "exclamationmark.triangle")
            Spacer()
            remedy
        }
        .padding(12)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12))
    }
}

private struct TileActions: View {
    let model: AppModel
    let choice: Choice

    var body: some View {
        if let source = choice.source { Link("See the Original Artwork", destination: source) }
        if case .installed(let pack) = choice {
            if pack.isPicture { Button("Edit…") { model.edit(pack) } }
            Button("Export…") { FilePicker.export(pack, from: model) }
            if model.canRemove(pack.folder) {
                Divider()
                Button("Move to Trash", role: .destructive) { model.remove(pack) }
            }
        }
    }
}

/// Gray until it matters: the pack under the pointer and the one in use show their color.
private struct Tile: View {
    let choice: Choice
    let isSelected: Bool
    let isMarked: Bool
    let isBusy: Bool
    let selection: Namespace.ID
    let action: () -> Void
    @State private var isHovered = false
    @Environment(\.colorScheme) private var scheme

    private var showsColor: Bool { isHovered || isSelected || isMarked }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                CursorImage(choice: choice, role: .arrow, scale: .longestSide(46))
                    .scaleEffect(isHovered ? 1.12 : 1)
                    .animation(Motion.settle, value: isHovered)
                    .frame(maxWidth: .infinity)
                    .frame(height: 104)
                    .background {
                        RoundedRectangle(cornerRadius: 14).fill(.quaternary.opacity(0.6))
                        RoundedRectangle(cornerRadius: 14).fill(choice.backdrop.color(scheme))
                            .opacity(showsColor ? 1 : 0)
                            .animation(Motion.answer, value: showsColor)
                    }
                    .overlay(alignment: .bottomTrailing) { if isBusy { ProgressView().controlSize(.small).padding(8) } }
                    .overlay {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 18).strokeBorder(.tint, lineWidth: 3).matchedGeometryEffect(id: "ring", in: selection).transition(.identity).padding(-5)
                        } else if isMarked {
                            RoundedRectangle(cornerRadius: 18).strokeBorder(.secondary, lineWidth: 3).padding(-5)
                        }
                    }
                Text(choice.name).lineLimit(1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .focusable(false)
        .onHover { isHovered = $0 }
        .tryCursor(choice, .arrow)
        .accessibilityLabel(choice.name)
        .accessibilityHint(choice.summary ?? "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Motion.answer, value: configuration.isPressed)
    }
}

/// The pack in use, large. Pointing at any of its cursors puts it on the real pointer.
private struct Show: View {
    let model: AppModel
    let choice: Choice
    @State private var hops = 0
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text(choice.name).font(.title.bold()).lineLimit(2)
                if let summary = choice.summary { Text(summary).lineLimit(2).fixedSize(horizontal: false, vertical: true) }
                if let credit = choice.credit { Text(credit).font(.caption).opacity(0.75).lineLimit(1) }
                if case .installed(let pack) = choice {
                    if pack.manifest.color != nil { ColorChoice(model: model, pack: pack).padding(.top, 8) }
                    if pack.isPicture { Button("Edit…") { model.edit(pack) }.padding(.top, 8) }
                }
            }
            .frame(width: 240, alignment: .leading)
            CursorImage(choice: choice, role: .arrow, scale: .longestSide(84))
                .hops(hops, height: 26)
                .frame(width: 110, height: 140)
                .tryCursor(choice, .arrow)
                .accessibilityHidden(true)
            others
        }
        .foregroundStyle(choice.backdrop.ink(scheme))
        .padding(.horizontal, 24)
        .frame(height: 196)
        .background(choice.backdrop.color(scheme), in: .rect(cornerRadius: 20))
        .animation(.easeOut(duration: 0.2), value: choice.id)
        .onChange(of: choice.id) { hops += 1 }
    }

    /// As many as fit. The most common ones come first.
    private var others: some View {
        GeometryReader { proxy in
            let columns = max(1, Int(proxy.size.width / 46)), rows = Int(proxy.size.height / 44)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: columns), spacing: 2) {
                ForEach(choice.roles.filter { $0 != .arrow }.prefix(columns * rows), id: \.self) { role in
                    CursorImage(choice: choice, role: role)
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .contentShape(.rect)
                        .tryCursor(choice, role)
                        .help(role.title)
                        .accessibilityLabel(role.title)
                }
            }
            .frame(maxHeight: .infinity)
        }
    }
}

/// The pack's own color, a few more, and any other.
private struct ColorChoice: View {
    let model: AppModel
    let pack: Pack
    @Namespace private var selection

    var body: some View {
        let original = pack.manifest.color.flatMap(PointerColor.init(_:)), chosen = pack.color.flatMap(PointerColor.init(_:))
        HStack(spacing: 2) {
            dot(original?.color ?? .gray, "Original", isSelected: chosen.map { original?.resembles($0) == true } ?? true) { model.setColor(nil, of: pack) }
            ForEach(PointerColor.all.prefix(9).filter { original?.resembles($0) != true }, id: \.hex) { color in
                dot(color.color, color.name, isSelected: pack.color == color.hex) { model.setColor(color.hex, of: pack) }
            }
            ColorPicker("Any Color", selection: Binding { (chosen ?? original)?.color ?? .gray } set: { model.setColor(NSColor($0).hex, of: pack) }, supportsOpacity: false)
                .labelsHidden()
                .controlSize(.small)
                .help("Any Color")
        }
        .animation(Motion.settle, value: pack.color)
    }

    private func dot(_ color: Color, _ name: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Circle().fill(color)
                .strokeBorder(.white.opacity(0.7), lineWidth: 1)
                .frame(width: 16, height: 16)
                .padding(2)
                .overlay { if isSelected { Circle().strokeBorder(lineWidth: 1.5).matchedGeometryEffect(id: "ring", in: selection).transition(.identity) } }
                .contentShape(.circle)
        }
        .buttonStyle(PressStyle())
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
