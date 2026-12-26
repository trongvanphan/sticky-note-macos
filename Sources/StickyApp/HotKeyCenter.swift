import AppKit
import Carbon

/// Global shortcuts through Carbon hot keys: the one way that needs no permission (F-14).
@MainActor
final class HotKeyCenter {
    enum Problem: Equatable { case usedBySystem, usedByOtherAction, refused }

    private let preferences: Preferences
    private let perform: (GlobalAction) -> Void
    private var registered: [GlobalAction: (shortcut: Shortcut, reference: EventHotKeyRef)] = [:]
    private var handler: EventHandlerRef?
    private var observer: NSObjectProtocol?

    /// True while a shortcut is being recorded, so that pressing a current one records it instead of running it.
    var isSuspended = false { didSet { update() } }

    /// While an alert is modal, a note could be opened but not written in.
    var isBlocked: () -> Bool = { NSApplication.shared.modalWindow != nil }

    init(preferences: Preferences, perform: @escaping (GlobalAction) -> Void) {
        self.preferences = preferences
        self.perform = perform
    }

    func start() {
        guard handler == nil else { return }
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        // The centre lives as long as the app; `stop` removes the handler where it does not (tests).
        InstallEventHandler(GetEventDispatcherTarget(), hotKeyPressed, 1, &pressed,
                            Unmanaged.passUnretained(self).toOpaque(), &handler)
        observer = NotificationCenter.default.addObserver(
            forName: Preferences.didChange, object: preferences, queue: nil
        ) { [weak self] _ in MainActor.assumeIsolated { self?.update() } }
        update()
    }

    func stop() {
        registered.values.forEach { UnregisterEventHotKey($0.reference) }
        registered = [:]
        if let handler { RemoveEventHandler(handler) }
        handler = nil
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
    }

    var activeShortcuts: [GlobalAction: Shortcut] { registered.mapValues(\.shortcut) }

    /// Why `shortcut` cannot be used for `action`, or `nil` when it can.
    func problem(with shortcut: Shortcut, for action: GlobalAction) -> Problem? {
        if GlobalAction.allCases.contains(where: { $0 != action && preferences.shortcut(for: $0) == shortcut }) {
            return .usedByOtherAction
        }
        if Self.isUsedBySystem(shortcut) { return .usedBySystem }
        if registered.values.contains(where: { $0.shortcut == shortcut }) { return nil }
        guard let reference = Self.register(shortcut, id: 0) else { return .refused }
        UnregisterEventHotKey(reference)
        return nil
    }

    func pressed(_ id: UInt32) {
        guard !isSuspended, !isBlocked(), let action = GlobalAction.allCases.first(where: { $0.hotKeyID == id }) else { return }
        perform(action)
    }

    /// Registers what changed and nothing else: preferences also change for reasons that are not shortcuts.
    private func update() {
        guard handler != nil else { return }
        let wanted: [GlobalAction: Shortcut] = isSuspended ? [:] : GlobalAction.allCases.reduce(into: [:]) {
            $0[$1] = preferences.shortcut(for: $1)
        }
        for (action, old) in registered where wanted[action] != old.shortcut {
            UnregisterEventHotKey(old.reference)
            registered[action] = nil
        }
        for (action, shortcut) in wanted where registered[action] == nil {
            if let reference = Self.register(shortcut, id: action.hotKeyID) {
                registered[action] = (shortcut, reference)
            }
        }
    }

    private static func register(_ shortcut: Shortcut, id: UInt32) -> EventHotKeyRef? {
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers, EventHotKeyID(signature: signature, id: id),
                                         GetEventDispatcherTarget(), 0, &reference)
        return status == noErr ? reference : nil
    }

    /// What macOS itself listens for (Spotlight, screenshots, input sources): those win, and ours would never fire.
    static func isUsedBySystem(_ shortcut: Shortcut) -> Bool { systemShortcuts().contains(shortcut) }

    private static func systemShortcuts() -> [Shortcut] {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr, let keys = list?.takeRetainedValue() as? [[String: Any]] else { return [] }
        return keys.compactMap { key in
            guard key[kHISymbolicHotKeyEnabled] as? Bool == true, let code = key[kHISymbolicHotKeyCode] as? Int,
                  let modifiers = key[kHISymbolicHotKeyModifiers] as? Int, (0..<0xFFFF).contains(code) else { return nil }
            return Shortcut(keyCode: UInt32(code), modifiers: UInt32(modifiers) & Shortcut.modifierMask)
        }
    }
}

private let signature: OSType = 0x5354_4B59 // "STKY"

/// Carbon calls this on the main thread.
private func hotKeyPressed(_: EventHandlerCallRef?, _ event: EventRef?, _ context: UnsafeMutableRawPointer?) -> OSStatus {
    var id = EventHotKeyID()
    let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                   MemoryLayout<EventHotKeyID>.size, nil, &id)
    guard status == noErr, id.signature == signature, let context else { return OSStatus(eventNotHandledErr) }
    let number = id.id
    nonisolated(unsafe) let center = context
    MainActor.assumeIsolated { Unmanaged<HotKeyCenter>.fromOpaque(center).takeUnretainedValue().pressed(number) }
    return noErr
}

extension GlobalAction {
    var hotKeyID: UInt32 { UInt32(GlobalAction.allCases.firstIndex(of: self)!) + 1 }
}

// MARK: - Shortcuts as people see them

extension Shortcut {
    static let modifierMask = UInt32(controlKey | optionKey | shiftKey | cmdKey)

    /// `nil` when the event has none of Control, Option and Command: it would take a plain key from every app.
    init?(event: NSEvent) {
        guard !event.modifierFlags.isDisjoint(with: [.control, .option, .command]) else { return nil }
        self.init(keyCode: UInt32(event.keyCode), flags: event.modifierFlags)
    }

    init(keyCode: UInt32, flags: NSEvent.ModifierFlags) {
        let pairs: [(NSEvent.ModifierFlags, Int)] = [(.control, controlKey), (.option, optionKey), (.shift, shiftKey), (.command, cmdKey)]
        self.init(keyCode: keyCode, modifiers: UInt32(pairs.reduce(0) { flags.contains($1.0) ? $0 | $1.1 : $0 }))
    }

    var modifierFlags: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if modifiers & UInt32(controlKey) != 0 { flags.insert(.control) }
        if modifiers & UInt32(optionKey) != 0 { flags.insert(.option) }
        if modifiers & UInt32(shiftKey) != 0 { flags.insert(.shift) }
        if modifiers & UInt32(cmdKey) != 0 { flags.insert(.command) }
        return flags
    }

    /// Such as ⌃⌥N, in the order macOS writes them.
    @MainActor var glyphs: String { modifierFlags.glyphs + KeyNames.name(of: keyCode) }

    /// To show the shortcut in a menu. Empty for keys that a menu cannot show.
    @MainActor var keyEquivalent: String { KeyNames.menuKeyEquivalent(of: keyCode) }
}

extension NSEvent.ModifierFlags {
    var glyphs: String {
        (contains(.control) ? "⌃" : "") + (contains(.option) ? "⌥" : "") + (contains(.shift) ? "⇧" : "")
            + (contains(.command) ? "⌘" : "")
    }
}

/// Names of keys in the user's keyboard layout.
@MainActor
enum KeyNames {
    static func name(of keyCode: UInt32) -> String {
        if let special = special[Int(keyCode)] { return special.glyph }
        let character = character(of: keyCode)
        return character.isEmpty ? "#\(keyCode)" : character.uppercased()
    }

    static func menuKeyEquivalent(of keyCode: UInt32) -> String {
        if let special = special[Int(keyCode)] { return UnicodeScalar(special.character).map { String($0) } ?? "" }
        return character(of: keyCode).lowercased()
    }

    /// The key that writes `key` without Shift; the main keys come before the number pad, which alone has a `+`.
    static func keyCode(of key: String) -> UInt32? { (0..<128).first { menuKeyEquivalent(of: $0) == key } }

    static func shifted(_ keyCode: UInt32) -> String { special[Int(keyCode)] == nil ? character(of: keyCode, shift: true) : "" }

    private static func character(of keyCode: UInt32, shift: Bool = false) -> String {
        // An input method such as Telex sits on a layout; only the layout knows the keys.
        let sources = [TISCopyCurrentKeyboardLayoutInputSource(), TISCopyCurrentASCIICapableKeyboardLayoutInputSource()]
        for source in sources.compactMap({ $0?.takeRetainedValue() }) {
            guard let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { continue }
            let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
            let text = data.withUnsafeBytes { bytes -> String in
                guard let layout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return "" }
                var (deadKeys, length) = (UInt32(0), 0)
                var characters = [UniChar](repeating: 0, count: 4)
                UCKeyTranslate(layout, UInt16(keyCode), UInt16(kUCKeyActionDisplay), shift ? UInt32(shiftKey >> 8) : 0, UInt32(LMGetKbdType()),
                               OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, characters.count, &length, &characters)
                return String(utf16CodeUnits: characters, count: length)
            }
            if !text.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters)).isEmpty { return text }
        }
        return ""
    }

    /// Keys without a character of their own: the sign on a Mac keyboard, and the character a menu uses for them.
    private static let special: [Int: (glyph: String, character: UInt32)] = {
        var keys: [Int: (glyph: String, character: UInt32)] = [
            kVK_Return: ("↩", 0x0D), kVK_ANSI_KeypadEnter: ("⌅", 0x03), kVK_Tab: ("⇥", 0x09), kVK_Space: ("␣", 0x20),
            kVK_Delete: ("⌫", 0x08), kVK_ForwardDelete: ("⌦", 0xF728), kVK_Escape: ("⎋", 0x1B),
            kVK_Home: ("↖", 0xF729), kVK_End: ("↘", 0xF72B), kVK_PageUp: ("⇞", 0xF72C), kVK_PageDown: ("⇟", 0xF72D),
            kVK_UpArrow: ("↑", 0xF700), kVK_DownArrow: ("↓", 0xF701), kVK_LeftArrow: ("←", 0xF702),
            kVK_RightArrow: ("→", 0xF703),
        ]
        let functionKeys = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12,
                            kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20]
        for (index, key) in functionKeys.enumerated() { keys[key] = ("F\(index + 1)", 0xF704 + UInt32(index)) }
        return keys
    }()
}
