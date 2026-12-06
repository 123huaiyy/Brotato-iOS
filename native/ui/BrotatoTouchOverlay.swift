import SwiftUI
import UIKit

// Minimalist Stardew-style virtual overlay for Brotato-iOS:
// - Clean translucent left analog stick + minimalist circular buttons
// - Right-edge floating utility bar (Hide / Gear / 60·120f RAM pill)
// - Live drag-and-drop layout editor + auto-hide when physical gamepad connects

struct BrotatoHudHitRectsKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

extension View {
    func brotatoHitRegion(_ id: String) -> some View {
        background(
            GeometryReader { geo in
                Color.clear.preference(key: BrotatoHudHitRectsKey.self, value: [id: geo.frame(in: .global)])
            }
        )
    }
}

struct BrotatoRootOverlayView: View {
    @ObservedObject var hostState: BrotatoOverlayState
    @ObservedObject var store: BrotatoSettingsStore = .shared

    private var visibleControls: [BrotatoVirtualControlItem] {
        guard !hostState.isHudHidden && !hostState.controllerConnected else { return [] }
        return store.settings.controls.filter { $0.visible }
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if hostState.isEditingLayout {
                    BrotatoLayoutEditorView(hostState: hostState, store: store, canvasSize: geo.size)
                } else {
                    ForEach(visibleControls) { item in
                        let px = CGFloat(item.normX) * geo.size.width
                        let py = CGFloat(item.normY) * geo.size.height
                        BrotatoLiveControlView(
                            item: item,
                            globalScale: CGFloat(store.settings.hudScale)
                        )
                        .opacity(max(0.15, min(1.0, store.settings.hudOpacity * item.opacityScale)))
                        .brotatoHitRegion("ctrl_\(item.id)")
                        .position(x: px, y: py)
                    }

                    // Right-edge floating minimalist bar (matches StardewValley-iOS ergonomics!)
                    HStack {
                        Spacer()
                        VStack(spacing: 8) {
                            // 1. Hide / Show toggle pill
                            Button {
                                withAnimation(.easeInOut(duration: 0.16)) {
                                    hostState.isHudHidden.toggle()
                                }
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: hostState.isHudHidden ? "chevron.left" : "eye.slash")
                                        .font(.system(size: 10, weight: .bold))
                                    Text(hostState.isHudHidden ? "展开" : "隐藏")
                                        .font(.system(size: 10, weight: .semibold))
                                }
                                .foregroundColor(Color(red: 0.96, green: 0.93, blue: 0.86))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(
                                    Capsule()
                                        .fill(Color(red: 0.12, green: 0.13, blue: 0.16).opacity(hostState.isHudHidden ? 0.45 : 0.82))
                                        .overlay(Capsule().stroke(Color(red: 0.86, green: 0.68, blue: 0.34).opacity(0.65), lineWidth: 1))
                                )
                            }
                            .brotatoHitRegion("bar_hide")

                            // 2. Gear button -> Mod Manager / Workshop / Settings Hub
                            Button {
                                BrotatoOverlayHost.shared.openModManager()
                            } label: {
                                ZStack {
                                    Circle()
                                        .fill(
                                            LinearGradient(
                                                colors: [Color(red: 0.22, green: 0.24, blue: 0.29), Color(red: 0.11, green: 0.12, blue: 0.15)],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            )
                                        )
                                        .frame(width: 42, height: 42)
                                        .overlay(Circle().stroke(Color(red: 0.92, green: 0.72, blue: 0.32), lineWidth: 1.6))
                                        .shadow(color: .black.opacity(0.45), radius: 4, x: 0, y: 2)

                                    Image(systemName: "gearshape.fill")
                                        .font(.system(size: 19, weight: .semibold))
                                        .foregroundColor(Color(red: 0.98, green: 0.90, blue: 0.66))
                                }
                            }
                            .opacity(hostState.isHudHidden ? 0.42 : 0.92)
                            .brotatoHitRegion("bar_gear")

                            // 3. FPS & RAM telemetry pill (tap to quick-toggle 60 <-> 120 FPS!)
                            Button {
                                let nextFps = store.settings.targetFPS >= 120 ? 60 : 120
                                store.setTargetFPS(nextFps)
                                hostState.showToast("已切换帧率上限：\(nextFps) FPS" + (nextFps >= 120 ? " (ProMotion + 2D插值)" : " (省电模式)"))
                            } label: {
                                let is120 = store.settings.targetFPS >= 120
                                let accent = is120
                                    ? Color(red: 0.45, green: 0.92, blue: 0.68)
                                    : Color(red: 0.88, green: 0.82, blue: 0.62)
                                let fpsText = hostState.liveFps > 0 ? "\(hostState.liveFps)f" : "\(store.settings.targetFPS)f"
                                let ramText = hostState.liveMemoryShortText.isEmpty ? "" : "·\(hostState.liveMemoryShortText)"
                                HStack(spacing: 3) {
                                    Image(systemName: is120 ? "bolt.fill" : "gauge.medium")
                                        .font(.system(size: 9, weight: .bold))
                                    Text("\(fpsText)\(ramText)")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .monospacedDigit()
                                }
                                .foregroundColor(accent)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 5)
                                .background(
                                    Capsule()
                                        .fill(Color(red: 0.10, green: 0.11, blue: 0.14).opacity(hostState.isHudHidden ? 0.42 : 0.84))
                                        .overlay(Capsule().stroke(accent.opacity(0.68), lineWidth: 1))
                                )
                            }
                            .brotatoHitRegion("bar_fps")
                        }
                        .padding(.trailing, max(12, geo.safeAreaInsets.trailing + 4))
                        .padding(.top, 12)
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                }

                // Subtle non-blocking toast banner
                if let toast = hostState.toastMessage {
                    VStack {
                        Text(toast)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(
                                Capsule()
                                    .fill(Color.black.opacity(0.78))
                                    .overlay(Capsule().stroke(Color(red: 0.92, green: 0.72, blue: 0.32).opacity(0.7), lineWidth: 1))
                            )
                            .padding(.top, 14)
                        Spacer()
                    }
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }
            }
            .onPreferenceChange(BrotatoHudHitRectsKey.self) { rects in
                BrotatoOverlayHost.shared.updateHitRects(rects, isEditing: hostState.isEditingLayout)
            }
        }
        .edgesIgnoringSafeArea(.all)
    }
}

// MARK: - Minimalist Virtual Joystick & Action Button

// Tracks latest non-zero movement direction so pressing the Attack/Aim stick
// without dragging immediately fires along the player's facing vector.
private final class BrotatoStickTracker {
    static var lastMoveX: Float = 1.0
    static var lastMoveY: Float = 0.0
}

private struct BrotatoLiveControlView: View {
    let item: BrotatoVirtualControlItem
    let globalScale: CGFloat

    var body: some View {
        let s = max(0.6, min(1.6, CGFloat(item.scale) * globalScale))
        switch item.kind {
        case .moveJoystick:
            BrotatoAnalogStickView(
                radius: 50 * s,
                axisX: 0,
                axisY: 1,
                accent: Color(red: 0.96, green: 0.84, blue: 0.56),
                isAttackAimStick: false
            )
        case .aimJoystick:
            BrotatoAnalogStickView(
                radius: 50 * s,
                axisX: 2,
                axisY: 3,
                accent: Color(red: 0.98, green: 0.44, blue: 0.36),
                isAttackAimStick: true
            )
        case .button:
            BrotatoActionButtonView(item: item, diameter: 52 * s)
        }
    }
}

private struct BrotatoAnalogStickView: View {
    let radius: CGFloat
    let axisX: Int32
    let axisY: Int32
    let accent: Color
    let isAttackAimStick: Bool

    @State private var knobOffset: CGSize = .zero
    @State private var isDragging: Bool = false

    var body: some View {
        let outer = radius * 2
        let knob = radius * 0.84
        let maxTravel = radius * 0.74

        ZStack {
            Circle()
                .fill(Color.black.opacity(isDragging ? 0.38 : 0.26))
                .overlay(
                    Circle()
                        .stroke(accent.opacity(isDragging ? 0.86 : 0.48), lineWidth: isAttackAimStick ? 1.8 : 1.5)
                )
                .frame(width: outer, height: outer)

            // Subtle crosshairs
            Circle()
                .stroke(Color.white.opacity(0.14), lineWidth: 1)
                .frame(width: outer * 0.46, height: outer * 0.46)

            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [accent.opacity(isDragging ? 0.90 : 0.64), accent.opacity(isDragging ? 0.50 : 0.30)],
                            center: .center,
                            startRadius: 2,
                            endRadius: knob * 0.6
                        )
                    )
                    .overlay(Circle().stroke(Color.white.opacity(0.70), lineWidth: 1.2))
                    .frame(width: knob, height: knob)

                if isAttackAimStick {
                    VStack(spacing: 1) {
                        Image(systemName: "scope")
                            .font(.system(size: max(12, knob * 0.34), weight: .bold))
                        Text("攻击")
                            .font(.system(size: max(8, knob * 0.22), weight: .bold))
                    }
                    .foregroundColor(Color.white.opacity(0.95))
                }
            }
            .offset(knobOffset)
        }
        .frame(width: outer + 24, height: outer + 24)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    if !isDragging { isDragging = true }
                    let dx = value.location.x - (outer + 24) / 2
                    let dy = value.location.y - (outer + 24) / 2
                    let dist = hypot(dx, dy)
                    let clamped = min(dist, maxTravel)
                    let angle = atan2(dy, dx)
                    let ox = cos(angle) * clamped
                    let oy = sin(angle) * clamped
                    knobOffset = CGSize(width: ox, height: oy)

                    let nx = Float(ox / maxTravel)
                    let ny = Float(oy / maxTravel)
                    if isAttackAimStick {
                        if dist < 6.0 {
                            // Tap/hold center -> attack along current facing direction
                            brotato_bridge_inject_joy_axis(0, axisX, BrotatoStickTracker.lastMoveX)
                            brotato_bridge_inject_joy_axis(0, axisY, BrotatoStickTracker.lastMoveY)
                        } else {
                            // Drag -> 360° manual aim & attack vector
                            let mag = max(0.001, hypot(nx, ny))
                            let outX = (mag < 0.35) ? (nx / mag) * 0.65 : nx
                            let outY = (mag < 0.35) ? (ny / mag) * 0.65 : ny
                            brotato_bridge_inject_joy_axis(0, axisX, outX)
                            brotato_bridge_inject_joy_axis(0, axisY, outY)
                        }
                    } else {
                        let outX = abs(nx) < 0.08 ? 0 : nx
                        let outY = abs(ny) < 0.08 ? 0 : ny
                        if hypot(outX, outY) > 0.20 {
                            let inv = 1.0 / hypot(outX, outY)
                            BrotatoStickTracker.lastMoveX = outX * inv
                            BrotatoStickTracker.lastMoveY = outY * inv
                        }
                        brotato_bridge_inject_joy_axis(0, axisX, outX)
                        brotato_bridge_inject_joy_axis(0, axisY, outY)
                    }
                }
                .onEnded { _ in
                    isDragging = false
                    knobOffset = .zero
                    brotato_bridge_inject_joy_axis(0, axisX, 0)
                    brotato_bridge_inject_joy_axis(0, axisY, 0)
                }
        )
    }
}

private struct BrotatoActionButtonView: View {
    let item: BrotatoVirtualControlItem
    let diameter: CGFloat
    @State private var isPressed = false

    var body: some View {
        let action = item.action ?? .confirm
        let accent = action.accentColor
        ZStack {
            Circle()
                .fill(isPressed ? accent.opacity(0.62) : Color.black.opacity(0.34))
                .overlay(
                    Circle()
                        .stroke(accent.opacity(isPressed ? 0.96 : 0.60), lineWidth: 1.5)
                )
                .frame(width: diameter, height: diameter)

            VStack(spacing: 1) {
                Image(systemName: action.iconName)
                    .font(.system(size: diameter * 0.27, weight: .bold))
                Text(item.label)
                    .font(.system(size: max(8.5, diameter * 0.19), weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundColor(Color.white.opacity(0.94))
        }
        .scaleEffect(isPressed ? 0.92 : 1.0)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !isPressed {
                        isPressed = true
                        action.send(pressed: true)
                    }
                }
                .onEnded { _ in
                    if isPressed {
                        isPressed = false
                        action.send(pressed: false)
                    }
                }
        )
    }
}

// MARK: - Live Drag Layout Editor

private struct BrotatoLayoutEditorView: View {
    @ObservedObject var hostState: BrotatoOverlayState
    @ObservedObject var store: BrotatoSettingsStore
    let canvasSize: CGSize
    @State private var selectedId: String?

    var body: some View {
        ZStack {
            Color.black.opacity(0.42).edgesIgnoringSafeArea(.all)

            ForEach($store.settings.controls) { $ctrl in
                if ctrl.visible {
                    let px = CGFloat(ctrl.normX) * canvasSize.width
                    let py = CGFloat(ctrl.normY) * canvasSize.height
                    let isSel = selectedId == ctrl.id

                    BrotatoLiveControlView(item: ctrl, globalScale: CGFloat(store.settings.hudScale))
                        .allowsHitTesting(false)
                        .overlay(
                            Circle()
                                .stroke(isSel ? Color.yellow : Color.white.opacity(0.6), style: StrokeStyle(lineWidth: 2, dash: [5, 3]))
                        )
                        .position(x: px, y: py)
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { val in
                                    selectedId = ctrl.id
                                    ctrl.normX = max(0.05, min(0.95, Double(val.location.x / max(1, canvasSize.width))))
                                    ctrl.normY = max(0.08, min(0.93, Double(val.location.y / max(1, canvasSize.height))))
                                }
                                .onEnded { _ in
                                    store.save()
                                }
                        )
                }
            }

            VStack {
                HStack(spacing: 10) {
                    Text("拖动按键自定义布局")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                    Spacer()
                    ForEach(BrotatoLayoutPreset.allCases) { p in
                        Button(p.shortTitle) {
                            store.applyPreset(p)
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.white.opacity(0.16)))
                        .foregroundColor(.white)
                    }
                    Button("完成") {
                        store.save()
                        hostState.isEditingLayout = false
                    }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color(red: 0.90, green: 0.68, blue: 0.26)))
                    .foregroundColor(.black)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color.black.opacity(0.75))

                Spacer()
            }
        }
    }
}
