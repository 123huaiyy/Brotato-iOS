import Foundation
import CryptoKit

// MARK: - Compatibility Status & Report Models

public enum BrotatoModCompatStatus: String, Codable {
    case compatible = "compatible"       // ✅ 原生兼容 1.2.0.6
    case autoRepaired = "autoRepaired"   // 🔧 已自动修复并可运行
    case warning = "warning"             // ⚠️ 可尝试运行但有风险/缺前置依赖
    case incompatible = "incompatible"   // ❌ 不支持/已安全拦截
    case quarantined = "quarantined"     // 🛡️ 上次启动触发崩溃已自动隔离

    public var badgeText: String {
        switch self {
        case .compatible: return "原生兼容"
        case .autoRepaired: return "自动修复"
        case .warning: return "风险/缺依赖"
        case .incompatible: return "不支持"
        case .quarantined: return "崩溃隔离"
        }
    }

    public var isLoadable: Bool {
        switch self {
        case .compatible, .autoRepaired, .warning:
            return true
        case .incompatible, .quarantined:
            return false
        }
    }
}

public struct BrotatoModControlState: Codable {
    public var autoCompatEnabled: Bool = true
    public var disabledModIds: [String] = []
    public var quarantined: [String: String] = [:]
    public var consecutiveBootCrashes: Int = 0

    public init() {}
}

public struct BrotatoModDiagnosticItem: Codable, Identifiable {
    public var id: String { modId }
    public var modId: String
    public var displayName: String
    public var author: String
    public var version: String
    public var description: String
    public var sourcePath: String        // Relative to Documents/mods/
    public var sourceKind: String        // "lcmodhub" | "workshop" | "nexus" | "local"
    public var previewImageUrl: String?
    public var nexusModId: Int?
    public var workshopId: String?
    public var status: BrotatoModCompatStatus
    public var enabled: Bool
    public var willLoad: Bool
    public var declaredGameVersions: [String]
    public var declaredModLoaderVersions: [String]
    public var dependencies: [String]
    public var missingDependencies: [String]
    public var conflicts: [String]
    public var repairs: [String]
    public var warnings: [String]
    public var blockReason: String?
    public var activeZipPath: String?
    public var contentSha256: String
    public var fileCount: Int
    public var sizeBytes: UInt64
}

public struct BrotatoCompatReport: Codable {
    public var schemaVersion: Int = 1
    public var gameVersion: String = "1.2.0.6"
    public var modLoaderVersion: String = "6.3.0"
    public var generatedAt: Int64
    public var autoCompatEnabled: Bool
    public var lastCrashQuarantinedMod: String?
    public var lastCrashReason: String?
    public var totalDiscovered: Int
    public var activeCount: Int
    public var compatibleCount: Int
    public var autoRepairedCount: Int
    public var warningCount: Int
    public var incompatibleCount: Int
    public var quarantinedCount: Int
    public var mods: [BrotatoModDiagnosticItem]
}

public struct BrotatoRemoteCompatHint {
    public enum Level: String {
        case likelyCompatible
        case needsAutoCompat
        case riskyOldVersion
        case unsupported
    }
    public let level: Level
    public let badge: String
    public let detail: String
}

private struct BrotatoBootSentinel: Codable {
    var startedAt: Int64
    var activeModIds: [String]
    var newestModId: String?
}

// MARK: - Core Engine

public final class BrotatoAutoCompatEngine {
    public static let shared = BrotatoAutoCompatEngine()

    public static let targetGameVersion = "1.2.0.6"
    public static let targetModLoaderVersion = "6.3.0"

    // Core scripts heavily refactored in Brotato 1.2 (Primal Dread)
    private static let highRiskCoreScripts12: [String] = [
        "res://main.gd",
        "res://ui/menus/shop/shop.gd",
        "res://ui/menus/shop/base_shop.gd",
        "res://ui/menus/shop/coop_shop.gd",
        "res://singletons/item_service.gd",
        "res://singletons/run_data.gd",
        "res://singletons/progress_data.gd",
        "res://singletons/zone_service.gd",
        "res://ui/menus/run/difficulty_selection.gd",
    ]

    private static let nativeBinaryExtensions: Set<String> = [
        "dll", "so", "dylib", "exe", "bat", "cmd", "msi", "ps1", "gdns", "gdnlib", "gdextension", "ct"
    ]

    // ModLoader v5 -> v6 deterministic GDScript API upgrades
    private static let legacyApiRewrites: [(pattern: String, replacement: String, note: String)] = [
        ("ModLoader.install_script_extension(", "ModLoaderMod.install_script_extension(", "升级 ModLoader v5 接口 install_script_extension → ModLoaderMod"),
        ("ModLoader.add_translation_from_resource(", "ModLoaderMod.add_translation(", "升级 ModLoader v5 接口 add_translation_from_resource → ModLoaderMod.add_translation"),
        ("ModLoader.append_node_in_scene(", "ModLoaderMod.append_node_in_scene(", "升级 ModLoader v5 接口 append_node_in_scene → ModLoaderMod"),
        ("ModLoader.save_scene(", "ModLoaderMod.save_scene(", "升级 ModLoader v5 接口 save_scene → ModLoaderMod"),
        ("ModLoader.register_global_classes_from_array(", "ModLoaderMod.register_global_classes_from_array(", "升级 ModLoader v5 接口 register_global_classes_from_array → ModLoaderMod"),
        ("ModLoader.get_mod_config(", "ModLoaderConfig.get_config(", "升级 ModLoader v5 接口 get_mod_config → ModLoaderConfig"),
        ("ModLoader.get_mod_data_all(", "ModLoaderMod.get_mod_data_all(", "升级 ModLoader v5 接口 get_mod_data_all → ModLoaderMod"),
        ("ModLoader.get_unpacked_dir(", "ModLoaderMod.get_unpacked_dir(", "升级 ModLoader v5 接口 get_unpacked_dir → ModLoaderMod"),
        ("ModLoader.is_mod_loaded(", "ModLoaderMod.is_mod_loaded(", "升级 ModLoader v5 接口 is_mod_loaded → ModLoaderMod"),
        ("OS.get_executable_path().get_base_dir()", "OS.get_user_data_dir()", "重定向只读程序目录 OS.get_executable_path() → 可写 user:// 目录"),
    ]

    public init() {}

    // MARK: - Paths

    public func modsDirURL(documentsURL: URL) -> URL {
        documentsURL.appendingPathComponent("mods", isDirectory: true)
    }

    public func cacheRootURL(documentsURL: URL) -> URL {
        modsDirURL(documentsURL: documentsURL).appendingPathComponent(".brotatocompat_cache", isDirectory: true)
    }

    public func activeModsDirURL(documentsURL: URL) -> URL {
        cacheRootURL(documentsURL: documentsURL).appendingPathComponent("active", isDirectory: true)
    }

    public func configsDirURL(documentsURL: URL) -> URL {
        documentsURL.appendingPathComponent("configs", isDirectory: true)
    }

    public func controlFileURL(documentsURL: URL) -> URL {
        documentsURL.appendingPathComponent("mods_control.json")
    }

    public func reportFileURL(documentsURL: URL) -> URL {
        documentsURL.appendingPathComponent("mods_compat_report.json")
    }

    public func sentinelFileURL(documentsURL: URL) -> URL {
        modsDirURL(documentsURL: documentsURL).appendingPathComponent(".brotato_boot_sentinel.json")
    }

    // MARK: - Control State Persistence

    public func loadControlState(documentsURL: URL) -> BrotatoModControlState {
        let url = controlFileURL(documentsURL: documentsURL)
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(BrotatoModControlState.self, from: data) else {
            return BrotatoModControlState()
        }
        return decoded
    }

    public func saveControlState(_ state: BrotatoModControlState, documentsURL: URL) {
        let url = controlFileURL(documentsURL: documentsURL)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(state) {
            try? data.write(to: url, options: .atomic)
        }
    }

    public func loadLastReport(documentsURL: URL) -> BrotatoCompatReport? {
        let url = reportFileURL(documentsURL: documentsURL)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(BrotatoCompatReport.self, from: data)
    }

    public func setModEnabled(modId: String, enabled: Bool, documentsURL: URL) {
        var st = loadControlState(documentsURL: documentsURL)
        let low = modId.lowercased()
        st.disabledModIds.removeAll { $0.lowercased() == low }
        if !enabled {
            st.disabledModIds.append(modId)
        }
        saveControlState(st, documentsURL: documentsURL)
    }

    public func clearQuarantine(modId: String, documentsURL: URL) {
        var st = loadControlState(documentsURL: documentsURL)
        let keys = st.quarantined.keys.filter { $0.caseInsensitiveCompare(modId) == .orderedSame }
        for k in keys { st.quarantined.removeValue(forKey: k) }
        st.consecutiveBootCrashes = 0
        saveControlState(st, documentsURL: documentsURL)
    }

    public func setAutoCompatEnabled(_ enabled: Bool, documentsURL: URL) {
        var st = loadControlState(documentsURL: documentsURL)
        st.autoCompatEnabled = enabled
        saveControlState(st, documentsURL: documentsURL)
    }

    // MARK: - Boot Sentinel

    public func markBootHealthy(documentsURL: URL) {
        let fm = FileManager.default
        let sURL = sentinelFileURL(documentsURL: documentsURL)
        if fm.fileExists(atPath: sURL.path) {
            try? fm.removeItem(at: sURL)
        }
        var st = loadControlState(documentsURL: documentsURL)
        if st.consecutiveBootCrashes != 0 {
            st.consecutiveBootCrashes = 0
            saveControlState(st, documentsURL: documentsURL)
        }
    }

    private func inspectPreviousCrashSentinel(documentsURL: URL, control: inout BrotatoModControlState) -> (String?, String?) {
        let fm = FileManager.default
        let sURL = sentinelFileURL(documentsURL: documentsURL)
        guard fm.fileExists(atPath: sURL.path),
              let sData = try? Data(contentsOf: sURL),
              let sentinel = try? JSONDecoder().decode(BrotatoBootSentinel.self, from: sData) else {
            return (nil, nil)
        }

        // Remove stale sentinel before deciding quarantine
        try? fm.removeItem(at: sURL)
        guard !sentinel.activeModIds.isEmpty else { return (nil, nil) }

        control.consecutiveBootCrashes += 1
        let logClue = scanLogsForCrashingMod(documentsURL: documentsURL, candidates: sentinel.activeModIds)

        if let culprit = logClue.modId {
            let reason = logClue.reason ?? "上次启动加载该 Mod 时发生异常或崩溃，已自动隔离"
            control.quarantined[culprit] = reason
            saveControlState(control, documentsURL: documentsURL)
            return (culprit, reason)
        }

        // Fallback: isolate newest mod on 1st crash, or all active mods on >=2 consecutive crashes
        if control.consecutiveBootCrashes >= 2 {
            let reason = "连续两次启动未进入主菜单，为防止闪退循环已隔离全部活跃 Mod，请逐个解除排查"
            for mid in sentinel.activeModIds {
                control.quarantined[mid] = reason
            }
            saveControlState(control, documentsURL: documentsURL)
            return (sentinel.activeModIds.last, reason)
        } else if let suspect = sentinel.newestModId ?? sentinel.activeModIds.last {
            let reason = "上次启动在进入主界面前闪退（未捕获日志线索），已自动隔离最近启用的 Mod 以保护启动"
            control.quarantined[suspect] = reason
            saveControlState(control, documentsURL: documentsURL)
            return (suspect, reason)
        }

        return (nil, nil)
    }

    private func scanLogsForCrashingMod(documentsURL: URL, candidates: [String]) -> (modId: String?, reason: String?) {
        let logCandidates = [
            documentsURL.appendingPathComponent("logs/mod_loader.log"),
            documentsURL.appendingPathComponent("logs/godot.log"),
            documentsURL.appendingPathComponent("log.txt"),
        ]
        var combinedLines: [String] = []
        for u in logCandidates {
            if let text = try? String(contentsOf: u, encoding: .utf8) {
                let tail = text.components(separatedBy: .newlines).suffix(180)
                combinedLines.append(contentsOf: tail)
            }
        }
        guard !combinedLines.isEmpty else { return (nil, nil) }

        let candLow = Dictionary(uniqueKeysWithValues: candidates.map { ($0.lowercased(), $0) })
        // Search backwards from newest error lines
        for line in combinedLines.reversed() {
            let low = line.lowercased()
            let isErrorLine = low.contains("error") || low.contains("fatal") || low.contains("parse") ||
                              low.contains("script error") || low.contains("invalid") || low.contains("crash")
            if !isErrorLine { continue }

            if let range = low.range(of: "mods-unpacked/") {
                let tail = low[range.upperBound...]
                let modSeg = tail.split(separator: "/").first.map(String.init) ?? ""
                if let matched = candLow[modSeg] {
                    return (matched, "日志定位崩溃: \(line.trimmingCharacters(in: .whitespaces))")
                }
            }
            for (kLow, orig) in candLow {
                if low.contains(kLow) {
                    return (orig, "日志定位崩溃: \(line.trimmingCharacters(in: .whitespaces))")
                }
            }
        }
        return (nil, nil)
    }

    // MARK: - Main Pre-Boot & On-Demand Scan Pipeline

    @discardableResult
    public func prepareModsForBoot(documentsURL: URL, writeBootSentinel: Bool = true) -> BrotatoCompatReport {
        let fm = FileManager.default
        let modsDir = modsDirURL(documentsURL: documentsURL)
        let activeDir = activeModsDirURL(documentsURL: documentsURL)
        let configsDir = configsDirURL(documentsURL: documentsURL)
        let logsDir = documentsURL.appendingPathComponent("logs", isDirectory: true)

        try? fm.createDirectory(at: modsDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: activeDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: configsDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: logsDir, withIntermediateDirectories: true)

        var control = loadControlState(documentsURL: documentsURL)
        var lastQuarantinedMod: String? = nil
        var lastCrashReason: String? = nil
        if writeBootSentinel {
            (lastQuarantinedMod, lastCrashReason) = inspectPreviousCrashSentinel(documentsURL: documentsURL, control: &control)
        }

        // Proactively read unmodified LCModHub bridge manifest (Documents/.lcmodhub_bridge.json)
        let lcBridgeMeta = loadLCModHubBridgeMetadata(documentsURL: documentsURL)
        let inGameMeta = loadInGameInstalledMeta(documentsURL: documentsURL)

        let disabledLow = Set(control.disabledModIds.map { $0.lowercased() })
        let quarantinedLow: [String: String] = Dictionary(
            uniqueKeysWithValues: control.quarantined.map { ($0.key.lowercased(), $0.value) }
        )

        // Discover all top-level items inside Documents/mods/
        let rawEntries = (try? fm.contentsOfDirectory(
            at: modsDir,
            includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )) ?? []

        let sortedEntries = rawEntries.sorted { $0.lastPathComponent.lowercased() < $1.lastPathComponent.lowercased() }

        var items: [BrotatoModDiagnosticItem] = []
        var usedModIds: Set<String> = []
        var newestModDate: Date = .distantPast
        var newestActiveModId: String? = nil

        for entryURL in sortedEntries {
            let name = entryURL.lastPathComponent
            if name.hasPrefix(".") { continue }

            let mdate = (try? entryURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            var item = inspectAndProcessSingleEntry(
                entryURL: entryURL,
                documentsURL: documentsURL,
                autoCompatEnabled: control.autoCompatEnabled,
                disabledLow: disabledLow,
                quarantinedLow: quarantinedLow,
                lcBridgeMeta: lcBridgeMeta,
                inGameMeta: inGameMeta
            )

            // Deduplicate modId if user accidentally dropped two copies of the same mod
            if usedModIds.contains(item.modId.lowercased()) {
                item.warnings.append("检测到重复的 Mod ID（\(item.modId)），已跳过重复副本")
                item.willLoad = false
                item.enabled = false
            } else {
                usedModIds.insert(item.modId.lowercased())
            }

            if item.willLoad && mdate >= newestModDate {
                newestModDate = mdate
                newestActiveModId = item.modId
            }
            items.append(item)
        }

        // Cross-mod dependency & incompatibility verification pass
        let activeIdSet = Set(items.filter { $0.willLoad }.map { $0.modId.lowercased() })
        for idx in items.indices {
            guard items[idx].status != .incompatible && items[idx].status != .quarantined else { continue }
            var missing: [String] = []
            for dep in items[idx].dependencies {
                if !activeIdSet.contains(dep.lowercased()) {
                    missing.append(dep)
                }
            }
            items[idx].missingDependencies = missing
            if !missing.isEmpty {
                items[idx].warnings.append("缺少前置依赖: \(missing.joined(separator: ", "))")
                if items[idx].status == .compatible {
                    items[idx].status = .warning
                }
            }

            var activeConflicts: [String] = []
            for inc in items[idx].conflicts {
                if activeIdSet.contains(inc.lowercased()) {
                    activeConflicts.append(inc)
                }
            }
            if !activeConflicts.isEmpty {
                items[idx].warnings.append("与已启用 Mod 存在声明冲突: \(activeConflicts.joined(separator: ", "))")
                if items[idx].status == .compatible {
                    items[idx].status = .warning
                }
            }
        }

        // Sync active directory: keep ONLY currently enabled & loadable cached packs!
        let desiredActiveFiles = Set(items.compactMap { $0.willLoad ? $0.activeZipPath.map { URL(fileURLWithPath: $0).lastPathComponent } : nil })
        let existingActive = (try? fm.contentsOfDirectory(at: activeDir, includingPropertiesForKeys: nil)) ?? []
        for u in existingActive {
            if !desiredActiveFiles.contains(u.lastPathComponent) {
                try? fm.removeItem(at: u)
            }
        }

        // Sanitize Documents/override.cfg so removed/disabled mods never leave dangling global script classes
        sanitizeOverrideCfg(documentsURL: documentsURL, activeModIds: activeIdSet)

        // Build final diagnostic report
        let activeIds = items.filter { $0.willLoad }.map { $0.modId }
        let report = BrotatoCompatReport(
            generatedAt: Int64(Date().timeIntervalSince1970),
            autoCompatEnabled: control.autoCompatEnabled,
            lastCrashQuarantinedMod: lastQuarantinedMod,
            lastCrashReason: lastCrashReason,
            totalDiscovered: items.count,
            activeCount: activeIds.count,
            compatibleCount: items.filter { $0.status == .compatible }.count,
            autoRepairedCount: items.filter { $0.status == .autoRepaired }.count,
            warningCount: items.filter { $0.status == .warning }.count,
            incompatibleCount: items.filter { $0.status == .incompatible }.count,
            quarantinedCount: items.filter { $0.status == .quarantined }.count,
            mods: items
        )

        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let rData = try? enc.encode(report) {
            try? rData.write(to: reportFileURL(documentsURL: documentsURL), options: .atomic)
        }

        // Write boot sentinel right before Godot loads mods
        if writeBootSentinel && !activeIds.isEmpty {
            let sentinel = BrotatoBootSentinel(
                startedAt: Int64(Date().timeIntervalSince1970),
                activeModIds: activeIds,
                newestModId: newestActiveModId
            )
            if let sData = try? enc.encode(sentinel) {
                try? sData.write(to: sentinelFileURL(documentsURL: documentsURL), options: .atomic)
            }
        }

        return report
    }

    // MARK: - Per-Mod Inspection, Classification & Auto-Repair

    private func inspectAndProcessSingleEntry(
        entryURL: URL,
        documentsURL: URL,
        autoCompatEnabled: Bool,
        disabledLow: Set<String>,
        quarantinedLow: [String: String],
        lcBridgeMeta: [String: LCBridgeModMeta],
        inGameMeta: [String: InGameModMeta]
    ) -> BrotatoModDiagnosticItem {
        let fm = FileManager.default
        let folderName = entryURL.lastPathComponent
        let ext = entryURL.pathExtension.lowercased()
        var isDir: ObjCBool = false
        fm.fileExists(atPath: entryURL.path, isDirectory: &isDir)

        let lcMeta = lcBridgeMeta[folderName.lowercased()]
        let igMeta = inGameMeta[folderName.lowercased()]
        let sourceKind = lcMeta != nil ? "lcmodhub" : (igMeta?.source ?? "local")

        let fallbackId = sanitizeModId(entryURL.deletingPathExtension().lastPathComponent)
        var item = BrotatoModDiagnosticItem(
            modId: fallbackId,
            displayName: lcMeta?.name ?? igMeta?.name ?? entryURL.deletingPathExtension().lastPathComponent,
            author: lcMeta?.author ?? igMeta?.author ?? "Unknown",
            version: lcMeta?.version ?? igMeta?.version ?? "1.0.0",
            description: "",
            sourcePath: folderName,
            sourceKind: sourceKind,
            previewImageUrl: lcMeta?.previewImageUrl ?? igMeta?.previewImageUrl,
            nexusModId: lcMeta?.nexusModId ?? igMeta?.nexusModId,
            workshopId: igMeta?.workshopId,
            status: .compatible,
            enabled: true,
            willLoad: false,
            declaredGameVersions: [],
            declaredModLoaderVersions: [],
            dependencies: [],
            missingDependencies: [],
            conflicts: [],
            repairs: [],
            warnings: [],
            blockReason: nil,
            activeZipPath: nil,
            contentSha256: "",
            fileCount: 0,
            sizeBytes: computeTotalBytes(url: entryURL)
        )

        // Reject unsupported loose file formats immediately (e.g. .dll, .exe, .ct, .rar, .7z)
        if !isDir.boolValue {
            if Self.nativeBinaryExtensions.contains(ext) {
                item.status = .incompatible
                item.enabled = false
                item.blockReason = "桌面二进制/修改器文件 (.\(ext))，iOS arm64 无法运行"
                return item
            }
            if ext == "pck" {
                return inspectRawPckFile(entryURL: entryURL, item: item, documentsURL: documentsURL, disabledLow: disabledLow, quarantinedLow: quarantinedLow)
            }
            if ext != "zip" && ext != "pcz" {
                item.status = .incompatible
                item.enabled = false
                item.blockReason = "不是土豆兄弟 Mod 包（仅支持 .zip / .pck 或 Mod 文件夹，当前为 .\(ext)）"
                return item
            }
        }

        // Compute deterministic content SHA-256 for fast cache reuse
        let sha = computeContentSHA256(url: entryURL, autoCompat: autoCompatEnabled)
        item.contentSha256 = sha

        // Unpack into a temporary working tree to inspect EVERY file honestly & apply repairs
        let workDir = fm.temporaryDirectory.appendingPathComponent("brotato-compat-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: workDir) }
        try? fm.createDirectory(at: workDir, withIntermediateDirectories: true)

        var repairs: [String] = []
        var warnings: [String] = []

        if !isDir.boolValue {
            // Top-level .zip
            var errBuf = [CChar](repeating: 0, count: 256)
            if !brotato_zip_extract_all(entryURL.path, workDir.path, &errBuf, errBuf.count) {
                item.status = .incompatible
                item.enabled = false
                item.blockReason = "压缩包损坏或加密无法解压: \(String(cString: errBuf))"
                return item
            }
        } else {
            // Directory: could be LCModHub Steam Workshop subfolder containing a nested .zip, OR unpacked manifest.json folder!
            let dirContents = (try? fm.contentsOfDirectory(at: entryURL, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
            let nestedZips = dirContents.filter { $0.pathExtension.lowercased() == "zip" }
            let hasManifestDirectly = findManifestURLs(under: entryURL).count > 0

            if !hasManifestDirectly && nestedZips.count == 1 {
                // Steam Workshop / LCModHub subfolder wrapping Author-Mod.zip!
                repairs.append("自动识别子目录内嵌工坊包 \(nestedZips[0].lastPathComponent)")
                var errBuf = [CChar](repeating: 0, count: 256)
                if !brotato_zip_extract_all(nestedZips[0].path, workDir.path, &errBuf, errBuf.count) {
                    item.status = .incompatible
                    item.enabled = false
                    item.blockReason = "内嵌工坊压缩包损坏: \(String(cString: errBuf))"
                    return item
                }
            } else {
                // Copy folder tree into working staging dir
                copyDirectoryContents(from: entryURL, to: workDir)
            }
        }

        // Handle double-zipped Nexus archives (zip containing a single .zip and no manifest yet)
        if findManifestURLs(under: workDir).isEmpty {
            let innerFiles = enumerateFiles(under: workDir)
            let innerZips = innerFiles.filter { $0.pathExtension.lowercased() == "zip" }
            if innerZips.count == 1 {
                let innerZip = innerZips[0]
                let subWork = workDir.appendingPathComponent("__unwrapped_inner", isDirectory: true)
                var errBuf = [CChar](repeating: 0, count: 256)
                if brotato_zip_extract_all(innerZip.path, subWork.path, &errBuf, errBuf.count) {
                    repairs.append("自动解包双层嵌套压缩包 (\(innerZip.lastPathComponent))")
                    try? fm.removeItem(at: innerZip)
                    copyDirectoryContents(from: subWork, to: workDir)
                    try? fm.removeItem(at: subWork)
                }
            }
        }

        // Scan ALL files for blockers (Windows DLL / GDNative / Godot 4 PCK)
        let allWorkFiles = enumerateFiles(under: workDir)
        item.fileCount = allWorkFiles.count

        for f in allWorkFiles {
            let fext = f.pathExtension.lowercased()
            if Self.nativeBinaryExtensions.contains(fext) {
                item.status = .incompatible
                item.enabled = false
                item.blockReason = "包含桌面原生插件/二进制 (\(f.lastPathComponent))，iOS arm64 无法加载"
                return item
            }
            if fext == "pck" {
                if let godotMajor = sniffPckGodotMajorVersion(url: f), godotMajor >= 4 {
                    item.status = .incompatible
                    item.enabled = false
                    item.blockReason = "包含 Godot \(godotMajor).x 格式资源包 (\(f.lastPathComponent))，不兼容 Godot 3.7"
                    return item
                }
            }
        }

        // Locate manifest.json
        let manifests = findManifestURLs(under: workDir)
        guard let manifestURL = manifests.first else {
            item.status = .incompatible
            item.enabled = false
            item.blockReason = "未找到 manifest.json（不是标准的土豆兄弟 GodotModLoader Mod）"
            return item
        }

        let modRootDir = manifestURL.deletingLastPathComponent()
        guard let manifestRaw = try? Data(contentsOf: manifestURL),
              var manifestObj = (try? JSONSerialization.jsonObject(with: manifestRaw)) as? [String: Any] else {
            item.status = .incompatible
            item.enabled = false
            item.blockReason = "manifest.json 格式无效，无法解析"
            return item
        }

        let ns = (manifestObj["namespace"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let mName = (manifestObj["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if ns.isEmpty || mName.isEmpty {
            item.status = .incompatible
            item.enabled = false
            item.blockReason = "manifest.json 缺少有效的 namespace 或 name 字段"
            return item
        }

        let canonicalModId = "\(ns)-\(mName)"
        item.modId = canonicalModId
        if lcMeta == nil {
            item.displayName = mName
        }
        if let ver = manifestObj["version_number"] as? String, !ver.isEmpty {
            item.version = ver
        }
        if let desc = manifestObj["description"] as? String {
            item.description = desc
        }
        if let deps = manifestObj["dependencies"] as? [String] {
            item.dependencies = deps.filter { !$0.isEmpty }
        }

        var extra = (manifestObj["extra"] as? [String: Any]) ?? [:]
        var godotExtra = (extra["godot"] as? [String: Any]) ?? [:]
        if let authors = godotExtra["authors"] as? [String], !authors.isEmpty {
            item.author = authors.joined(separator: ", ")
        }
        let compatGameVers = (godotExtra["compatible_game_version"] as? [String]) ?? []
        let compatMLVers = (godotExtra["compatible_mod_loader_version"] as? [String]) ?? []
        let incompatList = (godotExtra["incompatibilities"] as? [String]) ?? []
        item.declaredGameVersions = compatGameVers
        item.declaredModLoaderVersions = compatMLVers
        item.conflicts = incompatList

        // Check mod_main.gd existence (case-insensitive)
        let modRootFiles = enumerateFiles(under: modRootDir)
        let hasModMain = modRootFiles.contains { $0.lastPathComponent.lowercased() == "mod_main.gd" || $0.lastPathComponent.lowercased() == "mod_main.gdc" }
        if !hasModMain {
            item.status = .incompatible
            item.enabled = false
            item.blockReason = "缺少入口脚本 mod_main.gd（无法被 GodotModLoader 初始化）"
            return item
        }

        // Check quarantine & user disable state using canonical modId (or source folder name)
        if let qReason = quarantinedLow[canonicalModId.lowercased()] ?? quarantinedLow[folderName.lowercased()] {
            item.status = .quarantined
            item.enabled = false
            item.blockReason = qReason
            return item
        }
        let isDisabled = disabledLow.contains(canonicalModId.lowercased()) || disabledLow.contains(folderName.lowercased())
        item.enabled = !isDisabled

        // Check whether directory structure needed normalization (e.g. LCModHub stripped mods-unpacked/<id>/)
        let expectedRelPrefix = "mods-unpacked/\(canonicalModId)"
        let currentRelFromWork = relativePath(of: modRootDir, base: workDir)
        if currentRelFromWork != expectedRelPrefix {
            repairs.append("自动归一化目录结构 → \(expectedRelPrefix)/（兼容 LCModHub 与工坊格式）")
        }

        // Determine if mod targets pre-1.2 game version
        let isDeclared12 = compatGameVers.isEmpty || compatGameVers.contains { $0.hasPrefix("1.2") || $0 == "*" }
        var manifestModified = false
        if !isDeclared12 {
            if autoCompatEnabled {
                var updated = compatGameVers
                if !updated.contains("1.2.0.0") { updated.append("1.2.0.0") }
                if !updated.contains(Self.targetGameVersion) { updated.append(Self.targetGameVersion) }
                godotExtra["compatible_game_version"] = updated
                manifestModified = true
                repairs.append("已放宽 manifest 游戏版本限制 (\(compatGameVers.joined(separator: ",")) → 兼容 1.2.0.6)")
            } else {
                warnings.append("Mod 仅声明支持旧版游戏 (\(compatGameVers.joined(separator: ",")))")
            }
        }
        let isDeclaredML6 = compatMLVers.isEmpty || compatMLVers.contains { $0.hasPrefix("6.") }
        if !isDeclaredML6 {
            if autoCompatEnabled {
                var updated = compatMLVers
                updated.append(Self.targetModLoaderVersion)
                godotExtra["compatible_mod_loader_version"] = updated
                manifestModified = true
                repairs.append("已放宽 ModLoader 版本限制 (\(compatMLVers.joined(separator: ",")) → 兼容 6.3.0)")
            } else {
                warnings.append("Mod 声明需要旧版 ModLoader (\(compatMLVers.joined(separator: ",")))")
            }
        }
        if manifestModified {
            extra["godot"] = godotExtra
            manifestObj["extra"] = extra
            if let outJson = try? JSONSerialization.data(withJSONObject: manifestObj, options: [.prettyPrinted, .sortedKeys]) {
                try? outJson.write(to: manifestURL, options: .atomic)
            }
        }

        // Inspect & Auto-Fix GDScript (.gd), Resources (.tres/.tscn), and Textures (.stex)
        var rewrittenScripts = 0
        var transcodedStex = 0
        var unsupportedBptcCount = 0
        var hitDesktopExecute = false
        var touchedHighRiskCore12: Set<String> = []
        var appliedApiNotes: Set<String> = []

        for fileURL in modRootFiles {
            let fext = fileURL.pathExtension.lowercased()
            if fext == "gd" {
                guard var src = try? String(contentsOf: fileURL, encoding: .utf8) else { continue }
                let original = src

                // Hard blocker check: OS.execute launching Windows executables
                if src.contains("OS.execute(") && (src.contains(".exe") || src.contains("cmd") || src.contains("powershell")) {
                    hitDesktopExecute = true
                }

                // Detect extensions overriding core 1.2 refactored scripts in pre-1.2 mods
                if !isDeclared12 {
                    for coreScript in Self.highRiskCoreScripts12 {
                        if src.contains("extends \"\(coreScript)\"") || src.contains("extends '\(coreScript)'") {
                            touchedHighRiskCore12.insert(coreScript.replacingOccurrences(of: "res://", with: ""))
                        }
                    }
                }

                if autoCompatEnabled {
                    for rule in Self.legacyApiRewrites {
                        if src.contains(rule.pattern) {
                            src = src.replacingOccurrences(of: rule.pattern, with: rule.replacement)
                            appliedApiNotes.insert(rule.note)
                        }
                    }
                    // Fix Windows backslash inside res:// or user:// literals
                    if src.contains("res://") && src.contains("\\\\") {
                        let fixed = fixBackslashesInResPaths(src)
                        if fixed != src {
                            src = fixed
                            appliedApiNotes.insert("修正 GDScript 中 Windows 反斜杠资源路径")
                        }
                    }
                }

                if src != original {
                    try? src.write(to: fileURL, atomically: true, encoding: .utf8)
                    rewrittenScripts += 1
                }
            } else if fext == "tres" || fext == "tscn" {
                if autoCompatEnabled, let src = try? String(contentsOf: fileURL, encoding: .utf8), src.contains("res://") && src.contains("\\") {
                    let fixed = fixBackslashesInResPaths(src)
                    if fixed != src {
                        try? fixed.write(to: fileURL, atomically: true, encoding: .utf8)
                        appliedApiNotes.insert("修正资源文件 (.tres/.tscn) Windows 反斜杠路径")
                    }
                }
            } else if fext == "stex" {
                if autoCompatEnabled {
                    let res = brotato_stex_sanitize_file(fileURL.path)
                    if res == BROTATO_STEX_TRANSCODED_RGBA8 {
                        transcodedStex += 1
                    } else if res == BROTATO_STEX_UNSUPPORTED_VRAM {
                        unsupportedBptcCount += 1
                    }
                }
            }
        }

        if hitDesktopExecute {
            item.status = .incompatible
            item.enabled = false
            item.blockReason = "脚本调用 OS.execute() 启动外部 Windows 程序，iOS 沙盒不支持"
            return item
        }

        for note in appliedApiNotes.sorted() {
            repairs.append(note)
        }
        if rewrittenScripts > 0 {
            repairs.append("自动兼容改写 \(rewrittenScripts) 个 GDScript 文件")
        }
        if transcodedStex > 0 {
            repairs.append("自动将 \(transcodedStex) 张 PC 桌面 S3TC 贴图转码为 iOS RGBA8")
        }
        if unsupportedBptcCount > 0 {
            warnings.append("包含 \(unsupportedBptcCount) 张 BPTC 桌面压缩贴图，可能出现贴图异常")
        }
        if !touchedHighRiskCore12.isEmpty {
            warnings.append("旧版 Mod 覆写了 1.2 大改版核心脚本（\(touchedHighRiskCore12.sorted().joined(separator: ", "))），已启用崩溃哨兵保护，如不兼容将自动隔离")
        }

        item.repairs = repairs
        item.warnings = warnings

        if !warnings.isEmpty {
            item.status = .warning
        } else if !repairs.isEmpty {
            item.status = .autoRepaired
        } else {
            item.status = .compatible
        }

        // Build or reuse cached canonical ZIP in Documents/mods/.brotatocompat_cache/active/<modId>.zip
        let activeZipURL = activeModsDirURL(documentsURL: documentsURL).appendingPathComponent("\(canonicalModId).zip")
        let shaStampURL = cacheRootURL(documentsURL: documentsURL).appendingPathComponent("\(canonicalModId).sha256")

        if item.enabled && item.status.isLoadable {
            let cachedSha = (try? String(contentsOf: shaStampURL, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
            if cachedSha == sha && fm.fileExists(atPath: activeZipURL.path) {
                item.activeZipPath = activeZipURL.path
                item.willLoad = true
            } else {
                // Collect all files under modRootDir and pack them cleanly as mods-unpacked/<canonicalModId>/...
                let packFiles = enumerateFiles(under: modRootDir)
                var relPaths: [String] = []
                var srcPaths: [String] = []
                for f in packFiles {
                    let subRel = relativePath(of: f, base: modRootDir)
                    if subRel.isEmpty { continue }
                    relPaths.append("mods-unpacked/\(canonicalModId)/\(subRel)")
                    srcPaths.append(f.path)
                }

                // Also preserve any sibling top-level non-modRoot files (e.g. direct res:// overrides if present outside mods-unpacked)
                let parentName = modRootDir.deletingLastPathComponent().lastPathComponent.lowercased()
                if parentName == "mods-unpacked" {
                    let outerRoot = modRootDir.deletingLastPathComponent().deletingLastPathComponent()
                    let outerFiles = enumerateFiles(under: outerRoot)
                    let modPrefix = modRootDir.path + "/"
                    for f in outerFiles {
                        if f.path.hasPrefix(modPrefix) { continue }
                        let rel = relativePath(of: f, base: outerRoot)
                        if rel.isEmpty || rel.hasPrefix("__MACOSX/") { continue }
                        relPaths.append(rel)
                        srcPaths.append(f.path)
                    }
                }

                if createZip(at: activeZipURL, relPaths: relPaths, srcPaths: srcPaths) {
                    try? sha.write(to: shaStampURL, atomically: true, encoding: .utf8)
                    item.activeZipPath = activeZipURL.path
                    item.willLoad = true
                } else {
                    item.status = .incompatible
                    item.enabled = false
                    item.blockReason = "打包兼容缓存包失败（磁盘空间不足或权限受限）"
                }
            }
        }

        return item
    }

    private func inspectRawPckFile(
        entryURL: URL,
        item initial: BrotatoModDiagnosticItem,
        documentsURL: URL,
        disabledLow: Set<String>,
        quarantinedLow: [String: String]
    ) -> BrotatoModDiagnosticItem {
        var item = initial
        guard let major = sniffPckGodotMajorVersion(url: entryURL) else {
            item.status = .incompatible
            item.enabled = false
            item.blockReason = "无效的 Godot .pck 文件（文件头不是 GDPC）"
            return item
        }
        if major != 3 {
            item.status = .incompatible
            item.enabled = false
            item.blockReason = "该 .pck 为 Godot \(major).x 格式，土豆兄弟需要 Godot 3.x"
            return item
        }
        item.status = .warning
        item.warnings.append("裸 .pck 包缺少 manifest.json 元数据，请确认适配 1.2.0.6")
        if let q = quarantinedLow[item.modId.lowercased()] {
            item.status = .quarantined
            item.enabled = false
            item.blockReason = q
            return item
        }
        item.enabled = !disabledLow.contains(item.modId.lowercased())
        if item.enabled {
            let dst = activeModsDirURL(documentsURL: documentsURL).appendingPathComponent(entryURL.lastPathComponent)
            try? FileManager.default.removeItem(at: dst)
            if (try? FileManager.default.copyItem(at: entryURL, to: dst)) != nil {
                item.activeZipPath = dst.path
                item.willLoad = true
            }
        }
        return item
    }

    // MARK: - override.cfg Sanitizer (prevents dangling global classes after disabling/removing mods)

    private func sanitizeOverrideCfg(documentsURL: URL, activeModIds: Set<String>) {
        let overrideURL = documentsURL.appendingPathComponent("override.cfg")
        guard let raw = try? String(contentsOf: overrideURL, encoding: .utf8), !raw.isEmpty else { return }

        // Check if any res://mods-unpacked/<modId>/ entry in override.cfg points to an inactive/removed mod
        let regex = try? NSRegularExpression(pattern: "res://mods-unpacked/([^/\"']+)/", options: [.caseInsensitive])
        let nsRaw = raw as NSString
        let matches = regex?.matches(in: raw, range: NSRange(location: 0, length: nsRaw.length)) ?? []
        var hasStale = false
        for m in matches {
            if m.numberOfRanges >= 2 {
                let mid = nsRaw.substring(with: m.range(at: 1)).lowercased()
                if !activeModIds.contains(mid) {
                    hasStale = true
                    break
                }
            }
        }
        if hasStale {
            // Removing stale override.cfg lets GodotModLoader regenerate a clean global class registry on boot
            try? FileManager.default.removeItem(at: overrideURL)
        }
    }

    // MARK: - Pre-Download Remote Compatibility Evaluator (Steam Workshop & NexusMods)

    public static func evaluateRemoteModCompatibility(
        title: String,
        summary: String,
        fileName: String?,
        tags: [String],
        updatedTimestamp: Int64?
    ) -> BrotatoRemoteCompatHint {
        let combined = "\(title) \(summary) \(fileName ?? "") \(tags.joined(separator: " "))".lowercased()

        if let fn = fileName?.lowercased() {
            let ext = URL(fileURLWithPath: fn).pathExtension
            if nativeBinaryExtensions.contains(ext) || combined.contains("cheat engine") || combined.contains("trainer") {
                return BrotatoRemoteCompatHint(
                    level: .unsupported,
                    badge: "不支持",
                    detail: "桌面修改器 / 原生二进制文件，iOS 无法运行"
                )
            }
            if ext == "rar" || ext == "7z" {
                return BrotatoRemoteCompatHint(
                    level: .needsAutoCompat,
                    badge: "需手动解压",
                    detail: "为 .\(ext) 压缩包，需用文件 App 解压后再导入或通过 .zip 版本下载"
                )
            }
        }

        if combined.contains("primal dread") || combined.contains("1.2.") || combined.contains("1.2 ") || combined.contains("6.3") {
            return BrotatoRemoteCompatHint(
                level: .likelyCompatible,
                badge: "适配 1.2",
                detail: "已标明支持 1.2 / 原始恐惧版本，纯 GDScript 原生兼容"
            )
        }

        // Primal Dread 1.2 released late 2026; mods updated after 2026-10-01 are far more likely to support 1.2
        if let ts = updatedTimestamp, ts >= 1790812800 {
            return BrotatoRemoteCompatHint(
                level: .likelyCompatible,
                badge: "近期更新",
                detail: "近期有更新，预计可直接运行或经 AutoCompat 自动适配"
            )
        }

        if combined.contains("outdated") || combined.contains("deprecated") || combined.contains("broken") {
            return BrotatoRemoteCompatHint(
                level: .riskyOldVersion,
                badge: "旧版风险",
                detail: "作者标记已过时，将由 AutoCompat 尝试修复并受崩溃哨兵保护"
            )
        }

        return BrotatoRemoteCompatHint(
            level: .needsAutoCompat,
            badge: "自动适配",
            detail: "标准土豆兄弟 Mod，下载后将由内置 AutoCompat 自动检测并适配 1.2.0.6"
        )
    }

    // MARK: - LCModHub Proactive Read-Only Metadata Bridge

    private struct LCBridgeModMeta {
        let name: String
        let author: String?
        let version: String?
        let nexusModId: Int?
        let previewImageUrl: String?
    }

    private struct InGameModMeta {
        let name: String?
        let author: String?
        let version: String?
        let source: String
        let nexusModId: Int?
        let workshopId: String?
        let previewImageUrl: String?
    }

    private func loadLCModHubBridgeMetadata(documentsURL: URL) -> [String: LCBridgeModMeta] {
        let bridgeURL = documentsURL.appendingPathComponent(".lcmodhub_bridge.json")
        guard let data = try? Data(contentsOf: bridgeURL),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let modsArr = obj["mods"] as? [[String: Any]] else {
            return [:]
        }
        var map: [String: LCBridgeModMeta] = [:]
        for m in modsArr {
            let name = (m["name"] as? String) ?? "Mod"
            let author = m["author"] as? String
            let version = m["version"] as? String
            let nexusId = m["nexusModId"] as? Int
            let preview = m["previewImageUrl"] as? String
            let folders = (m["deployedFolders"] as? [String]) ?? []
            let meta = LCBridgeModMeta(name: name, author: author, version: version, nexusModId: (nexusId ?? 0) > 0 ? nexusId : nil, previewImageUrl: preview)
            for fn in folders {
                map[fn.lowercased()] = meta
            }
        }
        return map
    }

    private func loadInGameInstalledMeta(documentsURL: URL) -> [String: InGameModMeta] {
        let metaURL = documentsURL.appendingPathComponent(".brotato_installed_meta.json")
        guard let data = try? Data(contentsOf: metaURL),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let folders = obj["folders"] as? [String: [String: Any]] else {
            return [:]
        }
        var map: [String: InGameModMeta] = [:]
        for (k, v) in folders {
            map[k.lowercased()] = InGameModMeta(
                name: v["name"] as? String,
                author: v["author"] as? String,
                version: v["version"] as? String,
                source: (v["source"] as? String) ?? "local",
                nexusModId: v["nexusModId"] as? Int,
                workshopId: v["workshopId"] as? String,
                previewImageUrl: v["previewImageUrl"] as? String
            )
        }
        return map
    }

    // MARK: - Helpers

    private func sniffPckGodotMajorVersion(url: URL) -> UInt32? {
        guard let fh = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? fh.close() }
        let hdr = fh.readData(ofLength: 16)
        guard hdr.count >= 16 else { return nil }
        if hdr[0] != 0x47 || hdr[1] != 0x44 || hdr[2] != 0x50 || hdr[3] != 0x43 { // "GDPC"
            return nil
        }
        let major = hdr.withUnsafeBytes { ptr -> UInt32 in
            ptr.load(fromByteOffset: 8, as: UInt32.self).littleEndian
        }
        return major
    }

    private func findManifestURLs(under root: URL) -> [URL] {
        enumerateFiles(under: root).filter { $0.lastPathComponent.lowercased() == "manifest.json" }
    }

    private func enumerateFiles(under root: URL) -> [URL] {
        let fm = FileManager.default
        guard let en = fm.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]) else {
            return []
        }
        var out: [URL] = []
        for case let u as URL in en {
            if u.lastPathComponent == "__MACOSX" {
                en.skipDescendants()
                continue
            }
            if (try? u.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
                out.append(u)
            }
        }
        return out.sorted { $0.path < $1.path }
    }

    private func relativePath(of url: URL, base: URL) -> String {
        let bPath = base.standardizedFileURL.path
        let uPath = url.standardizedFileURL.path
        let prefix = bPath.hasSuffix("/") ? bPath : bPath + "/"
        if uPath == bPath { return "" }
        if uPath.hasPrefix(prefix) {
            return String(uPath.dropFirst(prefix.count))
        }
        return url.lastPathComponent
    }

    private func copyDirectoryContents(from src: URL, to dst: URL) {
        let fm = FileManager.default
        let items = (try? fm.contentsOfDirectory(at: src, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        for item in items {
            if item.lastPathComponent == "__MACOSX" { continue }
            let target = dst.appendingPathComponent(item.lastPathComponent)
            try? fm.removeItem(at: target)
            try? fm.copyItem(at: item, to: target)
        }
    }

    private func computeTotalBytes(url: URL) -> UInt64 {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return 0 }
        if !isDir.boolValue {
            return (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(UInt64.init) ?? 0
        }
        var total: UInt64 = 0
        for f in enumerateFiles(under: url) {
            total += (try? f.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(UInt64.init) ?? 0
        }
        return total
    }

    private func computeContentSHA256(url: URL, autoCompat: Bool) -> String {
        var hasher = SHA256()
        hasher.update(data: Data("v1-compat:\(autoCompat ? 1 : 0)-game:\(Self.targetGameVersion)|".utf8))
        let fm = FileManager.default
        var isDir: ObjCBool = false
        fm.fileExists(atPath: url.path, isDirectory: &isDir)
        let files = isDir.boolValue ? enumerateFiles(under: url) : [url]
        for f in files {
            let rel = isDir.boolValue ? relativePath(of: f, base: url) : f.lastPathComponent
            let rv = try? f.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            let sz = rv?.fileSize ?? 0
            let mt = Int64(rv?.contentModificationDate?.timeIntervalSince1970 ?? 0)
            hasher.update(data: Data("\(rel):\(sz):\(mt)\n".utf8))
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private func createZip(at dstURL: URL, relPaths: [String], srcPaths: [String]) -> Bool {
        guard relPaths.count == srcPaths.count, !relPaths.isEmpty else { return false }
        let cRels = relPaths.map { strdup($0) }
        let cSrcs = srcPaths.map { strdup($0) }
        defer {
            for p in cRels { free(p) }
            for p in cSrcs { free(p) }
        }
        var errBuf = [CChar](repeating: 0, count: 256)
        return cRels.withUnsafeBufferPointer { rBuf in
            cSrcs.withUnsafeBufferPointer { sBuf in
                let rPtr = UnsafePointer<UnsafePointer<CChar>?>(OpaquePointer(rBuf.baseAddress))
                let sPtr = UnsafePointer<UnsafePointer<CChar>?>(OpaquePointer(sBuf.baseAddress))
                return brotato_zip_create_from_files(dstURL.path, rPtr, sPtr, relPaths.count, &errBuf, errBuf.count)
            }
        }
    }

    private func fixBackslashesInResPaths(_ text: String) -> String {
        guard let rx = try? NSRegularExpression(pattern: "(res|user)://[^\"'\\s\\)]+", options: []) else {
            return text
        }
        let ns = text as NSString
        let matches = rx.matches(in: text, range: NSRange(location: 0, length: ns.length))
        if matches.isEmpty { return text }
        var out = text
        for m in matches.reversed() {
            let sub = ns.substring(with: m.range)
            if sub.contains("\\") {
                let fixed = sub.replacingOccurrences(of: "\\\\", with: "/").replacingOccurrences(of: "\\", with: "/")
                if let r = Range(m.range, in: out) {
                    out.replaceSubrange(r, with: fixed)
                }
            }
        }
        return out
    }

    private func sanitizeModId(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let cleaned = raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        let s = String(cleaned).trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        return s.isEmpty ? "unknown_mod" : s
    }
}
