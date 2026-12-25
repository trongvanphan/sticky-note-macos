import AppKit
import Testing
@testable import StickyApp

@MainActor @Test func shortcutsHaveDefaultsAndCanBeCleared() throws {
    let name = "test." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let preferences = Preferences(defaults: defaults)
    #expect(preferences.shortcut(for: .peek) == Shortcut(keyCode: 1, modifiers: 0x1800))
    preferences.setShortcut(nil, for: .peek)
    #expect(preferences.shortcut(for: .peek) == nil)
}
