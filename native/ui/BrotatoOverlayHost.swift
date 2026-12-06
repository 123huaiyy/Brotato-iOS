import Foundation
import GameController
import SwiftUI
import UIKit

/// Landscape-locked hosting controller for modal Mod Manager, Workshop, and Layout Editor sheets.
private final class BrotatoLandscapeHostingController<Content: View>: UIHostingController<Content> {
    var onDismiss: (() -> Void)?
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }
    override var preferredInterfaceOrientationForPresentation: UIInterfaceOrientation { .landscapeRight }
    override var prefersStatusBarHidden: Bool { true }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed || presentingViewController == nil {
            onDismiss?()
        }
    }
}

/// Isolated live telemetry store so 1-second FPS/RAM updates NEVER rebuild BrotatoRootOverlayView
/// or interrupt active UIKit multi-touch joystick/button tracking.
public final class BrotatoTelemetryState: ObservableObject {
    public static let shared = BrotatoTelemetryState()

    @Published public var liveFps: Int = 0
    @Published public var liveMemoryShortText: String = ""
    @Published public var liveMemoryRatio: Double = 0.0

    private init() {}
}

public final class BrotatoOverlayState: ObservableObject {
    @Published public var isHudHidden: Bool = false {
        didSet {
            if isHudHidden {
                BrotatoDirectTouchUIView.resetAll()
            }
        }
    }
    @Published public var isEditingLayout: Bool = false {
        didSet {
            BrotatoOverlayHost.shared.setCaptureAllTouches(isEditingLayout)
            if isEditingLayout {
                BrotatoDirectTouchUIView.resetAll()
            }
        }
    }
    @Published public var controllerConnected: Bool = false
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

/// Pass-through container view that routes touches inside active HUD controls/buttons to SwiftUI/UIKit
/// and lets every other touch fall cleanly through to GodotView (menus, shop cards, world taps).
final class BrotatoPassThroughOverlayView: UIView {
    var hitRects: [CGRect] = []
    var captureAllTouches: Bool = false

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if !captureAllTouches {
            let globalPt = convert(point, to: nil)
            var matched = false
            for r in hitRects {
                if r.insetBy(dx: -8, dy: -8).contains(globalPt) {
                    matched = true
                    break
                }
            }
            if !matched {
                return nil
            }
        }
        let hit = super.hitTest(point, with: event)
        return (hit === self) ? nil : hit
    }
}

public final class BrotatoOverlayHost {
    public static let shared = BrotatoOverlayHost()

    public let state = BrotatoOverlayState()
    private weak var rootVC: UIViewController?
    private weak var godotView: UIView?
    private var overlayContainer: BrotatoPassThroughOverlayView?
    private var overlayHostingVC: UIHostingController<BrotatoRootOverlayView>?
    private var modalHostingVC: UIViewController?
    private var telemetryTimer: Timer?
    private var documentsURL: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]

    private init() {
        NotificationCenter.default.addObserver(
            forName: UIApplication.willResignActiveNotification,
            object: nil,
            queue: .main
        ) { _ in
            BrotatoDirectTouchUIView.resetAll()
        }
        NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { _ in
            BrotatoDirectTouchUIView.resetAll()
        }
    }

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
        container.isMultipleTouchEnabled = true

        let hostVC = UIHostingController(rootView: BrotatoRootOverlayView(hostState: state))
        hostVC.view.backgroundColor = .clear
        hostVC.view.frame = container.bounds
        hostVC.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        hostVC.view.isMultipleTouchEnabled = true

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

    public func setCaptureAllTouches(_ capture: Bool) {
        overlayContainer?.captureAllTouches = capture
    }

    public func openModManager(initialTab: BrotatoHubTab = .mods) {
        guard let vc = rootVC else { return }
        if modalHostingVC != nil { return }
        BrotatoDirectTouchUIView.resetAll()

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
        let host = BrotatoLandscapeHostingController(rootView: sheet)
        host.modalPresentationStyle = .pageSheet
        if #available(iOS 16.0, *), let sp = host.sheetPresentationController {
            sp.detents = [.large()]
            sp.prefersGrabberVisible = true
        }
        host.onDismiss = { [weak self] in
            if self?.modalHostingVC === host {
                self?.modalHostingVC = nil
            }
        }
        modalHostingVC = host
        vc.present(host, animated: true)
    }

    public func presentEditorSheet<V: View>(_ view: V) {
        guard let vc = rootVC else { return }
        let presenter = vc.presentedViewController ?? vc
        BrotatoDirectTouchUIView.resetAll()
        let host = BrotatoLandscapeHostingController(rootView: view)
        host.modalPresentationStyle = .pageSheet
        if #available(iOS 16.0, *), let sp = host.sheetPresentationController {
            sp.detents = [.large()]
            sp.prefersGrabberVisible = true
        }
        presenter.present(host, animated: true)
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
                BrotatoDirectTouchUIView.resetAll()
                state.showToast("已连接手柄，自动隐藏虚拟按键")
            }
        }
    }

    private func startTelemetry() {
        telemetryTimer?.invalidate()
        telemetryTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { _ in
            let fps = Int(brotato_bridge_get_live_fps())
            var foot: UInt64 = 0
            var avail: UInt64 = 0
            brotato_get_memory_stats(&foot, &avail)
            let mb = Double(foot) / (1024.0 * 1024.0)
            let total = Double(foot + avail)
            let ratio = total > 0 ? Double(foot) / total : 0.0
            let tel = BrotatoTelemetryState.shared
            tel.liveFps = fps
            tel.liveMemoryShortText = String(format: "%.0fM", mb)
            tel.liveMemoryRatio = ratio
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
