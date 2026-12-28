import StickyCore
import Testing

private let safari = "com.apple.Safari", mail = "com.apple.mail"

/// A note at rest on the desktop, except for what is given.
private func note(
    layer: Layer = .desktop, app: String? = nil, frontApp: String? = nil, isPeeking: Bool = false, isHidden: Bool = false,
    isFocused: Bool = false, isVisited: Bool = false, isPresented: Bool = false, isCalling: Bool = false, isSummoned: Bool = false,
    hasForm: Bool = false, isAsking: Bool = false, hasSound: Bool = false
) -> Presence {
    Presence(
        layer: layer, app: app, frontApp: frontApp, isPeeking: isPeeking, isHidden: isHidden, isFocused: isFocused, isVisited: isVisited,
        isPresented: isPresented, isCalling: isCalling, isSummoned: isSummoned, hasForm: hasForm, isAsking: isAsking, hasSound: hasSound)
}

/// ADR 0003, F-38. What the windows make of it is in NotesControllerTests, NoteWithAnAppTests and ReminderTests.
@Suite struct PresenceTests {
    @Test(arguments: [
        ("at rest", note(), true),
        ("hidden", note(isHidden: true), false),
        ("Peek after Hide All", note(isPeeking: true, isHidden: true), true),
        ("a due reminder after Hide All", note(isHidden: true, isCalling: true, isSummoned: true), true),
        ("clicked, but not answered", note(isHidden: true, isSummoned: true), true),
        ("hidden after it came due", note(isHidden: true, isCalling: true), false),
        // Hide All is the wish of the user, whatever the note is busy with.
        ("hidden with the keyboard", note(isHidden: true, isFocused: true), false),
        ("hidden while it records", note(isHidden: true, hasSound: true), false),
        ("hidden with a file window", note(isHidden: true, isAsking: true), false),
        ("hidden, just made by another app", note(isHidden: true, isPresented: true), false),
    ] as [(String, Presence, Bool)])
    func aNoteIsOnTheScreen(_ situation: String, _ presence: Presence, _ expected: Bool) {
        #expect(presence.isOnScreen == expected, "\(situation)")
    }

    @Test(arguments: [
        ("its app is in front", note(app: safari, frontApp: safari), true),
        ("another app is", note(app: safari, frontApp: mail), false),
        ("nobody knows which", note(app: safari), false),
        ("Peek", note(app: safari, frontApp: mail, isPeeking: true), true),
        ("a due reminder", note(app: safari, frontApp: mail, isSummoned: true), true),
        ("somebody writes in it", note(app: safari, frontApp: mail, isFocused: true), true),
        ("opened from the Library", note(app: safari, frontApp: mail, isVisited: true), true),
        ("back from a deletion", note(app: safari, frontApp: mail, isPresented: true), true),
        ("its reminder form is open", note(app: safari, frontApp: mail, hasForm: true), true),
        ("its file window is open", note(app: safari, frontApp: mail, isAsking: true), true),
        ("it records or plays", note(app: safari, frontApp: mail, hasSound: true), true),
        ("hidden, its app in front", note(app: safari, frontApp: safari, isHidden: true), false),
        ("hidden, opened before", note(app: safari, frontApp: mail, isHidden: true, isVisited: true), false),
        ("hidden, a due reminder", note(app: safari, frontApp: mail, isHidden: true, isSummoned: true), true),
    ] as [(String, Presence, Bool)])
    func aNoteWithAnAppIsOnTheScreen(_ situation: String, _ presence: Presence, _ expected: Bool) {
        #expect(presence.isOnScreen == expected, "\(situation)")
    }

    /// What a note of each layer is while something is true of it: desktop, normal, floating.
    @Test(arguments: [
        ("at rest", note(), [.desktop, .normal, .floating]),
        ("Peek", note(isPeeking: true), [.floating, .floating, .floating]),
        ("made by another app, or back from a deletion", note(isPresented: true), [.floating, .floating, .floating]),
        ("a due reminder", note(isCalling: true, isSummoned: true), [.floating, .floating, .floating]),
        ("clicked, but not answered", note(isSummoned: true), [.desktop, .normal, .floating]),
        // Lowered afterwards, a normal note would land in front of the app the user went to.
        ("with the keyboard", note(isFocused: true), [.floating, .normal, .floating]),
        ("its reminder form is open", note(hasForm: true), [.floating, .normal, .floating]),
        ("opened, and not left yet", note(isVisited: true), [.desktop, .normal, .floating]),
        ("its file window is open", note(isAsking: true), [.desktop, .normal, .floating]),
        ("it records or plays", note(hasSound: true), [.desktop, .normal, .floating]),
    ] as [(String, Presence, [Layer])])
    func aNoteIsLifted(_ situation: String, _ presence: Presence, _ expected: [Layer]) {
        for (layer, height) in zip([Layer.desktop, .normal, .floating], expected) {
            var presence = presence
            presence.layer = layer
            #expect(presence.height == height, "\(situation), \(layer)")
        }
    }

    /// Peek shows the notes of the space the user is in. A reminder has to be seen in every one.
    @Test func onlyADueNoteLeavesItsSpace() {
        let busy = note(layer: .normal, isPeeking: true, isFocused: true, isPresented: true, isSummoned: true, hasForm: true)
        #expect(busy.height == .floating && busy.spaces == .normal)
        #expect(note(layer: .normal, isCalling: true).spaces == .floating)
        #expect(note(layer: .desktop, isCalling: true).spaces == .floating)
        #expect(note(layer: .desktop, isPeeking: true).spaces == .desktop)
    }
}
