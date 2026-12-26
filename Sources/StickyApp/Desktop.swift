import AppKit

/// What the notes need from the window server. Tests put their own in its place, so that no window ever shows.
@MainActor
struct Desktop {
    /// Without menu bar and Dock.
    var screens: () -> [CGRect] = { NSScreen.screens.map(\.visibleFrame) }
    var pointer: () -> CGPoint = { NSEvent.mouseLocation }
    /// In front of its layer, without the keyboard, also while another app is active.
    var show: (NSWindow) -> Void = { $0.orderFrontRegardless() }
    /// Like `show`, but a note in another space comes to this one.
    var gather: (NSWindow) -> Void = { window in bringHere(window) { window.orderFrontRegardless() } }
    /// With the keyboard. The app of the user stays the active one, because notes are non-activating panels.
    var focus: (NSWindow) -> Void = { window in bringHere(window) { window.makeKeyAndOrderFront(nil) } }
    /// The app the user is in, by bundle id, empty for a program without one. `nil` when that is this one.
    var frontApp: () -> String? = {
        let app = NSWorkspace.shared.frontmostApplication
        return app?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : app?.bundleIdentifier ?? ""
    }
    var hide: (NSWindow) -> Void = { $0.orderOut(nil) }
    var animates: () -> Bool = { !Motion.isReduced }

    private static func bringHere(_ window: NSWindow, _ order: () -> Void) {
        let behavior = window.collectionBehavior
        // A note among the windows of another space comes here; the user should not be taken there.
        if window.isVisible, !window.isOnActiveSpace, !behavior.contains(.canJoinAllSpaces) {
            window.orderOut(nil)
            window.collectionBehavior = behavior.subtracting(.managed).union(.moveToActiveSpace)
        }
        order()
        window.collectionBehavior = behavior
    }
    /// After a note gave up the keyboard. Does something only when this app is active for no other reason.
    var giveBack: () -> Void = { Activation.shared.giveBack() }
    var number: (NSWindow) -> Int = { $0.windowNumber }
    /// The numbers of the windows of all apps on the normal level, front to back. Order needs no permission.
    var normalWindows: () -> [Int] = {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        return (list ?? []).filter { $0[kCGWindowLayer as String] as? Int == 0 }.compactMap { $0[kCGWindowNumber as String] as? Int }
    }
    /// Directly behind a window of any app on the same level.
    var putBehind: (NSWindow, Int) -> Void = { $0.order(.below, relativeTo: $1) }
}

/// What a window does when it gets or loses the keyboard, apart from AppKit's own part. Tests call these: the
/// `becomeKey` of AppKit tells the window server, which takes the keyboard from whoever is typing on this Mac.
@MainActor
protocol KeyboardUser: NSWindow {
    func keyboardCame()
    func keyboardLeft()
}
