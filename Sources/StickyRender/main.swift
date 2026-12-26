import AppKit
import CoreImage
import StickyApp
import StickyCore

// Draws sample notes to PNG files at 2x, into the folder given as argument. See scripts/render.sh.
guard CommandLine.arguments.count == 2 else {
    print("usage: StickyRender <folder>")
    exit(2)
}
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
// Never in the Dock, never active, no window.
NSApplication.shared.setActivationPolicy(.prohibited)

MainActor.assumeIsolated {
    let scene = Scene(folder: folder)
    for paper in Paper.allCases {
        for dark in [false, true] {
            scene.save("\(paper.rawValue)-\(dark ? "dark" : "light")", size: CGSize(width: 340, height: 320), dark: dark) {
                $0.draw(.paper(paper), at: CGPoint(x: 40, y: 36))
            }
        }
    }
    for dark in [false, true] {
        scene.save("states-\(dark ? "dark" : "light")", size: CGSize(width: 1244, height: 330), dark: dark) { scene in
            var hovered = Sample.paper(.sky)
            hovered.layer = .floating
            scene.draw(hovered, at: CGPoint(x: 40, y: 36), showsControls: true)
            for (index, paper) in [Paper.pink, .mint, .graphite].enumerated() {
                var collapsed = Sample.paper(paper)
                collapsed.isCollapsed = true
                scene.draw(collapsed, at: CGPoint(x: 340, y: 36 + CGFloat(index) * 44), showsControls: index == 1)
            }
            var narrow = Sample(paper: .sand, text: "Short note, small window")
            narrow.size = CGSize(width: 160, height: 90)
            scene.draw(narrow, at: CGPoint(x: 340, y: 176), showsControls: true)
            var glass = Sample.paper(.yellow)
            glass.isTranslucent = true
            scene.draw(glass, at: CGPoint(x: 650, y: 36))
            scene.draw(glass, at: CGPoint(x: 934, y: 36), showsControls: true)
        }
        scene.save("type-\(dark ? "dark" : "light")", size: CGSize(width: 1200, height: 380), dark: dark) { scene in
            for (index, design) in ["rounded", "serif", "monospaced"].enumerated() {
                var sample = Sample.paper([.mint, .peach, .lilac][index])
                sample.design = design
                scene.draw(sample, at: CGPoint(x: 40 + CGFloat(index) * 284, y: 36))
            }
            var large = Sample(paper: .graphite, text: "- [x] Ở nhà\n- [ ] Đi chợ 🥬\n  - [ ] rau muống\n- ề ộ ự ỹ Ễ")
            large.fontSize = 24
            scene.draw(large, at: CGPoint(x: 892, y: 36))
        }
    }
    for dark in [false, true] {
        scene.save("tables-\(dark ? "dark" : "light")", size: CGSize(width: 1180, height: 330), dark: dark, Sample.tables)
    }
    for dark in [false, true] {
        scene.save("patterns-\(dark ? "dark" : "light")", size: CGSize(width: 1180, height: 330), dark: dark, Sample.patterns)
    }
    Reminders.draw(in: scene)
    Backgrounds.draw(in: scene)
    Windows.draw(in: scene)
    for inEnglish in [false, true] {
        scene.save(inEnglish ? "hero-en" : "hero", size: CGSize(width: 1120, height: 660), dark: false) { Hero.draw($0, inEnglish: inEnglish) }
    }
}
