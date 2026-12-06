import SwiftUI
import UIKit
import WebKit

// MARK: - Steam Workshop Tab (AppID 1942280 via SwiftSteam)

struct BrotatoSteamWorkshopTab: View {
    let documentsURL: URL
    @Binding var searchText: String
    let onModInstalled: (BrotatoCompatReport, String) -> Void

    @ObservedObject private var service = BrotatoWorkshopService.shared
    @State private var order: SteamWorkshopRequests.Order = .trend
    @State private var showSignIn = false
    @State private var alertMessage: String? = nil

    var body: some View {
        VStack(spacing: 0) {
            // Top Steam account & search bar
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    if service.steamSignedIn {
                        Label(service.steamAccountName ?? "Steam", systemImage: service.steamLicenseVerified ? "checkmark.seal.fill" : "person.crop.circle")
                            .font(.caption.bold())
                            .foregroundColor(service.steamLicenseVerified ? .green : .orange)
                        Spacer()
                        if !service.steamLicenseVerified {
                            Button(service.steamCheckingLicense ? "验证中…" : "验证正版许可") {
                                Task { await service.verifyBrotatoSteamLicense() }
                            }
                            .font(.caption.bold())
                            .buttonStyle(.borderedProminent)
                            .disabled(service.steamCheckingLicense)
                        }
                        Button("账号") { showSignIn = true }
                            .font(.caption)
                            .buttonStyle(.bordered)
                    } else {
                        Label("需登录拥有《土豆兄弟》的 Steam 账号", systemImage: "lock.fill")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Spacer()
                        Button("Steam 登录") { showSignIn = true }
                            .font(.caption.bold())
                            .buttonStyle(.borderedProminent)
                    }
                }

                HStack(spacing: 8) {
                    TextField("搜索工坊 Mod 或粘贴工坊 ID / 链接…", text: $searchText)
                        .textFieldStyle(.roundedBorder)
                        .submitLabel(.search)
                        .onSubmit { triggerSearch() }

                    Picker("排序", selection: $order) {
                        Text("本周热门").tag(SteamWorkshopRequests.Order.trend)
                        Text("最多订阅").tag(SteamWorkshopRequests.Order.subscribed)
                        Text("最新发布").tag(SteamWorkshopRequests.Order.recent)
                    }
                    .pickerStyle(.menu)
                    .onChange(of: order) { _ in triggerSearch() }

                    Button("搜索") { triggerSearch() }
                        .buttonStyle(.borderedProminent)
                        .disabled(service.steamLoading)
                }
            }
            .padding(12)
            .background(Color(.secondarySystemBackground))

            if let licErr = service.steamLicenseError {
                Text(licErr)
                    .font(.caption)
                    .foregroundColor(.red)
                    .padding(10)
            }
            if let err = service.steamError {
                Text(err)
                    .font(.caption)
                    .foregroundColor(.red)
                    .padding(10)
            }

            if service.steamLoading {
                Spacer()
                ProgressView("正在加载 Steam 创意工坊 (1942280)…")
                Spacer()
            } else if service.steamItems.isEmpty {
                Spacer()
                VStack(spacing: 10) {
                    Image(systemName: "shippingbox")
                        .font(.system(size: 36))
                        .foregroundColor(.secondary)
                    Text(service.steamSignedIn ? "点击「搜索」浏览土豆兄弟 Steam 创意工坊" : "请先点击右上角「Steam 登录」验证正版许可")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    if service.steamSignedIn {
                        Button("加载热门创意工坊") { triggerSearch() }
                            .buttonStyle(.borderedProminent)
                    }
                }
                Spacer()
            } else {
                List(service.steamItems) { item in
                    BrotatoSteamItemRow(
                        item: item,
                        isDownloading: service.steamDownloadingId == item.id,
                        progress: service.steamDownloadProgress,
                        status: service.steamDownloadStatus,
                        busyAny: service.steamDownloadingId != nil
                    ) {
                        Task {
                            let res = await service.downloadSteamWorkshopItem(item, documentsURL: documentsURL)
                            switch res {
                            case .success(let report):
                                onModInstalled(report, "已下载并自动适配：\(item.title)")
                            case .failure(let err):
                                alertMessage = err.localizedDescription
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .sheet(isPresented: $showSignIn) {
            SteamSignInView()
        }
        .alert("Steam 工坊提示", isPresented: Binding(get: { alertMessage != nil }, set: { if !$0 { alertMessage = nil } })) {
            Button("好", role: .cancel) {}
        } message: {
            Text(alertMessage ?? "")
        }
        .onAppear {
            if service.steamSignedIn && service.steamItems.isEmpty {
                triggerSearch()
            }
        }
    }

    private func triggerSearch() {
        Task {
            await service.loadSteamWorkshop(order: order, query: searchText, page: 1)
        }
    }
}

private struct BrotatoSteamItemRow: View {
    let item: SteamWorkshopItem
    let isDownloading: Bool
    let progress: Double
    let status: String
    let busyAny: Bool
    let onDownload: () -> Void

    var body: some View {
        let hint = BrotatoAutoCompatEngine.evaluateRemoteModCompatibility(
            title: item.title,
            summary: item.summary,
            fileName: item.fileName,
            tags: [],
            updatedTimestamp: item.timeUpdated > 0 ? Int64(item.timeUpdated) : nil
        )
        HStack(alignment: .top, spacing: 10) {
            AsyncImage(url: item.normalizedPreviewURL) { phase in
                if let img = phase.image {
                    img.resizable().scaledToFill()
                } else {
                    Color.gray.opacity(0.2)
                        .overlay(Image(systemName: "puzzlepiece.extension").foregroundColor(.secondary))
                }
            }
            .frame(width: 58, height: 58)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(item.title)
                        .font(.subheadline.bold())
                        .lineLimit(1)
                    BrotatoRemoteHintBadge(hint: hint)
                }
                if !item.summary.isEmpty {
                    Text(item.summary)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
                HStack(spacing: 10) {
                    Text("ID: \(item.id)")
                    if item.fileSize > 0 {
                        Text(ByteCountFormatter.string(fromByteCount: Int64(item.fileSize), countStyle: .file))
                    }
                    if item.subscriptions > 0 {
                        Text("订阅 \(item.subscriptions)")
                    }
                }
                .font(.caption2)
                .foregroundColor(.secondary)

                if isDownloading {
                    ProgressView(value: progress)
                    Text(status).font(.caption2).foregroundColor(.accentColor)
                }
            }

            Spacer(minLength: 4)

            Button(isDownloading ? "下载中" : "下载") {
                onDownload()
            }
            .font(.caption.bold())
            .buttonStyle(.borderedProminent)
            .disabled(busyAny || hint.level == .unsupported)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - NexusMods Tab (domain: brotato, gameId: 5144)

struct BrotatoNexusTab: View {
    let documentsURL: URL
    @Binding var searchText: String
    let onModInstalled: (BrotatoCompatReport, String) -> Void

    @ObservedObject private var service = BrotatoWorkshopService.shared
    @State private var sortField = "endorsements"
    @State private var selectedMod: BrotatoNexusModCard? = nil

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                TextField("搜索 N 网 (NexusMods) 土豆兄弟 Mod…", text: $searchText)
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.search)
                    .onSubmit { triggerSearch() }

                Picker("排序", selection: $sortField) {
                    Text("推荐度").tag("endorsements")
                    Text("下载量").tag("downloads")
                    Text("最新更新").tag("updatedAt")
                }
                .pickerStyle(.menu)
                .onChange(of: sortField) { _ in triggerSearch() }

                Button("搜索") { triggerSearch() }
                    .buttonStyle(.borderedProminent)
                    .disabled(service.nexusLoading)
            }
            .padding(12)
            .background(Color(.secondarySystemBackground))

            if let err = service.nexusError {
                Text(err).font(.caption).foregroundColor(.red).padding(8)
            }

            if service.nexusLoading {
                Spacer()
                ProgressView("正在加载 N 网土豆兄弟 Mod…")
                Spacer()
            } else if service.nexusMods.isEmpty {
                Spacer()
                Button("加载 N 网热门 Mod") { triggerSearch() }
                    .buttonStyle(.borderedProminent)
                Spacer()
            } else {
                List(service.nexusMods) { mod in
                    let hint = BrotatoAutoCompatEngine.evaluateRemoteModCompatibility(
                        title: mod.name,
                        summary: mod.summary,
                        fileName: nil,
                        tags: [],
                        updatedTimestamp: mod.updatedAt
                    )
                    Button {
                        selectedMod = mod
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            AsyncImage(url: mod.pictureUrl.flatMap(URL.init(string:))) { phase in
                                if let img = phase.image { img.resizable().scaledToFill() }
                                else { Color.gray.opacity(0.2) }
                            }
                            .frame(width: 58, height: 58)
                            .clipShape(RoundedRectangle(cornerRadius: 8))

                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(mod.name).font(.subheadline.bold()).foregroundColor(.primary).lineLimit(1)
                                    BrotatoRemoteHintBadge(hint: hint)
                                }
                                Text(mod.summary).font(.caption).foregroundColor(.secondary).lineLimit(2)
                                HStack(spacing: 10) {
                                    Text("作者 \(mod.author)")
                                    if !mod.version.isEmpty { Text("v\(mod.version)") }
                                    Text("下载 \(mod.downloads)")
                                }
                                .font(.caption2)
                                .foregroundColor(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption).foregroundColor(.secondary)
                        }
                        .padding(.vertical, 3)
                    }
                }
                .listStyle(.plain)
            }
        }
        .sheet(item: $selectedMod) { mod in
            BrotatoNexusDetailSheet(mod: mod, documentsURL: documentsURL) { report, msg in
                selectedMod = nil
                onModInstalled(report, msg)
            }
        }
        .onAppear {
            if service.nexusMods.isEmpty {
                triggerSearch()
            }
        }
    }

    private func triggerSearch() {
        Task {
            await service.loadNexusMods(keyword: searchText, sortField: sortField)
        }
    }
}

private struct BrotatoNexusDetailSheet: View {
    let mod: BrotatoNexusModCard
    let documentsURL: URL
    let onInstalled: (BrotatoCompatReport, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var service = BrotatoWorkshopService.shared
    @State private var files: [BrotatoNexusModFile] = []
    @State private var loading = true
    @State private var errorMsg: String? = nil
    @State private var webDownloadFile: BrotatoNexusModFile? = nil

    var body: some View {
        NavigationStack {
            List {
                Section("简介") {
                    Text(mod.summary.isEmpty ? "暂无简介" : mod.summary).font(.footnote)
                    LabeledContent("作者", value: mod.author)
                    LabeledContent("Nexus ID", value: "#\(mod.id)")
                }

                Section("可用文件（已附带兼容性预检）") {
                    if loading {
                        ProgressView("正在拉取文件列表…")
                    } else if let err = errorMsg {
                        Text(err).foregroundColor(.red).font(.caption)
                    } else if files.isEmpty {
                        Text("暂无可下载文件").foregroundColor(.secondary)
                    } else {
                        ForEach(files) { file in
                            let hint = BrotatoAutoCompatEngine.evaluateRemoteModCompatibility(
                                title: "\(mod.name) \(file.name)",
                                summary: file.description,
                                fileName: file.uri,
                                tags: [],
                                updatedTimestamp: mod.updatedAt
                            )
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(file.name).font(.subheadline.bold())
                                    Spacer()
                                    BrotatoRemoteHintBadge(hint: hint)
                                }
                                Text("\(file.uri) · \(ByteCountFormatter.string(fromByteCount: file.sizeInBytes, countStyle: .file))")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                Text(hint.detail).font(.caption2).foregroundColor(.secondary)

                                if service.nexusDownloadingFileId == file.id {
                                    ProgressView(value: service.nexusDownloadProgress)
                                    Text(service.nexusDownloadStatus).font(.caption2)
                                } else {
                                    HStack(spacing: 8) {
                                        if let apiKey = service.effectiveNexusApiKey(documentsURL: documentsURL), !apiKey.isEmpty {
                                            Button("API 极速下载") {
                                                Task { await startApiDownload(file: file, apiKey: apiKey) }
                                            }
                                            .font(.caption.bold())
                                            .buttonStyle(.borderedProminent)
                                            .disabled(hint.level == .unsupported || service.nexusDownloadingFileId != nil)
                                        }
                                        Button("免费网页下载 (Slow)") {
                                            webDownloadFile = file
                                        }
                                        .font(.caption.bold())
                                        .buttonStyle(.bordered)
                                        .disabled(hint.level == .unsupported || service.nexusDownloadingFileId != nil)
                                    }
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
            .navigationTitle(mod.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .sheet(item: $webDownloadFile) { f in
                BrotatoNexusWebDownloadSheet(mod: mod, file: f, documentsURL: documentsURL) { report in
                    webDownloadFile = nil
                    onInstalled(report, "已从 N 网下载并适配：\(mod.name)")
                }
            }
            .task {
                do {
                    files = try await service.fetchNexusFiles(modId: mod.id)
                } catch {
                    errorMsg = error.localizedDescription
                }
                loading = false
            }
        }
    }

    private func startApiDownload(file: BrotatoNexusModFile, apiKey: String) async {
        do {
            let dlURL = try await service.fetchNexusDirectDownloadURL(modId: mod.id, fileId: file.id, apiKey: apiKey)
            let res = await service.downloadAndInstallNexusURL(dlURL, suggestedFileName: file.uri, mod: mod, fileId: file.id, documentsURL: documentsURL)
            switch res {
            case .success(let report):
                onInstalled(report, "已从 N 网直链下载并适配：\(mod.name)")
            case .failure(let err):
                errorMsg = err.localizedDescription
            }
        } catch {
            errorMsg = error.localizedDescription
        }
    }
}

// MARK: - Free NexusMods WKWebView Slow Download Interceptor

private struct BrotatoNexusWebDownloadSheet: View {
    let mod: BrotatoNexusModCard
    let file: BrotatoNexusModFile
    let documentsURL: URL
    let onDone: (BrotatoCompatReport) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var statusText = "请在页面中登录 N 网账号并点击「Slow Download」，下载将自动拦截安装…"

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Text(statusText)
                    .font(.caption)
                    .padding(8)
                    .frame(maxWidth: .infinity)
                    .background(Color(.secondarySystemBackground))

                BrotatoNexusWebView(
                    url: URL(string: "https://www.nexusmods.com/brotato/mods/\(mod.id)?tab=files&file_id=\(file.id)")!,
                    onInterceptDownload: { dlURL, suggestedName in
                        statusText = "已拦截下载链接，正在下载并自动适配…"
                        Task {
                            let res = await BrotatoWorkshopService.shared.downloadAndInstallNexusURL(
                                dlURL,
                                suggestedFileName: suggestedName.isEmpty ? file.uri : suggestedName,
                                mod: mod,
                                fileId: file.id,
                                documentsURL: documentsURL
                            )
                            switch res {
                            case .success(let report):
                                onDone(report)
                            case .failure(let err):
                                statusText = "下载失败: \(err.localizedDescription)"
                            }
                        }
                    }
                )
            }
            .navigationTitle("N 网免费下载")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}

private struct BrotatoNexusWebView: UIViewRepresentable {
    let url: URL
    let onInterceptDownload: (URL, String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onIntercept: onInterceptDownload) }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.navigationDelegate = context.coordinator
        wv.load(URLRequest(url: url))
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKDownloadDelegate {
        let onIntercept: (URL, String) -> Void
        var intercepted = false

        init(onIntercept: @escaping (URL, String) -> Void) { self.onIntercept = onIntercept }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if let u = navigationAction.request.url {
                let host = (u.host ?? "").lowercased()
                let ext = u.pathExtension.lowercased()
                if !intercepted && (host.contains("cf-files.nexusmods.com") || host.contains("supporter-files.nexusmods.com") || ext == "zip" || ext == "pck") {
                    intercepted = true
                    decisionHandler(.cancel)
                    onIntercept(u, u.lastPathComponent)
                    return
                }
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            if !navigationResponse.canShowMIMEType, let u = navigationResponse.response.url {
                if !intercepted {
                    intercepted = true
                    decisionHandler(.cancel)
                    onIntercept(u, navigationResponse.response.suggestedFilename ?? u.lastPathComponent)
                    return
                }
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
            download.delegate = self
        }

        func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
            if !intercepted, let u = response.url {
                intercepted = true
                onIntercept(u, suggestedFilename)
            }
            completionHandler(nil)
        }
    }
}

struct BrotatoRemoteHintBadge: View {
    let hint: BrotatoRemoteCompatHint

    var color: Color {
        switch hint.level {
        case .likelyCompatible: return .green
        case .needsAutoCompat: return .blue
        case .riskyOldVersion: return .orange
        case .unsupported: return .red
        }
    }

    var body: some View {
        Text(hint.badge)
            .font(.system(size: 10, weight: .bold))
            .foregroundColor(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.15)))
    }
}
