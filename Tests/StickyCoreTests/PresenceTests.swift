import StickyCore
import Testing

private let safari = "com.apple.Safari", mail = "com.apple.mail"

/// ADR 0003, F-38. What the windows make of it is in NotesControllerTests, NoteWithAnAppTests and ReminderTests.
@Suite struct PresenceTests {
    @Test(arguments: [
        ("at rest", Presence(), true),
        ("hidden", Presence(isHidden: true), false),
        ("Peek after Hide All", Presence(isPeeking: true, isHidden: true), true),
        ("a due reminder after Hide All", Presence(isHidden: true, isCalling: true, isSummoned: true), true),
        ("clicked, but not answered", Presence(isHidden: true, isSummoned: true), true),
        // Hide All is the wish of the user, whatever the note is busy with.
        ("hidden with the keyboard", Presence(isHidden: true, isFocused: true), false),
        ("hidden while it records", Presence(isHidden: true, hasSound: true), false),
        ("hidden with a file window", Presence(isHidden: true, isAsking: true), false),
        ("hidden, just made by another app", Presence(isHidden: true, isPresented: true), false),
    ] as [(String, Presence, Bool)])
    func aNoteIsOnTheScreen(_ situation: String, _ presence: Presence, _ expected: Bool) {
        #expect(presence.isOnScreen == expected, "\(situation)")
    }

    @Test(arguments: [
        ("its app is in front", Presence(app: safari, frontApp: safari), true),
        ("another app is", Presence(app: safari, frontApp: mail), false),
        ("nobody knows which", Presence(app: safari), false),
        ("Peek", Presence(app: safari, frontApp: mail, isPeeking: true), true),
        ("a due reminder", Presence(app: safari, frontApp: mail, isSummoned: true), true),
        ("somebody writes in it", Presence(app: safari, frontApp: mail, isFocused: true), true),
        ("opened from the Library", Presence(app: safari, frontApp: mail, isVisited: true), true),
        ("back from a deletion", Presence(app: safari, frontApp: mail, isPresented: true), true),
        ("its reminder form is open", Presence(app: safari, frontApp: mail, hasForm: true), true),
        ("its file window is open", Presence(app: safari, frontApp: mail, isAsking: true), true),
        ("it records or plays", Presence(app: safari, frontApp: mail, hasSound: true), true),
        ("hidden, its app in front", Presence(app: safari, frontApp: safari, isHidden: true), false),
        ("hidden, opened before", Presence(app: safari, frontApp: mail, isHidden: true, isVisited: true), false),
        ("hidden, a due reminder", Presence(app: safari, frontApp: mail, isHidden: true, isSummoned: true), true),
    ] as [(String, Presence, Bool)])
    func aNoteWithAnAppIsOnTheScreen(_ situation: String, _ presence: Presence, _ expected: Bool) {
        #expect(presence.isOnScreen == expected, "\(situation)")
    }

    /// What a note of each layer is while something is true of it: desktop, normal, floating.
    @Test(arguments: [
        ("at rest", Presence(), [.desktop, .normal, .floating]),
        ("Peek", Presence(isPeeking: true), [.floating, .floating, .floating]),
        ("made by another app, or back from a deletion", Presence(isPresented: true), [.floating, .floating, .floating]),
        ("a due reminder", Presence(isCalling: true, isSummoned: true), [.floating, .floating, .floating]),
        ("clicked, but not answered", Presence(isSummoned: true), [.desktop, .normal, .floating]),
        // Lowered afterwards, a normal note would land in front of the app the user went to.
        ("with the keyboard", Presence(isFocused: true), [.floating, .normal, .floating]),
        ("its reminder form is open", Presence(hasForm: true), [.floating, .normal, .floating]),
        ("opened, and not left yet", Presence(isVisited: true), [.desktop, .normal, .floating]),
        ("its file window is open", Presence(isAsking: true), [.desktop, .normal, .floating]),
        ("it records or plays", Presence(hasSound: true), [.desktop, .normal, .floating]),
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
        let busy = Presence(layer: .normal, isPeeking: true, isFocused: true, isPresented: true, isSummoned: true, hasForm: true)
        #expect(busy.height == .floating && busy.spaces == .normal)
        #expect(Presence(layer: .normal, isCalling: true).spaces == .floating)
        #expect(Presence(layer: .desktop, isCalling: true).spaces == .floating)
        #expect(Presence(layer: .desktop, isPeeking: true).spaces == .desktop)
    }
}
