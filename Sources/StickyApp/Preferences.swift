import AppKit
import StickyCore

enum TextDesign: String, CaseIterable { case system, rounded, serif, monospaced }

/// A global shortcut. `keyCode` is a virtual key code, `modifiers` are Carbon flags.
struct Shortcut: Codable, Equatable {
    var keyCode: UInt32
    var modifiers: UInt32
}

enum GlobalAction: String, CaseIterable { case newNote, peek, library }

/// Settings in `UserDefaults`. Posts `Preferences.didChange` after every change.
@MainActor
final class Preferences {
    static let didChange = Notification.Name("PreferencesDidChange")
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    var showsDockIcon: Bool {
        get { defaults.bool(forKey: "showsDockIcon") }
        set { set(newValue, "showsDockIcon") }
    }
    var newNotePaper: Paper {
        get { defaults.string(forKey: "newNotePaper").flatMap(Paper.init) ?? .yellow }
        set { set(newValue.rawValue, "newNotePaper") }
    }
    var newNoteLayer: Layer {
        get { defaults.string(forKey: "newNoteLayer").flatMap(Layer.init) ?? .desktop }
        set { set(newValue.rawValue, "newNoteLayer") }
    }
    var textDesign: TextDesign {
        get { defaults.string(forKey: "textDesign").flatMap(TextDesign.init) ?? .system }
        set { set(newValue.rawValue, "textDesign") }
    }
    /// Command-V takes only the characters of a text (F-45).
    var pastesPlain: Bool {
        get { defaults.bool(forKey: "pastesPlain") }
        set { set(newValue, "pastesPlain") }
    }
    var libraryOrder: NoteOrder {
        get { defaults.string(forKey: "libraryOrder").flatMap(NoteOrder.init) ?? .edited }
        set { set(newValue.rawValue, "libraryOrder") }
    }
    /// Holds `Sticky Notes`, the copy for other Macs (F-41); `nil` while sync is off. The path and not a bookmark, which would follow
    /// the folder into the Trash and go on writing there.
    var syncFolder: URL? {
        get { defaults.string(forKey: "syncFolder").map { URL(fileURLWithPath: $0, isDirectory: true) } }
        set { set(newValue?.path, "syncFolder") }
    }
    /// What other programs may do through `sticky` (F-37).
    var agentAccess: AgentAccess {
        get { defaults.string(forKey: "agentAccess").flatMap(AgentAccess.init) ?? .off }
        set { set(newValue.rawValue, "agentAccess") }
    }
    /// `nil` when the user cleared it. Defaults: Control-Option-N, S, L.
    func shortcut(for action: GlobalAction) -> Shortcut? {
        guard let data = defaults.data(forKey: "shortcut." + action.rawValue) else { return action.defaultShortcut }
        return try? JSONDecoder().decode(Shortcut?.self, from: data)
    }
    func setShortcut(_ shortcut: Shortcut?, for action: GlobalAction) {
        set(try? JSONEncoder().encode(shortcut), "shortcut." + action.rawValue)
    }

    private func set(_ value: Any?, _ key: String) {
        defaults.set(value, forKey: key)
        NotificationCenter.default.post(name: Self.didChange, object: self)
    }
}

extension GlobalAction {
    /// Control-Option plus N, S or L (Carbon: controlKey 0x1000, optionKey 0x0800).
    var defaultShortcut: Shortcut {
        let key: UInt32 = switch self { case .newNote: 45; case .peek: 1; case .library: 37 }
        return Shortcut(keyCode: key, modifiers: 0x1800)
    }
}
