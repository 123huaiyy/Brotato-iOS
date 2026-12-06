import Foundation

// Host-side automated verification suite for BrotatoAutoCompatEngine, BrotatoZipArchive, and BrotatoStexTranscoder.

func assertTrue(_ cond: Bool, _ msg: String) {
    if !cond {
        fputs("FAIL: \(msg)\n", stderr)
        exit(1)
    }
    print("  [PASS] \(msg)")
}

func makeFakeDxt1Stex(width: UInt16 = 4, height: UInt16 = 4) -> Data {
    var d = Data()
    d.append(contentsOf: [0x47, 0x44, 0x53, 0x54]) // GDST
    var w = width.littleEndian; var lw: UInt16 = 0
    var h = height.littleEndian; var lh: UInt16 = 0
    var flags: UInt32 = 4 // FLAG_FILTER
    var df: UInt32 = 17   // GD3_FMT_DXT1 (no PNG/WebP bit!)
    d.append(Data(bytes: &w, count: 2))
    d.append(Data(bytes: &lw, count: 2))
    d.append(Data(bytes: &h, count: 2))
    d.append(Data(bytes: &lh, count: 2))
    d.append(Data(bytes: &flags, count: 4))
    d.append(Data(bytes: &df, count: 4))
    // 1 DXT1 4x4 block (8 bytes): solid bright red RGB565 (0xF800)
    d.append(contentsOf: [0x00, 0xF8, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00])
    return d
}

@main
struct AutoCompatTestRunner {
    static func main() {
        let fm = FileManager.default
        let docs = fm.temporaryDirectory.appendingPathComponent("brotato-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: docs) }
        let modsDir = docs.appendingPathComponent("mods", isDirectory: true)
        try! fm.createDirectory(at: modsDir, withIntermediateDirectories: true)

        let engine = BrotatoAutoCompatEngine()

        // 1. Native 1.2 compatible mod (properly structured mods-unpacked/<id>/ inside .zip)
        do {
            let tmp = docs.appendingPathComponent("src_native", isDirectory: true)
            let inner = tmp.appendingPathComponent("mods-unpacked/Test-Native12", isDirectory: true)
            try! fm.createDirectory(at: inner, withIntermediateDirectories: true)
            let manifest = """
            {
              "name": "Native12",
              "namespace": "Test",
              "version_number": "1.2.0",
              "description": "Clean 1.2 mod",
              "dependencies": [],
              "extra": { "godot": { "authors": ["Tester"], "compatible_game_version": ["1.2.0.6"], "compatible_mod_loader_version": ["6.3.0"] } }
            }
            """
            try! manifest.write(to: inner.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
            try! "extends Node\nfunc _init(): pass\n".write(to: inner.appendingPathComponent("mod_main.gd"), atomically: true, encoding: .utf8)

            let zipOut = modsDir.appendingPathComponent("Test-Native12.zip")
            let relStrs: [String] = ["mods-unpacked/Test-Native12/manifest.json", "mods-unpacked/Test-Native12/mod_main.gd"]
            let srcStrs: [String] = [inner.appendingPathComponent("manifest.json").path, inner.appendingPathComponent("mod_main.gd").path]
            let rels = relStrs.map { $0.withCString { strdup($0) } }
            let srcs = srcStrs.map { $0.withCString { strdup($0) } }
            var err = [CChar](repeating: 0, count: 256)
            let ok = rels.withUnsafeBufferPointer { rb in
                srcs.withUnsafeBufferPointer { sb in
                    brotato_zip_create_from_files(zipOut.path, UnsafePointer(OpaquePointer(rb.baseAddress)), UnsafePointer(OpaquePointer(sb.baseAddress)), 2, &err, 256)
                }
            }
            rels.forEach { free($0) }; srcs.forEach { free($0) }
            assertTrue(ok, "Created Test-Native12.zip")
        }

        // 2. LCModHub unpacked Nexus folder (stripped mods-unpacked/, legacy ModLoader v5 API, old game ver, backslash path, S3TC DXT1 stex!)
        do {
            let folder = modsDir.appendingPathComponent("LegacyMod_Nexus", isDirectory: true)
            try! fm.createDirectory(at: folder, withIntermediateDirectories: true)
            let manifest = """
            {
              "name": "OldHero",
              "namespace": "Author",
              "version_number": "1.0.5",
              "description": "Old 1.1 hero mod",
              "dependencies": [],
              "extra": { "godot": { "authors": ["Author"], "compatible_game_version": ["1.1.0.0"], "compatible_mod_loader_version": ["5.1.0"] } }
            }
            """
            try! manifest.write(to: folder.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
            let gd = """
            extends Node
            func _init():
                ModLoader.install_script_extension("res://mods-unpacked\\\\Author-OldHero\\\\ext.gd")
                var dir = OS.get_executable_path().get_base_dir()
            """
            try! gd.write(to: folder.appendingPathComponent("mod_main.gd"), atomically: true, encoding: .utf8)
            try! makeFakeDxt1Stex().write(to: folder.appendingPathComponent("icon.stex"))
        }

        // 3. Incompatible mod containing Windows .dll
        do {
            let folder = modsDir.appendingPathComponent("BadDllMod", isDirectory: true)
            try! fm.createDirectory(at: folder, withIntermediateDirectories: true)
            try! Data([0x4D, 0x5A]).write(to: folder.appendingPathComponent("hook.dll"))
            try! "{\"name\":\"Bad\",\"namespace\":\"X\"}".write(to: folder.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
            try! "extends Node\n".write(to: folder.appendingPathComponent("mod_main.gd"), atomically: true, encoding: .utf8)
        }

        // 4. Warning mod missing dependency Darkly77-ContentLoader + extending core 1.2 main.gd from 1.1
        do {
            let folder = modsDir.appendingPathComponent("RiskyCoreMod", isDirectory: true)
            try! fm.createDirectory(at: folder, withIntermediateDirectories: true)
            let manifest = """
            {
              "name": "CoreOverhaul",
              "namespace": "OldDev",
              "version_number": "0.9.0",
              "dependencies": ["Darkly77-ContentLoader"],
              "extra": { "godot": { "compatible_game_version": ["1.1.0.0"], "compatible_mod_loader_version": ["6.2.0"] } }
            }
            """
            try! manifest.write(to: folder.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
            try! "extends \"res://main.gd\"\nfunc _ready(): pass\n".write(to: folder.appendingPathComponent("mod_main.gd"), atomically: true, encoding: .utf8)
        }

        // Run boot prepare
        let report = engine.prepareModsForBoot(documentsURL: docs, writeBootSentinel: true)
        assertTrue(report.totalDiscovered == 4, "Discovered all 4 mods (got \(report.totalDiscovered))")

        let mNative = report.mods.first { $0.modId == "Test-Native12" }
        assertTrue(mNative?.status == .compatible && mNative?.willLoad == true, "Native 1.2 mod classified as compatible & active")

        let mLegacy = report.mods.first { $0.modId == "Author-OldHero" }
        assertTrue(mLegacy?.status == .autoRepaired && mLegacy?.willLoad == true, "LCModHub legacy mod auto-repaired & active")
        assertTrue((mLegacy?.repairs.count ?? 0) >= 4, "Legacy mod recorded structure + manifest + API + S3TC repairs (\(mLegacy?.repairs.count ?? 0))")

        // Verify transcoded STEX inside active zip is now RGBA8 (fmt=5)
        if let activeZip = mLegacy?.activeZipPath {
            var ptr: UnsafeMutablePointer<UInt8>? = nil
            var len: Int = 0
            var err = [CChar](repeating: 0, count: 256)
            let ok = brotato_zip_read_entry(activeZip, "mods-unpacked/Author-OldHero/icon.stex", &ptr, &len, &err, 256)
            assertTrue(ok && ptr != nil && len == 20 + 64, "Transcoded RGBA8 .stex packed cleanly into active zip (len=\(len))")
            if let p = ptr {
                let df = UInt32(p[16]) | (UInt32(p[17]) << 8) | (UInt32(p[18]) << 16) | (UInt32(p[19]) << 24)
                assertTrue((df & 0xFFFF) == 5, "Transcoded .stex format is FORMAT_RGBA8 (5)")
                free(p)
            }
        }

        let mBad = report.mods.first { $0.sourcePath == "BadDllMod" }
        assertTrue(mBad?.status == .incompatible && mBad?.willLoad == false, "Windows DLL mod blocked as incompatible")

        let mRisky = report.mods.first { $0.modId == "OldDev-CoreOverhaul" }
        assertTrue(mRisky?.status == .warning, "Pre-1.2 core override + missing dep classified as warning")
        assertTrue(mRisky?.missingDependencies == ["Darkly77-ContentLoader"], "Missing dependency accurately detected")

        // 5. Simulate a boot crash attributed to OldDev-CoreOverhaul in godot.log -> Crash Sentinel auto-quarantine!
        let logURL = docs.appendingPathComponent("logs/godot.log")
        try! "SCRIPT ERROR: Parse Error at res://mods-unpacked/OldDev-CoreOverhaul/mod_main.gd:2\n".write(to: logURL, atomically: true, encoding: .utf8)

        let report2 = engine.prepareModsForBoot(documentsURL: docs, writeBootSentinel: true)
        assertTrue(report2.lastCrashQuarantinedMod == "OldDev-CoreOverhaul", "Crash Sentinel pinpointed & quarantined OldDev-CoreOverhaul")
        let mQ = report2.mods.first { $0.modId == "OldDev-CoreOverhaul" }
        assertTrue(mQ?.status == .quarantined && mQ?.willLoad == false, "Quarantined mod disabled on subsequent boot")

        // 6. Healthy boot clears sentinel
        engine.markBootHealthy(documentsURL: docs)
        assertTrue(!fm.fileExists(atPath: engine.sentinelFileURL(documentsURL: docs).path), "Healthy boot cleared sentinel")

        // 7. Remote pre-download evaluator
        let h1 = BrotatoAutoCompatEngine.evaluateRemoteModCompatibility(title: "Super Potato (1.2 Primal Dread)", summary: "Updated for 1.2", fileName: "Super.zip", tags: ["Characters"], updatedTimestamp: nil)
        assertTrue(h1.level == .likelyCompatible, "Remote 1.2 mod identified as likelyCompatible")
        let h2 = BrotatoAutoCompatEngine.evaluateRemoteModCompatibility(title: "Cheat Engine Table", summary: "Windows trainer", fileName: "Brotato.CT", tags: ["Cheats"], updatedTimestamp: nil)
        assertTrue(h2.level == .unsupported, "Remote Cheat Engine table identified as unsupported")

        print("ALL BROTATO AUTOCOMPAT TESTS PASSED!")
    }
}
