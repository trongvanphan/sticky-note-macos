import AppKit
import StickyCore

@MainActor public func runStickyNote() {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    // `NSApplication` does not keep its delegate.
    withExtendedLifetime(delegate) { app.run() }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, AppActions, NSMenuItemValidation {
    private let preferences: Preferences
    /// Set at launch, and by tests.
    var notes: NotesController?
    private var menuBar: MenuBarController?
    private var hotKeys: HotKeyCenter?
    private var library: LibraryWindowController?
    private var settings: SettingsWindowController?
    private var service: SelectionService?
    private var sync: SyncDesk?
    private var copies: CopiesDesk?
    private var agentDesk: AgentDesk?
    private var showsDockIcon = false

    init(preferences: Preferences = Preferences()) { self.preferences = preferences }

    // MARK: Start and end

    func applicationWillFinishLaunching(_ notification: Notification) {
        showsDockIcon = preferences.showsDockIcon
        NSApp.setActivationPolicy(showsDockIcon ? .regular : .accessory)
        let menu = MainMenu.make(target: self)
        // It has the standard keys, so for most people there is nothing to do at launch.
        if !preferences.noteShortcuts.isEmpty { NoteShortcuts.apply(preferences, to: menu) }
        NSApp.mainMenu = menu
        NSApp.windowsMenu = menu.items.last?.submenu
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let home = NoteStore.defaultHome
        // Asked before the store makes the folder. Its presence also says that the welcome note was shown once.
        let isFirstLaunch = Self.isFirstLaunch(home: home)
        let offered = try? String(contentsOf: CopiesDesk.offerMark(in: home), encoding: .utf8) // Nearly never there.
        let store: NoteStore
        do {
            store = try NoteStore(home: home)
        } catch NoteStore.StoreError.inUse {
            exit(0)
        } catch {
            Self.alert(L("Your notes cannot be opened"), L("Sticky Note could not read or write this folder:"), home, error)
            exit(1)
        }
        store.onError = { error in
            // After the store is done, and from the run loop: the store must keep saving while the alert is up.
            RunLoop.main.perform {
                MainActor.assumeIsolated {
                    let (title, text, cause) = StoreAlerts.failure(error)
                    Self.alert(title, text, home, cause)
                }
            }
        }

        // First of all that watches the store, so that a copy is what was there before the day began.
        let copies = CopiesDesk(store: store, preferences: preferences)
        self.copies = copies
        Activation.shared.start()
        let notes = NotesController(store: store, preferences: preferences)
        self.notes = notes
        notes.start()
        let measurement = Measurement(notes: notes)
        measurement?.reportLaunch()

        let menuBar = MenuBarController(notes: notes, target: self)
        menuBar.install()
        self.menuBar = menuBar
        let hotKeys = HotKeyCenter(preferences: preferences) { [weak self] action in
            switch action {
            case .newNote: self?.newNote(nil)
            case .peek: self?.togglePeek(nil)
            case .library: self?.showLibrary(nil)
            }
        }
        hotKeys.start()
        self.hotKeys = hotKeys
        // The app does not keep it.
        let service = SelectionService(notes: notes)
        NSApp.servicesProvider = service
        self.service = service

        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(preferencesChanged), name: Preferences.didChange, object: preferences)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(save), name: NSWorkspace.willSleepNotification, object: nil)
        // Log out and shut down ask `applicationShouldTerminate`, which saves too and can say what is wrong.

        if offered != nil || isFirstLaunch && store.notes.isEmpty {
            let welcome: @MainActor () -> Void = { [preferences] in
                // Sync may have brought some while the question was up.
                if store.notes.isEmpty { notes.newNote(body: welcomeText(preferences), takesFocus: false) }
            }
            let days = DailyCopies.days(in: copies.copies.root)
            if let day = days.first(where: { $0.name == offered }) ?? days.first {
                Task { await copies.offerNewest(day, otherwise: welcome) }
            } else if isFirstLaunch { welcome() }
        }
        sync = SyncDesk(notes: notes)
        store.removeExpired()
        if !store.unreadableFiles.isEmpty {
            // From the run loop: the app is ready while the alert is up.
            RunLoop.main.perform { MainActor.assumeIsolated { StoreAlerts.showUnreadable(store.unreadableFiles) } }
        }

        // The centre is kept by the controller. The system's notifications need it before the launch is over: a click on
        // one may be what started the app.
        var system = ReminderSystem()
        system.announcer = .system { [weak notes] in notes?.show($0) }
        ReminderCenter(notes: notes, system: system).start()
        // After the reminders, which it may set.
        agentDesk = AgentDesk(notes: notes)
    }

    static func isFirstLaunch(home: URL) -> Bool {
        !FileManager.default.fileExists(atPath: home.appendingPathComponent("notes").path)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let notes else { return .terminateNow }
        // A recording goes into its note, and that has to be saved.
        notes.voice.stop()
        defer { SharedFile.clear() }
        return Quitting(store: notes.store).mayQuit() ? .terminateNow : .terminateCancel
    }

    func applicationWillTerminate(_ notification: Notification) {
        sync?.stop()
        agentDesk?.stop()
        save()
    }
    @objc private func save() { notes?.store.flush() }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard NSApp.modalWindow == nil, let notes else { return false }
        if hasOpenNotes {
            notes.showAll()
            // On the desktop they may all be covered, and then nothing would seem to happen.
            if !notes.isPeeking { notes.togglePeek() }
        } else {
            showLibrary(nil)
        }
        return false
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        menu.add(L("New Note"), #selector(AppActions.newNote), target: self)
        return menu
    }

    @objc private func preferencesChanged() {
        if let menu = NSApp.mainMenu { NoteShortcuts.apply(preferences, to: menu) }
        guard preferences.showsDockIcon != showsDockIcon else { return }
        showsDockIcon = preferences.showsDockIcon
        NSApp.setActivationPolicy(showsDockIcon ? .regular : .accessory)
        // macOS deactivates an app that leaves the Dock, which would put Settings behind other windows.
        if let window = settings?.window { Activation.shared.open(window) }
    }

    private static func alert(_ title: String, _ text: String, _ folder: URL, _ error: Error) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = "\(text)\n\(folder.path)\n\n\(error.localizedDescription)"
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
        Activation.shared.giveBack(closing: alert.window)
    }

    // MARK: AppActions

    func newNote(_ sender: Any?) { notes?.newNote() }
    func togglePeek(_ sender: Any?) { notes?.togglePeek() }
    func toggleHidden(_ sender: Any?) {
        guard let notes else { return }
        if notes.isHidden { notes.showAll() } else { notes.hideAll() }
    }
    func tidyUp(_ sender: Any?) { notes?.tidyUp() }
    func stack(_ sender: Any?) { notes?.stack() }
    func gatherNotes(_ sender: Any?) { notes?.gather() }
    func openNote(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? UUID { notes?.show(id) }
    }

    func showLibrary(_ sender: Any?) { libraryController()?.show() }
    func searchLibrary(_ sender: Any?) {
        guard let library = libraryController() else { return }
        library.show()
        library.focusSearch()
    }
    private func libraryController() -> LibraryWindowController? {
        if library == nil, let notes { library = LibraryWindowController(notes: notes) }
        return library
    }

    func showSettings(_ sender: Any?) {
        guard let notes, let hotKeys else { return }
        let settings = settings ?? SettingsWindowController(preferences: preferences, hotKeys: hotKeys, home: notes.store.home, sync: sync, copies: copies)
        settings.agentProblem = { [weak self] in self?.agentDesk?.problem }
        self.settings = settings
        settings.show()
    }

    func importNotes(_ sender: Any?) {
        guard let notes else { return }
        Importer(store: notes.store, preferences: preferences).askAndImport { [weak self] in self?.showLibrary(nil) }
    }
    func exportNotes(_ sender: Any?) {
        guard let notes else { return }
        Importer(store: notes.store, preferences: preferences).askAndExport()
    }

    func bringBackNotes(_ sender: Any?) {
        Task { [weak self] in await self?.copies?.askAndBringBack { self?.showLibrary(nil) } }
    }
    func undoDelete(_ sender: Any?) { notes?.undoDelete(lifts: library?.window?.isKeyWindow != true) }

    func showAbout(_ sender: Any?) {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(sender)
    }

    /// The browser opens the page and sends it (N-20). Of this Mac it says only the two versions.
    func reportProblem(_ sender: Any?) { NSWorkspace.shared.open(Self.problemPage()) }

    static func problemPage(
        app: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "development",
        system: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion
    ) -> URL {
        // An address of our own, with two numbers in it.
        var page = URLComponents(string: "https://github.com/trongvanphan/sticky-note-macos/issues/new")!
        page.queryItems = [
            .init(name: "template", value: "problem.yml"), .init(name: "version", value: app),
            .init(name: "macos", value: "\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)"),
        ]
        return page.url!
    }

    /// The end of the responder chain: Command-W reaches this in every window that is not a note.
    @objc func closeNote(_ sender: Any?) { NSApp.keyWindow?.performClose(sender) }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(toggleHidden):
            item.title = notes?.isHidden == true ? L("Show All Notes") : L("Hide All Notes")
            return hasOpenNotes
        case #selector(togglePeek):
            item.state = notes?.isPeeking == true ? .on : .off
            return hasOpenNotes
        case #selector(tidyUp), #selector(stack), #selector(gatherNotes): return hasOpenNotes
        case #selector(undoDelete): return notes?.canUndoDelete == true
        case #selector(exportNotes): return notes?.store.notes.isEmpty == false
        case #selector(closeNote): return NSApp.keyWindow?.styleMask.contains(.closable) == true
        default: return true
        }
    }
    private var hasOpenNotes: Bool { notes?.store.notes.contains(where: \.isOpen) == true }
}

/// The note a new user finds: what the app is for, by using it.
@MainActor
func welcomeText(_ preferences: Preferences) -> RichText {
    func keys(_ action: GlobalAction) -> String { (preferences.shortcut(for: action) ?? action.defaultShortcut).glyphs }
    return RichText([
        L("Welcome to Sticky Note"),
        "☑ " + L("Open the app"),
        "☐ " + String(format: L("Press %@ for a new note, wherever you are"), keys(.newNote)),
        "☐ " + String(format: L("Press %@ to see your notes above every window"), keys(.peek)),
        "☐ " + L("Tick this line with a click"),
        "☐ " + L("Write “remind me tomorrow at 9pm” below, and click the time that appears"),
    ].joined(separator: "\n"))
}

/// Prints times for scripts/measure.sh, only when `STICKY_NOTE_MEASURE` is set.
@MainActor
final class Measurement: NSObject {
    static let newNote = Notification.Name("io.github.trongvanphan.sticky-note.measure.new")
    private let notes: NotesController

    init?(notes: NotesController, environment: [String: String] = ProcessInfo.processInfo.environment) {
        guard environment["STICKY_NOTE_MEASURE"] != nil else { return nil }
        self.notes = notes
        super.init()
        // The notification centre does not keep its observer; this one stays until the process ends.
        _ = Unmanaged.passRetained(self)
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(measureNewNote), name: Self.newNote, object: nil, suspensionBehavior: .deliverImmediately)
    }

    func reportLaunch() {
        guard let start = Self.processStart else { return }
        report("launch_ms", Date().timeIntervalSince(start))
    }

    @objc private func measureNewNote() {
        let start = Date()
        notes.newNote()
        report("new_note_ms", Date().timeIntervalSince(start))
    }

    private func report(_ name: String, _ time: TimeInterval) {
        print("\(name)=\(Int((time * 1000).rounded()))")
        fflush(stdout)
    }

    /// When the kernel made this process, so that loading the binary counts too.
    static var processStart: Date? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var name = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&name, UInt32(name.count), &info, &size, nil, 0) == 0, size > 0 else { return nil }
        let start = info.kp_proc.p_starttime
        return Date(timeIntervalSince1970: Double(start.tv_sec) + Double(start.tv_usec) / 1_000_000)
    }
}
