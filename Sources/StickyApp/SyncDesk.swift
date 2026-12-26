import AppKit
import StickyCore

/// Runs sync as long as a folder is chosen (F-41): connects the engine with the windows, and Settings with the engine.
@MainActor
final class SyncDesk: NSObject {
    private let notes: NotesController
    private let preferences: Preferences
    private var engine: SyncEngine?
    /// Where the last arrivals lie, also closed ones, so that they do not lie on each other.
    private var arrived: [CGRect] = []
    /// For Settings.
    var onChange: (() -> Void)?
    private(set) var problem: String?

    var folder: URL? { preferences.syncFolder }
    var state: SyncState? { engine?.state }

    /// Before the store removes expired notes: the other Macs have to hear of them.
    init(notes: NotesController) {
        self.notes = notes
        preferences = notes.preferences
        super.init()
        notes.onKeyboardLeft = { [weak self] in self?.keyboardLeft() }
        // The folder may be on a disk that was just connected.
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(look), name: NSWorkspace.didMountNotification, object: nil)
        run()?.start()
    }

    private func run() -> SyncEngine? {
        engine = folder.map { SyncEngine(store: notes.store, chosen: $0) }
        guard let engine else { return nil }
        engine.otherVersion = L("Other version, from another Mac:")
        engine.isBusy = { [weak notes] in notes?.isBeingWritten($0) == true }
        engine.place = { [weak self] in self?.place($0) ?? (CGRect(origin: .zero, size: Note.defaultSize), .desktop) }
        engine.onState = { [weak self] _ in self?.onChange?() }
        notes.isSyncing = { [weak engine] in engine?.isApplying == true }
        return engine
    }

    func keyboardLeft() { engine?.keyboardLeft() }
    @objc private func look() { engine?.look() }

    /// At the end of the app. What is being written there is finished first.
    func stop() { engine?.stop() }

    /// Starts over with this folder, as a Mac that joins it.
    func choose(_ chosen: URL) async {
        // Somebody who sees "Sticky Notes" there takes it for the folder to choose.
        let chosen = chosen.lastPathComponent == SyncEngine.folderName ? chosen.deletingLastPathComponent() : chosen
        do {
            try SyncEngine.prepare(chosen)
            if chosen.standardizedFileURL != folder?.standardizedFileURL {
                try await forget()
                preferences.syncFolder = chosen
                run()?.look()
            } else { look() }
            problem = nil
        } catch { problem = error.localizedDescription }
        onChange?()
    }

    func turnOff() async {
        do {
            try await forget()
            problem = nil
        } catch { problem = error.localizedDescription }
        onChange?()
    }

    private func forget() async throws {
        let old = engine
        engine = nil
        preferences.syncFolder = nil
        try await old?.forget()
    }

    // MARK: Places

    private func place(_ arrival: SyncEngine.Arrival) -> (frame: CGRect, layer: Layer) {
        switch arrival {
        case .beside(let note):
            // Where there is no screen on its right, `place` moves it back until it can be reached.
            let beside = note.frame.offsetBy(dx: note.frame.width + Placement.gap, dy: 0)
            return (Placement.place(beside, on: notes.desktop.screens()), note.layer)
        case .new(let isOpen):
            let frame = notes.frameForNewNote(avoiding: arrived)
            arrived = (arrived + [frame]).suffix(isOpen ? 5 : 20)
            return (frame, preferences.newNoteLayer)
        }
    }
}

extension SyncDesk {
    /// One line for Settings.
    var summary: String {
        if let problem { return problem }
        return switch state {
        case nil: L("Off")
        case .upToDate: L("Up to date")
        case .waiting(1): L("1 note waits for its files")
        case .waiting(let count): String(format: L("%ld notes wait for their files"), count)
        case .folderMissing: L("The folder is not there. Nothing is copied until it is back.")
        case .failed(let text): text
        }
    }
}
