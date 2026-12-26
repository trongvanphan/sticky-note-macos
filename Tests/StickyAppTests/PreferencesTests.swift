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

/// `scripts/measure.sh` runs the bundle with the settings of the installed app and made-up notes.
@MainActor @Test func aCopyWithItsOwnNotesNeverUsesTheSyncFolderOfTheUser() throws {
    let name = "test." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let mine = Preferences(defaults: defaults, isCopy: false)
    mine.syncFolder = URL(fileURLWithPath: "/tmp/mine")
    let copy = Preferences(defaults: defaults, isCopy: true)
    #expect(copy.syncFolder == nil)
    copy.syncFolder = URL(fileURLWithPath: "/tmp/copy")
    #expect(copy.syncFolder?.path == "/tmp/copy" && mine.syncFolder?.path == "/tmp/mine")
    copy.syncFolder = nil
    #expect(mine.syncFolder?.path == "/tmp/mine")
    // Not the current directory.
    defaults.set("", forKey: "syncFolder")
    #expect(mine.syncFolder == nil)
}
