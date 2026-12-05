#if NATIVE_MODULE
import AppKit
import SwiftUI

@available(macOS 26.0, *)
@MainActor
@objc(NativeSearchModule)
public final class NativeSearchModule: NSObject {
    private static weak var active: NativeSearchModule?
    private var representation: NSHostingSceneRepresentation<SearchScene>?
    private let links = Links()
    private var menu: NSMenu?

    private var automationBrowser: Browser?
    private var requestedLayoutWorkspace: UUID?
    private var hostedQuitTask: Task<Void, Never>?

    private func initialize() {
        Self.active = self
        if representation == nil {
            let notification = Notification(name: NSApplication.didFinishLaunchingNotification, object: NSApp)
            links.applicationWillFinishLaunching(notification)
            let scene = NSHostingSceneRepresentation { SearchScene() }
            representation = scene
            NSApp.addSceneRepresentation(scene)
            links.applicationDidFinishLaunching(notification)
            menu = NativeSearchMenus.build()
        }
    }

    @objc public func listLayoutWorkspaces() -> NSArray {
        PersonalWorkspaces.list() as NSArray
    }

    @objc public func captureLayoutWorkspace() -> NSDictionary? {
        PersonalWorkspaces.captureCurrent().map { $0 as NSDictionary }
    }

    @objc public func activateLayoutWorkspace(_ identifier: NSString) -> NSNumber {
        guard let id = UUID(uuidString: identifier as String), PersonalWorkspaces.contains(id) else {
            requestedLayoutWorkspace = nil
            return false
        }
        initialize()
        requestedLayoutWorkspace = id
        // Finish Search's cold-start window ordering before making this window key.
        DispatchQueue.main.async { [weak self] in
            guard self?.requestedLayoutWorkspace == id else { return }
            PersonalWorkspaces.activate(id)
        }
        return true
    }

    @objc public func cancelLayoutActivation() {
        requestedLayoutWorkspace = nil
    }

    @objc public func show() {
        initialize()
        DispatchQueue.main.async { [self] in
            if let browser = (Browsers.front !== automationBrowser ? Browsers.front : nil) ?? Browsers.all.first(where: { $0 !== automationBrowser && $0.window != nil }), browser.window != nil {
                Browsers.show(browser)
            } else {
                representation?.environment.openWindow(id: Browsers.sceneID)
            }
            NSApp.mainMenu = menu
            NSApp.activate()
        }
    }

    @objc public func newWindow() {
        // An explicit host request creates another window after restoring any
        // windows Search temporarily kept away for an incoming link.
        Browsers.bringBack()
        Browsers.newWindow()
    }

    @objc public func prepareAutomation(_ enable: NSNumber) -> NSDictionary {
        initialize()
        if enable.boolValue { Shared.prefs.agents = true }
        guard Shared.prefs.agents else { return ["ok": false, "error": "BROWSER_AUTOMATION_DISABLED"] }
        if automationBrowser?.window == nil {
            _ = SceneSlot.shared.browser
            let browser = Browser(record: WindowRecord())
            browser.transientWindow = true
            automationBrowser = browser
            Browsers.open(browser, frame: nil, present: false)
            browser.window?.title = "Browser Automation"
        }
        AgentControl.shared.preferredBrowser = automationBrowser
        AgentControl.shared.start()
        guard AgentControl.shared.running else { return ["ok": false, "error": "BROWSER_LISTENER_UNAVAILABLE"] }
        if enable.boolValue, let browser = automationBrowser { Browsers.show(browser) }
        return ["ok": true, "result": ["ready": true, "visible": automationBrowser?.window?.isVisible ?? false, "appPath": Bundle.main.bundlePath, "dataDirectory": Store.folder.path, "agentSocket": AgentControl.socket.path]]
    }

    @objc public func automationStatus() -> NSDictionary {
        ["ok": true, "result": ["visible": automationBrowser?.window?.isVisible ?? false,
          "agent": AgentControl.shared.state,
          "windows": Browsers.all.compactMap { browser -> [String: Any]? in
              guard let window = browser.window else { return nil }
              return ["number": window.windowNumber, "automation": browser === automationBrowser,
                      "visible": window.isVisible, "activeURL": browser.active?.address?.absoluteString ?? ""]
          }]]
    }

    @objc public func automationProbePersonalURL(_ url: URL) {
        guard Store.testing,
              let browser = Browsers.all.first(where: { $0 !== automationBrowser && $0.window != nil }) else { return }
        browser.open(url, foreground: true)
        Browsers.show(browser)
    }

    @objc public func automationProbeConsent() {
        guard Store.testing else { return }
        AgentControl.shared.answerForTest(allow: true, seesTabs: false)
    }

    @objc public func automationPresentation(_ hidden: NSNumber) -> NSDictionary {
        guard let browser = automationBrowser, let window = browser.window else { return ["ok": false, "error": "BROWSER_SESSION_UNAVAILABLE"] }
        if hidden.boolValue {
            guard AgentControl.shared.session?.consent.state == .allowed else { return ["ok": false, "error": "BROWSER_CONSENT_REQUIRED"] }
            window.orderOut(nil)
        } else { Browsers.show(browser) }
        return ["ok": true, "result": ["visible": window.isVisible]]
    }

    @objc public func showSettings(_ section: String?) {
        DispatchQueue.main.async {
            let browser = Browsers.acting
            if let section {
                browser.show(InternalPage(.settings, section))
            } else {
                browser.tuning = true
            }
        }
    }

    static func windowReady(_ window: NSWindow) {
        if window.isMainWindow, let menu = active?.menu { NSApp.mainMenu = menu }
    }

    @objc public func openURL(_ url: URL) {
        Links.arrived(url)
    }

    @objc public func ownsWindow(_ window: NSWindow) -> NSNumber {
        NSNumber(value: Browsers.browser(for: window) != nil || LittleWindow.owning(window) != nil)
    }

    @objc public func moduleMenu() -> NSMenu? { menu }

    // The hosted process, not Search, owns termination. The completion
    // token is single-use and is invalidated by the host on cancellation.
    @objc public func prepareTermination(_ completion: NSObject) -> NSNumber {
        hostedQuitTask?.cancel()
        hostedQuitTask = nil
        guard representation != nil, Browser.cancelAllFileImports() else {
            return NSNumber(value: NSApplication.TerminateReply.terminateNow.rawValue)
        }
        hostedQuitTask = Task { @MainActor in
            let until = Date().addingTimeInterval(5)
            while Browser.hasActiveFileImports, Date() < until, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(50))
            }
            guard !Task.isCancelled else { return }
            hostedQuitTask = nil
            // Unlike the standalone timeout, a hosted readiness decision
            // must fail closed if imports have not actually settled.
            completion.perform(NSSelectorFromString("resolve:"), with: NSNumber(value: !Browser.hasActiveFileImports))
        }
        return NSNumber(value: NSApplication.TerminateReply.terminateLater.rawValue)
    }

    @objc public func validateTermination() -> NSNumber {
        NSNumber(value: representation == nil || !Browser.hasActiveFileImports)
    }

    @objc public func commitTermination() {
        if representation != nil { Browsers.quitting = true }
    }

    @objc public func cancelTermination() {
        hostedQuitTask?.cancel()
        hostedQuitTask = nil
        if representation != nil { Browsers.quitting = false }
    }

    @objc public func terminate() {
        links.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification, object: NSApp))
    }

    @objc public func diagnostics() -> NSDictionary {
        ["preferences": Store.namespace, "storage": Store.folder.path,
         "windows": Browsers.all.count, "windowNumbers": Browsers.all.compactMap { $0.window?.windowNumber }, "networking": Store.networking]
    }
}
#endif
