import AppKit
import StickyCore

/// Another app, by its bundle id, as a person knows it.
@MainActor
struct OtherApp {
    let id: String
    private var url: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) }
    /// The id where the app is not installed any more.
    var name: String {
        guard let url else { return id }
        let name = FileManager.default.displayName(atPath: url.path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }
    func icon(_ side: CGFloat = 16) -> NSImage? {
        guard let icon = url.map({ NSWorkspace.shared.icon(forFile: $0.path) })?.copy() as? NSImage else {
            return NSImage(systemSymbolName: "app.dashed", accessibilityDescription: nil)
        }
        icon.size = NSSize(width: side, height: side)
        return icon
    }

    /// Apps with windows that run now, the one the user is in first. Without this one.
    static func running(front: String?) -> [OtherApp] {
        let own = ProcessInfo.processInfo.processIdentifier
        var seen: Set<String> = []
        let ids = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.processIdentifier != own && $0.bundleIdentifier != Bundle.main.bundleIdentifier }
            .sorted { ($0.localizedName ?? "").localizedStandardCompare($1.localizedName ?? "") == .orderedAscending }
            .compactMap(\.bundleIdentifier).filter { seen.insert($0).inserted }
        return (ids.filter { $0 == front } + ids.filter { $0 != front }).map(OtherApp.init)
    }
}

/// "Show Only With": the app beside which a note is on the screen (F-38). Filled when it opens, because apps come and go.
final class AppMenu: NSMenu, NSMenuDelegate {
    private let source: () -> NoteWindow?

    /// `source` says which note, each time the menu opens.
    init(_ source: @escaping () -> NoteWindow?) {
        self.source = source
        super.init(title: L("Show Only With"))
        delegate = self
    }
    @available(*, unavailable) required init(coder: NSCoder) { fatalError() }

    func menuNeedsUpdate(_ menu: NSMenu) {
        removeAllItems()
        guard let window = source(), let note = window.note else { return }
        add(L("Always Show"), #selector(NoteWindow.chooseApp), target: window).state = note.app == nil ? .on : .off
        addItem(.separator())
        var apps = OtherApp.running(front: window.controller?.frontApp)
        if let app = note.app, !apps.contains(where: { $0.id == app }) { apps.insert(OtherApp(id: app), at: 0) }
        for app in apps {
            let item = add(app.name, #selector(NoteWindow.chooseApp), target: window)
            item.representedObject = app.id
            item.image = app.icon()
            item.state = app.id == note.app ? .on : .off
        }
    }

    /// It has no shortcuts; AppKit need not fill it to look for one.
    func menuHasKeyEquivalent(
        _ menu: NSMenu, for event: NSEvent, target: AutoreleasingUnsafeMutablePointer<AnyObject?>,
        action: UnsafeMutablePointer<Selector?>
    ) -> Bool { false }
}

extension NoteWindow {
    @objc func chooseApp(_ sender: NSMenuItem) {
        let app = sender.representedObject as? String
        store.update(id) {
            $0.app = app
            // On the desktop it would lie under the windows of the very app it belongs to.
            if app != nil, $0.layer == .desktop { $0.layer = .floating }
        }
    }

    @objc func showAppMenu(_ sender: NSView) {
        let menu = AppMenu { [weak self] in self }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY + 4), in: sender)
    }
}
