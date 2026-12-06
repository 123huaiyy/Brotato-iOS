import Foundation
import SwiftUI

// Minimalist Brotato virtual gamepad layout & persisted iOS settings (inspired by StardewValley-iOS).

public enum BrotatoControlKind: String, Codable, CaseIterable {
    case moveJoystick = "move_joystick"
    case aimJoystick = "aim_joystick"
    case button = "button"
}

public enum BrotatoKeyAction: String, Codable, CaseIterable {
    case pause = "pause"           // Esc (16777217) + Joy Start (11) -> ui_pause
    case confirm = "confirm"       // Enter (16777221) + Joy A (0)    -> ui_accept
    case selectLock = "select_lock"// E (69) + Joy X (2)              -> ui_select (锁定/选装备/Mod交互)
    case rerollInfo = "reroll_info"// F (70) + Joy Y (3)              -> ui_info (商店刷新/详情)
    case banLock = "ban_lock"      // R (82) + Joy B (1)              -> ui_ban + ui_cancel (禁用/返回)
    case cancel = "cancel"         // Esc (16777217) + Joy B (1)      -> ui_cancel (取消/返回)
    case leftPage = "left_page"    // Joy LB (4)                      -> ltrigger (左切页)
    case rightPage = "right_page"  // Joy RB (5)                      -> rtrigger (右切页)
    case skillSpace = "skill_space"// Space (32)                      -> 冲刺/主动技能 Mod / 确认
    case modKeyQ = "mod_q"         // Q (81)                          -> Mod 技能快捷键
    case modMenuF1 = "mod_f1"      // F1 (16777244)                   -> Mod 菜单
    case modMenuTab = "mod_tab"    // Tab (16777218)                  -> Mod 面板

    public var label: String {
        switch self {
        case .pause: return "暂停"
        case .confirm: return "确认"
        case .selectLock: return "锁定"
        case .rerollInfo: return "刷新"
        case .banLock: return "禁用"
        case .cancel: return "返回"
        case .leftPage: return "L 上页"
        case .rightPage: return "R 下页"
        case .skillSpace: return "技能"
        case .modKeyQ: return "Q"
        case .modMenuF1: return "F1"
        case .modMenuTab: return "Tab"
        }
    }

    public var iconName: String {
        switch self {
        case .pause: return "pause.fill"
        case .confirm: return "checkmark"
        case .selectLock: return "lock.fill"
        case .rerollInfo: return "arrow.clockwise"
        case .banLock: return "nosign"
        case .cancel: return "arrow.uturn.backward"
        case .leftPage: return "chevron.left"
        case .rightPage: return "chevron.right"
        case .skillSpace: return "bolt.fill"
        case .modKeyQ: return "sparkles"
        case .modMenuF1: return "wrench.and.screwdriver"
        case .modMenuTab: return "rectangle.grid.2x2"
        }
    }

    public var accentColor: Color {
        switch self {
        case .confirm:
            return Color(red: 0.48, green: 0.90, blue: 0.62)
        case .selectLock:
            return Color(red: 0.96, green: 0.80, blue: 0.36)
        case .rerollInfo:
            return Color(red: 0.46, green: 0.80, blue: 0.98)
        case .banLock, .cancel:
            return Color(red: 0.96, green: 0.48, blue: 0.46)
        case .skillSpace, .modKeyQ:
            return Color(red: 0.78, green: 0.60, blue: 0.98)
        default:
            return Color(red: 0.95, green: 0.85, blue: 0.62)
        }
    }

    public func send(pressed: Bool) {
        let flag: Int32 = pressed ? 1 : 0
        switch self {
        case .pause:
            brotato_bridge_inject_key(16777217, flag)    // KEY_ESCAPE -> ui_pause
            brotato_bridge_inject_joy_button(0, 11, flag)// JOY_START -> ui_pause
        case .confirm:
            brotato_bridge_inject_key(16777221, flag)    // KEY_ENTER -> ui_accept
            brotato_bridge_inject_joy_button(0, 0, flag) // JOY_A -> ui_accept
        case .selectLock:
            brotato_bridge_inject_key(69, flag)          // KEY_E -> ui_select
            brotato_bridge_inject_joy_button(0, 2, flag) // JOY_X -> ui_select
        case .rerollInfo:
            brotato_bridge_inject_key(70, flag)          // KEY_F -> ui_info (shop reroll / info)
            brotato_bridge_inject_joy_button(0, 3, flag) // JOY_Y -> ui_info
        case .banLock:
            brotato_bridge_inject_key(82, flag)          // KEY_R -> ui_ban
            brotato_bridge_inject_joy_button(0, 1, flag) // JOY_B -> ui_ban + ui_cancel
        case .cancel:
            brotato_bridge_inject_key(16777217, flag)    // KEY_ESCAPE -> ui_cancel
            brotato_bridge_inject_joy_button(0, 1, flag) // JOY_B -> ui_cancel
        case .leftPage:
            brotato_bridge_inject_joy_button(0, 4, flag) // JOY_LB -> ltrigger
        case .rightPage:
            brotato_bridge_inject_joy_button(0, 5, flag) // JOY_RB -> rtrigger
        case .skillSpace:
            brotato_bridge_inject_key(32, flag)          // KEY_SPACE
        case .modKeyQ:
            brotato_bridge_inject_key(81, flag)          // KEY_Q
        case .modMenuF1:
            brotato_bridge_inject_key(16777244, flag)    // KEY_F1
        case .modMenuTab:
            brotato_bridge_inject_key(16777218, flag)    // KEY_TAB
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
    case fullCombat = "full_combat"
    case minimalist = "minimalist"
    case modShortcuts = "mod_shortcuts"

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .fullCombat: return "完整双摇杆 + 商店全按键（推荐）"
        case .minimalist: return "极简自动攻击（单摇杆）"
        case .modShortcuts: return "完整双摇杆 + Mod 扩展键"
        }
    }

    public var shortTitle: String {
        switch self {
        case .fullCombat: return "全按键双摇杆"
        case .minimalist: return "极简单摇杆"
        case .modShortcuts: return "Mod 扩展"
        }
    }
}

public struct BrotatoPersistedSettings: Codable {
    public static let currentLayoutVersion = 2

    public var layoutVersion: Int = BrotatoPersistedSettings.currentLayoutVersion
    public var activePresetRaw: String = BrotatoLayoutPreset.fullCombat.rawValue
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
    public var controls: [BrotatoVirtualControlItem] = BrotatoSettingsStore.defaultControls(preset: .fullCombat)

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        layoutVersion = try c.decodeIfPresent(Int.self, forKey: .layoutVersion) ?? 1
        activePresetRaw = try c.decodeIfPresent(String.self, forKey: .activePresetRaw) ?? BrotatoLayoutPreset.fullCombat.rawValue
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
        controls = try c.decodeIfPresent([BrotatoVirtualControlItem].self, forKey: .controls) ?? BrotatoSettingsStore.defaultControls(preset: .fullCombat)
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
        case .fullCombat:
            return [
                BrotatoVirtualControlItem(id: "move_stick", kind: .moveJoystick, action: nil, label: "移动", normX: 0.15, normY: 0.72, scale: 1.0, opacityScale: 1.0, visible: true),
                BrotatoVirtualControlItem(id: "aim_stick", kind: .aimJoystick, action: nil, label: "攻击/瞄准", normX: 0.82, normY: 0.73, scale: 1.0, opacityScale: 1.0, visible: true),
                BrotatoVirtualControlItem(id: "btn_confirm", kind: .button, action: .confirm, label: "确认", normX: 0.70, normY: 0.83, scale: 0.82, opacityScale: 0.94, visible: true),
                BrotatoVirtualControlItem(id: "btn_select", kind: .button, action: .selectLock, label: "锁定", normX: 0.69, normY: 0.64, scale: 0.78, opacityScale: 0.90, visible: true),
                BrotatoVirtualControlItem(id: "btn_info", kind: .button, action: .rerollInfo, label: "刷新", normX: 0.75, normY: 0.49, scale: 0.78, opacityScale: 0.90, visible: true),
                BrotatoVirtualControlItem(id: "btn_ban", kind: .button, action: .banLock, label: "禁用/返", normX: 0.85, normY: 0.46, scale: 0.78, opacityScale: 0.90, visible: true),
                BrotatoVirtualControlItem(id: "btn_l", kind: .button, action: .leftPage, label: "L 上页", normX: 0.13, normY: 0.18, scale: 0.72, opacityScale: 0.84, visible: true),
                BrotatoVirtualControlItem(id: "btn_r", kind: .button, action: .rightPage, label: "R 下页", normX: 0.83, normY: 0.18, scale: 0.72, opacityScale: 0.84, visible: true),
                BrotatoVirtualControlItem(id: "btn_pause", kind: .button, action: .pause, label: "暂停", normX: 0.76, normY: 0.18, scale: 0.72, opacityScale: 0.86, visible: true),
                BrotatoVirtualControlItem(id: "btn_space", kind: .button, action: .skillSpace, label: "技能", normX: 0.61, normY: 0.78, scale: 0.76, opacityScale: 0.88, visible: false),
                BrotatoVirtualControlItem(id: "btn_q", kind: .button, action: .modKeyQ, label: "Q", normX: 0.61, normY: 0.61, scale: 0.74, opacityScale: 0.86, visible: false),
                BrotatoVirtualControlItem(id: "btn_f1", kind: .button, action: .modMenuF1, label: "F1", normX: 0.68, normY: 0.18, scale: 0.70, opacityScale: 0.84, visible: false),
                BrotatoVirtualControlItem(id: "btn_tab", kind: .button, action: .modMenuTab, label: "Tab", normX: 0.61, normY: 0.18, scale: 0.70, opacityScale: 0.84, visible: false),
            ]
        case .minimalist:
            return [
                BrotatoVirtualControlItem(id: "move_stick", kind: .moveJoystick, action: nil, label: "移动", normX: 0.15, normY: 0.72, scale: 1.0, opacityScale: 1.0, visible: true),
                BrotatoVirtualControlItem(id: "aim_stick", kind: .aimJoystick, action: nil, label: "攻击/瞄准", normX: 0.82, normY: 0.73, scale: 1.0, opacityScale: 1.0, visible: false),
                BrotatoVirtualControlItem(id: "btn_confirm", kind: .button, action: .confirm, label: "确认", normX: 0.83, normY: 0.78, scale: 0.90, opacityScale: 0.92, visible: true),
                BrotatoVirtualControlItem(id: "btn_select", kind: .button, action: .selectLock, label: "锁定", normX: 0.75, normY: 0.66, scale: 0.78, opacityScale: 0.88, visible: true),
                BrotatoVirtualControlItem(id: "btn_info", kind: .button, action: .rerollInfo, label: "刷新", normX: 0.84, normY: 0.56, scale: 0.78, opacityScale: 0.88, visible: true),
                BrotatoVirtualControlItem(id: "btn_ban", kind: .button, action: .banLock, label: "禁用/返", normX: 0.74, normY: 0.84, scale: 0.78, opacityScale: 0.88, visible: false),
                BrotatoVirtualControlItem(id: "btn_l", kind: .button, action: .leftPage, label: "L 上页", normX: 0.13, normY: 0.18, scale: 0.72, opacityScale: 0.82, visible: false),
                BrotatoVirtualControlItem(id: "btn_r", kind: .button, action: .rightPage, label: "R 下页", normX: 0.83, normY: 0.18, scale: 0.72, opacityScale: 0.82, visible: false),
                BrotatoVirtualControlItem(id: "btn_pause", kind: .button, action: .pause, label: "暂停", normX: 0.76, normY: 0.18, scale: 0.74, opacityScale: 0.85, visible: true),
                BrotatoVirtualControlItem(id: "btn_space", kind: .button, action: .skillSpace, label: "技能", normX: 0.65, normY: 0.78, scale: 0.76, opacityScale: 0.86, visible: false),
                BrotatoVirtualControlItem(id: "btn_q", kind: .button, action: .modKeyQ, label: "Q", normX: 0.65, normY: 0.62, scale: 0.74, opacityScale: 0.86, visible: false),
                BrotatoVirtualControlItem(id: "btn_f1", kind: .button, action: .modMenuF1, label: "F1", normX: 0.68, normY: 0.18, scale: 0.70, opacityScale: 0.84, visible: false),
                BrotatoVirtualControlItem(id: "btn_tab", kind: .button, action: .modMenuTab, label: "Tab", normX: 0.61, normY: 0.18, scale: 0.70, opacityScale: 0.84, visible: false),
            ]
        case .modShortcuts:
            return [
                BrotatoVirtualControlItem(id: "move_stick", kind: .moveJoystick, action: nil, label: "移动", normX: 0.15, normY: 0.72, scale: 1.0, opacityScale: 1.0, visible: true),
                BrotatoVirtualControlItem(id: "aim_stick", kind: .aimJoystick, action: nil, label: "攻击/瞄准", normX: 0.82, normY: 0.73, scale: 1.0, opacityScale: 1.0, visible: true),
                BrotatoVirtualControlItem(id: "btn_confirm", kind: .button, action: .confirm, label: "确认", normX: 0.70, normY: 0.83, scale: 0.82, opacityScale: 0.94, visible: true),
                BrotatoVirtualControlItem(id: "btn_select", kind: .button, action: .selectLock, label: "锁定", normX: 0.69, normY: 0.64, scale: 0.78, opacityScale: 0.90, visible: true),
                BrotatoVirtualControlItem(id: "btn_info", kind: .button, action: .rerollInfo, label: "刷新", normX: 0.75, normY: 0.49, scale: 0.78, opacityScale: 0.90, visible: true),
                BrotatoVirtualControlItem(id: "btn_ban", kind: .button, action: .banLock, label: "禁用/返", normX: 0.85, normY: 0.46, scale: 0.78, opacityScale: 0.90, visible: true),
                BrotatoVirtualControlItem(id: "btn_l", kind: .button, action: .leftPage, label: "L 上页", normX: 0.13, normY: 0.18, scale: 0.72, opacityScale: 0.84, visible: true),
                BrotatoVirtualControlItem(id: "btn_r", kind: .button, action: .rightPage, label: "R 下页", normX: 0.83, normY: 0.18, scale: 0.72, opacityScale: 0.84, visible: true),
                BrotatoVirtualControlItem(id: "btn_pause", kind: .button, action: .pause, label: "暂停", normX: 0.76, normY: 0.18, scale: 0.72, opacityScale: 0.86, visible: true),
                BrotatoVirtualControlItem(id: "btn_space", kind: .button, action: .skillSpace, label: "技能", normX: 0.61, normY: 0.78, scale: 0.76, opacityScale: 0.90, visible: true),
                BrotatoVirtualControlItem(id: "btn_q", kind: .button, action: .modKeyQ, label: "Q", normX: 0.61, normY: 0.61, scale: 0.74, opacityScale: 0.88, visible: true),
                BrotatoVirtualControlItem(id: "btn_f1", kind: .button, action: .modMenuF1, label: "F1", normX: 0.68, normY: 0.18, scale: 0.70, opacityScale: 0.86, visible: true),
                BrotatoVirtualControlItem(id: "btn_tab", kind: .button, action: .modMenuTab, label: "Tab", normX: 0.61, normY: 0.18, scale: 0.70, opacityScale: 0.86, visible: true),
            ]
        }
    }

    public func load() {
        guard let data = try? Data(contentsOf: settingsURL),
              var decoded = try? JSONDecoder().decode(BrotatoPersistedSettings.self, from: data) else {
            return
        }
        // Automatically migrate v1 minimalist 3-button layout to v2 full combat + attack stick layout
        if decoded.layoutVersion < BrotatoPersistedSettings.currentLayoutVersion || decoded.controls.isEmpty {
            decoded.layoutVersion = BrotatoPersistedSettings.currentLayoutVersion
            decoded.activePresetRaw = BrotatoLayoutPreset.fullCombat.rawValue
            decoded.controls = Self.defaultControls(preset: .fullCombat)
            settings = decoded
            save()
            return
        }
        settings = decoded
    }

    public func save() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(settings) {
            try? data.write(to: settingsURL, options: .atomic)
        }
    }

    public func applyPreset(_ preset: BrotatoLayoutPreset) {
        settings.layoutVersion = BrotatoPersistedSettings.currentLayoutVersion
        settings.activePresetRaw = preset.rawValue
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
