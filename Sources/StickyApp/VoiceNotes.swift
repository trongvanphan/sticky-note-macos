import AVFAudio
import AppKit
import StickyCore

/// Something that sounds or listens until it is stopped.
@MainActor protocol AudioRun: AnyObject { func stop() }

/// What macOS does with sound. Tests have their own: the microphone asks for permission, and ends a program that has no
/// text in its Info.plist to ask with.
@MainActor
struct AudioSystem {
    var isAvailable: () -> Bool
    var isAllowed: () async -> Bool
    var explainDenied: () -> Void
    /// No microphone, for example.
    var explainFailed: () -> Void
    /// The recording could not be put into the notes folder. It still is at this place.
    var explainUnsaved: (URL) -> Void
    /// `ended` is for a recorder that stops by itself.
    var record: (URL, _ ended: @escaping @MainActor () -> Void) throws -> any AudioRun
    var play: (URL, _ ended: @escaping @MainActor () -> Void) throws -> any AudioRun

    static let mac = AudioSystem(
        isAvailable: { Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") != nil },
        isAllowed: {
            switch AVAudioApplication.shared.recordPermission {
            case .granted: true
            case .undetermined: await AVAudioApplication.requestRecordPermission()
            default: false
            }
        },
        explainDenied: {
            let alert = NSAlert()
            alert.messageText = L("Sticky Note may not use the microphone")
            alert.informativeText = L("Allow it in System Settings, under Privacy & Security, Microphone.")
            alert.addButton(withTitle: L("Open Settings…"))
            alert.addButton(withTitle: L("Cancel")).keyEquivalent = "\u{1b}"
            NSApp.activate(ignoringOtherApps: true)
            let answer = alert.runModal()
            Activation.shared.giveBack(closing: alert.window)
            if answer == .alertFirstButtonReturn,
               let page = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
                NSWorkspace.shared.open(page)
            }
        },
        explainFailed: {
            let alert = NSAlert()
            alert.messageText = L("Recording could not start")
            alert.informativeText = L("Check that a microphone is connected.")
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
            Activation.shared.giveBack(closing: alert.window)
        },
        explainUnsaved: { file in
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = L("The recording could not be saved")
            alert.informativeText = L("It is in a temporary folder, which macOS empties. Move it to a safe place now.")
            alert.addButton(withTitle: L("Show in Finder"))
            alert.addButton(withTitle: L("Cancel")).keyEquivalent = "\u{1b}"
            NSApp.activate(ignoringOtherApps: true)
            if alert.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.activateFileViewerSelecting([file])
            } else {
                Activation.shared.giveBack(closing: alert.window)
            }
        },
        record: { try MacRecorder($0, ended: $1) }, play: { try MacPlayer($0, ended: $1) })
}

@MainActor private final class MacRecorder: NSObject, AudioRun, AVAudioRecorderDelegate {
    private let recorder: AVAudioRecorder
    private var ended: (@MainActor () -> Void)?

    init(_ file: URL, ended: @escaping @MainActor () -> Void) throws {
        self.ended = ended
        // Speech, about 0.4 MB a minute.
        recorder = try AVAudioRecorder(url: file, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue])
        super.init()
        recorder.delegate = self
        guard recorder.record() else { throw CocoaError(.fileWriteUnknown) }
    }
    func stop() {
        ended = nil
        recorder.stop()
    }
    // A full disk, for example.
    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor in ended?() }
    }
    nonisolated func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: (any Error)?) {
        Task { @MainActor in ended?() }
    }
}

@MainActor private final class MacPlayer: NSObject, AudioRun, AVAudioPlayerDelegate {
    private let player: AVAudioPlayer
    private let ended: @MainActor () -> Void

    init(_ file: URL, ended: @escaping @MainActor () -> Void) throws {
        player = try AVAudioPlayer(contentsOf: file)
        self.ended = ended
        super.init()
        player.delegate = self
        guard player.play() else { throw CocoaError(.fileReadUnknown) }
    }
    func stop() { player.stop() }
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in ended() }
    }
}

/// Recording into a note, and playing what is there (F-33). One thing at a time in the whole app, and no timer: the strip
/// in the note says since when it records.
@MainActor
final class VoiceNotes {
    enum Activity: Equatable { case recording(since: Date), playing(name: String) }

    var system: AudioSystem
    private let store: NoteStore
    private var current: (id: UUID, activity: Activity, run: any AudioRun, file: URL)?
    private var isAsking = false
    /// The strip of this note has to be drawn again.
    var onChange: (UUID) -> Void = { _ in }
    /// Puts the text where the user writes; `false` when that note has no window.
    var insert: (RichText, UUID) -> Bool = { _, _ in false }

    init(store: NoteStore, system: AudioSystem = .mac) {
        self.store = store
        self.system = system
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(macSleeps), name: NSWorkspace.willSleepNotification, object: nil)
    }
    @objc private func macSleeps() { stop() }

    func activity(in id: UUID) -> Activity? { current?.id == id ? current?.activity : nil }
    func isRecording(in id: UUID) -> Bool { if case .recording = activity(in: id) { true } else { false } }

    func record(in id: UUID) async {
        stop()
        guard !isAsking else { return }
        isAsking = true
        let isAllowed = await system.isAllowed()
        isAsking = false
        guard isAllowed else { return system.explainDenied() }
        // The question may have been open for a while.
        guard let note = store[id], note.isOpen, note.deleted == nil, !note.isLocked else { return }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        do {
            let run = try system.record(file) { [weak self] in
                guard self?.current?.file == file else { return }
                NSSound.beep()
                self?.stop()
            }
            current = (id, .recording(since: Date()), run, file)
            onChange(id)
        } catch { system.explainFailed() }
    }

    func toggle(_ name: String, in id: UUID) {
        let wasPlaying = activity(in: id) == .playing(name: name)
        stop()
        guard !wasPlaying else { return }
        let file = store.imageURL(name)
        do {
            let run = try system.play(file) { [weak self] in
                if self?.activity(in: id) == .playing(name: name) { self?.stop() }
            }
            current = (id, .playing(name: name), run, file)
            onChange(id)
        } catch { NSSound.beep() }
    }

    /// Ends what is going on. A recording goes into its note.
    func stop() {
        guard let (id, activity, run, file) = current else { return }
        current = nil
        run.stop()
        defer { onChange(id) }
        guard case .recording(let start) = activity else { return }
        guard let name = try? store.addFile(file) else { return system.explainUnsaved(file) }
        try? FileManager.default.removeItem(at: file) // The system empties this folder too.
        let title = String(format: L("Recording %@"), start.formatted(date: .abbreviated, time: .shortened))
        let text = RichText.file(name, title: title)
        if !insert(text, id) { append(text, to: id) }
    }

    private func append(_ text: RichText, to id: UUID) {
        // The note is gone for good, but not what was said.
        guard store[id] != nil else { _ = store.create(Note(), body: text); return }
        store.setBody(store.body(of: id).appending(text), of: id)
    }
}

extension RichText {
    /// A file in the attachments, as a link with its title.
    static func file(_ name: String, title: String) -> RichText {
        let title = title.components(separatedBy: .controlCharacters.union(.newlines)).joined()
            .replacingOccurrences(of: "\u{FFFC}", with: "")
        let words = title.trimmingCharacters(in: .whitespaces).isEmpty ? name : title
        return RichText(words, spans: [
            .init(range: NSRange(location: 0, length: (words as NSString).length), link: Markdown.link(toAttachment: name))])
    }
}

/// At the bottom of a note that records or plays.
final class VoiceBar: FooterBar {
    var activity = VoiceNotes.Activity.playing(name: "") {
        didSet {
            switch activity {
            case .recording(let start):
                show(String(format: L("Recording since %@"), start.formatted(date: .omitted, time: .shortened)), symbol: "mic.fill")
            case .playing: show(L("Playing"), symbol: "speaker.wave.2.fill")
            }
        }
    }
    init() { super.init(button: L("Stop")) }
}

/// What goes on in a note, and a button that ends it.
class FooterBar: NSView, NoteFooter {
    let button: PaperButton
    private var look = NoteLook()
    private(set) var text = ""
    private var symbol = ""

    init(button title: String) {
        button = PaperButton(title, style: .filled)
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        addSubview(button)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    func show(_ text: String, symbol: String) {
        (self.text, self.symbol) = (text, symbol)
        setAccessibilityLabel(text)
        needsLayout = true
        needsDisplay = true
    }
    func apply(_ look: NoteLook) {
        self.look = look
        button.look = look
        needsDisplay = true
    }
    func height(in size: NSSize) -> CGFloat { size.height < 70 ? 40 : 42 }

    private var box: NSRect { NSRect(x: 8, y: bounds.height - 42, width: bounds.width - 16, height: 34) }

    override func layout() {
        super.layout()
        let width = button.fittingWidth
        button.frame = NSRect(x: box.maxX - 5 - width, y: box.minY + 5, width: width, height: 24)
        needsDisplay = true
    }
    override func draw(_ dirtyRect: NSRect) {
        look.highlight.withAlphaComponent(look.isDark ? 0.75 : 0.6).setFill()
        NSBezierPath(roundedRect: box, xRadius: 9, yRadius: 9).fill()
        NSImage.symbol(symbol, 11, look.ink)?.draw(centredAt: NSPoint(x: box.minX + 16, y: box.midY))
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        let words = NSAttributedString(string: text, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold), .foregroundColor: look.ink, .paragraphStyle: style])
        let height = words.size().height
        words.draw(in: NSRect(x: box.minX + 29, y: (box.midY - height / 2).rounded(), width: max(0, button.frame.minX - box.minX - 35), height: height))
    }
}
