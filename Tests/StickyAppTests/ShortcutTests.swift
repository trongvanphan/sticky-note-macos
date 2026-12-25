import AppKit
import Testing
@testable import StickyApp

/// Combinations nobody uses, so that a test never takes a key from the person at this Mac.
private let f19 = Shortcut(keyCode: 80, modifiers: 0x1B00), f18 = Shortcut(keyCode: 79, modifiers: 0x1B00)

@MainActor func withPreferences(_ body: @MainActor (Preferences) throws -> Void) throws {
    let name = "test." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let preferences = Preferences(defaults: defaults)
    for action in GlobalAction.allCases { preferences.setShortcut(nil, for: action) }
    try body(preferences)
}

@MainActor private func press(_ keyCode: UInt16, _ modifiers: NSEvent.ModifierFlags = [], _ characters: String = "") throws -> NSEvent {
    try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0,
                                  context: nil, characters: characters, charactersIgnoringModifiers: characters,
                                  isARepeat: false, keyCode: keyCode))
}

@MainActor @Suite struct ShortcutTests {
    @Test func aShortcutIsWrittenLikeInAMenu() {
        #expect(Shortcut(keyCode: 49, modifiers: 0x1800).glyphs == "⌃⌥␣")
        #expect(Shortcut(keyCode: 122, modifiers: 0x0300).glyphs == "⇧⌘F1")
        #expect(Shortcut(keyCode: 126, modifiers: 0x0100).glyphs == "⌘↑")
    }

    @Test func theDefaultsAreReadable() {
        // N is in the same place on every Latin layout this app is likely to meet, but do not depend on it.
        let glyphs = GlobalAction.newNote.defaultShortcut.glyphs
        #expect(glyphs.hasPrefix("⌃⌥") && glyphs.count == 3, "\(glyphs)")
    }

    @Test func aShortcutDoesNothingWhileAnAlertIsModal() throws {
        try withPreferences { preferences in
            var performed: [GlobalAction] = []
            var isModal = true
            let center = HotKeyCenter(preferences: preferences) { performed.append($0) }
            center.isBlocked = { isModal }
            center.pressed(GlobalAction.newNote.hotKeyID)
            #expect(performed.isEmpty)
            isModal = false
            center.pressed(GlobalAction.newNote.hotKeyID)
            #expect(performed == [.newNote])
        }
    }

    @Test func hotKeysFollowThePreferences() throws {
        try withPreferences { preferences in
            let center = HotKeyCenter(preferences: preferences) { _ in }
            center.start()
            defer { center.stop() }
            #expect(center.activeShortcuts.isEmpty)
            preferences.setShortcut(f19, for: .peek)
            #expect(center.activeShortcuts == [.peek: f19])
            preferences.setShortcut(f18, for: .peek)
            #expect(center.activeShortcuts == [.peek: f18])
            center.isSuspended = true
            #expect(center.activeShortcuts.isEmpty)
            center.isSuspended = false
            #expect(center.activeShortcuts == [.peek: f18])
            preferences.setShortcut(nil, for: .peek)
            #expect(center.activeShortcuts.isEmpty)
        }
    }

    @Test func oneCombinationCannotDoTwoThings() throws {
        try withPreferences { preferences in
            let center = HotKeyCenter(preferences: preferences) { _ in }
            center.start()
            defer { center.stop() }
            preferences.setShortcut(f19, for: .peek)
            #expect(center.problem(with: f19, for: .library) == .usedByOtherAction)
            #expect(center.problem(with: f19, for: .peek) == nil)
            #expect(center.problem(with: f18, for: .library) == nil)
        }
    }

    @Test func recordingTakesACombination() throws {
        let recorder = ShortcutRecorder(label: "Peek")
        var (changes, recording): ([Shortcut?], [Bool]) = ([], [])
        recorder.onChange = { changes.append($0) }
        recorder.onRecording = { recording.append($0) }
        #expect(recorder.text == "None")
        recorder.startRecording()
        #expect(recorder.text == "Type Shortcut")
        recorder.record(try press(80, [.control, .option]))
        #expect(recorder.text == "⌃⌥F19")
        #expect(changes == [Shortcut(keyCode: 80, modifiers: 0x1800)])
        #expect(recording == [true, false])
    }

    @Test func aCommandCombinationIsRecordedAndNotRun() throws {
        let recorder = ShortcutRecorder(label: "Peek")
        #expect(!recorder.performKeyEquivalent(with: try press(80, .command)))
        recorder.startRecording()
        #expect(recorder.performKeyEquivalent(with: try press(80, .command)))
        #expect(recorder.shortcut == Shortcut(keyCode: 80, modifiers: 0x0100))
    }

    @Test func escapeKeepsAndDeleteClears() throws {
        let recorder = ShortcutRecorder(label: "Peek")
        recorder.shortcut = f19
        recorder.startRecording()
        recorder.record(try press(53))
        #expect(recorder.shortcut == f19 && !recorder.isRecording)
        recorder.startRecording()
        recorder.record(try press(51))
        #expect(recorder.shortcut == nil && !recorder.isRecording)
    }

    @Test func aPlainKeyAndATakenCombinationAreRefusedWithAReason() throws {
        let recorder = ShortcutRecorder(label: "Peek")
        var message: String?
        recorder.onMessage = { message = $0 }
        recorder.problem = { _ in "taken" }
        recorder.startRecording()
        recorder.record(try press(45, .shift, "N"))
        #expect(message == "Add Control, Option or Command to the key.")
        recorder.record(try press(45, .command, "n"))
        #expect(message == "taken")
        #expect(recorder.isRecording && recorder.shortcut == nil)
    }
}
