import Foundation
import SwiftUI
import UIKit

// ---- Stardew-Style Minimalist Theme System (ported 1:1 from StardewValley-iOS) ----

public enum BrotatoHudTheme: Int, CaseIterable, Codable, Identifiable {
    case woodMinimal = 0     // 星露谷木框（简约深木 + 暖金描边，默认）
    case parchmentLight = 1  // 羊皮纸清透（经典羊皮纸 + 橡木框）
    case frostedMinimal = 2  // 极简雾透（低干扰暗色半透）

    public var id: Int { rawValue }

    public var displayName: String {
        switch self {
        case .woodMinimal: return "星露谷木框"
        case .parchmentLight: return "羊皮纸清透"
        case .frostedMinimal: return "极简雾透"
        }
    }

    public var fillTop: Color {
        switch self {
        case .woodMinimal:
            return Color(red: 0.27, green: 0.16, blue: 0.08).opacity(0.76)
        case .parchmentLight:
            return Color(red: 0.97, green: 0.87, blue: 0.67).opacity(0.84)
        case .frostedMinimal:
            return Color(red: 0.16, green: 0.13, blue: 0.10).opacity(0.46)
        }
    }

    public var fillBottom: Color {
        switch self {
        case .woodMinimal:
            return Color(red: 0.17, green: 0.10, blue: 0.05).opacity(0.84)
        case .parchmentLight:
            return Color(red: 0.89, green: 0.74, blue: 0.49).opacity(0.88)
        case .frostedMinimal:
            return Color(red: 0.10, green: 0.08, blue: 0.06).opacity(0.56)
        }
    }

    public var pressedFill: Color {
        switch self {
        case .woodMinimal:
            return Color(red: 0.78, green: 0.54, blue: 0.22).opacity(0.88)
        case .parchmentLight:
            return Color(red: 0.82, green: 0.56, blue: 0.20).opacity(0.92)
        case .frostedMinimal:
            return Color(red: 0.88, green: 0.72, blue: 0.38).opacity(0.78)
        }
    }

    public var outerBorder: Color {
        switch self {
        case .woodMinimal:
            return Color(red: 0.40, green: 0.22, blue: 0.09).opacity(0.92)
        case .parchmentLight:
            return Color(red: 0.46, green: 0.25, blue: 0.10).opacity(0.95)
        case .frostedMinimal:
            return Color(red: 0.95, green: 0.86, blue: 0.68).opacity(0.42)
        }
    }

    public var innerRim: Color {
        switch self {
        case .woodMinimal:
            return Color(red: 0.94, green: 0.77, blue: 0.43).opacity(0.58)
        case .parchmentLight:
            return Color(red: 1.00, green: 0.96, blue: 0.85).opacity(0.78)
        case .frostedMinimal:
            return Color.white.opacity(0.18)
        }
    }

    public var primaryText: Color {
        switch self {
        case .woodMinimal:
            return Color(red: 1.00, green: 0.95, blue: 0.84)
        case .parchmentLight:
            return Color(red: 0.24, green: 0.12, blue: 0.04)
        case .frostedMinimal:
            return Color(red: 0.98, green: 0.95, blue: 0.88)
        }
    }

    public var secondaryText: Color {
        switch self {
        case .woodMinimal:
            return Color(red: 0.92, green: 0.81, blue: 0.58).opacity(0.86)
        case .parchmentLight:
            return Color(red: 0.42, green: 0.24, blue: 0.10).opacity(0.88)
        case .frostedMinimal:
            return Color(red: 0.90, green: 0.85, blue: 0.74).opacity(0.75)
        }
    }

    public var joystickTrackFill: Color {
        switch self {
        case .woodMinimal:
            return Color(red: 0.18, green: 0.11, blue: 0.06).opacity(0.48)
        case .parchmentLight:
            return Color(red: 0.94, green: 0.84, blue: 0.64).opacity(0.46)
        case .frostedMinimal:
            return Color.black.opacity(0.28)
        }
    }

    public var joystickKnobTop: Color {
        switch self {
        case .woodMinimal:
            return Color(red: 0.93, green: 0.76, blue: 0.43).opacity(0.92)
        case .parchmentLight:
            return Color(red: 0.62, green: 0.37, blue: 0.16).opacity(0.90)
        case .frostedMinimal:
            return Color(red: 0.96, green: 0.88, blue: 0.70).opacity(0.78)
        }
    }

    public var joystickKnobBottom: Color {
        switch self {
        case .woodMinimal:
            return Color(red: 0.68, green: 0.46, blue: 0.19).opacity(0.94)
        case .parchmentLight:
            return Color(red: 0.42, green: 0.23, blue: 0.09).opacity(0.94)
        case .frostedMinimal:
            return Color(red: 0.76, green: 0.66, blue: 0.48).opacity(0.82)
        }
    }
}

public enum BrotatoButtonAccent: String, CaseIterable, Codable, Identifiable {
    case wood
    case green
    case gold
    case coral
    case sky
    case lavender

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .wood: return "原木"
        case .green: return "草绿"
        case .gold: return "麦金"
        case .coral: return "珊瑚红"
        case .sky: return "晴空蓝"
        case .lavender: return "淡紫"
        }
    }

    public var tintColor: Color {
        switch self {
        case .wood:     return Color(red: 0.91, green: 0.74, blue: 0.40)
        case .green:    return Color(red: 0.48, green: 0.82, blue: 0.44)
        case .gold:     return Color(red: 0.96, green: 0.77, blue: 0.30)
        case .coral:    return Color(red: 0.92, green: 0.44, blue: 0.38)
        case .sky:      return Color(red: 0.46, green: 0.76, blue: 0.92)
        case .lavender: return Color(red: 0.74, green: 0.60, blue: 0.92)
        }
    }
}

// ---- Virtual Control Model & Godot Input Dispatch --------------------------

public enum BrotatoControlKind: String, CaseIterable, Codable, Identifiable {
    case moveJoystick
    case aimAttackJoystick
    case dpad
    case faceButton
    case shoulderButton
    case miniButton

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .moveJoystick: return "左摇杆（移动）"
        case .aimAttackJoystick: return "右摇杆（攻击/瞄准）"
        case .dpad: return "木纹十字键"
        case .faceButton: return "手柄圆键"
        case .shoulderButton: return "肩键条"
        case .miniButton: return "简约小键"
        }
    }

    public var baseSize: CGSize {
        switch self {
        case .moveJoystick: return CGSize(width: 112, height: 112)
        case .aimAttackJoystick: return CGSize(width: 112, height: 112)
        case .dpad: return CGSize(width: 116, height: 116)
        case .faceButton: return CGSize(width: 52, height: 52)
        case .shoulderButton: return CGSize(width: 66, height: 30)
        case .miniButton: return CGSize(width: 44, height: 29)
        }
    }
}

public enum BrotatoControlAction: Codable, Equatable, Hashable {
    case moveJoystick
    case aimAttackJoystick
    case dpad
    case confirm       // Enter (16777221) + Joy A (0) -> ui_accept
    case selectLock    // E (69) + Joy X (2)           -> ui_select (锁定/选装备)
    case rerollInfo    // F (70) + Joy Y (3)           -> ui_info (商店刷新/详情)
    case banCancel     // R (82) + Joy B (1)           -> ui_ban + ui_cancel (禁用/返回)
    case cancel        // Esc (16777217) + Joy B (1)   -> ui_cancel
    case pause         // Esc (16777217) + Joy Start(11) -> ui_pause
    case leftPage      // Joy LB (4)                   -> ltrigger (左切页)
    case rightPage     // Joy RB (5)                   -> rtrigger (右切页)
    case key(scancode: Int32)
    case keyCombo(modScancode: Int32, scancode: Int32)

    public var shortDescription: String {
        switch self {
        case .moveJoystick: return "360° 移动摇杆"
        case .aimAttackJoystick: return "360° 攻击/瞄准"
        case .dpad: return "8 向十字键"
        case .confirm: return "确认 (A / Enter)"
        case .selectLock: return "锁定 (X / E)"
        case .rerollInfo: return "刷新/详情 (Y / F)"
        case .banCancel: return "禁用/返回 (B / R)"
        case .cancel: return "返回 (B / Esc)"
        case .pause: return "暂停 (Start / Esc)"
        case .leftPage: return "左切页 (LB)"
        case .rightPage: return "右切页 (RB)"
        case .key(let sc): return BrotatoKeyCatalog.keyName(forScancode: sc)
        case .keyCombo(let msc, let sc):
            return "\(BrotatoKeyCatalog.modifierShortName(forScancode: msc))+\(BrotatoKeyCatalog.keyName(forScancode: sc))"
        }
    }

    public func trigger(pressed: Bool) {
        let flag: Int32 = pressed ? 1 : 0
        switch self {
        case .moveJoystick, .aimAttackJoystick, .dpad:
            break
        case .confirm:
            brotato_bridge_inject_key(16777221, flag)    // KEY_ENTER
            brotato_bridge_inject_joy_button(0, 0, flag) // JOY_A
        case .selectLock:
            brotato_bridge_inject_key(69, flag)          // KEY_E
            brotato_bridge_inject_joy_button(0, 2, flag) // JOY_X
        case .rerollInfo:
            brotato_bridge_inject_key(70, flag)          // KEY_F
            brotato_bridge_inject_joy_button(0, 3, flag) // JOY_Y
        case .banCancel:
            brotato_bridge_inject_key(82, flag)          // KEY_R
            brotato_bridge_inject_joy_button(0, 1, flag) // JOY_B
        case .cancel:
            brotato_bridge_inject_key(16777217, flag)    // KEY_ESCAPE
            brotato_bridge_inject_joy_button(0, 1, flag) // JOY_B
        case .pause:
            brotato_bridge_inject_key(16777217, flag)    // KEY_ESCAPE
            brotato_bridge_inject_joy_button(0, 11, flag)// JOY_START
        case .leftPage:
            brotato_bridge_inject_joy_button(0, 4, flag) // JOY_LB
        case .rightPage:
            brotato_bridge_inject_joy_button(0, 5, flag) // JOY_RB
        case .key(let sc):
            brotato_bridge_inject_key(sc, flag)
        case .keyCombo(let msc, let sc):
            if pressed {
                brotato_bridge_inject_key(msc, 1)
                brotato_bridge_inject_key(sc, 1)
            } else {
                brotato_bridge_inject_key(sc, 0)
                brotato_bridge_inject_key(msc, 0)
            }
        }
    }
}

public struct BrotatoVirtualControlItem: Identifiable, Codable, Equatable {
    public var id: String
    public var kind: BrotatoControlKind
    public var label: String
    public var sublabel: String
    public var symbolName: String?
    public var accent: BrotatoButtonAccent
    public var action: BrotatoControlAction
    public var normX: Double
    public var normY: Double
    public var sizeScale: Double
    public var opacityScale: Double

    public init(
        id: String = UUID().uuidString,
        kind: BrotatoControlKind,
        label: String,
        sublabel: String = "",
        symbolName: String? = nil,
        accent: BrotatoButtonAccent = .wood,
        action: BrotatoControlAction,
        normX: Double,
        normY: Double,
        sizeScale: Double = 1.0,
        opacityScale: Double = 1.0
    ) {
        self.id = id
        self.kind = kind
        self.label = label
        self.sublabel = sublabel
        self.symbolName = symbolName
        self.accent = accent
        self.action = action
        self.normX = normX
        self.normY = normY
        self.sizeScale = sizeScale
        self.opacityScale = opacityScale
    }

    public var isDirectionalControl: Bool {
        kind == .moveJoystick || kind == .aimAttackJoystick || kind == .dpad
    }
}

// ---- Built-in Presets & Godot Key Catalog ----------------------------------

public enum BrotatoLayoutPreset: Int, CaseIterable, Identifiable {
    case twinStickFull = 0     // 双摇杆 + 全按键（推荐）
    case stardewGamepad = 1    // 星露谷简约手柄（左摇杆 + ABXY 菱形）
    case fullWithMods = 2      // 双摇杆 + Mod 快捷键
    case retroDpad = 3         // 十字键复古掌机

    public var id: Int { rawValue }

    public var displayName: String {
        switch self {
        case .twinStickFull: return "双摇杆全按键（推荐）"
        case .stardewGamepad: return "简约手柄（ABXY 菱形）"
        case .fullWithMods: return "双摇杆 + Mod 热键"
        case .retroDpad: return "十字键复古掌机"
        }
    }

    public var subtitle: String {
        switch self {
        case .twinStickFull: return "左移动 + 右攻击/瞄准双摇杆 + A/X/Y/B + LB/RB + 暂停"
        case .stardewGamepad: return "星露谷经典左摇杆 + ABXY 菱形键 + LB/RB（自动攻击清爽版）"
        case .fullWithMods: return "双摇杆全按键 + 技能(Space) / Q / F1 / Tab 模组热键"
        case .retroDpad: return "木纹 8 向十字键 + 右攻击摇杆 + ABXY + LB/RB + 暂停"
        }
    }

    public func makeControls() -> [BrotatoVirtualControlItem] {
        switch self {
        case .twinStickFull:
            return [
                BrotatoVirtualControlItem(id: "move_stick", kind: .moveJoystick, label: "移动", accent: .wood, action: .moveJoystick, normX: 0.145, normY: 0.74),
                BrotatoVirtualControlItem(id: "aim_stick", kind: .aimAttackJoystick, label: "攻击", accent: .coral, action: .aimAttackJoystick, normX: 0.825, normY: 0.74),
                BrotatoVirtualControlItem(id: "lb", kind: .shoulderButton, label: "LB", sublabel: "上页", accent: .wood, action: .leftPage, normX: 0.125, normY: 0.14),
                BrotatoVirtualControlItem(id: "rb", kind: .shoulderButton, label: "RB", sublabel: "下页", accent: .wood, action: .rightPage, normX: 0.825, normY: 0.14),
                BrotatoVirtualControlItem(id: "mini_pause", kind: .miniButton, label: "暂停", symbolName: "pause.fill", accent: .wood, action: .pause, normX: 0.735, normY: 0.14),
                BrotatoVirtualControlItem(id: "btn_a", kind: .faceButton, label: "A", sublabel: "确认", accent: .green, action: .confirm, normX: 0.695, normY: 0.835, sizeScale: 0.94),
                BrotatoVirtualControlItem(id: "btn_x", kind: .faceButton, label: "X", sublabel: "锁定", accent: .gold, action: .selectLock, normX: 0.685, normY: 0.655, sizeScale: 0.92),
                BrotatoVirtualControlItem(id: "btn_y", kind: .faceButton, label: "Y", sublabel: "刷新", accent: .sky, action: .rerollInfo, normX: 0.750, normY: 0.505, sizeScale: 0.92),
                BrotatoVirtualControlItem(id: "btn_b", kind: .faceButton, label: "B", sublabel: "禁用", accent: .coral, action: .banCancel, normX: 0.855, normY: 0.485, sizeScale: 0.92),
            ]
        case .stardewGamepad:
            return [
                BrotatoVirtualControlItem(id: "move_stick", kind: .moveJoystick, label: "移动", accent: .wood, action: .moveJoystick, normX: 0.145, normY: 0.74),
                BrotatoVirtualControlItem(id: "lb", kind: .shoulderButton, label: "LB", sublabel: "上页", accent: .wood, action: .leftPage, normX: 0.125, normY: 0.14),
                BrotatoVirtualControlItem(id: "rb", kind: .shoulderButton, label: "RB", sublabel: "下页", accent: .wood, action: .rightPage, normX: 0.825, normY: 0.14),
                BrotatoVirtualControlItem(id: "mini_pause", kind: .miniButton, label: "暂停", symbolName: "pause.fill", accent: .wood, action: .pause, normX: 0.735, normY: 0.14),
                BrotatoVirtualControlItem(id: "btn_y", kind: .faceButton, label: "Y", sublabel: "刷新", accent: .sky, action: .rerollInfo, normX: 0.835, normY: 0.56),
                BrotatoVirtualControlItem(id: "btn_x", kind: .faceButton, label: "X", sublabel: "锁定", accent: .gold, action: .selectLock, normX: 0.765, normY: 0.70),
                BrotatoVirtualControlItem(id: "btn_b", kind: .faceButton, label: "B", sublabel: "禁用", accent: .coral, action: .banCancel, normX: 0.905, normY: 0.70),
                BrotatoVirtualControlItem(id: "btn_a", kind: .faceButton, label: "A", sublabel: "确认", accent: .green, action: .confirm, normX: 0.835, normY: 0.84),
            ]
        case .fullWithMods:
            return [
                BrotatoVirtualControlItem(id: "move_stick", kind: .moveJoystick, label: "移动", accent: .wood, action: .moveJoystick, normX: 0.145, normY: 0.74),
                BrotatoVirtualControlItem(id: "aim_stick", kind: .aimAttackJoystick, label: "攻击", accent: .coral, action: .aimAttackJoystick, normX: 0.825, normY: 0.74),
                BrotatoVirtualControlItem(id: "lb", kind: .shoulderButton, label: "LB", sublabel: "上页", accent: .wood, action: .leftPage, normX: 0.125, normY: 0.14),
                BrotatoVirtualControlItem(id: "rb", kind: .shoulderButton, label: "RB", sublabel: "下页", accent: .wood, action: .rightPage, normX: 0.825, normY: 0.14),
                BrotatoVirtualControlItem(id: "mini_pause", kind: .miniButton, label: "暂停", symbolName: "pause.fill", accent: .wood, action: .pause, normX: 0.735, normY: 0.14),
                BrotatoVirtualControlItem(id: "btn_a", kind: .faceButton, label: "A", sublabel: "确认", accent: .green, action: .confirm, normX: 0.695, normY: 0.835, sizeScale: 0.94),
                BrotatoVirtualControlItem(id: "btn_x", kind: .faceButton, label: "X", sublabel: "锁定", accent: .gold, action: .selectLock, normX: 0.685, normY: 0.655, sizeScale: 0.92),
                BrotatoVirtualControlItem(id: "btn_y", kind: .faceButton, label: "Y", sublabel: "刷新", accent: .sky, action: .rerollInfo, normX: 0.750, normY: 0.505, sizeScale: 0.92),
                BrotatoVirtualControlItem(id: "btn_b", kind: .faceButton, label: "B", sublabel: "禁用", accent: .coral, action: .banCancel, normX: 0.855, normY: 0.485, sizeScale: 0.92),
                BrotatoVirtualControlItem(id: "mini_space", kind: .miniButton, label: "技能", accent: .lavender, action: .key(scancode: 32), normX: 0.225, normY: 0.14),
                BrotatoVirtualControlItem(id: "mini_q", kind: .miniButton, label: "Q", accent: .lavender, action: .key(scancode: 81), normX: 0.295, normY: 0.14),
                BrotatoVirtualControlItem(id: "mini_f1", kind: .miniButton, label: "F1", accent: .wood, action: .key(scancode: 16777244), normX: 0.595, normY: 0.14),
                BrotatoVirtualControlItem(id: "mini_tab", kind: .miniButton, label: "Tab", accent: .wood, action: .key(scancode: 16777218), normX: 0.665, normY: 0.14),
            ]
        case .retroDpad:
            return [
                BrotatoVirtualControlItem(id: "dpad", kind: .dpad, label: "十字键", accent: .wood, action: .dpad, normX: 0.145, normY: 0.74),
                BrotatoVirtualControlItem(id: "aim_stick", kind: .aimAttackJoystick, label: "攻击", accent: .coral, action: .aimAttackJoystick, normX: 0.825, normY: 0.74),
                BrotatoVirtualControlItem(id: "lb", kind: .shoulderButton, label: "LB", sublabel: "上页", accent: .wood, action: .leftPage, normX: 0.125, normY: 0.14),
                BrotatoVirtualControlItem(id: "rb", kind: .shoulderButton, label: "RB", sublabel: "下页", accent: .wood, action: .rightPage, normX: 0.825, normY: 0.14),
                BrotatoVirtualControlItem(id: "mini_pause", kind: .miniButton, label: "暂停", symbolName: "pause.fill", accent: .wood, action: .pause, normX: 0.735, normY: 0.14),
                BrotatoVirtualControlItem(id: "btn_a", kind: .faceButton, label: "A", sublabel: "确认", accent: .green, action: .confirm, normX: 0.695, normY: 0.835, sizeScale: 0.94),
                BrotatoVirtualControlItem(id: "btn_x", kind: .faceButton, label: "X", sublabel: "锁定", accent: .gold, action: .selectLock, normX: 0.685, normY: 0.655, sizeScale: 0.92),
                BrotatoVirtualControlItem(id: "btn_y", kind: .faceButton, label: "Y", sublabel: "刷新", accent: .sky, action: .rerollInfo, normX: 0.750, normY: 0.505, sizeScale: 0.92),
                BrotatoVirtualControlItem(id: "btn_b", kind: .faceButton, label: "B", sublabel: "禁用", accent: .coral, action: .banCancel, normX: 0.855, normY: 0.485, sizeScale: 0.92),
            ]
        }
    }
}

public struct BrotatoControlTemplate: Identifiable {
    public let id: String
    public let title: String
    public let detail: String
    public let makeItem: () -> BrotatoVirtualControlItem
}

public struct BrotatoGodotKeyDef: Identifiable, Hashable {
    public var id: Int32 { scancode }
    public let name: String
    public let scancode: Int32
}

public enum BrotatoKeyCatalog {
    /// Godot 3 KeyList scancodes (verified against Brotato project.binary)
    public static let allKeyboardKeys: [BrotatoGodotKeyDef] = {
        var list: [BrotatoGodotKeyDef] = []
        // A-Z (65...90)
        for i in 0..<26 {
            let letter = String(UnicodeScalar(65 + i)!)
            list.append(BrotatoGodotKeyDef(name: letter, scancode: Int32(65 + i)))
        }
        // F1-F12 (0x0100001C...0x01000027 = 16777244...16777255)
        for i in 0..<12 {
            list.append(BrotatoGodotKeyDef(name: "F\(i + 1)", scancode: Int32(16777244 + i)))
        }
        // 1-9, 0 (49...57, 48)
        for i in 0..<9 {
            list.append(BrotatoGodotKeyDef(name: "\(i + 1)", scancode: Int32(49 + i)))
        }
        list.append(BrotatoGodotKeyDef(name: "0", scancode: 48))
        // Common special keys
        list.append(contentsOf: [
            BrotatoGodotKeyDef(name: "Space", scancode: 32),
            BrotatoGodotKeyDef(name: "Enter", scancode: 16777221),
            BrotatoGodotKeyDef(name: "Esc", scancode: 16777217),
            BrotatoGodotKeyDef(name: "Tab", scancode: 16777218),
            BrotatoGodotKeyDef(name: "Backspace", scancode: 16777220),
            BrotatoGodotKeyDef(name: "Shift", scancode: 16777237),
            BrotatoGodotKeyDef(name: "Ctrl", scancode: 16777238),
            BrotatoGodotKeyDef(name: "Alt", scancode: 16777240),
            BrotatoGodotKeyDef(name: "-", scancode: 45),
            BrotatoGodotKeyDef(name: "=", scancode: 61),
            BrotatoGodotKeyDef(name: "[", scancode: 91),
            BrotatoGodotKeyDef(name: "]", scancode: 93),
            BrotatoGodotKeyDef(name: "←", scancode: 16777231),
            BrotatoGodotKeyDef(name: "↑", scancode: 16777232),
            BrotatoGodotKeyDef(name: "→", scancode: 16777233),
            BrotatoGodotKeyDef(name: "↓", scancode: 16777234),
        ])
        return list
    }()

    public static let modifiers: [BrotatoGodotKeyDef] = [
        BrotatoGodotKeyDef(name: "无组合", scancode: 0),
        BrotatoGodotKeyDef(name: "Shift", scancode: 16777237),
        BrotatoGodotKeyDef(name: "Ctrl", scancode: 16777238),
        BrotatoGodotKeyDef(name: "Alt", scancode: 16777240),
    ]

    public static func keyName(forScancode sc: Int32) -> String {
        allKeyboardKeys.first(where: { $0.scancode == sc })?.name ?? "Key#\(sc)"
    }

    public static func modifierShortName(forScancode sc: Int32) -> String {
        modifiers.first(where: { $0.scancode == sc })?.name ?? "Mod"
    }

    public static let gamepadTemplates: [BrotatoControlTemplate] = [
        BrotatoControlTemplate(id: "tpl_move", title: "左摇杆（360° 移动）", detail: "星露谷木框罗盘摇杆，原生模拟摇杆输入") {
            BrotatoVirtualControlItem(kind: .moveJoystick, label: "移动", accent: .wood, action: .moveJoystick, normX: 0.145, normY: 0.74)
        },
        BrotatoControlTemplate(id: "tpl_aim", title: "右摇杆（攻击 / 360° 手动瞄准）", detail: "拖动向指定方向瞄准开火，按住中心沿当前朝向开火，松手回自动瞄准") {
            BrotatoVirtualControlItem(kind: .aimAttackJoystick, label: "攻击", accent: .coral, action: .aimAttackJoystick, normX: 0.825, normY: 0.74)
        },
        BrotatoControlTemplate(id: "tpl_dpad", title: "木纹十字键（8 向 D-Pad）", detail: "支持 8 向滑移按住，复古掌机手感") {
            BrotatoVirtualControlItem(kind: .dpad, label: "十字键", accent: .wood, action: .dpad, normX: 0.145, normY: 0.74)
        },
        BrotatoControlTemplate(id: "tpl_a", title: "A 键 · 确认 / 购买", detail: "确认购买、升级、下一波、菜单选择（Enter / Joy A）") {
            BrotatoVirtualControlItem(kind: .faceButton, label: "A", sublabel: "确认", accent: .green, action: .confirm, normX: 0.5, normY: 0.5)
        },
        BrotatoControlTemplate(id: "tpl_x", title: "X 键 · 锁定 / 选择", detail: "商店锁定/解锁道具、选装备、Mod 交互（E / Joy X）") {
            BrotatoVirtualControlItem(kind: .faceButton, label: "X", sublabel: "锁定", accent: .gold, action: .selectLock, normX: 0.5, normY: 0.5)
        },
        BrotatoControlTemplate(id: "tpl_y", title: "Y 键 · 刷新 / 详情", detail: "商店一键刷新（Reroll）、查看属性与角色详情（F / Joy Y）") {
            BrotatoVirtualControlItem(kind: .faceButton, label: "Y", sublabel: "刷新", accent: .sky, action: .rerollInfo, normX: 0.5, normY: 0.5)
        },
        BrotatoControlTemplate(id: "tpl_b", title: "B 键 · 禁用 / 返回", detail: "商店禁用道具、取消、返回上一页（R / Joy B）") {
            BrotatoVirtualControlItem(kind: .faceButton, label: "B", sublabel: "禁用", accent: .coral, action: .banCancel, normX: 0.5, normY: 0.5)
        },
        BrotatoControlTemplate(id: "tpl_lb", title: "LB 肩键 · 上一页", detail: "商店/属性页/图鉴向左切页（ltrigger）") {
            BrotatoVirtualControlItem(kind: .shoulderButton, label: "LB", sublabel: "上页", accent: .wood, action: .leftPage, normX: 0.5, normY: 0.35)
        },
        BrotatoControlTemplate(id: "tpl_rb", title: "RB 肩键 · 下一页", detail: "商店/属性页/图鉴向右切页（rtrigger）") {
            BrotatoVirtualControlItem(kind: .shoulderButton, label: "RB", sublabel: "下页", accent: .wood, action: .rightPage, normX: 0.5, normY: 0.35)
        },
        BrotatoControlTemplate(id: "tpl_pause", title: "暂停键 (Esc / Start)", detail: "随时呼出游戏暂停菜单") {
            BrotatoVirtualControlItem(kind: .miniButton, label: "暂停", symbolName: "pause.fill", accent: .wood, action: .pause, normX: 0.5, normY: 0.35)
        },
        BrotatoControlTemplate(id: "tpl_cancel", title: "返回键 (Esc)", detail: "关闭弹窗或返回上一级菜单") {
            BrotatoVirtualControlItem(kind: .miniButton, label: "返回", accent: .coral, action: .cancel, normX: 0.5, normY: 0.35)
        },
    ]

    public static let modHotkeyTemplates: [BrotatoControlTemplate] = [
        BrotatoControlTemplate(id: "tpl_space", title: "技能 / 冲刺 (Space)", detail: "空格键，适配主流冲刺/主动技能 Mod") {
            BrotatoVirtualControlItem(kind: .miniButton, label: "技能", accent: .lavender, action: .key(scancode: 32), normX: 0.5, normY: 0.45)
        },
        BrotatoControlTemplate(id: "tpl_shift", title: "冲刺 / 减速 (Shift)", detail: "Shift 键，适配精准走位与主动技能 Mod") {
            BrotatoVirtualControlItem(kind: .miniButton, label: "Shift", accent: .lavender, action: .key(scancode: 16777237), normX: 0.5, normY: 0.45)
        },
        BrotatoControlTemplate(id: "tpl_q", title: "Q · 技能快捷键", detail: "常用 Mod 主动技能键") {
            BrotatoVirtualControlItem(kind: .miniButton, label: "Q", accent: .lavender, action: .key(scancode: 81), normX: 0.5, normY: 0.45)
        },
        BrotatoControlTemplate(id: "tpl_f1", title: "F1 · Mod 菜单 / 调试", detail: "ModOptions / 调试面板常用键") {
            BrotatoVirtualControlItem(kind: .miniButton, label: "F1", accent: .wood, action: .key(scancode: 16777244), normX: 0.5, normY: 0.45)
        },
        BrotatoControlTemplate(id: "tpl_f2", title: "F2 · Mod 调试菜单", detail: "Brotato 原生调试菜单 / Mod 热键") {
            BrotatoVirtualControlItem(kind: .miniButton, label: "F2", accent: .wood, action: .key(scancode: 16777245), normX: 0.5, normY: 0.45)
        },
        BrotatoControlTemplate(id: "tpl_tab", title: "Tab · Mod 面板切换", detail: "常用模组信息面板热键") {
            BrotatoVirtualControlItem(kind: .miniButton, label: "Tab", accent: .wood, action: .key(scancode: 16777218), normX: 0.5, normY: 0.45)
        },
        BrotatoControlTemplate(id: "tpl_k", title: "K · 模组快捷键 K", detail: "自定义模组热键") {
            BrotatoVirtualControlItem(kind: .miniButton, label: "K", accent: .gold, action: .key(scancode: 75), normX: 0.5, normY: 0.45)
        },
        BrotatoControlTemplate(id: "tpl_p", title: "P · 模组快捷键 P", detail: "自定义模组热键") {
            BrotatoVirtualControlItem(kind: .miniButton, label: "P", accent: .gold, action: .key(scancode: 80), normX: 0.5, normY: 0.45)
        },
    ]
}

// ---- Persisted Custom Touch Layout Store (Documents/brotato_touch_layout.json) ----

private struct BrotatoTouchLayoutFileDTO: Codable {
    var version: Int
    var theme: BrotatoHudTheme
    var activePresetRaw: Int
    var hapticsEnabled: Bool
    var snapToGrid: Bool
    var controls: [BrotatoVirtualControlItem]
}

public final class BrotatoTouchLayoutStore: ObservableObject {
    public static let shared = BrotatoTouchLayoutStore()

    @Published public var theme: BrotatoHudTheme = .woodMinimal { didSet { persist() } }
    @Published public var activePreset: BrotatoLayoutPreset = .twinStickFull { didSet { persist() } }
    @Published public var hapticsEnabled: Bool = true { didSet { persist() } }
    @Published public var snapToGrid: Bool = true { didSet { persist() } }
    @Published public var controls: [BrotatoVirtualControlItem] = []

    private var isBootstrapping = false
    private let lightHaptic = UIImpactFeedbackGenerator(style: .light)

    private var fileURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("brotato_touch_layout.json")
    }

    private init() {
        load()
    }

    public func load() {
        isBootstrapping = true
        defer { isBootstrapping = false }

        if let data = try? Data(contentsOf: fileURL),
           let dto = try? JSONDecoder().decode(BrotatoTouchLayoutFileDTO.self, from: data),
           !dto.controls.isEmpty {
            theme = dto.theme
            activePreset = BrotatoLayoutPreset(rawValue: dto.activePresetRaw) ?? .twinStickFull
            hapticsEnabled = dto.hapticsEnabled
            snapToGrid = dto.snapToGrid
            controls = dto.controls
        } else {
            theme = .woodMinimal
            activePreset = .twinStickFull
            hapticsEnabled = true
            snapToGrid = true
            controls = BrotatoLayoutPreset.twinStickFull.makeControls()
        }
    }

    public func persist() {
        guard !isBootstrapping else { return }
        let dto = BrotatoTouchLayoutFileDTO(
            version: 1,
            theme: theme,
            activePresetRaw: activePreset.rawValue,
            hapticsEnabled: hapticsEnabled,
            snapToGrid: snapToGrid,
            controls: controls
        )
        if let data = try? JSONEncoder().encode(dto) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    public func applyPreset(_ preset: BrotatoLayoutPreset) {
        activePreset = preset
        controls = preset.makeControls()
        persist()
    }

    @discardableResult
    public func addControl(_ item: BrotatoVirtualControlItem) -> BrotatoVirtualControlItem {
        var placed = item
        var nx = placed.normX
        var ny = placed.normY
        for _ in 0..<8 {
            let overlaps = controls.contains { abs($0.normX - nx) < 0.035 && abs($0.normY - ny) < 0.055 }
            if !overlaps { break }
            nx = min(0.88, max(0.12, nx + 0.045))
            ny = min(0.84, max(0.16, ny + 0.045))
        }
        placed.normX = nx
        placed.normY = ny
        controls.append(placed)
        persist()
        return placed
    }

    public func updateControl(_ updated: BrotatoVirtualControlItem, persistNow: Bool = true) {
        guard let idx = controls.firstIndex(where: { $0.id == updated.id }) else { return }
        controls[idx] = updated
        if persistNow {
            persist()
        }
    }

    public func deleteControl(id: String) {
        controls.removeAll { $0.id == id }
        persist()
    }

    public func fireLightHaptic() {
        guard hapticsEnabled else { return }
        lightHaptic.impactOccurred()
    }
}

// ---- Persisted Core App / Display / DLC Settings ---------------------------

public struct BrotatoPersistedSettings: Codable {
    public var targetFPS: Int = 60                     // 60 or 120
    public var physicsInterpolationFor120: Bool = true // Smooth 2D interpolation at 120 FPS
    public var stretchMode: Int = 0                    // 0 = 铺满全屏(ignore), 1 = 居中16:9(keep), 2 = 宽屏扩展(expand)
    public var avoidDynamicIsland: Bool = true         // Inset horizontally past Dynamic Island / Notch safe area
    public var dlcAbyssalEnabled: Bool = true          // DLC1 Abyssal Terrors (2868390)
    public var dlcPrimalEnabled: Bool = true           // DLC2 Primal Dread (4498220)
    public var hudOpacity: Double = 0.78
    public var hudScale: Double = 1.0
    public var nexusApiKey: String = ""

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        targetFPS = try c.decodeIfPresent(Int.self, forKey: .targetFPS) ?? 60
        physicsInterpolationFor120 = try c.decodeIfPresent(Bool.self, forKey: .physicsInterpolationFor120) ?? true
        stretchMode = try c.decodeIfPresent(Int.self, forKey: .stretchMode) ?? 0
        avoidDynamicIsland = try c.decodeIfPresent(Bool.self, forKey: .avoidDynamicIsland) ?? true
        dlcAbyssalEnabled = try c.decodeIfPresent(Bool.self, forKey: .dlcAbyssalEnabled) ?? true
        dlcPrimalEnabled = try c.decodeIfPresent(Bool.self, forKey: .dlcPrimalEnabled) ?? true
        hudOpacity = try c.decodeIfPresent(Double.self, forKey: .hudOpacity) ?? 0.78
        hudScale = try c.decodeIfPresent(Double.self, forKey: .hudScale) ?? 1.0
        nexusApiKey = try c.decodeIfPresent(String.self, forKey: .nexusApiKey) ?? ""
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

    public func load() {
        guard let data = try? Data(contentsOf: settingsURL),
              let decoded = try? JSONDecoder().decode(BrotatoPersistedSettings.self, from: data) else {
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
