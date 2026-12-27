import AppKit
import StickyCore

/// Whether the app may quit: not while text is only in memory, unless the user says so (N-11). Also asked at log out.
@MainActor
struct Quitting {
    enum Answer { case tryAgain, saveCopy, quitAnyway, cancel }

    let store: NoteStore
    var ask: () -> Answer
    /// `nil` when the user chose none.
    var chooseFolder: () -> URL?
    var showError: (any Error) -> Void

    func mayQuit() -> Bool {
        // The question says it all; the usual alert would come on top of it.
        let onError = store.onError
        store.onError = nil
        defer { store.onError = onError }
        while true {
            store.flush()
            guard store.hasUnsavedChanges else { return true }
            switch ask() {
            case .tryAgain: continue
            case .quitAnyway: return true
            case .cancel: return false
            case .saveCopy:
                guard let folder = chooseFolder() else { continue }
                do {
                    // Everything, because nobody knows whether the notes folder can be read again.
                    _ = try store.export(to: folder, includingDeleted: true)
                    return true
                } catch { showError(error) }
            }
        }
    }
}

extension Quitting {
    init(store: NoteStore) {
        self.init(store: store, ask: { Self.question(folder: store.home) }, chooseFolder: Self.folder, showError: { error in
            let alert = NSAlert(error: error)
            alert.messageText = L("The notes could not be exported")
            alert.informativeText = error.localizedDescription
            alert.runModal()
        })
    }

    private static func question(folder: URL) -> Answer {
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = L("Your notes cannot be saved")
        alert.informativeText = L("If you quit now, your latest changes are lost. The folder is:") + "\n" + folder.path
        alert.addButton(withTitle: L("Try Again"))
        alert.addButton(withTitle: L("Save a Copy…"))
        alert.addButton(withTitle: L("Quit Anyway")).hasDestructiveAction = true
        // AppKit gives Escape only to a button that is called "Cancel" in English.
        alert.addButton(withTitle: L("Cancel")).keyEquivalent = "\u{1b}"
        NSApp.activate(ignoringOtherApps: true)
        return switch alert.runModal() {
        case .alertFirstButtonReturn: .tryAgain
        case .alertSecondButtonReturn: .saveCopy
        case .alertThirdButtonReturn: .quitAnyway
        default: cancelled(alert)
        }
    }

    private static func cancelled(_ alert: NSAlert) -> Answer {
        Activation.shared.giveBack(closing: alert.window)
        return .cancel
    }

    private static func folder() -> URL? {
        let panel = NSOpenPanel()
        panel.message = L("Choose a folder. Every note is written there as a Markdown file.")
        panel.prompt = L("Save")
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        return panel.runModal() == .OK ? panel.url : nil
    }
}

/// What the store has to tell.
@MainActor
enum StoreAlerts {
    /// `cause` is what the system said.
    static func failure(_ error: any Error) -> (title: String, text: String, cause: any Error) {
        switch error {
        case let error as NoteStore.CopyError:
            (L("An earlier version could not be kept"), L("The current text of the note is saved. The folder is:"), error.underlying)
        case let error as NoteStore.AttachmentError:
            (L("The image or file could not be added"), L("It is not in the note. Keep the original and add it again later. The folder is:"),
             error.underlying)
        default:
            (L("Your notes cannot be saved"), L("Your text is kept in memory and saved again with the next change. The folder is:"), error)
        }
    }

    /// `nil` when every file was read.
    static func unreadable(_ files: [URL]) -> NSAlert? {
        guard !files.isEmpty else { return nil }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L("Some files could not be read")
        let names = files.prefix(10).map(\.lastPathComponent) + (files.count > 10 ? ["…"] : [])
        alert.informativeText = ([L("They are not shown as notes, and nothing in them was changed:")] + names).joined(separator: "\n")
        alert.addButton(withTitle: L("Show in Finder"))
        alert.addButton(withTitle: L("OK"))
        return alert
    }

    static func showUnreadable(_ files: [URL]) {
        guard let alert = unreadable(files) else { return }
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.activateFileViewerSelecting(files)
        } else {
            Activation.shared.giveBack(closing: alert.window)
        }
    }
}
