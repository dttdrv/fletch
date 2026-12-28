import FletchCore
import SwiftUI

/// The first launch: the icon flies in, the real pointer changes, and a few more cursors are one click away.
struct Welcome: View {
    let model: AppModel
    let finish: () -> Void

    private enum Act { case empty, icon, pointer }

    @State private var act = Act.empty
    @State private var washes: [Wash] = []
    @State private var hops = 0
    @State private var hole = 0.0
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let coral = LinearGradient(colors: [Color(red: 1, green: 0.5, blue: 0.27), Color(red: 1, green: 0.25, blue: 0.08)], startPoint: .top, endPoint: .bottom)
    private static let stage = UnitPoint(x: 0.5, y: 0.34)

    var body: some View {
        let isInstalling = model.stage == .installing
        ZStack {
            Rectangle().fill(Self.coral)
            ForEach(washes) { $0 }
            VStack(spacing: 0) {
                ZStack {
                    if act == .pointer {
                        CursorImage(choice: model.activeChoice, role: .arrow, scale: .longestSide(120))
                            .hops(hops, height: 46)
                            .tryCursor(model.activeChoice, .arrow)
                            .transition(.scale(0.5).combined(with: .opacity))
                    } else {
                        FlyingIcon(isHere: act == .icon, flies: !Installation.hasJustInstalled && !reduceMotion)
                            .frame(width: 190, height: 190)
                            .transition(.scale(0.7).combined(with: .opacity))
                    }
                }
                .frame(height: 230)
                VStack(spacing: 8) {
                    Text(act == .pointer ? "Pick a cursor" : "Fletch").font(.system(size: 40, weight: .bold))
                    Text(act == .pointer ? "It works in every app and stays on after you quit Fletch." : isInstalling ? "Installing…" : "Change your cursor").font(.title3).opacity(0.8)
                }
                .id(act == .pointer)
                .opacity(act == .empty ? 0 : 1)
                .offset(y: act == .empty && !reduceMotion ? 18 : 0)
                .transition(.blurReplace)
                HStack(spacing: 14) {
                    ForEach(Array(model.packs.prefix(6).enumerated()), id: \.element.id) { place, pack in
                        Pick(choice: .installed(pack), isSelected: model.activePackID == pack.id) { choose(pack, at: place) }
                            .opacity(act == .pointer ? 1 : 0)
                            .scaleEffect(act == .pointer || reduceMotion ? 1 : 0.6)
                            .offset(y: act == .pointer || reduceMotion ? 0 : 30)
                            .animation(Motion.arrive.delay(0.35 + 0.05 * Double(place)), value: act)
                    }
                }
                .padding(.top, 34)
                Button(action: leave) { Text("See All \(model.count) Cursors").padding(.horizontal, 10) }
                    .keyboardShortcut(.defaultAction)
                    .controlSize(.extraLarge)
                    .padding(.top, 34)
                    .opacity(act == .pointer ? 1 : 0)
                    .animation(Motion.arrive.delay(0.8), value: act)
            }
            .disabled(act != .pointer)
        }
        .foregroundStyle(act == .pointer ? model.activeChoice.backdrop.ink(scheme) : .white)
        .mask { Iris(center: UnitPoint(x: 0.5, y: 0.9), openness: hole, isHole: true).fill(style: FillStyle(eoFill: true)) }
        .contentShape(.rect)
        .ignoresSafeArea()
        .task {
            withAnimation(Motion.arrive) { act = .icon }
            try? await Task.sleep(for: .seconds(1.7))
            if isInstalling { await Installation.install(orElse: model) } else { change() }
        }
    }

    /// The moment the real pointer changes.
    private func change() {
        model.putOnFirstPack()
        wash(from: Self.stage)
        withAnimation(Motion.arrive) { act = .pointer }
        hops += 1
    }

    private func choose(_ pack: Pack, at place: Int) {
        model.use(.installed(pack))
        wash(from: UnitPoint(x: 0.5 + (Double(place) - 2.5) * 0.09, y: 0.7))
        hops += 1
    }

    private func wash(from center: UnitPoint) {
        washes = washes.suffix(3) + [Wash(color: model.activeChoice.backdrop.color(scheme), center: center)]
    }

    private func leave() {
        model.stage = .ready
        withAnimation(reduceMotion ? .easeOut(duration: 0.2) : Wash.motion) { hole = 1 } completion: { finish() }
    }
}

/// A color that floods the window from a point.
private struct Wash: View, Identifiable {
    /// Leaves fast and lands softly.
    static let motion = Animation.timingCurve(0.32, 0.72, 0, 1, duration: 0.8)

    let id = UUID()
    let color: Color
    let center: UnitPoint
    @State private var openness = 0.0

    var body: some View {
        Rectangle().fill(color)
            .clipShape(Iris(center: center, openness: openness))
            .onAppear { withAnimation(Self.motion) { openness = 1 } }
    }
}

/// The three arrows of the app icon. The first one leads and the others catch up.
private struct FlyingIcon: View {
    let isHere: Bool
    let flies: Bool

    var body: some View {
        ZStack {
            ForEach([2, 1, 0], id: \.self) { layer in
                let isAway = flies && !isHere
                IconArrow()
                    .fill(.white.opacity([1, 0.55, 0.3][layer]))
                    .visualEffect { arrow, proxy in
                        // the arrow points to the top left, so it comes from the bottom right
                        let step = proxy.size.width * IconArrow.step * Double(layer) + (isAway ? 620 : 0)
                        return arrow.offset(x: step, y: step)
                    }
                    .animation(.spring(duration: 0.75, bounce: 0.32).delay(0.09 * Double(layer)), value: isHere)
            }
        }
    }
}

/// The arrow of `design/icon.svg`, without its trail.
private struct IconArrow: Shape {
    /// How far apart the arrows are, as a part of the whole.
    static let step = 65.05 / 600

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 292.5, y: 331))
        path.addLine(to: CGPoint(x: 425.9, y: 635.4))
        path.addQuadCurve(to: CGPoint(x: 499.7, y: 632.8), control: CGPoint(x: 466, y: 727))
        path.addLine(to: CGPoint(x: 529.4, y: 549.8))
        path.addQuadCurve(to: CGPoint(x: 549.8, y: 529.4), control: CGPoint(x: 534.8, y: 534.8))
        path.addLine(to: CGPoint(x: 632.8, y: 499.7))
        path.addQuadCurve(to: CGPoint(x: 635.4, y: 425.9), control: CGPoint(x: 727, y: 466))
        path.addLine(to: CGPoint(x: 331, y: 292.5))
        path.addQuadCurve(to: CGPoint(x: 292.5, y: 331), control: CGPoint(x: 262.4, y: 262.4))
        // the icon's arrows with their trail, centered
        let scale = rect.width / 600
        return path.applying(CGAffineTransform(translationX: -272, y: -272).concatenating(CGAffineTransform(scaleX: scale, y: scale)))
    }
}

private struct Pick: View {
    let choice: Choice
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovered = false
    @State private var hops = 0

    var body: some View {
        Button(action: action) {
            CursorImage(choice: choice, role: .arrow, scale: .longestSide(40))
                .hops(hops, height: 14)
                .frame(width: 76, height: 76)
                .background(.white.opacity(isHovered || isSelected ? 0.45 : 0.25), in: .rect(cornerRadius: 18))
                .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(lineWidth: 3).opacity(isSelected ? 0.9 : 0) }
                .animation(Motion.answer, value: isHovered)
                .animation(Motion.answer, value: isSelected)
                .contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .onHover { isHovered = $0; if $0 { hops += 1 } }
        .tryCursor(choice, .arrow)
        .help(choice.name)
        .accessibilityLabel(choice.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
