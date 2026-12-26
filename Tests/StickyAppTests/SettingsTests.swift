import AppKit
import ServiceManagement
import Testing
@testable import StickyApp

@MainActor @Suite struct SettingsTests {
    private func settings(_ preferences: Preferences, _ loginItem: LoginItem) -> SettingsWindowController {
        SettingsWindowController(preferences: preferences, hotKeys: HotKeyCenter(preferences: preferences) { _ in },
                                 home: FileManager.default.temporaryDirectory, loginItem: loginItem)
    }

    @Test func controlsShowAndChangeThePreferences() throws {
        try withPreferences { preferences in
            preferences.newNotePaper = .mint
            let settings = settings(preferences, LoginItem(status: { .notRegistered }, setEnabled: { _ in }))
            #expect(settings.paperMenu.titleOfSelectedItem == "Mint")
            settings.paperMenu.selectItem(withTitle: "Sky")
            settings.paperMenu.sendAction(settings.paperMenu.action, to: settings.paperMenu.target)
            #expect(preferences.newNotePaper == .sky)
            settings.layerMenu.selectItem(withTitle: "Floating")
            settings.layerMenu.sendAction(settings.layerMenu.action, to: settings.layerMenu.target)
            #expect(preferences.newNoteLayer == .floating)
            #expect(settings.sizeMenu.titleOfSelectedItem == "14")
            settings.sizeMenu.selectItem(withTitle: "18")
            settings.sizeMenu.sendAction(settings.sizeMenu.action, to: settings.sizeMenu.target)
            #expect(preferences.newNoteFontSize == 18)
            settings.designMenu.selectItem(withTitle: "Serif")
            settings.designMenu.sendAction(settings.designMenu.action, to: settings.designMenu.target)
            #expect(preferences.textDesign == .serif)
            settings.dockBox.performClick(nil)
            #expect(preferences.showsDockIcon)
            #expect(settings.plainPasteBox.state == .off && !preferences.pastesPlain)
            settings.plainPasteBox.performClick(nil)
            #expect(preferences.pastesPlain)
        }
    }

    @Test func openAtLoginShowsWhatMacOSSays() throws {
        try withPreferences { preferences in
            var status = SMAppService.Status.notRegistered
            let settings = settings(preferences, LoginItem(status: { status }, setEnabled: { status = $0 ? .requiresApproval : .notRegistered }))
            #expect(settings.loginBox.state == .off && settings.loginMessage.stringValue.isEmpty)
            settings.loginBox.performClick(nil)
            #expect(settings.loginBox.state == .on)
            #expect(settings.loginMessage.stringValue == "Allow Sticky Note in System Settings to finish this.")
            status = .enabled
            settings.windowDidBecomeKey(Notification(name: NSWindow.didBecomeKeyNotification))
            #expect(settings.loginBox.state == .on && settings.loginMessage.stringValue.isEmpty)
        }
    }

    @Test func aFailedRegistrationIsNotShownAsOn() throws {
        try withPreferences { preferences in
            let settings = settings(preferences, LoginItem(status: { .notFound }, setEnabled: { _ in throw CocoaError(.fileNoSuchFile) }))
            settings.loginBox.performClick(nil)
            #expect(settings.loginBox.state == .off && !settings.loginMessage.stringValue.isEmpty)
        }
    }

    @Test func recordingRestsTheGlobalShortcuts() throws {
        try withPreferences { preferences in
            let hotKeys = HotKeyCenter(preferences: preferences) { _ in }
            let settings = SettingsWindowController(preferences: preferences, hotKeys: hotKeys, home: FileManager.default.temporaryDirectory,
                                                    loginItem: LoginItem(status: { .enabled }, setEnabled: { _ in }))
            settings.recorders[.peek]?.startRecording()
            #expect(hotKeys.isSuspended)
            settings.windowWillClose(Notification(name: NSWindow.willCloseNotification))
            #expect(!hotKeys.isSuspended)
        }
    }
}
