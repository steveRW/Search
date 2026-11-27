#if NATIVE_MODULE
import AppKit
import SwiftUI

@available(macOS 26.0, *)
@MainActor
enum NativeSearchMenus {
    static func build() -> NSMenu {
        let bar = NSMenu()
        func add<Content: View>(_ title: String, @ViewBuilder content: () -> Content) {
            let root = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            root.submenu = NSHostingMenu(rootView: content())
            root.submenu?.title = title
            bar.addItem(root)
        }
        add(ProcessInfo.processInfo.processName) {
            SearchMenuContent(section: 7)
            Divider()
            SearchMenuContent(section: 8)
            Divider()
            Button("Hide") { NSApp.hide(nil) }.keyboardShortcut("h")
            Button("Hide Others") { NSApp.hideOtherApplications(nil) }.keyboardShortcut("h", modifiers: [.command, .option])
            Button("Show All") { NSApp.unhideAllApplications(nil) }
            Button("Quit") { if Links.shouldQuit() { NSApp.terminate(nil) } }.keyboardShortcut("q")
        }
        add("File") {
            SearchMenuContent(section: 0)
            Divider()
            SearchMenuContent(section: 1)
        }
        add("Edit") {
            Button("Undo") { send("undo:") }.keyboardShortcut("z")
            Button("Redo") { send("redo:") }.keyboardShortcut("z", modifiers: [.command, .shift])
            Divider()
            Button("Cut") { send("cut:") }.keyboardShortcut("x")
            Button("Copy") { send("copy:") }.keyboardShortcut("c")
            Button("Paste") { send("paste:") }.keyboardShortcut("v")
            Button("Select All") { send("selectAll:") }.keyboardShortcut("a")
            Divider()
            SearchMenuContent(section: 2)
        }
        add("View") { SearchMenuContent(section: 3) }
        add("Tabs") { SearchMenuContent(section: 4) }
        add("Bookmarks") { SearchMenuContent(section: 5) }
        add("History") { SearchMenuContent(section: 6) }
        let window = NSMenuItem(title: "Window", action: nil, keyEquivalent: "")
        let windows = NSMenu(title: "Window")
        windows.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windows.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        window.identifier = NSUserInterfaceItemIdentifier("native.windows")
        window.submenu = windows
        bar.addItem(window)
        add("Help") { NativeSearchHelp() }
        bar.items.last?.identifier = NSUserInterfaceItemIdentifier("native.help")
        return bar
    }

    private static func send(_ selector: String) {
        NSApp.sendAction(NSSelectorFromString(selector), to: nil, from: nil)
    }
}
@available(macOS 26.0, *)
private struct NativeSearchHelp: View {
    @ObservedObject private var iphoneAsk = IPhoneAskWatch.shared
    var body: some View {
        Button("Send Feedback…") { Links.writeFeedback() }
        if iphoneAsk.open {
            Button(IPhoneAsk.menuTitle) { Browsers.frontBrowser.iphoneAsking = true }
        }
    }
}

#endif
