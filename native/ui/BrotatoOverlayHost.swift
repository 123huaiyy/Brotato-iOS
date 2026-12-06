import Foundation
import GameController
import SwiftUI
import UIKit

public final class BrotatoOverlayState: ObservableObject {
    @Published public var isHudHidden: Bool = false
    @Published public var isEditingLayout: Bool = false
    @Published public var controllerConnected: Bool = false
    @Published public var liveFps: Int = 0
    @Published public var liveMemoryShortText: String = ""
    @Published public var toastMessage: String? = nil

    private var toastToken = UUID()

    public func showToast(_ msg: String, duration: TimeInterval = 2.4) {
        let token = UUID()
        toastToken = token
        DispatchQueue.main.async {
            withAnimation(.easeInOut(duration: 0.18)) {
                self.toastMessage = msg
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
                if self.toastToken == token {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        self.toastMessage = nil
                    }
                }
            }
        }
    }
}

/// Pass-through container view that only intercepts touches inside active HUD controls/buttons,
/// forwarding all other screen touches straight down to GodotView (menus, shop cards, buttons).
final class BrotatoPassThroughOverlayView: UIView {
    var hitRects: [CGRect] = []
    var captureAllTouches: Bool = false

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        if captureAllTouches { return true }
        let globalPt = convert(point, to: nil)
        for r in hitRects {
            if r.insetBy(dx: -6, dy: -6).contains(globalPt) {
                return true
            }
        }
        return false
    }
}

public final class BrotatoOverlayHost {
    public static let shared = BrotatoOverlayHost()

    public let state = BrotatoOverlayState()
    private weak var rootVC: UIViewController?
    private weak var godotView: UIView?
    private var overlayContainer: BrotatoPassThroughOverlayView?
    private var overlayHostingVC: UIHostingController<BrotatoRootOverlayView>?
    private var modalHostingVC: UIHostingController<BrotatoHubSheetView>?
    private var telemetryTimer: Timer?
    private var documentsURL: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]

    private init() {}

    public func setDocumentsURL(_ url: URL) {
        documentsURL = url
    }

    public var currentDocumentsURL: URL { documentsURL }

    public func attach(to vc: UIViewController, godotView: UIView) {
        self.rootVC = vc
        self.godotView = godotView

        guard overlayContainer == nil else { return }

        let container = BrotatoPassThroughOverlayView(frame: vc.view.bounds)
        container.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.backgroundColor = .clear

        let hostVC = UIHostingController(rootView: BrotatoRootOverlayView(hostState: state))
        hostVC.view.backgroundColor = .clear
        hostVC.view.frame = container.bounds
        hostVC.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]

        vc.addChild(hostVC)
        container.addSubview(hostVC.view)
        hostVC.didMove(toParent: vc)
        vc.view.addSubview(container)

        self.overlayContainer = container
        self.overlayHostingVC = hostVC

        observeControllers()
        startTelemetry()

        // Show friendly banner if CrashSentinel isolated a bad mod on this boot
        if let report = BrotatoAutoCompatEngine.shared.loadLastReport(documentsURL: documentsURL),
           let qMod = report.lastCrashQuarantinedMod {
            state.showToast("崩溃哨兵已自动隔离异常 Mod: \(qMod)", duration: 4.5)
        }
    }

    public func updateHitRects(_ rects: [String: CGRect], isEditing: Bool) {
        overlayContainer?.hitRects = Array(rects.values)
        overlayContainer?.captureAllTouches = isEditing
    }

    public func openModManager(initialTab: BrotatoHubTab = .mods) {
        guard let vc = rootVC else { return }
        if modalHostingVC != nil { return }

        let sheet = BrotatoHubSheetView(
            documentsURL: documentsURL,
            initialTab: initialTab,
            onDismiss: { [weak self] in
                self?.dismissModal()
            },
            onStartLayoutEdit: { [weak self] in
                self?.dismissModal()
                self?.state.isHudHidden = false
                self?.state.isEditingLayout = true
            }
        )
        let host = UIHostingController(rootView: sheet)
        host.modalPresentationStyle = .pageSheet
        if #available(iOS 16.0, *), let sp = host.sheetPresentationController {
            sp.detents = [.large()]
            sp.prefersGrabberVisible = true
        }
        modalHostingVC = host
        vc.present(host, animated: true)
    }

    public func openWorkshop(url: String) {
        let lower = url.lowercased()
        let tab: BrotatoHubTab = lower.contains("nexus") ? .nexus : .steamWorkshop
        openModManager(initialTab: tab)
    }

    public func dismissModal() {
        modalHostingVC?.dismiss(animated: true)
        modalHostingVC = nil
    }

    private func observeControllers() {
        updateControllerState()
        NotificationCenter.default.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] _ in
            self?.updateControllerState()
        }
        NotificationCenter.default.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in
            self?.updateControllerState()
        }
    }

    private func updateControllerState() {
        let connected = !GCController.controllers().isEmpty
        if state.controllerConnected != connected {
            state.controllerConnected = connected
            if connected {
                state.showToast("已连接手柄，自动隐藏虚拟按键")
            }
        }
    }

    private func startTelemetry() {
        telemetryTimer?.invalidate()
        telemetryTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            let fps = Int(brotato_bridge_get_live_fps())
            var foot: UInt64 = 0
            var avail: UInt64 = 0
            brotato_get_memory_stats(&foot, &avail)
            let mb = Double(foot) / (1024.0 * 1024.0)
            self.state.liveFps = fps
            self.state.liveMemoryShortText = String(format: "%.0fM", mb)
        }
    }
}

// MARK: - ObjC Bridge Entry Points (@objc)

@objc(BrotatoSwiftEntry)
public final class BrotatoSwiftEntry: NSObject {

    @objc public static func prebootPrepareWithDocumentsPath(_ docsPath: String) -> NSDictionary {
        let docsURL = URL(fileURLWithPath: docsPath, isDirectory: true)
        BrotatoOverlayHost.shared.setDocumentsURL(docsURL)

        let engine = BrotatoAutoCompatEngine.shared
        _ = engine.prepareModsForBoot(documentsURL: docsURL, writeBootSentinel: true)

        return [
            "activeModsDir": engine.activeModsDirURL(documentsURL: docsURL).path,
            "configsDir": engine.configsDirURL(documentsURL: docsURL).path,
        ]
    }

    @objc public static func attachOverlayToViewController(_ vc: UIViewController, godotView: UIView) {
        BrotatoOverlayHost.shared.attach(to: vc, godotView: godotView)
    }

    @objc public static func markBootHealthy() {
        let docs = BrotatoOverlayHost.shared.currentDocumentsURL
        BrotatoAutoCompatEngine.shared.markBootHealthy(documentsURL: docs)
    }

    @objc public static func openModManager() {
        BrotatoOverlayHost.shared.openModManager(initialTab: .mods)
    }

    @objc public static func openWorkshopWithUrl(_ url: String) {
        BrotatoOverlayHost.shared.openWorkshop(url: url)
    }

    @objc public static func initialDisplayPrefs() -> NSDictionary {
        let s = BrotatoSettingsStore.shared.settings
        return [
            "fps": NSNumber(value: s.targetFPS),
            "physicsInterp": NSNumber(value: s.physicsInterpolationFor120 ? 1 : 0),
            "stretchMode": NSNumber(value: s.stretchMode),
            "avoidSafeArea": NSNumber(value: s.avoidDynamicIsland ? 1 : 0),
        ]
    }

    @objc public static func initialDlcFlags() -> NSDictionary {
        let s = BrotatoSettingsStore.shared.settings
        return [
            "abyssal": NSNumber(value: s.dlcAbyssalEnabled ? 1 : 0),
            "primal": NSNumber(value: s.dlcPrimalEnabled ? 1 : 0),
        ]
    }

    @objc public static func steamIdentity() -> NSDictionary {
        if let tokens = SteamTokenStore().loadTokens() {
            return [
                "steamId": NSNumber(value: tokens.steamID),
                "persona": tokens.accountName.isEmpty ? "Brotato-iOS" : tokens.accountName,
            ]
        }
        return [
            "steamId": NSNumber(value: UInt64(76561198001942280)),
            "persona": "Brotato-iOS",
        ]
    }
}
