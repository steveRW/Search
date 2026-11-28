import AppKit
import XCTest
@testable import Search

@MainActor
final class HostedKeyboardTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    func testForeignWindowKeepsCommandKWithBrowserLoaded() throws {
        _ = NSApplication.shared
        let browser = Browser(record: WindowRecord())
        let browserWindow = window()
        browser.window = browserWindow
        Browsers.register(browser)
        let filesWindow = window()
        defer {
            browser.window = nil
            browser.closeAll()
            browserWindow.close()
            filesWindow.close()
        }
        XCTAssertTrue(Browsers.acting === browser)
        let filesKey = try key("k", in: filesWindow)
        XCTAssertFalse(ContentView.permitsHostedBrowserKeys(filesKey, hosted: true), "Files must receive its palette shortcut")
        XCTAssertTrue(ContentView.permitsHostedBrowserKeys(filesKey, hosted: false), "standalone Search keeps its panel fallback")
        XCTAssertTrue(ContentView.permitsHostedBrowserKeys(try key("k", in: browserWindow), hosted: true), "Browser still owns its own Command-K")
        XCTAssertFalse(ContentView.permitsHostedBrowserKeys(try key(",", in: browserWindow), hosted: true), "EP's application menu owns Settings")
        XCTAssertTrue(ContentView.permitsHostedBrowserKeys(try key(",", in: browserWindow), hosted: false), "standalone Search still opens its own Settings")
    }

    func testOnlyBrowserAttachedPanelsUseBrowserFallback() throws {
        _ = NSApplication.shared
        let browser = Browser(record: WindowRecord())
        let browserWindow = window()
        browser.window = browserWindow
        Browsers.register(browser)
        let panel = window()
        browserWindow.addChildWindow(panel, ordered: .above)
        defer {
            browserWindow.removeChildWindow(panel)
            browser.window = nil
            browser.closeAll()
            panel.close()
            browserWindow.close()
        }
        XCTAssertTrue(ContentView.permitsHostedBrowserKeys(try key("k", in: panel), hosted: true))
        browserWindow.removeChildWindow(panel)
        XCTAssertFalse(ContentView.permitsHostedBrowserKeys(try key("k", in: panel), hosted: true))
    }

    private func window() -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: -20_000, y: -20_000, width: 640, height: 480),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        return window
    }

    private func key(_ character: String, in window: NSWindow) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
            timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: character,
            charactersIgnoringModifiers: character, isARepeat: false, keyCode: character == "k" ? 40 : 43))
    }
}
