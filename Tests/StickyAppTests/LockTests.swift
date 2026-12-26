import AppKit
import CoreImage
import StickyCore
import Testing
import UniformTypeIdentifiers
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

    @Test func tidyingGoesAroundItAndGatheringTakesItAlong() throws {
        let desk = try TestDesk()
        // Where the first tidied note would go.
        let free = try desk.note("tự do")
        desk.notes.tidyUp()
        let corner = free.frame
        let window = try desk.note("khóa", at: corner)
        window.toggleLocked(nil)
        desk.notes.tidyUp()
        #expect(window.frame == corner)
        #expect(!free.frame.intersects(corner))

        desk.screens = [TestDesk.main, TestDesk.second]
        desk.pointer = CGPoint(x: 2000, y: 500)
        desk.notes.gather()
        #expect(TestDesk.second.contains(window.frame) && TestDesk.second.contains(free.frame))
        #expect(window.note?.isLocked == true)
    }

    @Test func aResizeThatHappensAllTheSameIsTakenBack() throws {
        let desk = try TestDesk(), window = try locked(desk)
        let frame = window.frame
        window.setFrame(frame.insetBy(dx: -40, dy: -30), display: false)
        window.windowDidEndLiveResize(Notification(name: NSWindow.didEndLiveResizeNotification))
        #expect(window.frame == frame)
        #expect(desk.store[window.id]?.frame == frame)
    }

    @Test func whatDoesNotChangeItStillWorks() throws {
        let desk = try TestDesk(), window = try locked(desk, "gạo\n☐ hai")
        let pasteboard = NSPasteboard(name: .init("test." + UUID().uuidString))
        defer { pasteboard.releaseGlobally() }
        #expect(window.textView.isSelectable)
        window.textView.select("gạo")
        #expect(window.textView.writeSelection(to: pasteboard, types: window.textView.writablePasteboardTypes))
        #expect(pasteboard.string(forType: .string) == "gạo")
        #expect(desk.store.search("gao").map(\.id) == [window.id])
        window.makeTextBigger(nil)
        #expect((desk.store[window.id]?.fontSize ?? 0) > Note.defaultFontSize)
        let sky = NSMenuItem()
        sky.tag = try #require(Paper.allCases.firstIndex(of: .sky))
        window.choosePaper(sky)
        #expect(desk.store[window.id]?.paper == .sky)
        for action in [#selector(NoteActions.remindMe), #selector(NoteActions.makeTextBigger), #selector(NoteActions.choosePicture)] {
            #expect(window.validateMenuItem(NSMenuItem(title: "", action: action, keyEquivalent: "")))
        }
    }

    @Test func anEarlierVersionCanBeReadButNotChosen() throws {
        let desk = try TestDesk(), window = try desk.note("trước")
        desk.store.flush()
        window.textView.selectAll(nil)
        window.textView.type("sau")
        func versions() throws -> [NSMenuItem] {
            let menu = try #require(window.moreMenu().items.first { $0.title == "Earlier Versions" }?.submenu)
            menu.delegate?.menuNeedsUpdate?(menu)
            return menu.items
        }
        let open = try versions().map { $0.action != nil }
        #expect(open == [true])
        window.toggleLocked(nil)
        let closed = try versions().map { $0.action != nil }
        #expect(closed == [false])
    }

    @Test func anEmptyOneIsKeptWhenItCloses() throws {
        let desk = try TestDesk(), window = try locked(desk, ""), id = window.id
        window.closeNote(nil)
        #expect(desk.store[id]?.isOpen == false)
        #expect(desk.store[id]?.deleted == nil)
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
        #expect(look.veil.map { $0 >= 0.7 && $0 < 1 } == true)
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

    /// The soft corners of the paper once let the bare picture shine out beside them.
    @Test func noRimOfThePictureShowsAtTheCorners() throws {
        let desk = try TestDesk()
        let white = try #require(CIContext().createCGImage(CIImage.white, from: CGRect(x: 0, y: 0, width: 200, height: 200)))
        let file = try file(try #require(NSBitmapImageRep(cgImage: white).representation(using: .png, properties: [:])), desk)
        var look = NoteLook()
        let note = Note(paper: .sky, picture: file.lastPathComponent)
        let drawn = try #require(NotePictures.draw(note, body: RichText(), dark: true, images: desk.home) { look = $0.textView.look })
        // The brightest thing there is: the thin line of ink at the edge.
        let paper = look.tone.background.over(RGB(0xFFFFFF), alpha: try #require(look.veil))
        let brightest = look.tone.ink.over(paper, alpha: 0.16).red
        for x in 0..<24 {
            for y in 0..<24 {
                guard let color = drawn.colorAt(x: x, y: y), color.alphaComponent > 0.3 else { continue }
                #expect(color.redComponent < brightest + 0.03, "\(x), \(y)")
            }
        }
    }

    /// 1 × 600 pixels at 300 dpi is less than half a point wide: this once stopped the app.
    @Test(arguments: [[1, 600], [600, 1], [1, 1], [2, 1600]]) func aVeryThinPictureIsShown(_ side: [Int]) throws {
        let desk = try TestDesk(), window = try desk.note("a")
        let bitmap = try #require(NSBitmapImageRep(data: samplePNG(width: side[0], height: side[1])))
        bitmap.size = NSSize(width: CGFloat(side[0]) * 72 / 300, height: CGFloat(side[1]) * 72 / 300)
        let file = try file(try #require(bitmap.representation(using: .png, properties: [:])), desk)
        window.noteView.backdrop.loadsAtOnce = true
        #expect(PicturePanel.use(file, for: window.id, in: desk.store))
        #expect(window.noteView.backdrop.picture != nil)
    }

    @Test func aFileThatEndsInTheMiddleIsRefused() throws {
        let desk = try TestDesk(), window = try desk.note("a")
        // Noise, so that half of the file is half of the picture.
        let noise = try #require(CIFilter(name: "CIRandomGenerator")?.outputImage)
        let image = try #require(CIContext().createCGImage(noise, from: CGRect(x: 0, y: 0, width: 200, height: 200)))
        for type in [NSBitmapImageRep.FileType.png, .jpeg] {
            let whole = try #require(NSBitmapImageRep(cgImage: image).representation(using: type, properties: [:]))
            #expect(!PicturePanel.use(try file(whole.prefix(whole.count / 2), desk), for: window.id, in: desk.store))
            #expect(desk.store[window.id]?.picture == nil)
            #expect(PicturePanel.use(try file(whole, desk), for: window.id, in: desk.store))
            window.removePicture(nil)
        }
    }

    @Test func onlyWhatCanBeReadIsOffered() {
        for type in [UTType.png, .jpeg, .heic, .tiff, .gif, .webP] { #expect(ImageFile.types.contains(type), "\(type)") }
        #expect(!ImageFile.types.contains(.svg))
        #expect(!ImageFile.types.contains(.pdf))
    }

    /// A window with its picture, and the controller's work done at once.
    private func pictured(_ desk: TestDesk, _ text: String = "a", change: (inout Note) -> Void = { _ in }) throws -> NoteWindow {
        let window = try desk.note(text)
        window.noteView.backdrop.loadsAtOnce = true
        #expect(PicturePanel.use(try file(samplePNG(width: 1600, height: 1200), desk), for: window.id, in: desk.store))
        desk.store.update(window.id, change)
        return window
    }

    @Test func aBiggerNoteGetsASharperPicture() throws {
        let desk = try TestDesk(), window = try pictured(desk)
        let before = try #require(window.noteView.backdrop.picture).image.width
        desk.store.update(window.id) { $0.frame.size = CGSize(width: 600, height: 500) }
        let after = try #require(window.noteView.backdrop.picture).image.width
        #expect(after > before * 2)
    }

    @Test func aNoteWithAPictureIsNotSeeThrough() throws {
        let desk = try TestDesk(), window = try pictured(desk) { $0.isTranslucent = true }
        let item = NSMenuItem(title: "", action: #selector(NoteActions.toggleTranslucent), keyEquivalent: "")
        #expect(!window.textView.look.isTranslucent)
        #expect(!window.validateMenuItem(item))
        window.removePicture(nil)
        #expect(window.textView.look.isTranslucent)
        #expect(window.validateMenuItem(item))
    }

    @Test func selectedTextIsAsReadableAsOnPlainPaper() throws {
        for paper in Paper.allCases {
            for isDark in [false, true] {
                let look = NoteLook(paper: paper, isDark: isDark, veil: 0.7)
                #expect(look.selection.alphaComponent == 1)
                #expect(look.tone.ink.over(look.tone.background, alpha: 0.16).contrast(with: look.tone.ink) >= 4.5, "\(paper) \(isDark)")
            }
        }
    }

    /// F-20: a picture that arrives while somebody types must not end the word.
    @Test func aPictureWaitsForTheWordThatIsBeingComposed() throws {
        let desk = try TestDesk(), window = try desk.note("")
        let text = window.textView
        text.setMarkedText("việ", selectedRange: NSRange(location: 3, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        window.noteView.backdrop.loadsAtOnce = true
        #expect(PicturePanel.use(try file(samplePNG(width: 300, height: 200), desk), for: window.id, in: desk.store))
        #expect(text.hasMarkedText())
        #expect(text.look.veil == nil)
        text.insertText("việt", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(text.string == "việt")
        #expect(text.look.veil != nil)
        #expect(!window.noteView.backdrop.isHidden)
    }

    /// Another change of the look ends the word anyway, and must not leave the picture behind.
    @Test func aPictureDoesNotWaitLongerThanTheWord() throws {
        let desk = try TestDesk(), window = try desk.note("")
        let text = window.textView
        text.setMarkedText("việ", selectedRange: NSRange(location: 3, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        window.noteView.backdrop.loadsAtOnce = true
        #expect(PicturePanel.use(try file(samplePNG(width: 300, height: 200), desk), for: window.id, in: desk.store))
        #expect(text.look.veil == nil)
        window.makeTextBigger(nil)
        #expect(!text.hasMarkedText())
        #expect(text.string == "việ")
        #expect(text.look.veil != nil)
        #expect(!window.noteView.backdrop.isHidden)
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
            for (increased, contrast) in [(false, 4.5), (true, 7)] {
                let veil = tone.veil(over: picture, increasesContrast: increased)
                for color in [RGB(0x000000), RGB(0xFFFFFF)] {
                    #expect(tone.background.over(color, alpha: veil).contrast(with: tone.ink) >= contrast)
                }
            }
        }
    }
}
