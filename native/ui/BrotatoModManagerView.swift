import SwiftUI
import UIKit
import UniformTypeIdentifiers

public enum BrotatoHubTab: String, CaseIterable, Identifiable {
    case mods = "mods"
    case steamWorkshop = "steam"
    case nexus = "nexus"
    case settings = "settings"

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .mods: return "Mod 诊断"
        case .steamWorkshop: return "Steam 工坊"
        case .nexus: return "N 网"
        case .settings: return "帧率/按键"
        }
    }
    public var icon: String {
        switch self {
        case .mods: return "checkmark.shield"
        case .steamWorkshop: return "cloud.fill"
        case .nexus: return "globe"
        case .settings: return "slider.horizontal.3"
        }
    }
}

enum BrotatoModFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case usable = "可用"
    case repaired = "已自动修复"
    case warning = "风险/缺依赖"
    case blocked = "不可用/隔离"

    var id: String { rawValue }
}

public struct BrotatoHubSheetView: View {
    let documentsURL: URL
    let onDismiss: () -> Void
    let onStartLayoutEdit: () -> Void

    @State private var selectedTab: BrotatoHubTab
    @State private var report: BrotatoCompatReport?
    @State private var filter: BrotatoModFilter = .all
    @State private var steamQuery: String = ""
    @State private var nexusQuery: String = ""
    @State private var showFileImporter = false
    @State private var bannerMessage: String? = nil
    @State private var needsRestartHint: Bool = false

    @ObservedObject private var settingsStore = BrotatoSettingsStore.shared
    @ObservedObject private var layoutStore = BrotatoTouchLayoutStore.shared

    public init(documentsURL: URL, initialTab: BrotatoHubTab = .mods, onDismiss: @escaping () -> Void, onStartLayoutEdit: @escaping () -> Void) {
        self.documentsURL = documentsURL
        self.onDismiss = onDismiss
        self.onStartLayoutEdit = onStartLayoutEdit
        self._selectedTab = State(initialValue: initialTab)
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("", selection: $selectedTab) {
                    ForEach(BrotatoHubTab.allCases) { tab in
                        Label(tab.title, systemImage: tab.icon).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                if let banner = bannerMessage {
                    HStack {
                        Image(systemName: "info.circle.fill").foregroundColor(.accentColor)
                        Text(banner).font(.caption)
                        Spacer()
                        Button("关闭") { bannerMessage = nil }.font(.caption2)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.accentColor.opacity(0.12))
                }

                if needsRestartHint {
                    HStack {
                        Image(systemName: "arrow.clockwise.circle.fill").foregroundColor(.orange)
                        Text("Mod 列表或开关已更新，重开游戏后立即生效（已自动准备缓存包）").font(.caption)
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.orange.opacity(0.14))
                }

                switch selectedTab {
                case .mods:
                    modsDiagnosticsView
                case .steamWorkshop:
                    BrotatoSteamWorkshopTab(documentsURL: documentsURL, searchText: $steamQuery) { newReport, msg in
                        report = newReport
                        bannerMessage = msg
                        needsRestartHint = true
                        selectedTab = .mods
                    }
                case .nexus:
                    BrotatoNexusTab(documentsURL: documentsURL, searchText: $nexusQuery) { newReport, msg in
                        report = newReport
                        bannerMessage = msg
                        needsRestartHint = true
                        selectedTab = .mods
                    }
                case .settings:
                    settingsTabView
                }
            }
            .navigationTitle("土豆兄弟 · 工坊与设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("返回游戏") { onDismiss() }
                }
                if selectedTab == .mods {
                    ToolbarItem(placement: .primaryAction) {
                        HStack(spacing: 10) {
                            Button {
                                showFileImporter = true
                            } label: {
                                Label("导入", systemImage: "square.and.arrow.down")
                            }
                            Button {
                                rescanMods()
                            } label: {
                                Image(systemName: "arrow.clockwise")
                            }
                        }
                    }
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.zip, .data],
                allowsMultipleSelection: true
            ) { result in
                handleImportedFiles(result)
            }
            .onAppear {
                if report == nil {
                    report = BrotatoAutoCompatEngine.shared.loadLastReport(documentsURL: documentsURL)
                        ?? BrotatoAutoCompatEngine.shared.prepareModsForBoot(documentsURL: documentsURL, writeBootSentinel: false)
                }
            }
        }
    }

    // MARK: - Tab 1: Installed Mods & Compatibility Diagnostics

    private var filteredMods: [BrotatoModDiagnosticItem] {
        let all = report?.mods ?? []
        switch filter {
        case .all: return all
        case .usable: return all.filter { $0.status.isLoadable }
        case .repaired: return all.filter { $0.status == .autoRepaired }
        case .warning: return all.filter { $0.status == .warning }
        case .blocked: return all.filter { $0.status == .incompatible || $0.status == .quarantined }
        }
    }

    private var modsDiagnosticsView: some View {
        VStack(spacing: 0) {
            if let r = report {
                // Summary KPI bar showing exactly which mods work vs don't!
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        kpiPill(title: "可用", count: r.compatibleCount + r.autoRepairedCount + r.warningCount, color: .green)
                        kpiPill(title: "原生兼容", count: r.compatibleCount, color: .mint)
                        kpiPill(title: "自动修复", count: r.autoRepairedCount, color: .blue)
                        kpiPill(title: "风险/缺依赖", count: r.warningCount, color: .orange)
                        kpiPill(title: "不支持", count: r.incompatibleCount, color: .red)
                        kpiPill(title: "崩溃隔离", count: r.quarantinedCount, color: .purple)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
                .background(Color(.secondarySystemBackground))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(BrotatoModFilter.allCases) { f in
                            Button(f.rawValue) { filter = f }
                                .font(.caption.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(filter == f ? Color.accentColor : Color(.tertiarySystemFill)))
                                .foregroundColor(filter == f ? .white : .primary)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                }
            }

            if filteredMods.isEmpty {
                Spacer()
                VStack(spacing: 10) {
                    Image(systemName: "puzzlepiece.extension")
                        .font(.system(size: 38))
                        .foregroundColor(.secondary)
                    Text((report?.mods.isEmpty ?? true) ? "尚未安装任何 Mod" : "当前筛选分类下没有 Mod")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Text("可在「Steam 工坊」「N 网」、右上角「导入 .zip/.pck」，或直接用三合一 LCModHub 安装 Mod。")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                }
                Spacer()
            } else {
                List {
                    ForEach(filteredMods) { mod in
                        BrotatoModDiagnosticRow(
                            mod: mod,
                            onToggleEnabled: { newVal in
                                BrotatoAutoCompatEngine.shared.setModEnabled(modId: mod.modId, enabled: newVal, documentsURL: documentsURL)
                                rescanMods()
                                needsRestartHint = true
                            },
                            onUnlockQuarantine: {
                                BrotatoAutoCompatEngine.shared.clearQuarantine(modId: mod.modId, documentsURL: documentsURL)
                                rescanMods()
                                needsRestartHint = true
                            },
                            onSearchDependency: { dep in
                                steamQuery = dep.split(separator: "-").last.map(String.init) ?? dep
                                selectedTab = .steamWorkshop
                            },
                            onDelete: {
                                deleteMod(mod)
                            }
                        )
                    }
                }
                .listStyle(.plain)
            }
        }
    }

    private func kpiPill(title: String, count: Int, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text("\(title) \(count)").font(.caption2.bold())
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(color.opacity(0.14)))
        .foregroundColor(color)
    }

    // MARK: - Tab 4: 60/120 FPS, Fullscreen, DLC, Minimalist Controls & 三合一 LCModHub Status

    private var settingsTabView: some View {
        let maxHz = UIScreen.main.maximumFramesPerSecond
        let lcEnv = BrotatoLCModHubBridge.shared.probeEnvironment(documentsURL: documentsURL)
        let autoCompatBinding = Binding<Bool>(
            get: { report?.autoCompatEnabled ?? BrotatoAutoCompatEngine.shared.loadControlState(documentsURL: documentsURL).autoCompatEnabled },
            set: { val in
                BrotatoAutoCompatEngine.shared.setAutoCompatEnabled(val, documentsURL: documentsURL)
                rescanMods()
                needsRestartHint = true
            }
        )

        return Form {
            Section("帧率与画面（实时生效）") {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("目标帧率上限")
                        Spacer()
                        Text("屏幕硬件最高 \(maxHz)Hz").font(.caption).foregroundColor(.secondary)
                    }
                    Picker("帧率", selection: Binding(
                        get: { settingsStore.settings.targetFPS >= 120 ? 120 : 60 },
                        set: { settingsStore.setTargetFPS($0) }
                    )) {
                        Text("60 FPS（省电稳定）").tag(60)
                        Text("120 FPS（ProMotion 高刷）").tag(120)
                    }
                    .pickerStyle(.segmented)
                }

                if settingsStore.settings.targetFPS >= 120 {
                    Toggle("120Hz 2D 物理插值平滑", isOn: Binding(
                        get: { settingsStore.settings.physicsInterpolationFor120 },
                        set: { settingsStore.setPhysicsInterpolation($0) }
                    ))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("屏幕比例与铺满模式")
                    Picker("画面模式", selection: Binding(
                        get: { settingsStore.settings.stretchMode },
                        set: { settingsStore.setStretchMode($0) }
                    )) {
                        Text("铺满全屏").tag(0)
                        Text("居中 16:9").tag(1)
                        Text("宽屏扩展").tag(2)
                    }
                    .pickerStyle(.segmented)
                    Text("「铺满全屏」铺满安全区无灰边；「居中 16:9」严格原始比例居中；「宽屏扩展」战斗视野更宽。")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Toggle("避让灵动岛 / 刘海安全区（推荐）", isOn: Binding(
                        get: { settingsStore.settings.avoidDynamicIsland },
                        set: { settingsStore.setAvoidDynamicIsland($0) }
                    ))
                    Text("开启后游戏画面自动避开左右灵动岛与圆角，左侧「开始/设置」与右侧按钮不会被灵动岛遮挡，边缘为 OLED 纯黑。")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }

            Section("星露谷同款简约手柄（UIKit 直连多点触控）") {
                Picker("手柄外观主题", selection: $layoutStore.theme) {
                    ForEach(BrotatoHudTheme.allCases) { t in
                        Text(t.displayName).tag(t)
                    }
                }
                .pickerStyle(.segmented)

                Picker("快捷布局预设", selection: Binding(
                    get: { layoutStore.activePreset },
                    set: { layoutStore.applyPreset($0) }
                )) {
                    ForEach(BrotatoLayoutPreset.allCases) { p in
                        Text(p.displayName).tag(p)
                    }
                }

                Button {
                    onStartLayoutEdit()
                } label: {
                    Label("进入可视化布局编辑器（拖拽/缩放/添加/改键/删除）", systemImage: "hand.draw")
                }

                Toggle("按键轻震动触感反馈", isOn: $layoutStore.hapticsEnabled)
                Toggle("编辑器网格对齐吸附", isOn: $layoutStore.snapToGrid)

                VStack(alignment: .leading) {
                    Text("全局按键透明度：\(Int(settingsStore.settings.hudOpacity * 100))%").font(.caption)
                    Slider(value: $settingsStore.settings.hudOpacity, in: 0.25...1.0, step: 0.05) { _ in settingsStore.save() }
                }

                VStack(alignment: .leading) {
                    Text("全局按键缩放：\(Int(settingsStore.settings.hudScale * 100))%").font(.caption)
                    Slider(value: $settingsStore.settings.hudScale, in: 0.7...1.35, step: 0.05) { _ in settingsStore.save() }
                }
            }

            Section("Mod 自动修复与 DLC") {
                Toggle("开启设备端 AutoCompat 自动兼容修复", isOn: autoCompatBinding)
                Toggle("DLC 1：深海魔怪 (Abyssal Terrors)", isOn: Binding(
                    get: { settingsStore.settings.dlcAbyssalEnabled },
                    set: { settingsStore.setDlcEnabled(appId: 2868390, enabled: $0); needsRestartHint = true }
                ))
                Toggle("DLC 2：原始恐惧 (Primal Dread)", isOn: Binding(
                    get: { settingsStore.settings.dlcPrimalEnabled },
                    set: { settingsStore.setDlcEnabled(appId: 4498220, enabled: $0); needsRestartHint = true }
                ))
            }

            Section("N 网 API Key（选填，留空可自动复用三合一 LCModHub）") {
                SecureField("NexusMods Personal API Key", text: $settingsStore.settings.nexusApiKey)
                    .onSubmit { settingsStore.save() }
                if settingsStore.settings.nexusApiKey.isEmpty, lcEnv.sharedNexusApiKey != nil {
                    Label("已自动复用三合一 LCModHub 中的 Nexus API Key", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundColor(.green)
                }
            }

            Section("三合一模块（LiveContainer + LCModHub）主动适配状态") {
                LabeledContent("容器环境", value: lcEnv.isLiveContainer ? "LiveContainer 沙盒" : "独立安装")
                LabeledContent("LCModHub 联动", value: lcEnv.lcModHubDetected ? "已主动对接 (v\(lcEnv.lcModHubVersion ?? "已安装"))" : "未检测到（独立模式正常可用）")
                LabeledContent("Bundle ID 匹配", value: "cv.o.brotato（自动命中内置规则）")
                LabeledContent("Mod 目录", value: "Documents/mods/")
                Text("土豆兄弟已主动适配三合一模块：通过 LCModHub 从 Steam 工坊或 N 网下载的 Mod 无需改模块，启动时自动归一化修复并加载；游戏内下载的 Mod 也会自动落盘到标准独立子目录供 LCModHub 识别。")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    // MARK: - Actions

    private func rescanMods() {
        report = BrotatoAutoCompatEngine.shared.prepareModsForBoot(documentsURL: documentsURL, writeBootSentinel: false)
    }

    private func deleteMod(_ mod: BrotatoModDiagnosticItem) {
        let fm = FileManager.default
        let target = BrotatoAutoCompatEngine.shared.modsDirURL(documentsURL: documentsURL).appendingPathComponent(mod.sourcePath)
        try? fm.removeItem(at: target)
        BrotatoLCModHubBridge.shared.removeInGameMeta(documentsURL: documentsURL, folderName: mod.sourcePath)
        BrotatoAutoCompatEngine.shared.clearQuarantine(modId: mod.modId, documentsURL: documentsURL)
        rescanMods()
        needsRestartHint = true
        bannerMessage = "已删除 Mod：\(mod.displayName)"
    }

    private func handleImportedFiles(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            var imported = 0
            for u in urls {
                let accessed = u.startAccessingSecurityScopedResource()
                defer { if accessed { u.stopAccessingSecurityScopedResource() } }
                if let newReport = try? BrotatoWorkshopService.shared.installLocalArchive(archiveURL: u, documentsURL: documentsURL) {
                    report = newReport
                    imported += 1
                }
            }
            if imported > 0 {
                bannerMessage = "已导入并自动适配 \(imported) 个本地 Mod"
                needsRestartHint = true
            }
        case .failure(let err):
            bannerMessage = "导入失败: \(err.localizedDescription)"
        }
    }
}

// MARK: - Diagnostic Mod Row

private struct BrotatoModDiagnosticRow: View {
    let mod: BrotatoModDiagnosticItem
    let onToggleEnabled: (Bool) -> Void
    let onUnlockQuarantine: () -> Void
    let onSearchDependency: (String) -> Void
    let onDelete: () -> Void

    @State private var expanded = false

    private var statusColor: Color {
        switch mod.status {
        case .compatible: return .green
        case .autoRepaired: return .blue
        case .warning: return .orange
        case .incompatible: return .red
        case .quarantined: return .purple
        }
    }

    private var sourceBadge: String {
        switch mod.sourceKind {
        case "lcmodhub": return "三合一 LCModHub"
        case "workshop": return "Steam 工坊"
        case "nexus": return "N 网"
        default: return "本地目录"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(mod.displayName)
                            .font(.subheadline.bold())
                            .lineLimit(1)
                        Text(mod.status.badgeText)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(statusColor)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(statusColor.opacity(0.15)))
                    }
                    HStack(spacing: 8) {
                        Text(mod.modId).font(.caption2.monospaced())
                        Text("v\(mod.version)").font(.caption2)
                        Text(sourceBadge)
                            .font(.system(size: 9, weight: .semibold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.secondary.opacity(0.15)))
                    }
                    .foregroundColor(.secondary)
                }

                Spacer()

                if mod.status.isLoadable {
                    Toggle("", isOn: Binding(get: { mod.enabled }, set: { onToggleEnabled($0) }))
                        .labelsHidden()
                } else if mod.status == .quarantined {
                    Button("解除隔离") { onUnlockQuarantine() }
                        .font(.caption.bold())
                        .buttonStyle(.borderedProminent)
                        .tint(.purple)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.16)) { expanded.toggle() }
            }

            if let reason = mod.blockReason {
                Label(reason, systemImage: "xmark.octagon.fill")
                    .font(.caption)
                    .foregroundColor(mod.status == .quarantined ? .purple : .red)
            }

            if !mod.missingDependencies.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange).font(.caption)
                    Text("缺前置: \(mod.missingDependencies.joined(separator: ", "))").font(.caption).foregroundColor(.orange)
                    Spacer()
                    if let first = mod.missingDependencies.first {
                        Button("去搜依赖") { onSearchDependency(first) }
                            .font(.caption2.bold())
                            .buttonStyle(.bordered)
                    }
                }
            }

            if expanded {
                VStack(alignment: .leading, spacing: 5) {
                    if !mod.declaredGameVersions.isEmpty {
                        Text("原声明游戏版本：\(mod.declaredGameVersions.joined(separator: ", "))")
                            .font(.caption2).foregroundColor(.secondary)
                    }
                    if !mod.repairs.isEmpty {
                        Text("自动修复明细：").font(.caption2.bold()).foregroundColor(.blue)
                        ForEach(mod.repairs, id: \.self) { r in
                            Text("• \(r)").font(.caption2).foregroundColor(.blue)
                        }
                    }
                    if !mod.warnings.isEmpty {
                        Text("兼容性提示：").font(.caption2.bold()).foregroundColor(.orange)
                        ForEach(mod.warnings, id: \.self) { w in
                            Text("• \(w)").font(.caption2).foregroundColor(.orange)
                        }
                    }
                    HStack {
                        Text("来源位置：Documents/mods/\(mod.sourcePath)")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Spacer()
                        Button(role: .destructive) {
                            onDelete()
                        } label: {
                            Label("删除 Mod", systemImage: "trash").font(.caption2)
                        }
                    }
                    .padding(.top, 4)
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(.secondarySystemBackground)))
            }
        }
        .padding(.vertical, 4)
    }
}
