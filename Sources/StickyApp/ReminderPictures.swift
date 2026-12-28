import AppKit
import StickyCore

/// Draws reminders as they look on screen, for StickyRender. The clock stands at Friday 25 December 2026, 22:00 in Vietnam.
@MainActor
public struct ReminderPictures {
    public enum State {
        case set, chip, due, late, early, reading
    }

    private let dark: Bool
    private let localization: Localization
    private let system: ReminderSystem

    /// `strings` is the `vi.lproj` folder, or nil for English.
    public init(dark: Bool, strings: URL?) {
        self.dark = dark
        localization = Localization(strings: strings)
        var hanoi = Calendar(identifier: .gregorian)
        hanoi.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .gmt
        system = ReminderSystem(now: { Self.now }, calendar: { hanoi }, isMonthFirst: false, uses24Hours: true)
    }

    private static let now = Date(timeIntervalSince1970: 1_798_210_800)

    /// `words` are what the reminder was read from.
    public func note(_ note: Note, body: RichText, words: String, _ state: State, showsControls: Bool = false,
                     images: URL = FileManager.default.temporaryDirectory) -> NSBitmapImageRep? {
        Localization.$current.withValue(localization) {
            let text = system.text, reminder = system.parse(words)?.reminder, due = reminder?.due ?? Self.now
            return NotePictures.draw(note, body: body, dark: dark, showsControls: showsControls, images: images) { view in
                if state != .chip, state != .reading { view.header.setReminder(text.short(due), isDue: state != .set) }
                switch state {
                case .set: break
                case .chip:
                    let chip = ReminderChip()
                    chip.show(due, early: reminder?.early, text)
                    view.footer = chip
                case .due, .late, .early:
                    let banner = ReminderBanner()
                    banner.text = switch state {
                    case .late: String(format: L("Late · %@"), text.short(due))
                    case .early: String(format: L("Coming up · %@"), text.short(due))
                    default: text.time(due)
                    }
                    view.footer = banner
                case .reading:
                    let bar = PictureBar()
                    bar.state = .reading
                    view.footer = bar
                }
            }
        }
    }

    public func form(_ words: String, paper: Paper, current: Reminder? = nil, isDenied: Bool = false) -> NSBitmapImageRep? {
        Localization.$current.withValue(localization) {
            let form = ReminderForm(system: system, look: NoteLook(paper: paper, isDark: dark), current: Note(reminder: current))
            form.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            form.fill(words)
            form.isDenied = isDenied
            form.layoutSubtreeIfNeeded()
            return NotePictures.bitmap(of: form)
        }
    }

    /// The Library, with some reminders in it.
    public func library(store: NoteStore, showsUpcoming: Bool = false, only paper: Paper? = nil, query: String = "", size: NSSize) -> NSBitmapImageRep? {
        Localization.$current.withValue(localization) {
            Pictures.library(store: store, showsUpcoming: showsUpcoming, only: paper, query: query, size: size, dark: dark, reminders: system)
        }
    }

    public func reminder(_ words: String) -> Reminder? { system.parse(words)?.reminder }
}
