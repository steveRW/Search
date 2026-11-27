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

    @objc public func show() {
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
        DispatchQueue.main.async { [self] in
            if let browser = Browsers.front, browser.window != nil {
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

    @objc public func terminationReply() -> NSNumber {
        NSNumber(value: links.applicationShouldTerminate(NSApp).rawValue)
    }

    @objc public func cancelTermination() {
        Browsers.quitting = false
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
