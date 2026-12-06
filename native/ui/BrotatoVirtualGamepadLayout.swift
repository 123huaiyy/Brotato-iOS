import Foundation
import SwiftUI

// Minimalist Brotato virtual gamepad layout & persisted iOS settings (inspired by StardewValley-iOS).

public enum BrotatoControlKind: String, Codable, CaseIterable {
    case moveJoystick = "move_joystick"
    case aimJoystick = "aim_joystick"
    case button = "button"
}

public enum BrotatoKeyAction: String, Codable, CaseIterable {
    case pause = "pause"       // Esc (16777217)
    case confirm = "confirm"   // Enter (16777221)
    case cancel = "cancel"     // Esc / Back
    case banLock = "ban_lock"  // X / ui_ban (Joypad button 2)
    case modMenuF1 = "mod_f1"  // F1 (16777244)
    case modMenuTab = "mod_tab"// Tab (16777218)

    public var label: String {
        switch self {
        case .pause: return "暂停"
        case .confirm: return "确认"
        case .cancel: return "返回"
        case .banLock: return "锁/禁"
        case .modMenuF1: return "F1"
        case .modMenuTab: return "Tab"
        }
    }

    public var iconName: String {
        switch self {
        case .pause: return "pause.fill"
        case .confirm: return "checkmark"
        case .cancel: return "xmark"
        case .banLock: return "lock.fill"
        case .modMenuF1: return "wrench.and.screwdriver"
        case .modMenuTab: return "rectangle.grid.2x2"
        }
    }

    public func send(pressed: Bool) {
        let flag: Int32 = pressed ? 1 : 0
        switch self {
        case .pause:
            brotato_bridge_inject_key(16777217, flag) // KEY_ESCAPE
        case .confirm:
            brotato_bridge_inject_key(16777221, flag) // KEY_ENTER
        case .cancel:
            brotato_bridge_inject_key(16777217, flag) // KEY_ESCAPE
        case .banLock:
            brotato_bridge_inject_joy_button(0, 2, flag) // JOY_XBOX_X (ui_ban)
        case .modMenuF1:
            brotato_bridge_inject_key(16777244, flag) // KEY_F1
        case .modMenuTab:
            brotato_bridge_inject_key(16777218, flag) // KEY_TAB
        }
    }
}

public struct BrotatoVirtualControlItem: Codable, Identifiable, Equatable {
    public var id: String
    public var kind: BrotatoControlKind
    public var action: BrotatoKeyAction?
    public var label: String
    public var normX: Double
    public var normY: Double
    public var scale: Double
    public var opacityScale: Double
    public var visible: Bool

    public var isMovementControl: Bool {
        kind == .moveJoystick
    }
}

public enum BrotatoLayoutPreset: String, CaseIterable, Identifiable {
    case minimalist = "minimalist"
    case twinStick = "twin_stick"
    case modShortcuts = "mod_shortcuts"

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .minimalist: return "简约单摇杆（推荐）"
        case .twinStick: return "双摇杆（手动瞄准）"
        case .modShortcuts: return "简约 + Mod 快捷键"
        }
    }
}

public struct BrotatoPersistedSettings: Codable {
    public var targetFPS: Int = 60                     // 60 or 120
    public var physicsInterpolationFor120: Bool = true // Smooth 2D interpolation at 120 FPS
    public var stretchMode: Int = 0                    // 0 = 铺满全屏(ignore), 1 = 居中16:9(keep), 2 = 宽屏扩展(expand)
    public var avoidDynamicIsland: Bool = true         // Inset horizontally past Dynamic Island / Notch safe area
    public var dlcAbyssalEnabled: Bool = true          // DLC1 Abyssal Terrors (2868390)
    public var dlcPrimalEnabled: Bool = true           // DLC2 Primal Dread (4498220)
    public var hudOpacity: Double = 0.72
    public var hudScale: Double = 1.0
    public var floatingJoystick: Bool = false          // Fixed vs dynamic floating stick
    public var nexusApiKey: String = ""
    public var controls: [BrotatoVirtualControlItem] = BrotatoSettingsStore.defaultControls(preset: .minimalist)

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        targetFPS = try c.decodeIfPresent(Int.self, forKey: .targetFPS) ?? 60
        physicsInterpolationFor120 = try c.decodeIfPresent(Bool.self, forKey: .physicsInterpolationFor120) ?? true
        stretchMode = try c.decodeIfPresent(Int.self, forKey: .stretchMode) ?? 0
        avoidDynamicIsland = try c.decodeIfPresent(Bool.self, forKey: .avoidDynamicIsland) ?? true
        dlcAbyssalEnabled = try c.decodeIfPresent(Bool.self, forKey: .dlcAbyssalEnabled) ?? true
        dlcPrimalEnabled = try c.decodeIfPresent(Bool.self, forKey: .dlcPrimalEnabled) ?? true
        hudOpacity = try c.decodeIfPresent(Double.self, forKey: .hudOpacity) ?? 0.72
        hudScale = try c.decodeIfPresent(Double.self, forKey: .hudScale) ?? 1.0
        floatingJoystick = try c.decodeIfPresent(Bool.self, forKey: .floatingJoystick) ?? false
        nexusApiKey = try c.decodeIfPresent(String.self, forKey: .nexusApiKey) ?? ""
        controls = try c.decodeIfPresent([BrotatoVirtualControlItem].self, forKey: .controls) ?? BrotatoSettingsStore.defaultControls(preset: .minimalist)
    }
}

public final class BrotatoSettingsStore: ObservableObject {
    public static let shared = BrotatoSettingsStore()

    @Published public var settings: BrotatoPersistedSettings = BrotatoPersistedSettings()

    private var settingsURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("brotato_ios_settings.json")
    }

    private init() {
        load()
    }

    public static func defaultControls(preset: BrotatoLayoutPreset) -> [BrotatoVirtualControlItem] {
        switch preset {
        case .minimalist:
            return [
                BrotatoVirtualControlItem(id: "move_stick", kind: .moveJoystick, action: nil, label: "移动", normX: 0.14, normY: 0.74, scale: 1.0, opacityScale: 1.0, visible: true),
                BrotatoVirtualControlItem(id: "btn_confirm", kind: .button, action: .confirm, label: "确认", normX: 0.87, normY: 0.78, scale: 0.92, opacityScale: 0.92, visible: true),
                BrotatoVirtualControlItem(id: "btn_pause", kind: .button, action: .pause, label: "暂停", normX: 0.92, normY: 0.62, scale: 0.82, opacityScale: 0.85, visible: true),
                BrotatoVirtualControlItem(id: "aim_stick", kind: .aimJoystick, action: nil, label: "瞄准", normX: 0.84, normY: 0.74, scale: 0.95, opacityScale: 0.95, visible: false),
                BrotatoVirtualControlItem(id: "btn_f1", kind: .button, action: .modMenuF1, label: "F1", normX: 0.80, normY: 0.86, scale: 0.74, opacityScale: 0.85, visible: false),
                BrotatoVirtualControlItem(id: "btn_tab", kind: .button, action: .modMenuTab, label: "Tab", normX: 0.72, normY: 0.86, scale: 0.74, opacityScale: 0.85, visible: false),
            ]
        case .twinStick:
            return [
                BrotatoVirtualControlItem(id: "move_stick", kind: .moveJoystick, action: nil, label: "移动", normX: 0.14, normY: 0.74, scale: 1.0, opacityScale: 1.0, visible: true),
                BrotatoVirtualControlItem(id: "aim_stick", kind: .aimJoystick, action: nil, label: "瞄准", normX: 0.85, normY: 0.74, scale: 0.95, opacityScale: 0.95, visible: true),
                BrotatoVirtualControlItem(id: "btn_pause", kind: .button, action: .pause, label: "暂停", normX: 0.92, normY: 0.50, scale: 0.80, opacityScale: 0.85, visible: true),
                BrotatoVirtualControlItem(id: "btn_confirm", kind: .button, action: .confirm, label: "确认", normX: 0.73, normY: 0.84, scale: 0.82, opacityScale: 0.88, visible: true),
                BrotatoVirtualControlItem(id: "btn_f1", kind: .button, action: .modMenuF1, label: "F1", normX: 0.64, normY: 0.86, scale: 0.74, opacityScale: 0.85, visible: false),
                BrotatoVirtualControlItem(id: "btn_tab", kind: .button, action: .modMenuTab, label: "Tab", normX: 0.56, normY: 0.86, scale: 0.74, opacityScale: 0.85, visible: false),
            ]
        case .modShortcuts:
            return [
                BrotatoVirtualControlItem(id: "move_stick", kind: .moveJoystick, action: nil, label: "移动", normX: 0.14, normY: 0.74, scale: 1.0, opacityScale: 1.0, visible: true),
                BrotatoVirtualControlItem(id: "btn_confirm", kind: .button, action: .confirm, label: "确认", normX: 0.88, normY: 0.78, scale: 0.90, opacityScale: 0.92, visible: true),
                BrotatoVirtualControlItem(id: "btn_pause", kind: .button, action: .pause, label: "暂停", normX: 0.92, normY: 0.62, scale: 0.82, opacityScale: 0.85, visible: true),
                BrotatoVirtualControlItem(id: "btn_f1", kind: .button, action: .modMenuF1, label: "F1", normX: 0.78, normY: 0.84, scale: 0.76, opacityScale: 0.88, visible: true),
                BrotatoVirtualControlItem(id: "btn_tab", kind: .button, action: .modMenuTab, label: "Tab", normX: 0.70, normY: 0.84, scale: 0.76, opacityScale: 0.88, visible: true),
                BrotatoVirtualControlItem(id: "aim_stick", kind: .aimJoystick, action: nil, label: "瞄准", normX: 0.84, normY: 0.74, scale: 0.95, opacityScale: 0.95, visible: false),
            ]
        }
    }

    public func load() {
        guard let data = try? Data(contentsOf: settingsURL),
              let decoded = try? JSONDecoder().decode(BrotatoPersistedSettings.self, from: data) else {
            return
        }
        settings = decoded
        if settings.controls.isEmpty {
            settings.controls = Self.defaultControls(preset: .minimalist)
        }
    }

    public func save() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(settings) {
            try? data.write(to: settingsURL, options: .atomic)
        }
    }

    public func applyPreset(_ preset: BrotatoLayoutPreset) {
        settings.controls = Self.defaultControls(preset: preset)
        save()
    }

    public func setTargetFPS(_ fps: Int) {
        let clamped = (fps >= 90) ? 120 : 60
        settings.targetFPS = clamped
        save()
        brotato_bridge_set_target_fps(Int32(clamped), settings.physicsInterpolationFor120 ? 1 : 0)
    }

    public func setPhysicsInterpolation(_ enabled: Bool) {
        settings.physicsInterpolationFor120 = enabled
        save()
        brotato_bridge_set_target_fps(Int32(settings.targetFPS), enabled ? 1 : 0)
    }

    public func setStretchMode(_ mode: Int) {
        let clamped = max(0, min(2, mode))
        settings.stretchMode = clamped
        save()
        brotato_bridge_set_fullscreen_stretch(Int32(clamped))
    }

    public func setAvoidDynamicIsland(_ enabled: Bool) {
        settings.avoidDynamicIsland = enabled
        save()
        brotato_bridge_set_avoid_safe_area(enabled ? 1 : 0)
    }

    public func setDlcEnabled(appId: UInt32, enabled: Bool) {
        if appId == 2868390 { settings.dlcAbyssalEnabled = enabled }
        if appId == 4498220 { settings.dlcPrimalEnabled = enabled }
        save()
        brotato_bridge_set_dlc_enabled(appId, enabled ? 1 : 0)
    }
}
