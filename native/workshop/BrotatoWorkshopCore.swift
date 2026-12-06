import Foundation
import SwiftUI

// Unified Steam Workshop (AppID 1942280) + NexusMods (domain: brotato, gameId: 5144) service.
// Every downloaded mod is cleanly installed into Documents/mods/<ModFolder>/ (auto-adopted by unmodified LCModHub)
// and immediately scanned & repaired by BrotatoAutoCompatEngine!

public struct BrotatoNexusModCard: Identifiable, Hashable {
    public let id: Int
    public let name: String
    public let summary: String
    public let author: String
    public let version: String
    public let pictureUrl: String?
    public let downloads: Int
    public let endorsements: Int
    public let updatedAt: Int64?
}

public struct BrotatoNexusModFile: Identifiable, Hashable {
    public let id: Int
    public let name: String
    public let version: String
    public let sizeInBytes: Int64
    public let category: String
    public let uri: String
    public let description: String
}

public enum BrotatoWorkshopError: LocalizedError {
    case message(String)
    public var errorDescription: String? {
        if case .message(let s) = self { return s }
        return nil
    }
}

@MainActor
final class BrotatoWorkshopService: ObservableObject {
    static let shared = BrotatoWorkshopService()
    static let brotatoAppID: UInt32 = 1942280
    static let nexusDomain = "brotato"
    static let nexusGameId = 5144

    // Steam Workshop state
    @Published var steamSignedIn: Bool = false
    @Published var steamAccountName: String? = nil
    @Published var steamLicenseVerified: Bool = false
    @Published var steamCheckingLicense: Bool = false
    @Published var steamLicenseError: String? = nil
    @Published var steamItems: [SteamWorkshopItem] = []
    @Published var steamLoading: Bool = false
    @Published var steamError: String? = nil
    @Published var steamDownloadingId: UInt64? = nil
    @Published var steamDownloadProgress: Double = 0
    @Published var steamDownloadStatus: String = ""

    // NexusMods state
    @Published var nexusMods: [BrotatoNexusModCard] = []
    @Published var nexusLoading: Bool = false
    @Published var nexusError: String? = nil
    @Published var nexusDownloadingFileId: Int? = nil
    @Published var nexusDownloadProgress: Double = 0
    @Published var nexusDownloadStatus: String = ""

    private let session = SteamSession()
    private lazy var fetcher = SteamLibraryFetcher(session: session)
    private lazy var depotDownloader = DepotDownloader(session: session)
    private var signInObserver: NSObjectProtocol?

    private init() {
        refreshSteamSignIn()
        signInObserver = NotificationCenter.default.addObserver(forName: SteamSignIn.didChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.refreshSteamSignIn()
            }
        }
    }

    public func refreshSteamSignIn() {
        steamSignedIn = SteamSignIn.isSignedIn
        steamAccountName = SteamSignIn.accountName
        if !steamSignedIn {
            steamLicenseVerified = false
            steamLicenseError = nil
        }
    }

    public func verifyBrotatoSteamLicense() async {
        guard !steamCheckingLicense else { return }
        refreshSteamSignIn()
        guard steamSignedIn, let name = steamAccountName else {
            steamLicenseError = "请先登录拥有正版《土豆兄弟》的 Steam 账号。"
            return
        }
        if steamLicenseVerified { return }

        steamCheckingLicense = true
        steamLicenseError = nil
        defer { steamCheckingLicense = false }

        do {
            try await session.ensureConnected()
            let sid = session.steamID
            guard sid != 0 else { throw SteamError.disconnected }
            let packages = try await session.awaitPersonalLicenseList()
            let owns = try await fetcher.includesApp(Self.brotatoAppID, in: packages)
            guard owns else {
                throw BrotatoWorkshopError.message("Steam 未返回此账号持有《土豆兄弟》(AppID 1942280) 的正版许可，无法下载创意工坊内容。")
            }
            steamLicenseVerified = true
            brotato_bridge_set_steam_identity(sid, name)
        } catch {
            steamLicenseError = (error as? LocalizedError)?.errorDescription ?? SteamSignIn.message(error)
        }
    }

    // MARK: - Steam Workshop Browse / Search / Download

    func loadSteamWorkshop(order: SteamWorkshopRequests.Order, query: String, page: UInt32 = 1) async {
        if !steamLicenseVerified {
            await verifyBrotatoSteamLicense()
        }
        guard steamLicenseVerified else {
            steamError = steamLicenseError ?? "请先登录并验证 Steam 账号"
            return
        }

        steamLoading = true
        steamError = nil
        defer { steamLoading = false }

        do {
            try await session.ensureConnected()
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

            // Support pasting a direct Workshop ID or steamcommunity URL!
            if let directId = extractWorkshopID(from: trimmed) {
                let resp = try await session.callServiceMethodWithResult(
                    method: .workshopGetDetails,
                    body: SteamWorkshopRequests.details(appID: Self.brotatoAppID, ids: [directId], full: true),
                    timeout: 20
                )
                guard resp.eresult == 1 else {
                    throw BrotatoWorkshopError.message("Steam 返回错误码 \(resp.eresult)")
                }
                let parsed = try SteamWorkshopRequests.page(resp.body, itemsField: 1, totalField: nil)
                steamItems = parsed.items.filter { $0.result == 1 && $0.appID == Self.brotatoAppID }
                if steamItems.isEmpty {
                    steamError = "未找到属于《土豆兄弟》的工坊物品 #\(directId)"
                }
                return
            }

            let effectiveOrder: SteamWorkshopRequests.Order = trimmed.isEmpty ? (order == .search ? .trend : order) : .search
            let resp = try await session.callServiceMethodWithResult(
                method: .workshopQueryFiles,
                body: SteamWorkshopRequests.query(appID: Self.brotatoAppID, order: effectiveOrder, text: trimmed, page: page),
                timeout: 20
            )
            guard resp.eresult == 1 else {
                throw BrotatoWorkshopError.message("工坊查询失败 (EResult=\(resp.eresult))")
            }
            let parsed = try SteamWorkshopRequests.page(resp.body, itemsField: 2)
            steamItems = parsed.items.filter { $0.downloadable }
        } catch {
            steamError = (error as? LocalizedError)?.errorDescription ?? SteamSignIn.message(error)
        }
    }

    func downloadSteamWorkshopItem(_ item: SteamWorkshopItem, documentsURL: URL) async -> Result<BrotatoCompatReport, Error> {
        if !steamLicenseVerified {
            await verifyBrotatoSteamLicense()
        }
        guard steamLicenseVerified else {
            return .failure(BrotatoWorkshopError.message(steamLicenseError ?? "请先验证 Steam 正版许可"))
        }

        steamDownloadingId = item.id
        steamDownloadProgress = 0.05
        steamDownloadStatus = "正在连接 SteamPipe CDN…"
        defer {
            steamDownloadingId = nil
            steamDownloadStatus = ""
        }

        let fm = FileManager.default
        let safeTitle = sanitizeFolderName(item.title, fallback: "Workshop_\(item.id)")
        let folderName = "WS_\(item.id)_\(safeTitle)"
        let targetDir = BrotatoAutoCompatEngine.shared.modsDirURL(documentsURL: documentsURL)
            .appendingPathComponent(folderName, isDirectory: true)
        let journalDir = fm.temporaryDirectory.appendingPathComponent("brotato-ws-journal-\(item.id)", isDirectory: true)
        let stagingDir = fm.temporaryDirectory.appendingPathComponent("brotato-ws-stage-\(item.id)", isDirectory: true)

        try? fm.removeItem(at: stagingDir)
        try? fm.createDirectory(at: stagingDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: journalDir, withIntermediateDirectories: true)
        defer {
            try? fm.removeItem(at: stagingDir)
            try? fm.removeItem(at: journalDir)
        }

        do {
            try await session.ensureConnected()
            if item.content != 0 && item.fileURL.isEmpty {
                _ = try await depotDownloader.installWorkshopItem(
                    appID: Self.brotatoAppID,
                    itemID: item.id,
                    manifestGID: item.content,
                    into: stagingDir,
                    journalDir: journalDir
                ) { [weak self] prog in
                    Task { @MainActor in
                        let frac = prog.fraction
                        self?.steamDownloadProgress = max(0.05, min(0.95, frac))
                        self?.steamDownloadStatus = "下载中 \(Int(frac * 100))%…"
                    }
                }
            } else if let directURL = URL(string: item.fileURL), !item.fileURL.isEmpty {
                steamDownloadStatus = "正在下载工坊直链文件…"
                let (tmpURL, _) = try await URLSession.shared.download(from: directURL)
                let fname = item.fileName.isEmpty ? "\(item.id).zip" : URL(fileURLWithPath: item.fileName).lastPathComponent
                try fm.moveItem(at: tmpURL, to: stagingDir.appendingPathComponent(fname))
            } else {
                throw BrotatoWorkshopError.message("该工坊条目没有可下载的内容清单")
            }

            steamDownloadProgress = 0.96
            steamDownloadStatus = "正在部署并执行 AutoCompat 适配检查…"

            try? fm.removeItem(at: targetDir)
            try fm.createDirectory(at: targetDir.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.moveItem(at: stagingDir, to: targetDir)

            BrotatoLCModHubBridge.shared.recordInGameInstall(
                documentsURL: documentsURL,
                folderName: folderName,
                name: item.title,
                author: nil,
                version: nil,
                source: "workshop",
                workshopId: String(item.id),
                previewImageUrl: item.normalizedPreviewURL?.absoluteString
            )

            let report = BrotatoAutoCompatEngine.shared.prepareModsForBoot(documentsURL: documentsURL, writeBootSentinel: false)
            steamDownloadProgress = 1.0
            return .success(report)
        } catch {
            return .failure(error)
        }
    }

    // MARK: - NexusMods GraphQL Browse / File List / Install

    public func loadNexusMods(keyword: String, sortField: String = "endorsements", offset: Int = 0) async {
        nexusLoading = true
        nexusError = nil
        defer { nexusLoading = false }

        let escapedKw = keyword
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")

        let filterClause: String
        if escapedKw.isEmpty {
            filterClause = "{ gameDomainName: [{ value: \"\(Self.nexusDomain)\", op: EQUALS }] }"
        } else {
            filterClause = "{ gameDomainName: [{ value: \"\(Self.nexusDomain)\", op: EQUALS }], name: [{ value: \"\(escapedKw)\", op: WILDCARD }] }"
        }

        let gql = """
        {
          mods(filter: \(filterClause), sort: [{ \(sortField): { direction: DESC } }], offset: \(offset), count: 24) {
            nodes {
              modId
              name
              summary
              author
              version
              pictureUrl
              downloads
              endorsements
              updatedAt
            }
          }
        }
        """

        do {
            let json = try await postNexusGraphQL(gql)
            guard let dataObj = json["data"] as? [String: Any],
                  let modsObj = dataObj["mods"] as? [String: Any],
                  let nodes = modsObj["nodes"] as? [[String: Any]] else {
                nexusMods = []
                return
            }
            nexusMods = nodes.compactMap { n in
                guard let id = n["modId"] as? Int else { return nil }
                var updatedTs: Int64? = nil
                if let iso = n["updatedAt"] as? String {
                    let f = ISO8601DateFormatter()
                    if let dt = f.date(from: iso) { updatedTs = Int64(dt.timeIntervalSince1970) }
                }
                return BrotatoNexusModCard(
                    id: id,
                    name: (n["name"] as? String) ?? "Mod #\(id)",
                    summary: (n["summary"] as? String) ?? "",
                    author: (n["author"] as? String) ?? "Unknown",
                    version: (n["version"] as? String) ?? "",
                    pictureUrl: n["pictureUrl"] as? String,
                    downloads: (n["downloads"] as? Int) ?? 0,
                    endorsements: (n["endorsements"] as? Int) ?? 0,
                    updatedAt: updatedTs
                )
            }
        } catch {
            nexusError = error.localizedDescription
        }
    }

    public func fetchNexusFiles(modId: Int) async throws -> [BrotatoNexusModFile] {
        let gql = """
        {
          modFiles(modId: \(modId), gameId: \(Self.nexusGameId)) {
            fileId
            name
            version
            sizeInBytes
            category
            uri
            description
          }
        }
        """
        let json = try await postNexusGraphQL(gql)
        guard let dataObj = json["data"] as? [String: Any],
              let arr = dataObj["modFiles"] as? [[String: Any]] else {
            return []
        }
        return arr.compactMap { f in
            guard let fid = f["fileId"] as? Int else { return nil }
            let sz: Int64
            if let num = f["sizeInBytes"] as? NSNumber { sz = num.int64Value }
            else if let str = f["sizeInBytes"] as? String, let v = Int64(str) { sz = v }
            else { sz = 0 }
            return BrotatoNexusModFile(
                id: fid,
                name: (f["name"] as? String) ?? "File #\(fid)",
                version: (f["version"] as? String) ?? "",
                sizeInBytes: sz,
                category: (f["category"] as? String) ?? "",
                uri: (f["uri"] as? String) ?? "",
                description: (f["description"] as? String) ?? ""
            )
        }
    }

    public func effectiveNexusApiKey(documentsURL: URL) -> String? {
        let localKey = BrotatoSettingsStore.shared.settings.nexusApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !localKey.isEmpty { return localKey }
        return BrotatoLCModHubBridge.shared.probeEnvironment(documentsURL: documentsURL).sharedNexusApiKey
    }

    public func fetchNexusDirectDownloadURL(modId: Int, fileId: Int, apiKey: String) async throws -> URL {
        guard let url = URL(string: "https://api.nexusmods.com/v1/games/\(Self.nexusDomain)/mods/\(modId)/files/\(fileId)/download_link.json") else {
            throw BrotatoWorkshopError.message("无效的 N 网下载接口")
        }
        var req = URLRequest(url: url)
        req.setValue(apiKey, forHTTPHeaderField: "apikey")
        req.setValue("Brotato-iOS/1.0", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode != 200 {
            throw BrotatoWorkshopError.message("N网 API 返回 HTTP \(http.statusCode)（非 Premium 账号请使用内置浏览器免费下载）")
        }
        guard let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]],
              let firstUri = arr.first?["URI"] as? String,
              let dlURL = URL(string: firstUri) else {
            throw BrotatoWorkshopError.message("未获取到 N 网直链地址")
        }
        return dlURL
    }

    /// Downloads via SVDownloader (multi-stream) and installs into Documents/mods/NX_<modId>_<name>/ then runs AutoCompat!
    public func downloadAndInstallNexusURL(
        _ directURL: URL,
        suggestedFileName: String,
        mod: BrotatoNexusModCard?,
        fileId: Int,
        documentsURL: URL
    ) async -> Result<BrotatoCompatReport, Error> {
        nexusDownloadingFileId = fileId
        nexusDownloadProgress = 0.05
        nexusDownloadStatus = "正在多线程下载…"
        defer {
            nexusDownloadingFileId = nil
            nexusDownloadStatus = ""
        }

        let maxConns = UInt(BrotatoLCModHubBridge.shared.probeEnvironment(documentsURL: documentsURL).sharedMaxConnections)
        let req = SVDownloadRequest()
        req.url = directURL
        req.suggestedFileName = suggestedFileName
        req.maxConnections = max(1, min(8, maxConns))

        do {
            let localURL: URL = try await withCheckedThrowingContinuation { cont in
                _ = SVDownloader.shared().startDownload(with: req, progress: { [weak self] p in
                    Task { @MainActor in
                        self?.nexusDownloadProgress = max(0.05, min(0.95, p.fraction))
                        self?.nexusDownloadStatus = p.statusMessage
                    }
                }, completion: { fileURL, _, err in
                    if let err {
                        cont.resume(throwing: err)
                    } else if let fileURL {
                        cont.resume(returning: fileURL)
                    } else {
                        cont.resume(throwing: BrotatoWorkshopError.message("下载未返回本地文件"))
                    }
                })
            }

            nexusDownloadProgress = 0.96
            nexusDownloadStatus = "正在安装并执行 AutoCompat 适配…"
            let report = try installLocalArchive(
                archiveURL: localURL,
                displayName: mod?.name ?? localURL.deletingPathExtension().lastPathComponent,
                author: mod?.author,
                version: mod?.version,
                source: "nexus",
                nexusModId: mod?.id,
                previewImageUrl: mod?.pictureUrl,
                documentsURL: documentsURL
            )
            try? FileManager.default.removeItem(at: localURL)
            nexusDownloadProgress = 1.0
            return .success(report)
        } catch {
            return .failure(error)
        }
    }

    /// Installs any local .zip / .pck file cleanly into Documents/mods/<ModFolder>/ (auto-adopted by LCModHub!) and runs AutoCompat.
    public func installLocalArchive(
        archiveURL: URL,
        displayName: String? = nil,
        author: String? = nil,
        version: String? = nil,
        source: String = "local",
        nexusModId: Int? = nil,
        previewImageUrl: String? = nil,
        documentsURL: URL
    ) throws -> BrotatoCompatReport {
        let fm = FileManager.default
        let modsDir = BrotatoAutoCompatEngine.shared.modsDirURL(documentsURL: documentsURL)
        try fm.createDirectory(at: modsDir, withIntermediateDirectories: true)

        let ext = archiveURL.pathExtension.lowercased()
        let baseTitle = displayName ?? archiveURL.deletingPathExtension().lastPathComponent
        let prefix = nexusModId != nil ? "NX_\(nexusModId!)_" : ""
        let folderName = sanitizeFolderName("\(prefix)\(baseTitle)", fallback: "Mod_\(Int(Date().timeIntervalSince1970))")
        let targetDir = modsDir.appendingPathComponent(folderName, isDirectory: true)

        if ext == "zip" {
            try? fm.removeItem(at: targetDir)
            try fm.createDirectory(at: targetDir, withIntermediateDirectories: true)
            var errBuf = [CChar](repeating: 0, count: 256)
            if !brotato_zip_extract_all(archiveURL.path, targetDir.path, &errBuf, errBuf.count) {
                // Keep raw zip inside subfolder so AutoCompat gives clear diagnostic if corrupt
                let dstZip = targetDir.appendingPathComponent(archiveURL.lastPathComponent)
                try? fm.copyItem(at: archiveURL, to: dstZip)
            }
        } else {
            let dstFile = modsDir.appendingPathComponent(archiveURL.lastPathComponent)
            try? fm.removeItem(at: dstFile)
            try fm.copyItem(at: archiveURL, to: dstFile)
        }

        BrotatoLCModHubBridge.shared.recordInGameInstall(
            documentsURL: documentsURL,
            folderName: folderName,
            name: baseTitle,
            author: author,
            version: version,
            source: source,
            nexusModId: nexusModId,
            previewImageUrl: previewImageUrl
        )

        return BrotatoAutoCompatEngine.shared.prepareModsForBoot(documentsURL: documentsURL, writeBootSentinel: false)
    }

    // MARK: - Helpers

    private func postNexusGraphQL(_ query: String) async throws -> [String: Any] {
        guard let url = URL(string: "https://api.nexusmods.com/v2/graphql") else {
            throw BrotatoWorkshopError.message("Invalid GraphQL URL")
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Brotato-iOS/1.0", forHTTPHeaderField: "User-Agent")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["query": query])
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
            throw BrotatoWorkshopError.message("N网 GraphQL 返回 HTTP \(http.statusCode)")
        }
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw BrotatoWorkshopError.message("N网返回数据格式异常")
        }
        return obj
    }

    private func extractWorkshopID(from input: String) -> UInt64? {
        if let direct = UInt64(input), direct > 100000 { return direct }
        if let rx = try? NSRegularExpression(pattern: "id=([0-9]{6,15})"),
           let m = rx.firstMatch(in: input, range: NSRange(location: 0, length: (input as NSString).length)),
           m.numberOfRanges >= 2 {
            return UInt64((input as NSString).substring(with: m.range(at: 1)))
        }
        return nil
    }

    private func sanitizeFolderName(_ raw: String, fallback: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let cleaned = raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        let s = String(cleaned).trimmingCharacters(in: CharacterSet(charactersIn: "_")).prefix(48)
        return s.isEmpty ? fallback : String(s)
    }
}
