import AppKit
import StickyCore
import Testing
@testable import StickyApp

/// F-29: a locked note stays as it is, whichever way somebody tries.
@MainActor @Suite struct LockTests {
    private func locked(_ desk: TestDesk, _ text: String = "một\n☐ hai") throws -> NoteWindow {
        let window = try desk.note(text)
        window.toggleLocked(nil)
        return window
    }

    @Test func nothingChangesTheText() throws {
        let desk = try TestDesk(), window = try desk.note("một\n☐ hai")
        let text = window.textView
        text.type("!")
        window.toggleLocked(nil)
        let before = text.content
        let pasteboard = NSPasteboard(name: .init("test." + UUID().uuidString))
        defer { pasteboard.releaseGlobally() }
        pasteboard.setString("dán", forType: .string)
        text.setSelectedRange(NSRange(location: 0, length: 0))
        text.type("a\n\t")
        text.deleteBackward(nil)
        text.deleteForward(nil)
        text.pastePlainText(from: pasteboard)
        #expect(!text.readSelection(from: pasteboard, type: .string))
        text.insert(RichText("kéo thả"))
        text.setMarkedText("ư", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        text.unmarkText()
        text.setSelectedRange(NSRange(location: 0, length: 3))
        window.toggleBold(nil)
        text.cut(nil)
        window.toggleChecklist(nil)
        window.toggleBullets(nil)
        text.setSelectedRange(NSRange(location: 6, length: 0))
        window.toggleDone(nil)
        #expect(text.content == before)
        #expect(desk.store.body(of: window.id) == before)
    }

    @Test func undoWaitsUntilTheNoteIsUnlocked() throws {
        let desk = try TestDesk(), window = try desk.note("một")
        window.textView.type(" hai")
        window.toggleLocked(nil)
        // The window answers `undo:`, so this is what turns the command off.
        #expect(!window.validateMenuItem(NSMenuItem(title: "", action: Selector(("undo:")), keyEquivalent: "")))
        window.toggleLocked(nil)
        window.textView.undo()
        #expect(window.textView.string == "một")
    }

    @Test func aHalfTypedWordIsKept() throws {
        let desk = try TestDesk(), window = try desk.note("")
        window.textView.setMarkedText("việ", selectedRange: NSRange(location: 3, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        window.toggleLocked(nil)
        #expect(desk.store.body(of: window.id).string == "việ")
    }

    @Test func itStaysInItsPlace() throws {
        let desk = try TestDesk(), window = try locked(desk)
        let frame = window.frame
        window.beginMove(at: NSPoint(x: 400, y: 530))
        window.move(to: NSPoint(x: 600, y: 700), snaps: false)
        window.endMove()
        #expect(window.frame == frame)
        #expect(window.minSize == frame.size)
        #expect(window.maxSize == frame.size)
        let other = try desk.note("tự do")
        desk.notes.tidyUp()
        desk.notes.stack()
        #expect(window.frame == frame)
        #expect(other.frame.origin != CGPoint(x: 300, y: 300))
        window.toggleLocked(nil)
        #expect(window.minSize == Metrics.minimumSize)
    }

    @Test func itIsNotDeletedByAccidentButClosesAndCollapses() throws {
        let desk = try TestDesk(), window = try locked(desk)
        window.deleteNote(nil)
        #expect(desk.store[window.id]?.deleted == nil)
        window.toggleCollapsed(nil)
        #expect(window.frame.height == Metrics.headerHeight)
        window.toggleCollapsed(nil)
        #expect(window.frame.height == 240)
        window.closeNote(nil)
        #expect(desk.store[window.id]?.isOpen == false)
    }

    @Test func menusAndHeaderSayThatItIsLocked() throws {
        let desk = try TestDesk(), window = try locked(desk)
        func isEnabled(_ action: Selector) -> Bool { window.validateMenuItem(NSMenuItem(title: "", action: action, keyEquivalent: "")) }
        #expect(!isEnabled(#selector(NoteActions.toggleBold)))
        #expect(!isEnabled(#selector(NoteActions.deleteNote)))
        #expect(isEnabled(#selector(NoteActions.toggleLocked)))
        #expect(isEnabled(#selector(NoteActions.choosePaper)))
        let header = window.noteView.header
        #expect(!header.lockButton.isHidden)
        window.noteView.layoutSubtreeIfNeeded()
        #expect(!header.lockButton.frame.intersects(header.closeButton.frame))
        header.lockButton.performClick(nil)
        #expect(desk.store[window.id]?.isLocked == false)
        #expect(header.lockButton.isHidden)
        #expect(window.textView.isEditable)
    }
}

/// F-28.
@MainActor @Suite struct PictureTests {
    private func file(_ data: Data, _ desk: TestDesk) throws -> URL {
        let file = desk.home.appendingPathComponent("photo.png")
        try data.write(to: file)
        return file
    }

    @Test(.timeLimit(.minutes(1))) func aChosenPictureIsCopiedAndShownUnderAVeil() async throws {
        let desk = try TestDesk(), window = try desk.note("đọc được")
        #expect(PicturePanel.use(try file(samplePNG(width: 2400, height: 900), desk), for: window.id, in: desk.store))
        let name = try #require(desk.store[window.id]?.picture)
        #expect(ImageFile.size(of: desk.store.imageURL(name))?.width == CGFloat(Metrics.maximumImageSide))
        while window.noteView.backdrop.picture == nil { try await Task.sleep(for: .milliseconds(5)) }
        let look = window.textView.look
        #expect(look.veil.map { $0 >= 0.5 && $0 < 1 } == true)
        #expect(look.secondaryInk == look.ink)
        #expect(!window.noteView.backdrop.isHidden)
        window.removePicture(nil)
        #expect(window.textView.look.veil == nil)
        #expect(window.noteView.backdrop.isHidden)
    }

    @Test func whatIsNoPictureChangesNothing() throws {
        let desk = try TestDesk(), window = try desk.note("a")
        #expect(!PicturePanel.use(try file(Data("no".utf8), desk), for: window.id, in: desk.store))
        #expect(desk.store[window.id]?.picture == nil)
    }

    @Test func theDarkestAndLightestPartsAreFound() throws {
        let desk = try TestDesk()
        let found = try #require(BackdropImage.load(try file(samplePNG(width: 300, height: 100), desk), filling: CGSize(width: 260, height: 240), scale: 1))
        #expect(abs(found.darkest.green - found.lightest.green) < 0.02)
        #expect(found.darkest.blue > 0.5)
        // Never more pixels than the file has.
        #expect(found.image.height == 100)
        // And none that the note does not show.
        #expect(found.image.width == 108)
        #expect(BackdropImage.load(desk.home.appendingPathComponent("gone.png"), filling: CGSize(width: 9, height: 9), scale: 1) == nil)
    }

    @Test func aMissingPictureLeavesPlainPaper() throws {
        let note = Note(isTranslucent: true, picture: "gone.png")
        var look: NoteLook?
        _ = NotePictures.draw(note, body: RichText("a"), dark: false) { look = $0.textView.look }
        #expect(look?.veil == nil)
        #expect(look?.isTranslucent == false)
    }

    /// From the file to the contrast: bars as wide as a letter must not be taken for the grey between them.
    @Test(arguments: [[260, 240, 8], [800, 600, 12], [800, 600, 20]] as [[Double]])
    func textIsReadableOnBars(_ numbers: [Double]) throws {
        let size = CGSize(width: numbers[0], height: numbers[1]), bar = numbers[2]
        let desk = try TestDesk()
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height), bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        for (index, x) in stride(from: 0, to: size.width, by: bar).enumerated() {
            (index.isMultiple(of: 2) ? NSColor.black : .white).setFill()
            CGRect(x: x, y: 0, width: bar, height: size.height).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        let file = try file(try #require(bitmap.representation(using: .png, properties: [:])), desk)
        let picture = try #require(BackdropImage.load(file, filling: size, scale: 2))
        for tone in Paper.allCases.flatMap({ [$0.tone(dark: false), $0.tone(dark: true)] }) {
            let veil = tone.veil(darkest: picture.darkest, lightest: picture.lightest)
            for color in [RGB(0x000000), RGB(0xFFFFFF)] {
                #expect(tone.background.over(color, alpha: veil).contrast(with: tone.ink) >= 4.4)
            }
        }
    }
}
