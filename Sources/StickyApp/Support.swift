import AppKit
import StickyCore

/// A string a person sees. English is the key; other languages are in `Resources/<language>.lproj`.
func L(_ key: String) -> String { NSLocalizedString(key, bundle: Localization.current.bundle, comment: "") }

/// Where the strings come from. Tests and pictures choose a language for a while with `$current.withValue`.
struct Localization: Sendable {
    var bundle: Bundle
    var isVietnamese: Bool
    @TaskLocal static var current = Localization(bundle: .main, isVietnamese: Bundle.main.preferredLocalizations.first == "vi")
}

extension Localization {
    /// For pictures: `strings` is the `vi.lproj` folder, or nil for English.
    init(strings: URL?) {
        let bundle = strings.flatMap(Bundle.init(url:))
        self.init(bundle: bundle ?? .main, isVietnamese: bundle != nil)
    }
}

/// The numbers of context/03-design/design-system.md.
enum Metrics {
    static let headerHeight: CGFloat = 28
    static let textInset = NSSize(width: 14, height: 12)
    static let cornerRadius: CGFloat = 12
    static let listIndent: CGFloat = 20
    static let minimumSize = NSSize(width: 160, height: 90)
    static let animation: TimeInterval = 0.15
    /// What nobody uses any more goes slowly: a translucent paper that steps back, the strip of a deleted note.
    static let stepBack: TimeInterval = 0.4
    /// A strip with one row and its buttons, 5 from the edge: a corner of 12 around one of 7.
    static let strip: CGFloat = 34
    static let stripButton: CGFloat = 24
}

extension NSColor {
    convenience init(_ rgb: RGB, alpha: CGFloat = 1) {
        self.init(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: alpha)
    }
}

extension NSAppearance {
    var isDark: Bool { bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
}

/// Actions the main menu sends to the focused note through the responder chain (target nil).
/// The note window or its text view implements them, with `validateMenuItem` for titles and ticks.
@MainActor @objc protocol NoteActions {
    func toggleBold(_ sender: Any?)
    func toggleItalic(_ sender: Any?)
    func toggleUnderline(_ sender: Any?)
    func toggleStrikethrough(_ sender: Any?)
    func toggleHighlight(_ sender: Any?)
    func toggleBullets(_ sender: Any?)
    func toggleChecklist(_ sender: Any?)
    func toggleDone(_ sender: Any?)
    func makeTextBigger(_ sender: Any?)
    func makeTextSmaller(_ sender: Any?)
    func resetTextSize(_ sender: Any?)
    /// `tag` is the index in `Paper.allCases`.
    func choosePaper(_ sender: NSMenuItem)
    /// `tag` is the index in `Layer.allCases`.
    func chooseLayer(_ sender: NSMenuItem)
    /// `tag` is the index in `PaperPattern.allCases`, or -1 for plain paper.
    func choosePattern(_ sender: NSMenuItem)
    func copyNoteLink(_ sender: Any?)
    func choosePicture(_ sender: Any?)
    func removePicture(_ sender: Any?)
    func toggleTranslucent(_ sender: Any?)
    func toggleLocked(_ sender: Any?)
    func toggleCollapsed(_ sender: Any?)
    func remindMe(_ sender: Any?)
    /// Answers to a reminder that is due. `tag` is the index in `Snooze.allCases`.
    func finishReminder(_ sender: Any?)
    func removeReminder(_ sender: Any?)
    func snoozeReminder(_ sender: NSMenuItem)
    func closeNote(_ sender: Any?)
    func deleteNote(_ sender: Any?)
    func printNote(_ sender: Any?)
    func exportNoteAsPDF(_ sender: Any?)
    func shareNote(_ sender: Any?)
    func shareNoteAsPDF(_ sender: Any?)
    func insertTable(_ sender: Any?)
    func attachFile(_ sender: Any?)
    func recordVoice(_ sender: Any?)
}

extension Metrics {
    static let lineSpacing: CGFloat = 1.15
    /// Longer side of a stored image, in pixels.
    static let maximumImageSide = 1600
}
