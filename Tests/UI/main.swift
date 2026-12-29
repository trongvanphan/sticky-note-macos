// Drives the real app with real mouse and keyboard events, and checks what a user would see:
// windows (from the window server) and files (from the notes folder). Run by scripts/ui-test.sh.
//
// It takes over the pointer and keyboard for about two minutes. It works on a temporary notes folder, and it types only
// after checking that the app under test has a focused note. The process itself plays "the other app": it owns a large
// window that covers the middle of the screen, so that nothing of the user's is clicked.
import AppKit
import Carbon.HIToolbox

setvbuf(stdout, nil, _IOLBF, 0)
let arguments = CommandLine.arguments
guard arguments.count == 4 else { print("usage: ui-test <app binary> <empty folder> <picture folder>"); exit(2) }
let binary = URL(fileURLWithPath: arguments[1])
let home = URL(fileURLWithPath: arguments[2])
let pictures = URL(fileURLWithPath: arguments[3])
guard AXIsProcessTrusted(), CGPreflightScreenCaptureAccess() else {
    print("The terminal needs Accessibility and Screen Recording permission for this test."); exit(2)
}

// MARK: - The other app

let app = NSApplication.shared
app.setActivationPolicy(.regular)
app.finishLaunching()
let screen = NSScreen.screens[0]
let cover = NSWindow(contentRect: screen.visibleFrame.insetBy(dx: 60, dy: 40), styleMask: [.titled, .closable],
                     backing: .buffered, defer: false)
cover.title = "Other app"
cover.backgroundColor = .windowBackgroundColor
let field = NSTextView(frame: NSRect(x: 20, y: 20, width: 300, height: 40))
cover.contentView?.addSubview(field)

func spin(_ seconds: Double) {
    let end = Date().addingTimeInterval(seconds)
    while Date() < end {
        if let event = app.nextEvent(matching: .any, until: min(end, Date().addingTimeInterval(0.02)), inMode: .default, dequeue: true) {
            app.sendEvent(event)
        }
    }
}

/// Waits until the condition holds, for at most `seconds`.
func wait(_ seconds: Double = 3, until condition: () -> Bool) -> Bool {
    let end = Date().addingTimeInterval(seconds)
    while Date() < end { if condition() { return true }; spin(0.03) }
    return condition()
}

func activateOtherApp() {
    cover.makeKeyAndOrderFront(nil)
    app.activate(ignoringOtherApps: true)
    cover.makeFirstResponder(field)
    _ = wait { NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid() }
}

// MARK: - Results

var failures = 0
func check(_ name: String, _ passed: Bool, _ detail: @autoclosure () -> String = "") {
    print((passed ? "ok    " : "FAIL  ") + name + (passed ? "" : "  " + detail()))
    if !passed { failures += 1 }
}

// MARK: - Input

let source = CGEventSource(stateID: .hidSystemState)
func key(_ code: Int, _ flags: CGEventFlags = []) {
    for down in [true, false] {
        let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(code), keyDown: down)!
        event.flags = flags
        event.post(tap: .cghidEventTap)
        spin(0.015)
    }
    spin(0.03)
}

/// Types into the focused note. Stops the test rather than typing into something else.
func type(_ text: String) {
    guard focusedElementIsInNote() else { check("focus is in the note before typing", false, text); finish() }
    post(text)
}
func post(_ text: String) {
    for character in text {
        if character == "\n" { key(kVK_Return); continue }
        if character == "\t" { key(kVK_Tab); continue }
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: character == " " ? CGKeyCode(kVK_Space) : 0, keyDown: down)!
            event.flags = []
            let units = Array(String(character).utf16)
            event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            event.post(tap: .cghidEventTap)
        }
        spin(0.012)
    }
    spin(0.05)
}

/// Presses the keys of a US keyboard, so that an input method composes as for a person.
func press(_ text: String, delay: Double = 0.02) {
    let codes: [Character: Int] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15,
        "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "9": 25, "7": 26, "-": 27, "8": 28, "0": 29, "]": 30,
        "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "l": 37, "j": 38, "k": 40, ",": 43, "n": 45, "m": 46, ".": 47, " ": 49, "\n": 36]
    guard focusedElementIsInNote() else { check("focus is in the note before typing", false, text); finish() }
    for character in text {
        for down in [true, false] {
            guard let code = codes[character] else { fatalError("no key for \(character)") }
            let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(code), keyDown: down)!
            event.flags = []
            event.post(tap: .cghidEventTap)
        }
        spin(delay)
    }
    spin(0.1)
}

/// Runs `body` with an input method the user has enabled, and puts the user's own back. False when it is not enabled.
func withInputMethod(_ id: String, _ body: () -> Void) -> Bool {
    let mine = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
    let filter = [kTISPropertyInputSourceID as String: id] as CFDictionary
    guard let found = (TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource])?.first else { return false }
    TISSelectInputSource(found); spin(0.4)
    body()
    TISSelectInputSource(mine); spin(0.2)
    return true
}

/// Points are in window server coordinates: origin top left.
func mouse(_ type: CGEventType, _ point: CGPoint, clicks: Int64 = 1) {
    let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left)!
    event.setIntegerValueField(.mouseEventClickState, value: clicks)
    event.flags = [] // Else it carries the Command key of an earlier shortcut.
    event.post(tap: .cghidEventTap)
    spin(0.02)
}
func click(_ point: CGPoint, count: Int = 1) {
    mouse(.mouseMoved, point); spin(0.05)
    for n in 1...count { mouse(.leftMouseDown, point, clicks: Int64(n)); mouse(.leftMouseUp, point, clicks: Int64(n)) }
    spin(0.1)
}
func drag(from: CGPoint, to: CGPoint) {
    mouse(.mouseMoved, from); spin(0.05)
    mouse(.leftMouseDown, from)
    for step in 1...12 {
        let t = CGFloat(step) / 12
        mouse(.leftMouseDragged, CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t))
    }
    mouse(.leftMouseUp, to); spin(0.1)
}

// MARK: - What is on screen and on disk

var child = Process()
var output = Pipe()
func launch() {
    child = Process()
    child.executableURL = binary
    child.environment = ProcessInfo.processInfo.environment.merging(["STICKY_NOTE_HOME": home.path]) { $1 }
    child.arguments = ["-AppleLanguages", "(en)", "-newNoteLayer", "desktop", "-showsDockIcon", "NO", "-agentAccess", "full"]
    // Not the usual shortcuts: an installed copy that runs would answer them too, in the user's own notes.
    for (action, code) in [("newNote", kVK_ANSI_N), ("peek", kVK_ANSI_S), ("library", kVK_ANSI_L)] {
        let json = Data(#"{"keyCode":\#(code),"modifiers":\#(controlKey | optionKey | shiftKey)}"#.utf8)
        child.arguments! += ["-shortcut." + action, "<" + json.map { String(format: "%02x", $0) }.joined() + ">"]
    }
    try! child.run()
}
func quit() {
    kill(child.processIdentifier, SIGTERM)
    _ = wait(5) { !child.isRunning }
}

struct Window { let number: Int; let layer: Int; let frame: CGRect }
/// The note windows of the app under test, front to back.
func windows() -> [Window] {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as! [[String: Any]]
    return list.compactMap { info in
        guard info[kCGWindowOwnerPID as String] as? Int32 == child.processIdentifier,
              let bounds = info[kCGWindowBounds as String] as? NSDictionary,
              let frame = CGRect(dictionaryRepresentation: bounds), frame.width >= 100, frame.height >= 20
        else { return nil }
        let layer = info[kCGWindowLayer as String] as! Int
        guard layer < 20 else { return nil } // Menu bar item and menus.
        return Window(number: info[kCGWindowNumber as String] as! Int, layer: layer, frame: frame)
    }
}
func window(_ number: Int) -> Window? { windows().first { $0.number == number } }

/// An attribute of the element of the app under test that has the keyboard.
func focused(_ attribute: String) -> String? {
    var focused: CFTypeRef?
    let element = AXUIElementCreateApplication(child.processIdentifier)
    AXUIElementCopyAttributeValue(element, kAXFocusedUIElementAttribute as CFString, &focused)
    guard let focused else { return nil }
    var value: CFTypeRef?
    AXUIElementCopyAttributeValue(focused as! AXUIElement, attribute as CFString, &value)
    return value as? String
}
func focusedElementIsInNote() -> Bool { focused(kAXRoleAttribute) == kAXTextAreaRole }

/// Whether the window of this process is somewhere in front of the note: both are on the normal level.
func isCovered(_ number: Int) -> Bool {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as! [[String: Any]]
    let order = list.compactMap { $0[kCGWindowNumber as String] as? Int }
    guard let mine = order.firstIndex(of: cover.windowNumber), let note = order.firstIndex(of: number) else { return false }
    return mine < note
}

func bodies() -> [String] {
    let folder = home.appendingPathComponent("notes")
    let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    return files.filter { $0.pathExtension == "md" }.compactMap { try? String(contentsOf: $0, encoding: .utf8) }
}
/// State of the note whose body contains `text`.
func state(_ text: String) -> [String: Any]? {
    let folder = home.appendingPathComponent("notes")
    let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    guard let body = files.first(where: {
        $0.pathExtension == "md" && ((try? String(contentsOf: $0, encoding: .utf8)) ?? "").contains(text)
    }), let data = try? Data(contentsOf: body.deletingPathExtension().appendingPathExtension("json")) else { return nil }
    return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
}

func picture(_ name: String) {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    task.arguments = ["-x", "-D", "1", pictures.appendingPathComponent(name + ".png").path]
    try? task.run(); task.waitUntilExit()
}

func finish() -> Never {
    if child.isRunning { quit() }
    if child.isRunning { kill(child.processIdentifier, SIGKILL) }
    print(failures == 0 ? "UI test passed" : "UI test: \(failures) failed")
    exit(failures == 0 ? 0 : 1)
}

// MARK: - The test

let desktopLayer = Int(CGWindowLevelForKey(.desktopIconWindow)) + 1
let floatingLayer = Int(CGWindowLevelForKey(.floatingWindow))
let hyper: CGEventFlags = [.maskControl, .maskAlternate, .maskShift]

activateOtherApp()
launch()
check("first launch shows the welcome note", wait(6) { windows().count == 1 }, "\(windows())")
spin(1)
check("a resting note is on the desktop layer", windows().first?.layer == desktopLayer, "\(windows())")
check("the welcome note is saved", wait { bodies().count == 1 })

// F-01, F-14: global shortcut, focus, front app unchanged.
let before = Set(windows().map(\.number))
key(kVK_ANSI_N, hyper)
check("the shortcut opens a note", wait { windows().count == before.count + 1 }, "\(windows())")
guard let made = windows().first(where: { !before.contains($0.number) }) else { finish() }
check("the new note is lifted", wait { window(made.number)?.layer == floatingLayer }, "\(String(describing: window(made.number)))")
check("the note has the keyboard", wait { focusedElementIsInNote() })
check("the front app is still the other app", NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid())

// F-09, F-10, N-10: typing, lists, styles, on disk within a second.
type("Mua đồ ăn tối\n[] gạo\ntrứng 🥚\n")
type("\tvịt\n")
key(kVK_Return); key(kVK_Return)
key(kVK_ANSI_B, .maskCommand); type("quan trọng"); key(kVK_ANSI_B, .maskCommand)
type(" xong")
let expected = "Mua đồ ăn tối\n- [ ] gạo\n- [ ] trứng 🥚\n  - [ ] vịt\n**quan trọng** xong"
spin(1)
check("text, checklist, level and bold are on disk after one second",
      bodies().contains { $0.trimmingCharacters(in: .newlines) == expected }, "\(bodies())")
picture("1-typing")

// Undo reaches the file.
key(kVK_ANSI_Z, .maskCommand); spin(1)
check("undo changes the file", !bodies().contains { $0.contains("xong") }, "\(bodies())")
key(kVK_ANSI_Z, [.maskCommand, .maskShift]); spin(1)
check("redo brings it back", bodies().contains { $0.contains("xong") }, "\(bodies())")

// F-10: click the first checkbox. Second line of text: below header and first line.
var frame = window(made.number)!.frame
var ticked = false
for y in stride(from: frame.minY + 44, to: frame.minY + 90, by: 7) where !ticked {
    click(CGPoint(x: frame.minX + 22, y: y))
    ticked = wait(0.8) { bodies().contains { $0.contains("- [x] gạo") } }
}
check("clicking a checkbox ticks it", ticked, "\(bodies())")
picture("2-ticked")

// F-02: focus leaves, the note goes back under the other window.
click(CGPoint(x: cover.frame.minX + 200, y: screen.frame.height - cover.frame.maxY + 14))
check("the note returns to the desktop", wait { window(made.number)?.layer == desktopLayer }, "\(String(describing: window(made.number)))")
check("the other app has the keyboard", wait { cover.isKeyWindow })

// Peek.
key(kVK_ANSI_S, hyper)
check("Peek lifts every note", wait { windows().count == 2 && windows().allSatisfy { $0.layer >= floatingLayer } }, "\(windows())")
spin(0.3); picture("3-peek")
key(kVK_ANSI_S, hyper)
check("Peek again puts them back", wait { windows().allSatisfy { $0.layer == desktopLayer } }, "\(windows())")

// F-02, ADR 0003: a note on the normal layer is a window among windows, also after Peek and after writing in it.
let resting = Set(windows().map(\.number))
key(kVK_ANSI_N, hyper)
_ = wait { windows().count == resting.count + 1 && focusedElementIsInNote() }
if let normal = windows().first(where: { !resting.contains($0.number) })?.number {
    type("lớp thường")
    key(kVK_ANSI_2, [.maskCommand, .maskAlternate])
    check("a normal note in use is in front, on the normal level", wait { window(normal)?.layer == 0 && !isCovered(normal) },
          "\(String(describing: window(normal)))")
    let corner = CGPoint(x: cover.frame.minX + 200, y: screen.frame.height - cover.frame.maxY + 14)
    click(corner)
    check("the other app covers it when focus leaves", wait { isCovered(normal) })
    check("the other app has the keyboard again", wait { cover.isKeyWindow })
    key(kVK_ANSI_S, hyper)
    check("Peek lifts the normal note", wait { (window(normal)?.layer ?? 0) >= floatingLayer && !isCovered(normal) })
    spin(0.3)
    key(kVK_ANSI_S, hyper)
    check("after Peek it is covered again", wait { window(normal)?.layer == 0 && isCovered(normal) })
    spin(0.5)
    check("and it stays covered", isCovered(normal))
    // Remove it again: the rest of the test counts notes.
    key(kVK_ANSI_S, hyper); spin(0.3)
    if let frame = window(normal)?.frame {
        click(CGPoint(x: frame.midX, y: frame.maxY - 20))
        if focusedElementIsInNote() { key(kVK_ANSI_A, .maskCommand); key(kVK_Delete); key(kVK_ANSI_W, .maskCommand) }
    }
    check("the normal note is gone", wait { window(normal) == nil })
    key(kVK_ANSI_S, hyper); spin(0.3)
    activateOtherApp()
} else {
    check("the shortcut opens a note for the normal layer", false, "\(windows())")
}

// F-03: the rest works on the desktop itself, so take the cover away.
key(kVK_ANSI_S, hyper); spin(0.3)
frame = window(made.number)!.frame
let grip = CGPoint(x: frame.midX, y: frame.minY + 12)
drag(from: grip, to: CGPoint(x: grip.x + 137, y: grip.y + 61))
var moved = window(made.number)!.frame
check("dragging the header moves the note", abs(moved.minX - frame.minX - 137) <= 9 && abs(moved.minY - frame.minY - 61) <= 9, "\(frame) \(moved)")
check("the new place is saved", wait {
    let saved = state("gạo")?["frame"] as? [String: Double]
    return saved.map { abs($0["x"]! - moved.minX) < 1 && abs($0["y"]! - (screen.frame.height - moved.maxY)) < 1 } ?? false
}, "\(String(describing: state("gạo"))) \(moved)")

drag(from: CGPoint(x: moved.maxX - 5, y: moved.maxY - 5), to: CGPoint(x: moved.maxX + 70, y: moved.maxY + 50))
let resized = window(made.number)!.frame
check("dragging the corner resizes", resized.width > moved.width + 40 && resized.height > moved.height + 25, "\(moved) \(resized)")

// F-05
click(CGPoint(x: resized.midX, y: resized.minY + 12), count: 2)
check("double-click collapses to the header", wait { window(made.number).map { $0.frame.height <= 40 && abs($0.frame.minY - resized.minY) < 2 } ?? false },
      "\(String(describing: window(made.number)))")
picture("4-collapsed")
spin(0.6)
click(CGPoint(x: resized.midX, y: resized.minY + 12), count: 2)
check("double-click expands again", wait { window(made.number).map { abs($0.frame.height - resized.height) < 2 } ?? false },
      "\(String(describing: window(made.number)))")
moved = window(made.number)!.frame

// F-06, F-02 by keyboard.
click(CGPoint(x: moved.midX, y: moved.maxY - 20))
key(kVK_ANSI_5, .maskCommand)
check("Command-5 chooses the sky paper", wait { state("gạo")?["paper"] as? String == "sky" }, "\(String(describing: state("gạo")))")
key(kVK_ANSI_3, [.maskCommand, .maskAlternate])
check("Command-Option-3 makes it floating", wait { state("gạo")?["layer"] as? String == "floating" })
key(kVK_ANSI_1, [.maskCommand, .maskAlternate])
picture("5-sky")

// N-13
let second = Process()
second.executableURL = binary
second.environment = child.environment
try! second.run()
check("a second copy quits by itself", wait(5) { !second.isRunning })
if second.isRunning { second.terminate() }

// N-10 the hard way: kill, start again.
type(" sống sót"); spin(1)
kill(child.processIdentifier, SIGKILL)
_ = wait { !child.isRunning }
launch()
check("after a crash both notes are back", wait(6) { windows().count == 2 }, "\(windows())")
check("the last words survived", bodies().contains { $0.contains("sống sót") }, "\(bodies())")
check("the note is where it was", wait { windows().contains { abs($0.frame.minX - moved.minX) < 2 && abs($0.frame.minY - moved.minY) < 2 && abs($0.frame.width - moved.width) < 2 } }, "\(moved) \(windows())")

// F-08: close keeps, closing an empty one removes.
activateOtherApp()
let saved = bodies().count
key(kVK_ANSI_N, hyper)
_ = wait { windows().count == 3 && focusedElementIsInNote() }
if focusedElementIsInNote() { key(kVK_ANSI_W, .maskCommand) }
check("closing an empty note removes it", wait { windows().count == 2 && bodies().count == saved }, "\(windows().count) \(bodies().count)")
key(kVK_ANSI_S, hyper); spin(0.3)
if let target = windows().first(where: { abs($0.frame.minX - moved.minX) < 2 }) {
    click(CGPoint(x: target.frame.midX, y: target.frame.maxY - 20))
    if focusedElementIsInNote() { key(kVK_ANSI_W, .maskCommand) }
}
check("closing a note keeps it", wait { windows().count == 1 && state("gạo")?["isOpen"] as? Bool == false }, "\(windows()) \(String(describing: state("gạo")))")

key(kVK_ANSI_S, hyper) // Peek ends here.
check("Peek ends after a note was closed in it", wait { windows().allSatisfy { $0.layer == desktopLayer } }, "\(windows())")

// F-20: OpenKey and EVKey let the key through, then send Backspace and the letters again, all at once.
func retype(_ steps: [(erase: Int, text: String)]) {
    for step in steps {
        for _ in 0..<step.erase {
            for down in [true, false] {
                let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Delete), keyDown: down)!
                event.flags = []
                event.post(tap: .cghidEventTap)
            }
        }
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down)!
            event.flags = []
            let units = Array(step.text.utf16)
            event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            event.post(tap: .cghidEventTap)
        }
        spin(0.02)
    }
}
activateOtherApp()
key(kVK_ANSI_N, hyper)
_ = wait { focusedElementIsInNote() }
spin(0.3)
if focusedElementIsInNote() {
    let word: [(Int, String)] = [(0, "t"), (0, "i"), (0, "e"), (1, "ê"), (0, "n"), (0, "g"), (3, "ếng"), (0, " ")]
    let short: [(Int, String)] = [(0, "a"), (1, "ă"), (0, "n"), (0, " ")]
    retype(word); key(kVK_Return)
    type("- "); retype(short); key(kVK_Return)
    retype(short); key(kVK_Return); key(kVK_Return)
    type("[] "); retype(short); retype(word)
    check("retyping input methods work in a line, a bullet and a checklist",
          wait { bodies().contains { $0 == "tiếng \n- ăn \n- ăn \n- [ ] ăn tiếng " } }, "\(bodies())")
    key(kVK_ANSI_W, .maskCommand)
}

// F-20: the input methods of macOS, in a plain line, a bullet and a checklist item.
for (id, keys) in [
    ("com.apple.inputmethod.VietnameseIM.VietnameseVNI", "tie61ng vie65t\n- d9u7o7ng2\nnga4\n\n[] a63n uo61ng\nnguye64n 2 "),
    ("com.apple.inputmethod.VietnameseIM.VietnameseTelex", "tieengs vieetj\n- dduwowngf\nngax\n\n[] aawrn uoongs\nnguyeenx 2 "),
] {
    activateOtherApp()
    let known = bodies()
    let ran = withInputMethod(id) {
        key(kVK_ANSI_N, hyper)
        _ = wait { focusedElementIsInNote() }
        spin(0.3) // The input method itself needs a moment after it was chosen.
        press(keys); spin(1)
        picture("7-" + id.components(separatedBy: ".").last!)
    }
    print("      " + id, ran ? bodies().filter { !known.contains($0) } : "not enabled, skipped")
    if ran, focusedElementIsInNote() { key(kVK_ANSI_W, .maskCommand) }
}

// F-15
activateOtherApp()
key(kVK_ANSI_L, hyper)
check("the shortcut opens the Library", wait { windows().contains { $0.frame.width > 400 } }, "\(windows())")
spin(0.6); picture("6-library")
check("the Library is in front of the other app", wait {
    NSWorkspace.shared.frontmostApplication?.processIdentifier == child.processIdentifier
})
key(kVK_ANSI_F, .maskCommand)
let searches = wait { focused(kAXRoleAttribute) == kAXTextFieldRole }
check("Command-F goes to its search field", searches, "\(String(describing: focused(kAXRoleAttribute)))")
if searches {
    post("sống")
    check("the search field takes what is typed", wait { focused(kAXValueAttribute) == "sống" }, "\(String(describing: focused(kAXValueAttribute)))")
    key(kVK_ANSI_W, .maskCommand)
    check("Command-W closes it", wait { !windows().contains { $0.frame.width > 400 } }, "\(windows())")
    check("the other app is in front again", wait { NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid() },
          "\(String(describing: NSWorkspace.shared.frontmostApplication?.localizedName))")
    check("the notes stay on the desktop", windows().contains { $0.layer == desktopLayer }, "\(windows())")
    key(kVK_ANSI_S, hyper)
    check("Peek still works", wait { !windows().isEmpty && windows().allSatisfy { $0.layer >= floatingLayer } }, "\(windows())")
    key(kVK_ANSI_S, hyper)
}

// F-13, F-17: the menu in the menu bar, and Settings.
func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    AXUIElementCopyAttributeValue(element, name as CFString, &value)
    return value
}
func children(_ element: AXUIElement) -> [AXUIElement] { attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
func centre(_ element: AXUIElement) -> CGPoint {
    var origin = CGPoint.zero, size = CGSize.zero
    if let value = attribute(element, kAXPositionAttribute) { AXValueGetValue(value as! AXValue, .cgPoint, &origin) }
    if let value = attribute(element, kAXSizeAttribute) { AXValueGetValue(value as! AXValue, .cgSize, &size) }
    return CGPoint(x: origin.x + size.width / 2, y: origin.y + size.height / 2)
}
func front() -> pid_t? { NSWorkspace.shared.frontmostApplication?.processIdentifier }
activateOtherApp()
let tested = AXUIElementCreateApplication(child.processIdentifier)
func useSettings() {
    let opened = wait { front() == child.processIdentifier && windows().contains { $0.layer == 0 && $0.frame.width > 300 } }
    check("Settings opens in front", opened, "\(windows())")
    spin(0.4); picture("12-settings")
    if opened {
        // F-46. Pressed through accessibility, because the list has to be scrolled to reach some of them.
        func press(_ name: String) -> AXUIElement? {
            guard let button = element(kAXButtonRole, name) else { return nil }
            AXUIElementPerformAction(button, kAXPressAction as CFString); spin(0.4)
            return button
        }
        func record(_ name: String, _ code: Int, _ flags: CGEventFlags) -> String? {
            guard let field = press(name) else { return nil }
            key(code, flags); spin(0.3)
            return attribute(field, kAXValueAttribute) as? String
        }
        if press("Note Shortcuts…") != nil, wait(until: { element(kAXButtonRole, "Strikethrough") != nil }) {
            check("a note command takes new keys", record("Strikethrough", kVK_ANSI_1, [.maskCommand, .maskShift]) == "⇧⌘1")
            check("also with Control alone", record("Highlight", kVK_ANSI_J, .maskControl) == "⌃J")
            check("and keys that edit text elsewhere", record("Remove Picture", kVK_ANSI_K, .maskControl) == "⌃K")
            check("keys in use are refused", record("Underline", kVK_ANSI_B, .maskCommand) == "Type Shortcut")
            key(kVK_Escape); spin(0.3); picture("12-note-shortcuts")
            _ = press("Done")
            check("Done closes the list", wait { element(kAXButtonRole, "Strikethrough") == nil })
        } else { check("Settings offers the note shortcuts", false) }
        key(kVK_ANSI_W, .maskCommand)
        check("Command-W closes Settings", wait { !windows().contains { $0.layer == 0 } }, "\(windows())")
        check("the other app is in front after Settings", wait { front() == getpid() })
    }
}
if let bar = attribute(tested, kAXExtrasMenuBarAttribute), let status = children(bar as! AXUIElement).first {
    click(centre(status)); spin(0.4)
    let items = children(status).first.map(children) ?? []
    let titles = items.compactMap { attribute($0, kAXTitleAttribute) as? String }
    check("the menu bar offers the commands", ["New Note", "Peek", "Library", "Settings…", "More", "Quit Sticky Note"].allSatisfy(titles.contains), "\(titles)")
    picture("11-menu")
    if let settings = items.first(where: { attribute($0, kAXTitleAttribute) as? String == "Settings…" }) {
        click(centre(settings))
        useSettings()
    } else { key(kVK_Escape) }
} else {
    check("the app is in the menu bar", false)
    // Settings from the Library instead, which closes before anything is checked.
    key(kVK_ANSI_L, hyper)
    _ = wait { front() == child.processIdentifier }
    key(kVK_ANSI_Comma, .maskCommand); spin(0.4)
    for window in attribute(tested, kAXWindowsAttribute) as? [AXUIElement] ?? [] where (attribute(window, kAXTitleAttribute) as? String)?.hasPrefix("Library") == true {
        if let close = attribute(window, kAXCloseButtonAttribute) { AXUIElementPerformAction(close as! AXUIElement, kAXPressAction as CFString) }
    }
    useSettings()
}

// MARK: - Pictures, locked notes and the order of the Library

/// The first element with this role and name in the windows of the app under test, as VoiceOver would find it.
func element(_ role: String, _ name: String) -> AXUIElement? {
    elements { attribute($0, kAXRoleAttribute) as? String == role && names($0).contains(name) }.first
}
func names(_ element: AXUIElement) -> [String] {
    [kAXTitleAttribute, kAXDescriptionAttribute, kAXHelpAttribute].compactMap { attribute(element, $0) as? String }
}
func elements(where matches: (AXUIElement) -> Bool) -> [AXUIElement] {
    var found: [AXUIElement] = []
    func visit(_ element: AXUIElement, _ depth: Int) {
        if matches(element) { found.append(element) }
        if depth < 14 { for child in children(element) { visit(child, depth + 1) } }
    }
    let tested = AXUIElementCreateApplication(child.processIdentifier)
    for window in attribute(tested, kAXWindowsAttribute) as? [AXUIElement] ?? [] { visit(window, 0) }
    return found
}
/// The item of an open menu below or beside `point`, and where it is.
func item(_ title: String, inMenuAt point: CGPoint, across: [CGFloat] = [30, -30], from top: CGFloat = 14) -> (element: AXUIElement, place: CGPoint)? {
    let tested = AXUIElementCreateApplication(child.processIdentifier)
    // A new note may open on another display than the main one, and its menu stays there.
    var display = CGMainDisplayID(), count: UInt32 = 0
    CGGetDisplaysWithPoint(point, 1, &display, &count)
    let bounds = CGDisplayBounds(display)
    for x in across.map({ point.x + $0 }) where x > bounds.minX && x < bounds.maxX {
        for y in stride(from: max(bounds.minY + 30, point.y + top), to: min(point.y + 560, bounds.maxY), by: 9) {
            var hit: AXUIElement?
            AXUIElementCopyElementAtPosition(tested, Float(x), Float(y), &hit)
            if let hit, attribute(hit, kAXRoleAttribute) as? String == kAXMenuItemRole, attribute(hit, kAXTitleAttribute) as? String == title {
                return (hit, CGPoint(x: x, y: y))
            }
        }
    }
    return nil
}
/// Clicks the item in the menu that is open below or beside `point`. Closes the menu when the item is not there.
func choose(_ title: String, inMenuAt point: CGPoint) -> Bool {
    // A click on a disabled item would leave the menu open.
    guard let found = item(title, inMenuAt: point), attribute(found.element, kAXEnabledAttribute) as? Bool == true else {
        key(kVK_Escape); return false
    }
    click(found.place); spin(0.3)
    return true
}
/// Brings a note that rests on the desktop above the other app, with Peek. Else a click would not reach it, and a check that
/// nothing happens to it would say nothing.
func reach(_ note: Int) {
    if (window(note)?.layer ?? 0) < floatingLayer { key(kVK_ANSI_S, hyper); spin(0.4) }
    check("the note is in reach", wait { (window(note)?.layer ?? 0) >= floatingLayer }, "\(windows())")
}
/// Clicks a button of the header of a note, which shows its buttons while the pointer is over it.
func header(_ name: String, of note: Int) -> CGPoint? {
    guard let frame = window(note)?.frame else { return nil }
    mouse(.mouseMoved, CGPoint(x: frame.midX, y: frame.minY + 14)); spin(0.4)
    let found = elements { attribute($0, kAXRoleAttribute) as? String == kAXButtonRole && names($0).contains(name) }
        .map(centre).first { frame.contains($0) }
    if let found { click(found); spin(0.3) }
    return found
}
func chooseFile(_ file: URL, for note: Int) -> Bool {
    let known = Set(windows().map(\.number))
    guard let button = header("Paper", of: note), choose("Choose Picture…", inMenuAt: button) else { return false }
    let opened = wait(6) { front() == child.processIdentifier && windows().contains { !known.contains($0.number) && $0.frame.width > 400 } }
    guard opened else { return false }
    spin(0.8)
    key(kVK_ANSI_G, [.maskCommand, .maskShift]); spin(0.8)
    post(file.path); spin(0.8)
    key(kVK_Return); spin(1)
    key(kVK_Return); spin(0.5)
    return true
}
/// Colours of the note as the window server shows it, at parts of its width and height.
func colours(_ note: Int, _ points: [CGPoint]) -> [NSColor] {
    let file = home.appendingPathComponent("window.png")
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    task.arguments = ["-x", "-o", "-l", "\(note)", file.path]
    try? task.run(); task.waitUntilExit()
    guard let data = try? Data(contentsOf: file), let bitmap = NSBitmapImageRep(data: data) else { return [] }
    return points.compactMap {
        bitmap.colorAt(x: Int($0.x * CGFloat(bitmap.pixelsWide)), y: Int($0.y * CGFloat(bitmap.pixelsHigh)))?.usingColorSpace(.sRGB)
    }
}
/// The test picture is red on the left and blue on the right.
func showsPicture(_ note: Int) -> Bool {
    let seen = colours(note, [CGPoint(x: 0.1, y: 0.85), CGPoint(x: 0.9, y: 0.85)])
    return seen.count == 2 && seen[0].redComponent - seen[1].redComponent > 0.1 && seen[1].blueComponent - seen[0].blueComponent > 0.1
}

let redAndBlue = home.appendingPathComponent("red-and-blue.png"), broken = home.appendingPathComponent("broken.png")
do {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 800, pixelsHigh: 600, bitsPerSample: 8, samplesPerPixel: 4,
                                  hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSColor.red.setFill(); NSRect(x: 0, y: 0, width: 400, height: 600).fill()
    NSColor.blue.setFill(); NSRect(x: 400, y: 0, width: 400, height: 600).fill()
    NSGraphicsContext.current = nil
    try! bitmap.representation(using: .png, properties: [:])!.write(to: redAndBlue)
    try! Data("not a picture".utf8).write(to: broken)
}

// F-28
activateOtherApp()
let others = Set(windows().map(\.number))
key(kVK_ANSI_N, hyper)
_ = wait { windows().count == others.count + 1 && focusedElementIsInNote() }
if let pictured = windows().first(where: { !others.contains($0.number) })?.number {
    type("ảnh nền\n[] một\nhai")
    let written = "ảnh nền\n- [ ] một\n- [ ] hai"
    func text() -> String? { bodies().first { $0.contains("ảnh nền") }?.trimmingCharacters(in: .newlines) }
    func stored(_ name: String) -> Any? { state("ảnh nền")?[name] }
    check("the note for the picture is saved", wait { text() == written }, "\(bodies())")
    check("a plain note shows no picture", !showsPicture(pictured))

    if chooseFile(broken, for: pictured) {
        spin(0.5); picture("14-no-picture")
        check("a file that is no picture is refused with a message", elements {
            (attribute($0, kAXValueAttribute) as? String) == "The picture could not be read"
        }.count == 1)
        key(kVK_Return); spin(0.5)
        check("and the note stays as it was", stored("picture") == nil)
    } else { check("Choose Picture… opens the file window", false, "\(windows())"); key(kVK_Escape) }

    reach(pictured)
    let asked = chooseFile(redAndBlue, for: pictured)
    check("a picture can be chosen", asked && wait(5) { stored("picture") is String }, "\(String(describing: state("ảnh nền")))")
    check("it is copied into the notes folder", (stored("picture") as? String).map {
        FileManager.default.fileExists(atPath: home.appendingPathComponent("attachments/" + $0).path)
    } ?? false)
    check("the note shows it", wait(4) { showsPicture(pictured) }, "\(colours(pictured, [CGPoint(x: 0.1, y: 0.85), CGPoint(x: 0.9, y: 0.85)]))")
    check("the other app is in front after the file window", wait { front() == getpid() })
    picture("15-picture")

    // F-29, with everything a hand could do to the note.
    var place = window(pictured)!.frame
    func focusNote() { click(CGPoint(x: place.midX, y: place.maxY - 20)) }
    reach(pictured)
    focusNote()
    check("the note has the keyboard before it is locked", wait { focusedElementIsInNote() })
    key(kVK_ANSI_L, [.maskCommand, .maskAlternate])
    check("Command-Option-L locks", wait { stored("isLocked") as? Bool == true }, "\(String(describing: state("ảnh nền")))")
    post("x"); key(kVK_Delete); key(kVK_ANSI_Z, .maskCommand); key(kVK_ANSI_V, .maskCommand); key(kVK_ANSI_B, .maskCommand)
    for y in stride(from: place.minY + 44, to: place.minY + 100, by: 9) { click(CGPoint(x: place.minX + 22, y: y)) }
    spin(1)
    check("keys, undo, paste and checkboxes change nothing", text() == written, "\(bodies())")
    reach(pictured)
    focusNote(); key(kVK_Delete, .maskCommand); spin(0.5)
    check("Command-Delete does not delete it", window(pictured) != nil && text() == written)
    drag(from: CGPoint(x: place.midX, y: place.minY + 12), to: CGPoint(x: place.midX + 90, y: place.minY + 70))
    check("the header does not move it", window(pictured)?.frame == place, "\(place) \(windows())")
    drag(from: CGPoint(x: place.maxX - 5, y: place.maxY - 5), to: CGPoint(x: place.maxX + 60, y: place.maxY + 50))
    drag(from: CGPoint(x: place.maxX - 1, y: place.midY), to: CGPoint(x: place.maxX + 60, y: place.midY))
    drag(from: CGPoint(x: place.minX + 1, y: place.midY), to: CGPoint(x: place.minX - 60, y: place.midY))
    check("its edges do not resize it", window(pictured)?.frame == place, "\(place) \(windows())")
    picture("16-locked")
    click(CGPoint(x: place.midX, y: place.minY + 12), count: 2)
    check("it still collapses", wait { (window(pictured)?.frame.height ?? 99) <= 40 }, "\(windows())")
    spin(0.6)
    click(CGPoint(x: place.midX, y: place.minY + 12), count: 2)
    check("and expands to its old size", wait { window(pictured)?.frame == place }, "\(place) \(windows())")

    // Both are there after the next launch. A signal ends the app without a last save, so give it the second it has (N-10).
    spin(1); quit(); activateOtherApp(); launch()
    func found() -> Window? { windows().first { abs($0.frame.minX - place.minX) < 2 && abs($0.frame.minY - place.minY) < 2 && $0.frame.size == place.size } }
    check("the note is back after a restart", wait(6) { found() != nil }, "\(place) \(windows())")
    check("still locked", stored("isLocked") as? Bool == true)
    if let again = found()?.number {
        reach(again)
        check("with its picture", wait(4) { showsPicture(again) })
        check("the lock in the header is there", header("Unlock", of: again) != nil)
        check("a click on it unlocks", wait { stored("isLocked") as? Bool != true }, "\(String(describing: state("ảnh nền")))")
        focusNote()
        key(kVK_DownArrow, .maskCommand); type(" ba")
        check("it can be written in again", wait { text() == written + " ba" }, "\(bodies())")
        drag(from: CGPoint(x: place.maxX - 5, y: place.maxY - 5), to: CGPoint(x: place.maxX + 80, y: place.maxY + 40))
        check("and resized", (window(again)?.frame.width ?? 0) > place.width + 40, "\(place) \(windows())")
        check("the picture fills the new size", wait(4) { showsPicture(again) })
        place = window(again)!.frame
        let removed = header("Paper", of: again).map { choose("Remove Picture", inMenuAt: $0) } ?? false
        check("Remove Picture brings the paper back", removed && wait(4) { stored("picture") == nil && !showsPicture(again) },
              "\(String(describing: state("ảnh nền")))")
    }
    if windows().contains(where: { $0.layer >= floatingLayer }) { key(kVK_ANSI_S, hyper); spin(0.3) }
} else {
    check("the shortcut opens a note for the picture", false, "\(windows())")
}

// F-30. The copy under test has settings of its own (scripts/ui-test.sh), so the order may be changed here.
func cards() -> [String] {
    elements {
        var size = CGSize.zero
        if let value = attribute($0, kAXSizeAttribute) { AXValueGetValue(value as! AXValue, .cgSize, &size) }
        return attribute($0, kAXRoleAttribute) as? String == kAXButtonRole && size.width > 120 && size.height > 100
    }
    .sorted { let a = centre($0), b = centre($1); return abs(a.y - b.y) > 20 ? a.y < b.y : a.x < b.x }
    .compactMap { (attribute($0, kAXDescriptionAttribute) as? String)?.components(separatedBy: ", ").first }
}
func sortMenu(_ title: String) -> Bool {
    guard let button = element(kAXMenuButtonRole, "Sort and Filter") ?? element(kAXButtonRole, "Sort and Filter")
            ?? element(kAXPopUpButtonRole, "Sort and Filter") else { return false }
    let point = centre(button)
    click(point); spin(0.4)
    return choose(title, inMenuAt: point)
}
activateOtherApp()
key(kVK_ANSI_L, hyper)
_ = wait { windows().contains { $0.frame.width > 400 } }
spin(0.6)
let newest = cards()
check("the Library starts with the note edited last", newest.count >= 3 && newest.first == "ảnh nền", "\(newest)")
check("the sort menu has Title", sortMenu("Title"))
let byTitle = newest.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
check("and it sorts the cards", newest != byTitle && wait { cards() == byTitle }, "\(cards()) expected \(byTitle)")
picture("17-by-title")
check("the sort menu has the papers", sortMenu("Sky"))
check("only notes on that paper are left", wait { cards() == ["Mua đồ ăn tối"] }, "\(cards())")
picture("18-only-sky")
key(kVK_ANSI_W, .maskCommand)
_ = wait { !windows().contains { $0.frame.width > 400 } }
key(kVK_ANSI_L, hyper)
_ = wait { windows().contains { $0.frame.width > 400 } }
check("opened again it has all notes, still by title", wait { cards() == byTitle }, "\(cards()) expected \(byTitle)")
check("back to the date", sortMenu("Date Edited") && wait { cards() == newest }, "\(cards())")
key(kVK_ANSI_W, .maskCommand); spin(0.3)

// MARK: - Tables, files, calculations, lines, links, apps, assistants

/// Opens the submenu `title` of a menu that is open, by resting the pointer on it, and clicks an item in it.
func choose(_ name: String, inSubmenu title: String, at point: CGPoint) -> Bool {
    if let parent = item(title, inMenuAt: point) {
        mouse(.mouseMoved, parent.place); spin(0.1)
        mouse(.mouseMoved, CGPoint(x: parent.place.x + 3, y: parent.place.y)); spin(0.8)
        if let found = item(name, inMenuAt: parent.place, across: Array(stride(from: 40, to: 700, by: 40)) + Array(stride(from: -40, to: -500, by: -40)), from: -200) {
            // Straight across first: on the way down the pointer would leave the parent item.
            mouse(.mouseMoved, CGPoint(x: found.place.x, y: parent.place.y)); spin(0.1)
            click(found.place); spin(0.3)
            return true
        }
    }
    picture("19-no-submenu"); key(kVK_Escape); key(kVK_Escape)
    return false
}
/// Runs the command in the bundle, as a person in the Terminal or an assistant does (F-35, F-36).
func sticky(_ arguments: [String], input: String? = nil) -> (text: String, code: Int32) {
    let task = Process(), output = Pipe(), entry = Pipe()
    task.executableURL = binary.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Helpers/sticky")
    task.environment = ProcessInfo.processInfo.environment.merging(["STICKY_NOTE_HOME": home.path]) { $1 }
    task.arguments = arguments
    task.standardOutput = output; task.standardError = output; task.standardInput = entry
    do { try task.run() } catch { return ("\(error)", -1) }
    if let input { entry.fileHandleForWriting.write(Data(input.utf8)) }
    try? entry.fileHandleForWriting.close()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    task.waitUntilExit()
    return (String(decoding: data, as: UTF8.self), task.terminationStatus)
}
func body(_ text: String) -> String? { bodies().first { $0.contains(text) }?.trimmingCharacters(in: .newlines) }

activateOtherApp()
let earlier = Set(windows().map(\.number))
key(kVK_ANSI_N, hyper)
_ = wait { windows().count == earlier.count + 1 && focusedElementIsInNote() }
if let made = windows().first(where: { !earlier.contains($0.number) })?.number {
    // F-31, F-43
    type("Đi chợ\n| Món | Tiền |\n| --- | --- |\n")
    // Every row after the line of dashes makes the next one.
    type("Rau\t15.000\tCà\t5.000\t\n")
    type("\nCà phê: 35.000 x 3 =\nhết")
    check("a table is typed with Tab and Return", wait { body("Đi chợ")?.contains("| Rau | 15.000 |\n| Cà | 5.000 |") == true }, "\(bodies())")
    check("Return after = writes the result", wait { body("Đi chợ")?.hasSuffix("Cà phê: 35.000 x 3 = 105.000\nhết") == true }, "\(bodies())")
    spin(0.3); picture("19-table")

    // F-54. The line it adds to is gone again afterwards, so that the next checks find the end of the text as it was.
    type("\n\nTrứng 30.000đ\nTổng =\n")
    check("a total adds the lines above", wait { body("Đi chợ")?.contains("Trứng 30.000đ\nTổng = 30.000đ") == true }, "\(bodies())")
    for _ in 0..<("\n\nTrứng 30.000đ\nTổng = 30.000đ\n".count) { key(kVK_Delete) }
    check("and the text is as before", wait { body("Đi chợ")?.hasSuffix("= 105.000\nhết") == true }, "\(bodies())")

    // F-46, with the keys that were recorded in Settings.
    key(kVK_ANSI_1, [.maskCommand, .maskShift]); type("bỏ"); key(kVK_ANSI_1, [.maskCommand, .maskShift])
    key(kVK_ANSI_J, .maskControl); type("nhớ"); key(kVK_ANSI_J, .maskControl)
    key(kVK_ANSI_X, [.maskCommand, .maskShift]); type("thường")
    check("the new keys work in a note and the old ones do not", wait { body("Đi chợ")?.hasSuffix("hết~~bỏ~~==nhớ==thường") == true }, "\(bodies())")
    // The note has no picture, so the command is disabled. Control-E in between shows that such keys do arrive in the text.
    key(kVK_LeftArrow); key(kVK_LeftArrow); key(kVK_ANSI_K, .maskControl); spin(0.3); key(kVK_ANSI_E, .maskControl); type("!")
    check("keys of a disabled command do not edit the text", wait { body("Đi chợ")?.hasSuffix("==thường!") == true }, "\(bodies())")
    key(kVK_Delete)

    // F-40
    check("the paper menu has Ruled", header("Paper", of: made).map { choose("Ruled", inMenuAt: $0) } ?? false)
    check("the lines are stored", wait { state("Đi chợ")?["pattern"] as? String == "ruled" }, "\(String(describing: state("Đi chợ")))")
    spin(0.3); picture("20-ruled")

    // F-32, with the real file window.
    let pdf = home.appendingPathComponent("Hợp đồng.pdf")
    try! NSTextField(labelWithString: "PDF").dataWithPDF(inside: NSRect(x: 0, y: 0, width: 200, height: 100)).write(to: pdf)
    let known = Set(windows().map(\.number))
    let asked = header("More", of: made).map { choose("Attach PDF…", inMenuAt: $0) } ?? false
    if asked, wait(6, until: { windows().contains { !known.contains($0.number) && $0.frame.width > 400 } }) {
        spin(0.8); key(kVK_ANSI_G, [.maskCommand, .maskShift]); spin(0.8)
        post(pdf.path); spin(0.8); key(kVK_Return); spin(1); key(kVK_Return)
        check("a PDF is chosen and put into the note", wait(5) { body("Đi chợ")?.contains("[Hợp đồng.pdf](../attachments/") == true }, "\(bodies())")
    } else { check("Attach PDF… opens the file window", false, "\(windows())"); key(kVK_Escape) }

    // F-35: on, by the arguments this copy was started with.
    let added = sticky(["add", "Từ trợ lý\n- [ ] một\n- [ ] hai"])
    check("sticky adds a note", added.code == 0 && wait { body("Từ trợ lý") != nil }, added.text)
    let code = added.text.components(separatedBy: "note ").last?.prefix { $0.isLetter || $0.isNumber }.description ?? ""
    check("the other app keeps the keyboard", wait { front() == getpid() })
    check("sticky ticks an item", sticky(["tick", code, "2"]).code == 0 && wait { body("Từ trợ lý")?.contains("- [x] hai") == true }, "\(bodies())")
    check("sticky shows a note", sticky(["show", code]).text.contains("- [x] hai"))
    let hello = #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"test","version":"1"}}}"#
    let tools = #"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#
    let served = sticky(["mcp"], input: hello + "\n" + tools + "\n")
    check("the MCP server lists its tools", served.code == 0 && served.text.contains(#""tools""#), served.text)
    picture("21-assistant")

    // F-39
    reach(made)
    if let frame = window(made)?.frame { click(CGPoint(x: frame.midX, y: frame.maxY - 20)) }
    key(kVK_DownArrow, .maskCommand)
    let linked = header("More", of: made).map { choose("Từ trợ lý", inSubmenu: "Link to Note", at: $0) } ?? false
    check("Link to Note puts in the title as a link", linked && wait { body("Đi chợ")?.contains("[Từ trợ lý](") == true }, "\(bodies())")

    // F-38: Finder always runs and is another app than the one of this test.
    reach(made)
    let tied = header("Layer", of: made).map { choose("Finder", inSubmenu: "Show Only With", at: $0) } ?? false
    check("a note is tied to an app", tied && wait { state("Đi chợ")?["app"] as? String == "com.apple.finder" }, "\(String(describing: state("Đi chợ")))")
    // Peek, which shows it with every app, has to end first. The note of the assistant may be in front without it.
    if windows().filter({ $0.number != made && $0.layer >= floatingLayer }).count > 1 { key(kVK_ANSI_S, hyper); spin(0.4) }
    check("Peek has ended", windows().filter { $0.number != made && $0.layer >= floatingLayer }.count <= 1, "\(windows())")
    let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first
    finder?.activate(options: [.activateIgnoringOtherApps])
    check("it is there while Finder is in front", wait { front() == finder?.processIdentifier && window(made) != nil }, "\(windows())")
    spin(0.3); picture("22-with-finder")
    activateOtherApp()
    check("and gone with another app in front", wait { window(made) == nil }, "\(windows())")
    check("the other notes stay", !windows().isEmpty)
} else {
    check("the shortcut opens a note for the new features", false, "\(windows())")
}

// F-26: the print window comes and goes, and the user's app has the keyboard again. Only when asked for: the print window
// of macOS looks for printers, and the first time macOS asks the owner whether this app may look at the local network.
// That answer is theirs, so nothing here presses a key while the question may be in front.
if ProcessInfo.processInfo.environment["UI_TEST_PRINT"] == "1" {
    activateOtherApp()
    key(kVK_ANSI_N, hyper)
    _ = wait { focusedElementIsInNote() }
    type("in thử")
    let shown = Set(windows().map(\.number))
    key(kVK_ANSI_P, .maskCommand)
    let isNew = { (window: Window) in !shown.contains(window.number) && window.frame.width > 300 }
    check("Command-P shows the print window", wait(8) { windows().contains(where: isNew) }, "\(windows())")
    spin(1.5); picture("13-print")
    if let panel = windows().first(where: isNew)?.frame {
        click(CGPoint(x: panel.maxX - 138, y: panel.maxY - 33)) // Cancel
        check("Cancel closes the print window", wait(5) { !windows().contains(where: isNew) }, "\(windows())")
        check("the other app is in front after printing", wait { front() == getpid() },
              "\(String(describing: NSWorkspace.shared.frontmostApplication?.localizedName))")
    }
}

// F-49: a translucent note steps back when it is left. F-50: a strip brings back a deleted one, without the keyboard.
activateOtherApp()
let beforeStrip = Set(windows().map(\.number))
key(kVK_ANSI_N, hyper)
_ = wait { focusedElementIsInNote() }
type("đừng làm mất")
key(kVK_ANSI_T, [.maskCommand, .maskAlternate])
if let note = windows().first(where: { !beforeStrip.contains($0.number) }) {
    // Beside the letters, in the lower half.
    let spot = CGPoint(x: 0.5, y: 0.7)
    mouse(.mouseMoved, CGPoint(x: note.frame.midX, y: note.frame.midY)); spin(0.8)
    let used = colours(note.number, [spot]).first
    picture("14-translucent-used")
    // A click in the other window: only that takes the keyboard from a note.
    click(CGPoint(x: note.frame.midX, y: note.frame.maxY + 60))
    check("after a click elsewhere the note rests on the desktop", wait { window(note.number)?.layer == desktopLayer }, "\(windows())")
    spin(1.2)
    let rests = colours(note.number, [spot]).first
    picture("15-translucent-rests")
    if NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
        print("      Reduce transparency is on in macOS, so no note is translucent: not checked")
    } else {
        check("a translucent note looks different when it rests", used != nil && rests != nil && used != rests, "\(String(describing: used)) \(String(describing: rests))")
    }
    reach(note.number)
    let place = window(note.number)?.frame ?? note.frame
    click(CGPoint(x: place.midX, y: place.midY))
    _ = wait { focusedElementIsInNote() }
    key(kVK_UpArrow, .maskCommand); key(kVK_Delete, .maskCommand)
    check("Command-Delete at the start deletes the note", wait { window(note.number) == nil })
    let strip = windows().first { !beforeStrip.contains($0.number) && $0.frame.height < 60 }
    check("a strip is where the note was", strip.map { place.insetBy(dx: -40, dy: -10).contains($0.frame) } ?? false, "\(windows())")
    spin(0.4); picture("16-deleted-strip")
    check("the other app has the keyboard while the strip is there", front() == getpid() && !focusedElementIsInNote())
    if let strip { click(CGPoint(x: strip.frame.maxX - 30, y: strip.frame.midY)) }
    check("Undo brings the note back where it was, in front", wait { windows().contains { $0.frame == place && $0.layer == floatingLayer } }, "\(windows())")
    check("the strip is gone", !windows().contains { $0.number == strip?.number })
} else { check("the shortcut opens a note to delete", false, "\(windows())") }

// F-21: a line that asks, Command-Shift-R, Return.
activateOtherApp()
key(kVK_ANSI_N, hyper)
_ = wait { focusedElementIsInNote() }
type("nhắc tôi 9h tối mai uống thuốc")
spin(0.3); picture("8-reminder-chip")
key(kVK_ANSI_R, [.maskCommand, .maskShift]); spin(0.5)
picture("9-reminder-form")
check("the front app stays while the form has the keyboard", NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid())
key(kVK_Return)
let calendar = Calendar(identifier: .gregorian)
let tomorrowAtNine = calendar.date(bySettingHour: 21, minute: 0, second: 0, of: calendar.date(byAdding: .day, value: 1, to: Date())!)!
func due(_ text: String) -> String? { (state(text)?["reminder"] as? [String: Any])?["due"] as? String }
check("the reminder is stored for tomorrow at 21:00", wait { due("uống thuốc") == tomorrowAtNine.formatted(.iso8601) },
      "\(String(describing: state("uống thuốc")))")
check("the note has the keyboard again", wait { focusedElementIsInNote() })

quit()
check("it quits when asked", !child.isRunning)

// F-21: a reminder that is due shortly after launch, in a note under the other window.
let reminded = UUID().uuidString, place = CGRect(x: cover.frame.midX - 130, y: cover.frame.midY - 120, width: 260, height: 240)
let folder = home.appendingPathComponent("notes")
let fields: [String: Any] = [
    "version": 1, "id": reminded, "layer": "desktop", "isOpen": true, "paper": "pink",
    "frame": ["x": place.minX, "y": place.minY, "width": place.width, "height": place.height],
    "reminder": ["due": Date().addingTimeInterval(10).formatted(.iso8601)]]
try! "Tưới cây".write(to: folder.appendingPathComponent(reminded + ".md"), atomically: true, encoding: .utf8)
try! JSONSerialization.data(withJSONObject: fields).write(to: folder.appendingPathComponent(reminded + ".json"))
// F-52: its early notice comes a few seconds after that.
let announced = UUID().uuidString, inAMinute = Date().addingTimeInterval(80).formatted(.iso8601), beside = place.offsetBy(dx: 0, dy: -place.height - 20)
let early = fields.merging(["id": announced, "paper": "mint", "reminder": ["due": inAMinute, "early": "1m"],
                            "frame": ["x": beside.minX, "y": beside.minY, "width": beside.width, "height": beside.height]]) { $1 }
try! "Nộp hồ sơ".write(to: folder.appendingPathComponent(announced + ".md"), atomically: true, encoding: .utf8)
try! JSONSerialization.data(withJSONObject: early).write(to: folder.appendingPathComponent(announced + ".json"))
activateOtherApp()
launch()
func remindedWindow(_ place: CGRect = place) -> Window? {
    windows().first { abs($0.frame.minX - place.minX) < 2 && abs($0.frame.minY - (screen.frame.height - place.maxY)) < 2 }
}
check("before its time the note is on the desktop layer", wait(6) { remindedWindow()?.layer == desktopLayer }, "\(windows())")
check("when it is due the note comes forward", wait(15) { remindedWindow()?.layer == floatingLayer }, "\(windows())")
check("the other app keeps the keyboard", cover.isKeyWindow && NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid())
spin(0.4); picture("10-reminder-due")
if let target = remindedWindow()?.frame {
    // "Done" is the button in the bottom right corner.
    click(CGPoint(x: target.maxX - 35, y: target.maxY - 25))
}
check("Done clears the reminder in the file", wait { state("Tưới cây").map { $0["reminder"] == nil } ?? false }, "\(String(describing: state("Tưới cây")))")
check("the note goes back to the desktop", wait { remindedWindow()?.layer == desktopLayer }, "\(windows())")
check("the other app still has the keyboard", cover.isKeyWindow)

check("an early notice brings its note forward", wait(20) { remindedWindow(beside)?.layer == floatingLayer }, "\(windows())")
spin(0.4); picture("10-reminder-early")
if let target = remindedWindow(beside)?.frame { click(CGPoint(x: target.maxX - 35, y: target.maxY - 25)) }
check("after Done the time itself is still to come", wait {
    due("Nộp hồ sơ") == inAMinute && (state("Nộp hồ sơ")?["snoozed"] as? String)?.prefix(19) == inAMinute.prefix(19)
}, "\(String(describing: state("Nộp hồ sơ")))")
check("and the note goes back", wait { remindedWindow(beside)?.layer == desktopLayer }, "\(windows())")

// F-53
key(kVK_ANSI_L, hyper)
_ = wait { windows().contains { $0.frame.width > 400 } }
spin(0.6)
if let upcoming = [kAXRadioButtonRole, kAXButtonRole, kAXCheckBoxRole].lazy.compactMap({ element($0, "Upcoming") }).first { click(centre(upcoming)) }
check("Upcoming has the next reminder first", wait { cards() == ["Nộp hồ sơ", "nhắc tôi 9h tối mai uống thuốc"] }, "\(cards())")
check("under the headings of their days", !elements {
    attribute($0, kAXRoleAttribute) as? String == kAXStaticTextRole && names($0).contains { $0.hasPrefix("Tomorrow  ") }
}.isEmpty)
picture("21-upcoming")
key(kVK_ANSI_W, .maskCommand); spin(0.3)

// F-47: an earlier launch of today found notes, and its first change copied them.
let copies = home.deletingLastPathComponent().appendingPathComponent(home.lastPathComponent + " Copies")
check("the day has its copy", wait {
    ((try? FileManager.default.subpathsOfDirectory(atPath: copies.path)) ?? []).contains { $0.hasSuffix(".md") }
})

quit()
finish()
