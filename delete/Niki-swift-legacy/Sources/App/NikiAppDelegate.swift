import AppKit

@MainActor
final class NikiAppDelegate: NSObject, NSApplicationDelegate {
    weak var desktopWindow: NSWindow?
    var appModel: NikiAppModel? = .shared

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        desktopWindow?.makeKeyAndOrderFront(nil)
        return true
    }

    func registerDesktopWindow(_ window: NSWindow) {
        desktopWindow = window
    }
}
