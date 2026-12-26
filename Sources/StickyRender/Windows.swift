import AppKit
import StickyApp
import StickyCore

/// The strip a deleted note leaves (F-50), and Settings, in both languages.
@MainActor
enum Windows {
    static func draw(in scene: Scene) {
        for dark in [false, true] {
            let look = dark ? "dark" : "light"
            scene.save("deleted-" + look, size: CGSize(width: 1180, height: 420), dark: dark, strips)
            for (language, strings) in [("en", nil), ("vi", Reminders.vietnamese)] {
                for (name, state) in [("settings", Pictures.SettingsState.usual), ("settings-troubled", .troubled)] {
                    guard let picture = Pictures.settings(state, dark: dark, strings: strings) else { continue }
                    print("\(name)-\(language): \(Int(picture.size.width)) x \(Int(picture.size.height)) points")
                    scene.save("\(name)-\(language)-\(look)", size: CGSize(width: picture.size.width + 80, height: picture.size.height + 80), dark: dark) {
                        $0.draw(picture, at: CGPoint(x: 40, y: 30), isActive: true)
                    }
                }
            }
        }
    }

    /// Left the note, and beside it what is there after it was deleted.
    private static func strips(_ scene: Scene) {
        func strip(_ paper: Paper, over note: CGRect, _ strings: URL?) {
            guard let picture = Pictures.deletedStrip(paper, width: note.width, dark: scene.isDark, strings: strings) else { return }
            scene.draw(picture, at: CGPoint(x: note.midX - picture.size.width / 2, y: note.minY))
        }
        scene.draw(Sample.paper(.yellow), at: CGPoint(x: 40, y: 36), showsControls: true)
        strip(.yellow, over: CGRect(x: 324, y: 36, width: 260, height: 240), nil)
        strip(.mint, over: CGRect(x: 324, y: 96, width: 260, height: 240), Reminders.vietnamese)
        // Collapsed notes stand between them: the strip must not be taken for one.
        var collapsed = Sample.paper(.pink)
        collapsed.isCollapsed = true
        scene.draw(collapsed, at: CGPoint(x: 324, y: 156))
        strip(.pink, over: CGRect(x: 324, y: 200, width: 260, height: 28), Reminders.vietnamese)
        // The narrowest note.
        var narrow = Sample(paper: .sand, text: "Short note, small window")
        narrow.size = CGSize(width: 160, height: 90)
        scene.draw(narrow, at: CGPoint(x: 624, y: 36), showsControls: true)
        strip(.sand, over: CGRect(x: 624, y: 146, width: 160, height: 90), nil)
        strip(.sand, over: CGRect(x: 624, y: 200, width: 160, height: 90), Reminders.vietnamese)
        // Every paper, and a wide note.
        for (index, paper) in Paper.allCases.enumerated() {
            strip(paper, over: CGRect(x: 860, y: 36 + CGFloat(index) * 46, width: 260, height: 240), index % 2 == 0 ? nil : Reminders.vietnamese)
        }
        var wide = Sample.paper(.lilac)
        wide.size = CGSize(width: 520, height: 28)
        wide.isCollapsed = true
        scene.draw(wide, at: CGPoint(x: 40, y: 310))
        strip(.lilac, over: CGRect(x: 40, y: 354, width: 520, height: 28), nil)
    }
}
