import AppKit

/// Which app is active. A note never needs that to be this one; the Library, Settings, panels and alerts do. The app the
/// user came from gets it back when the last of them closes.
@MainActor
final class Activation: NSObject {
    static let shared = Activation()

    /// The app the user was in before this one.
    private var previous: NSRunningApplication?
    /// Asked for the keyboard while this app was not active.
    private weak var waiting: NSWindow?

    func start() {
        remember(NSWorkspace.shared.frontmostApplication)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(otherAppActivated), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(becameActive), name: NSApplication.didBecomeActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(windowWillClose), name: NSWindow.willCloseNotification, object: nil)
    }

    /// Brings an ordinary window to the front, with the keyboard.
    func open(_ window: NSWindow) {
        let app = NSApplication.shared
        waiting = app.isActive ? nil : window
        // First the window, then the app: since macOS 14 activation is a request that is granted later, or not at all.
        // Until then the window can at least be seen.
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        app.activate(ignoringOtherApps: true)
    }

    /// Gives activation back when this app has no use for it. `closing` is a window that is still visible, but not for long.
    func giveBack(closing: NSWindow? = nil) {
        let app = NSApplication.shared
        // With a Dock icon it is an app like any other, and those stay active without a window.
        guard app.isActive, app.activationPolicy() == .accessory, app.modalWindow == nil else { return }
        let isNeeded = app.windows.contains { window in
            window !== closing && window.isVisible && (window.isKeyWindow || window.styleMask.contains(.titled))
        }
        guard !isNeeded, let previous, !previous.isTerminated else { return }
        // Not `hide`: the notes would then belong to a hidden app.
        app.yieldActivation(to: previous)
        previous.activate(from: .current, options: [])
    }

    private func remember(_ app: NSRunningApplication?) {
        if let app, app != .current { previous = app }
    }

    @objc private func otherAppActivated(_ notification: Notification) {
        remember(notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)
    }

    @objc private func becameActive() {
        if let waiting, waiting.isVisible { waiting.makeKeyAndOrderFront(nil) }
        waiting = nil
    }

    @objc private func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window.styleMask.contains(.titled) else { return }
        giveBack(closing: window)
    }
}
