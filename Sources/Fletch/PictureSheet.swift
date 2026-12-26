import FletchCore
import SwiftUI

/// Turns a picture into a cursor: choose the point that clicks, then the size.
struct PictureSheet: View {
    let model: AppModel
    @State var draft: PictureDraft
    @Environment(\.dismiss) private var dismiss

    private let canvas = 280.0

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Drag the ring to the point that clicks")
                .font(.title2.weight(.semibold))
            HotspotPicker(image: draft.image, hotspot: $draft.hotspot)
                .frame(width: canvas, height: canvas)
                .frame(maxWidth: .infinity)
                .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12))
            Form {
                TextField("Name", text: $draft.name)
                Slider(value: $draft.length, in: PictureDraft.lengths) { Text("Size") }
                if draft.cutout != nil {
                    Toggle("Remove the background", isOn: $draft.usesCutout)
                        .onChange(of: draft.usesCutout) { draft.hotspot = draft.suggestedHotspot }
                }
            }
            HStack {
                Text("Point here to try it")
                    .font(.callout)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
                    .pointerStyle(trial)
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Use This Cursor") { model.add(draft) }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 460)
    }

    private var trial: PointerStyle {
        let ratio = draft.length / Double(max(draft.image.width, draft.image.height))
        let size = CGSize(width: Double(draft.image.width) * ratio, height: Double(draft.image.height) * ratio)
        return .image(Image(nsImage: NSImage(cgImage: draft.image, size: size)), hotSpot: UnitPoint(x: draft.hotspot.x, y: draft.hotspot.y))
    }
}

private struct HotspotPicker: View {
    let image: CGImage
    @Binding var hotspot: CGPoint
    @FocusState private var isFocused: Bool

    var body: some View {
        GeometryReader { proxy in
            let area = proxy.size
            let scale = min((area.width - 40) / Double(image.width), (area.height - 40) / Double(image.height))
            let size = CGSize(width: Double(image.width) * scale, height: Double(image.height) * scale)
            let origin = CGPoint(x: (area.width - size.width) / 2, y: (area.height - size.height) / 2)
            ZStack(alignment: .topLeading) {
                Image(decorative: image, scale: 1).resizable().interpolation(.high)
                    .frame(width: size.width, height: size.height)
                    .offset(x: origin.x, y: origin.y)
                Circle().strokeBorder(isFocused ? AnyShapeStyle(.tint) : AnyShapeStyle(.white), lineWidth: 2)
                    .background { Circle().strokeBorder(.black.opacity(0.6), lineWidth: 4).padding(-1) }
                    .overlay { Circle().fill(.red).frame(width: 4, height: 4) }
                    .frame(width: 26, height: 26)
                    .offset(x: origin.x + hotspot.x * size.width - 13, y: origin.y + hotspot.y * size.height - 13)
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                hotspot = CGPoint(x: min(max((drag.location.x - origin.x) / size.width, 0), 1),
                                  y: min(max((drag.location.y - origin.y) / size.height, 0), 1))
            })
            .focusable()
            .focused($isFocused)
            .focusEffectDisabled()
            .onMoveCommand { direction in
                let step = 0.01
                switch direction {
                case .left: hotspot.x = max(0, hotspot.x - step)
                case .right: hotspot.x = min(1, hotspot.x + step)
                case .up: hotspot.y = max(0, hotspot.y - step)
                case .down: hotspot.y = min(1, hotspot.y + step)
                @unknown default: break
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Click point")
            .accessibilityValue("\(Int(hotspot.x * 100)) percent across, \(Int(hotspot.y * 100)) percent down")
        }
    }
}
