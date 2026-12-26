import AppKit
import ServiceManagement
import StickyCore

/// What macOS says about opening the app at login. Tests pass their own, so they never register anything.
@MainActor
struct LoginItem {
    var status: () -> SMAppService.Status = { SMAppService.mainApp.status }
    var setEnabled: (Bool) throws -> Void = { enabled in
        if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }
}

/// The settings window (F-17). Every control writes at once; there is nothing to confirm.
@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let preferences: Preferences
    private let hotKeys: HotKeyCenter
    private let home: URL
    private let loginItem: LoginItem
    private let sync: SyncDesk?
    private let copies: CopiesDesk?

    let loginBox = NSButton(checkboxWithTitle: L("Open at login"), target: nil, action: nil)
    let loginMessage = SettingsWindowController.caption("")
    let loginButton = NSButton(title: L("Open Login Items…"), target: nil, action: nil)
    let dockBox = NSButton(checkboxWithTitle: L("Show icon in the Dock"), target: nil, action: nil)
    let paperMenu = NSPopUpButton()
    let layerMenu = NSPopUpButton()
    let sizeMenu = NSPopUpButton()
    static let sizes = [11, 12, 13, 14, 15, 16, 18, 20, 22, 24, 28]
    let designMenu = NSPopUpButton()
    let agentMenu = NSPopUpButton()
    let agentSetup = NSPopUpButton(frame: .zero, pullsDown: true)
    let agentMessage = SettingsWindowController.caption("")
    /// Why programs cannot reach the notes although they may.
    var agentProblem: () -> String? = { nil }
    var pasteboard = NSPasteboard.general
    let plainPasteBox = NSButton(checkboxWithTitle: L("Paste text without its look"), target: nil, action: nil)
    private(set) var recorders: [GlobalAction: ShortcutRecorder] = [:]
    let shortcutMessage = SettingsWindowController.caption("")
    let noteShortcutsButton = NSButton(title: L("Note Shortcuts…"), target: nil, action: nil)
    private(set) var noteShortcuts: NoteShortcutsSheet?
    let copiesMessage = SettingsWindowController.caption("")
    let copiesShowButton = NSButton(title: L("Show in Finder"), target: nil, action: nil)
    let copiesFolderMessage = SettingsWindowController.caption("")
    let copiesOffButton = NSButton(title: L("Turn Off"), target: nil, action: nil)
    private var readingCopies: Task<Void, Never>?
    let syncMessage = SettingsWindowController.caption("")
    private let syncHint = SettingsWindowController.caption(
        L("Choose a folder that iCloud Drive or another service carries to your other Mac."))
    let syncShowButton = NSButton(title: L("Show in Finder"), target: nil, action: nil)
    let syncOffButton = NSButton(title: L("Turn Off"), target: nil, action: nil)

    init(preferences: Preferences, hotKeys: HotKeyCenter, home: URL, loginItem: LoginItem = LoginItem(), sync: SyncDesk? = nil,
         copies: CopiesDesk? = nil) {
        self.preferences = preferences
        self.hotKeys = hotKeys
        self.home = home
        self.loginItem = loginItem
        self.sync = sync
        self.copies = copies
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 400), styleMask: [.titled, .closable],
                              backing: .buffered, defer: true)
        window.title = L("Settings")
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        window.contentView = makeForm()
        refresh()
        fit()
        sync?.onChange = { [weak self] in self?.refreshSync() }
        copies?.onChange = { [weak self] in self?.refreshCopies() }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func show() {
        guard let window else { return }
        if !window.isVisible {
            refresh()
            window.center()
        }
        Activation.shared.open(window)
    }

    /// The user may come back from System Settings, where the login item can be changed too.
    func windowDidBecomeKey(_ notification: Notification) { refreshLoginItem() }
    func windowWillClose(_ notification: Notification) { window?.makeFirstResponder(nil) }

    // MARK: Form

    private func makeForm() -> NSView {
        connect(loginBox, #selector(changeLogin))
        connect(loginButton, #selector(openLoginItems))
        Self.makeSmall(loginButton)
        connect(dockBox, #selector(changeDock))

        for paper in Paper.allCases {
            paperMenu.addItem(withTitle: paper.title)
            paperMenu.lastItem?.image = NoteWindow.swatch(paper)
        }
        connect(paperMenu, #selector(changePaper))
        for layer in Layer.allCases { layerMenu.addItem(withTitle: layer.title) }
        connect(layerMenu, #selector(changeLayer))
        for size in Self.sizes { sizeMenu.addItem(withTitle: "\(size)") }
        connect(sizeMenu, #selector(changeSize))
        for design in TextDesign.allCases {
            designMenu.addItem(withTitle: design.displayName)
            designMenu.lastItem?.attributedTitle = NSAttributedString(
                string: design.displayName, attributes: [.font: NoteLook(design: design, fontSize: NSFont.systemFontSize).baseFont])
        }
        connect(designMenu, #selector(changeDesign))
        connect(plainPasteBox, #selector(changePlainPaste))

        for access in AgentAccess.allCases { agentMenu.addItem(withTitle: access.title) }
        connect(agentMenu, #selector(changeAgentAccess))
        agentMenu.setAccessibilityLabel(L("Assistants"))
        agentSetup.addItem(withTitle: L("Set Up…"))
        for setup in AgentSetup.allCases { agentSetup.addItem(withTitle: setup.title) }
        connect(agentSetup, #selector(copyAgentSetup))
        Self.makeSmall(agentSetup)

        for action in GlobalAction.allCases { recorders[action] = makeRecorder(action) }
        connect(noteShortcutsButton, #selector(showNoteShortcuts))
        Self.makeSmall(noteShortcutsButton)
        let folder = NSButton(title: L("Show in Finder"), target: self, action: #selector(showFolder))
        folder.setAccessibilityLabel(L("Show the notes folder in Finder"))
        Self.makeSmall(folder)

        let copiesButtons = Self.smallButtons([
            NSButton(title: L("Bring Back…"), target: self, action: #selector(bringBackNotes)), copiesShowButton])
        copiesButtons.views[0].setAccessibilityLabel(L("Bring back notes from a daily copy"))
        connect(copiesShowButton, #selector(showCopiesFolder))
        copiesShowButton.setAccessibilityLabel(L("Show the daily copies in Finder"))
        let copiesFolderButtons = Self.smallButtons([
            NSButton(title: L("Choose…"), target: self, action: #selector(chooseCopiesFolder)), copiesOffButton])
        copiesFolderButtons.views[0].setAccessibilityLabel(L("Choose a second folder for the daily copies"))
        connect(copiesOffButton, #selector(turnCopiesFolderOff))
        copiesOffButton.setAccessibilityLabel(L("Turn off the second folder for the daily copies"))

        let syncButtons = Self.smallButtons([
            NSButton(title: L("Choose…"), target: self, action: #selector(chooseSyncFolder)), syncShowButton, syncOffButton])
        syncButtons.views[0].setAccessibilityLabel(L("Choose the sync folder"))
        connect(syncShowButton, #selector(showSyncFolder))
        syncShowButton.setAccessibilityLabel(L("Show the sync folder in Finder"))
        connect(syncOffButton, #selector(turnSyncOff))
        syncOffButton.setAccessibilityLabel(L("Turn off the sync folder"))

        let login = NSStackView(views: [loginMessage, loginButton])
        login.orientation = .vertical
        login.alignment = .leading
        login.spacing = 6
        login.edgeInsets.left = 20

        let agent = NSStackView(views: [agentMessage, agentSetup])
        agent.orientation = .vertical
        agent.alignment = .leading
        agent.spacing = 6

        let empty = NSGridCell.emptyContentView
        let grid = NSGridView(views: [
            [Self.label(L("General:")), loginBox],
            [empty, login],
            [empty, dockBox],
            [Self.label(L("Paper for new notes:")), paperMenu],
            [Self.label(L("Layer for new notes:")), layerMenu],
            [Self.label(L("Text size for new notes:")), sizeMenu],
            [Self.label(L("Text in all notes:")), designMenu],
            [empty, plainPasteBox],
        ] + GlobalAction.allCases.map { [Self.label($0.displayName + ":"), recorders[$0]!] } + [
            [empty, shortcutMessage],
            [empty, noteShortcutsButton],
            [Self.label(L("Assistants:")), agentMenu],
            [empty, agent],
            [Self.label(L("Notes folder:")), folder],
            [Self.label(L("Daily copies:")), copiesButtons],
            [empty, copiesMessage],
            [Self.label(L("Second folder:")), copiesFolderButtons],
            [empty, copiesFolderMessage],
            [Self.label(L("Sync folder:")), syncButtons],
            [empty, syncMessage],
            [empty, syncHint],
        ])
        grid.rowSpacing = 6
        grid.columnSpacing = 10
        grid.rowAlignment = .firstBaseline
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 1).xPlacement = .leading
        // Fixed, so that a message does not change the width of the window.
        grid.column(at: 1).width = Self.captionWidth
        // A little air where the subject changes, less where only the folder does, and a caption close to what it is about.
        for control in [paperMenu, recorders[.newNote]!, agentMenu, folder] { grid.cell(for: control)?.row?.topPadding = 14 }
        for buttons in [copiesButtons, syncButtons] { grid.cell(for: buttons)?.row?.topPadding = 6 }
        for caption in [shortcutMessage, agent, copiesMessage, copiesFolderMessage, syncMessage, syncHint] {
            grid.cell(for: caption)?.row?.topPadding = -2
        }
        for recorder in recorders.values {
            grid.cell(for: recorder)?.row?.rowAlignment = .none
            grid.cell(for: recorder)?.row?.yPlacement = .center
        }
        loginRow = grid.cell(for: login)?.row
        syncRows = (grid.cell(for: syncMessage)?.row, grid.cell(for: syncHint)?.row)

        for popUp in [paperMenu, layerMenu, sizeMenu, designMenu] {
            popUp.widthAnchor.constraint(equalToConstant: 190).isActive = true
        }
        for recorder in recorders.values { recorder.widthAnchor.constraint(equalToConstant: 160).isActive = true }
        loginMessage.widthAnchor.constraint(equalToConstant: Self.captionWidth - 20).isActive = true
        for caption in [shortcutMessage, agentMessage, copiesMessage, copiesFolderMessage, syncMessage, syncHint] {
            caption.widthAnchor.constraint(equalToConstant: Self.captionWidth).isActive = true
        }

        let content = NSView()
        grid.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            grid.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -20),
            grid.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 36),
            grid.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -36),
        ])
        return content
    }
    private var loginRow: NSGridRow?
    private var syncRows: (message: NSGridRow?, hint: NSGridRow?)
    /// Wide enough for most captions on one line, in Vietnamese too.
    private static let captionWidth: CGFloat = 268

    private static func makeSmall(_ button: NSButton) {
        button.controlSize = .small
        button.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
    }

    /// Three of them have to fit beside the label, in Vietnamese too.
    private static func smallButtons(_ buttons: [NSButton]) -> NSStackView {
        for button in buttons {
            makeSmall(button)
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        let row = NSStackView(views: buttons)
        row.spacing = 6
        return row
    }

    private func connect(_ control: NSControl, _ action: Selector) {
        control.target = self
        control.action = action
    }

    private func makeRecorder(_ action: GlobalAction) -> ShortcutRecorder {
        let recorder = ShortcutRecorder(label: action.displayName)
        recorder.shortcut = preferences.shortcut(for: action)
        recorder.onChange = { [preferences] in preferences.setShortcut($0, for: action) }
        recorder.onRecording = { [hotKeys] in hotKeys.isSuspended = $0 }
        recorder.onMessage = { [weak self] in self?.showShortcutMessage($0) }
        recorder.problem = { [hotKeys, preferences] shortcut in
            if let title = NoteShortcuts.title(using: shortcut, preferences) {
                return String(format: L("%@ is already used for “%@”."), shortcut.glyphs, title)
            }
            return switch hotKeys.problem(with: shortcut, for: action) {
            case nil: nil
            case .usedBySystem: String(format: L("macOS already uses %@."), shortcut.glyphs)
            case .usedByOtherAction: String(format: L("%@ is already used by another shortcut here."), shortcut.glyphs)
            case .refused: String(format: L("%@ cannot be used. Another app may have it."), shortcut.glyphs)
            }
        }
        return recorder
    }

    private static func label(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.alignment = .right
        return label
    }

    static func caption(_ text: String) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        label.textColor = .secondaryLabelColor
        label.isSelectable = false
        return label
    }

    // MARK: State to controls

    private func refresh() {
        dockBox.state = preferences.showsDockIcon ? .on : .off
        paperMenu.selectItem(at: Paper.allCases.firstIndex(of: preferences.newNotePaper)!)
        layerMenu.selectItem(at: Layer.allCases.firstIndex(of: preferences.newNoteLayer)!)
        designMenu.selectItem(at: TextDesign.allCases.firstIndex(of: preferences.textDesign)!)
        // A size between two of the list came from somewhere else.
        sizeMenu.selectItem(at: Self.sizes.lastIndex { CGFloat($0) <= preferences.newNoteFontSize } ?? 0)
        plainPasteBox.state = preferences.pastesPlain ? .on : .off
        for (action, recorder) in recorders { recorder.shortcut = preferences.shortcut(for: action) }
        agentMenu.selectItem(at: AgentAccess.allCases.firstIndex(of: preferences.agentAccess)!)
        showAgentMessage(nil)
        showShortcutMessage(nil)
        refreshLoginItem()
        refreshSync()
        refreshCopies()
    }

    private func refreshCopies() {
        copiesOffButton.isEnabled = copies?.folder != nil
        copiesFolderMessage.stringValue = copies?.folderSummary ?? L("Off")
        showCopies(copyDays)
        guard let copies else { return }
        readingCopies?.cancel()
        readingCopies = Task { [weak self] in
            let days = await copies.copies.daysBeside()
            if !Task.isCancelled { self?.showCopies(days) }
        }
    }
    /// As far as they are known.
    private var copyDays: [DailyCopies.Day] = []
    private func showCopies(_ days: [DailyCopies.Day]) {
        copyDays = days
        copiesShowButton.isEnabled = !days.isEmpty
        copiesMessage.stringValue = copies?.summary(last: days.first) ?? L("Off")
        fit()
    }

    private func refreshSync() {
        let isOn = sync?.folder != nil
        syncShowButton.isEnabled = isOn
        syncOffButton.isEnabled = isOn
        let summary = sync?.summary ?? L("Off")
        syncMessage.stringValue = sync?.folder.map { "\($0.lastPathComponent): \(summary)" } ?? summary
        showSyncMessage(isOn || sync?.problem != nil)
        fit()
    }

    /// How sync is doing, or what the folder is for. Never both: that it is off can be seen from the buttons.
    func showSyncMessage(_ shown: Bool) {
        syncRows.message?.isHidden = !shown
        syncRows.hint?.isHidden = shown
    }

    private func showAgentMessage(_ message: String?) {
        let access = preferences.agentAccess
        agentMessage.stringValue = message ?? agentProblem() ?? access.explanation
        agentSetup.isHidden = access == .off
        fit()
    }

    private func refreshLoginItem() {
        let status = loginItem.status()
        loginBox.state = status == .enabled || status == .requiresApproval ? .on : .off
        showLoginMessage(status == .requiresApproval ? L("Allow it in System Settings to finish this.") : nil,
                         offersSettings: true)
    }

    private func showLoginMessage(_ message: String?, offersSettings: Bool) {
        loginMessage.stringValue = message ?? ""
        loginButton.isHidden = !offersSettings
        loginRow?.isHidden = message == nil
        fit()
    }

    private func showShortcutMessage(_ message: String?) {
        shortcutMessage.stringValue = message ?? L("These work in every app.")
        if let message, let window {
            NSAccessibility.post(element: window, notification: .announcementRequested, userInfo: [
                .announcement: message, .priority: NSAccessibilityPriorityLevel.high.rawValue,
            ])
        }
        fit()
    }

    /// Keeps the title bar where it is while the form grows or shrinks.
    func fit() {
        guard let window, let content = window.contentView else { return }
        content.layoutSubtreeIfNeeded()
        var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: content.fittingSize))
        frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        // A message at the bottom must not grow under the Dock.
        if window.isVisible, let screen = window.screen?.visibleFrame, frame.minY < screen.minY, window.frame.minY >= screen.minY {
            frame.origin.y = min(screen.minY, screen.maxY - frame.height)
        }
        if frame != window.frame { window.setFrame(frame, display: true) }
    }

    // MARK: Controls to state

    @objc private func changeLogin() {
        do {
            try loginItem.setEnabled(loginBox.state == .on)
            refreshLoginItem()
        } catch {
            refreshLoginItem()
            // Turning it on while approval is missing throws too; that message is already there and says what to do.
            if loginItem.status() != .requiresApproval { showLoginMessage(error.localizedDescription, offersSettings: false) }
        }
    }
    @objc private func openLoginItems() { SMAppService.openSystemSettingsLoginItems() }
    @objc private func changeDock() { preferences.showsDockIcon = dockBox.state == .on }
    @objc private func changePaper() { preferences.newNotePaper = Paper.allCases[paperMenu.indexOfSelectedItem] }
    @objc private func changeLayer() { preferences.newNoteLayer = Layer.allCases[layerMenu.indexOfSelectedItem] }
    @objc private func changeSize() { preferences.newNoteFontSize = CGFloat(Self.sizes[sizeMenu.indexOfSelectedItem]) }
    @objc private func changeDesign() { preferences.textDesign = TextDesign.allCases[designMenu.indexOfSelectedItem] }
    @objc private func bringBackNotes() { NSApp.sendAction(#selector(AppActions.bringBackNotes), to: nil, from: self) }
    @objc private func showCopiesFolder() {
        if let root = copies?.copies.root { NSWorkspace.shared.activateFileViewerSelecting([root]) }
    }
    @objc private func chooseCopiesFolder() {
        guard let window, let copies else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = copies.folder
        panel.prompt = L("Choose")
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let folder = panel.url else { return }
            Task { await copies.choose(folder) }
        }
    }
    @objc private func turnCopiesFolderOff() { Task { [copies] in await copies?.choose(nil) } }
    @objc private func chooseSyncFolder() {
        guard let window, let sync else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = sync.folder
        panel.prompt = L("Choose")
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let folder = panel.url else { return }
            Task { await sync.choose(folder) }
        }
    }
    @objc private func showSyncFolder() {
        if let folder = sync?.folder { NSWorkspace.shared.activateFileViewerSelecting([folder.appendingPathComponent(SyncEngine.folderName)]) }
    }
    @objc private func turnSyncOff() { Task { [sync] in await sync?.turnOff() } }
    @objc private func changeAgentAccess() {
        preferences.agentAccess = AgentAccess.allCases[agentMenu.indexOfSelectedItem]
        showAgentMessage(nil)
    }
    @objc private func copyAgentSetup() {
        // The first item is the title of the button.
        let setup = AgentSetup.allCases[agentSetup.indexOfSelectedItem - 1]
        pasteboard.clearContents()
        pasteboard.setString(setup.text(), forType: .string)
        showAgentMessage(setup.hint)
    }
    @objc func showNoteShortcuts() {
        // Made again each time: the keyboard layout may have changed.
        let sheet = NoteShortcutsSheet(preferences: preferences, hotKeys: hotKeys)
        noteShortcuts = sheet
        window?.beginSheet(sheet) { [weak self] _ in self?.noteShortcuts = nil }
    }
    @objc private func changePlainPaste() { preferences.pastesPlain = plainPasteBox.state == .on }
    @objc private func showFolder() { NSWorkspace.shared.activateFileViewerSelecting([home]) }
}

extension GlobalAction {
    var displayName: String {
        switch self {
        case .newNote: L("New Note")
        case .peek: L("Peek")
        case .library: L("Library")
        }
    }
}

extension TextDesign {
    var displayName: String {
        switch self {
        case .system: L("System")
        case .rounded: L("Rounded")
        case .serif: L("Serif")
        case .monospaced: L("Monospaced")
        }
    }
}
