import AppKit
import StickyCore

/// The writing surface of a note. Holds text and our own style attributes; the look is derived after each edit.
class NoteTextView: NSTextView, NSTextStorageDelegate {
    /// After every change of the text by the user, undo included.
    var onChange: (() -> Void)?
    /// Called once, when the input method has finished the word it is composing.
    var whenComposed: (() -> Void)?
    var onEscape: (() -> Void)?
    /// VoiceOver wants to write here.
    var onKeyboardRequest: (() -> Void)?
    /// Whether the user gave these keys to a command (F-46).
    var isCommand: (NSEvent) -> Bool = { _ in false }
    /// Command-Delete with nothing before the cursor.
    var onDeleteNote: (() -> Void)?

    /// A click on a PDF or a recording.
    var onOpenFile: ((String) -> Void)?

    /// A click on a link to another note.
    var onOpenNote: ((UUID) -> Void)?

    /// Whether Command-V takes only the characters of a text (F-45).
    var pastesPlain: () -> Bool = { false }

    /// Its separators are those of a result on a line that shows none (F-43).
    var locale = Locale.autoupdatingCurrent

    private let markers = NoteLayoutManager()
    private let paragraphs: NSTextStorage
    private var styler: NoteStyler
    private let imageURL: (String) -> URL
    private let reader: PasteReader
    /// What changed since the last styling, in current coordinates.
    private var unstyled: NSRange?
    private var isStyling = false

    init(look: NoteLook, imageURL: @escaping (String) -> URL, addImage: @escaping (Data) -> String?,
         addFile: @escaping (URL) -> String? = { _ in nil }) {
        styler = NoteStyler(look: look)
        self.imageURL = imageURL
        reader = PasteReader(addImage: addImage, addFile: addFile)
        // The text view does not own a storage that is made for it, so it is kept here.
        paragraphs = NSTextStorage()
        let container = NSTextContainer(size: NSSize(width: 200, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        container.lineFragmentPadding = 0
        paragraphs.addLayoutManager(markers)
        markers.addTextContainer(container)
        super.init(frame: NSRect(x: 0, y: 0, width: 200, height: 100), textContainer: container)
        paragraphs.delegate = self

        drawsBackground = false
        isRichText = true
        importsGraphics = true
        allowsUndo = true
        usesFindBar = true
        isIncrementalSearchingEnabled = true
        usesFontPanel = false
        usesRuler = false
        smartInsertDeleteEnabled = false
        // Each of these rewrites what was typed: wrong for lists, code and two languages in one note.
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        isAutomaticTextReplacementEnabled = false
        isAutomaticLinkDetectionEnabled = false
        isContinuousSpellCheckingEnabled = false
        // A prediction is marked text, and nothing about lists happens while there is marked text.
        inlinePredictionType = .no
        linkTextAttributes = [.cursor: NSCursor.pointingHand]
        textContainerInset = NSSize(width: Metrics.textInset.width, height: Self.verticalInset)
        isVerticallyResizable = true
        maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        autoresizingMask = .width
        setAccessibilityLabel(L("Note"))
        styler.setTextWidth(container.size.width)
        applyLook()
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    // The header is the space above the text, so nearly all of the inset goes below it.
    private static let topInset: CGFloat = 2
    private static let verticalInset = (topInset + Metrics.textInset.height) / 2
    override var textContainerOrigin: NSPoint { NSPoint(x: Metrics.textInset.width, y: Self.topInset) }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// A Genmoji is an attachment of its own kind, which neither the styler nor a note file can hold.
    @available(macOS 15, *) override var supportsAdaptiveImageGlyph: Bool { false }

    // MARK: - Text and look

    var content: RichText { RichTextBridge.richText(from: paragraphs) }

    /// Replaces everything, for example when the note was changed elsewhere. Not undoable.
    func load(_ text: RichText) {
        undoManager?.removeAllActions()
        isStyling = true
        paragraphs.setAttributedString(RichTextBridge.attributed(text, imageURL: imageURL))
        isStyling = false
        applyLook()
        setSelectedRange(NSRange(location: paragraphs.length, length: 0))
    }

    /// Changes only what is different, as one step for undo. False, with nothing changed, when styles elsewhere differ
    /// too: a tick and an added line never do that.
    func absorb(_ text: RichText) -> Bool {
        let old = string as NSString, new = RichTextBridge.attributed(text, imageURL: imageURL), words = new.string as NSString
        let shorter = min(old.length, words.length)
        var start = 0, end = 0
        while start < shorter, old.character(at: start) == words.character(at: start) { start += 1 }
        while end < shorter - start, old.character(at: old.length - 1 - end) == words.character(at: words.length - 1 - end) { end += 1 }
        let part = NSRange(location: start, length: old.length - start - end)
        let change = new.attributedSubstring(from: NSRange(location: start, length: words.length - start - end))
        // Tried on a copy first: a style that changed outside of that part would be lost.
        let result = NSMutableAttributedString(attributedString: paragraphs)
        result.replaceCharacters(in: part, with: change)
        guard RichTextBridge.richText(from: result) == text else { return false }
        commitComposition()
        breakUndoCoalescing()
        guard shouldChangeText(in: part, replacementString: change.string) else { return false }
        paragraphs.replaceCharacters(in: part, with: change)
        didChangeText()
        breakUndoCoalescing()
        return true
    }

    var look: NoteLook {
        get { styler.look }
        set {
            guard newValue != styler.look else { return }
            commitComposition()
            styler.look = newValue
            applyLook()
        }
    }

    private func applyLook() {
        let style = typingStyle
        markers.look = look
        insertionPointColor = look.ink
        selectedTextAttributes = [.backgroundColor: look.selection]
        restyle(NSRange(location: 0, length: paragraphs.length))
        setTypingStyle(style)
        needsDisplay = true
    }

    private func restyle(_ range: NSRange) {
        isStyling = true
        styler.style(paragraphs, in: range)
        isStyling = false
    }

    /// In a narrow note deep items are indented less, so the width matters to the styles.
    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        // Styling changes the height of the view, which ends up here in the middle of the styler's work.
        guard !isStyling, let width = textContainer?.size.width, styler.setTextWidth(width) else { return }
        let all = NSRange(location: 0, length: paragraphs.length)
        // While an input method composes, the text is styled when it has finished.
        if hasMarkedText() { unstyled = all } else { restyle(all) }
    }

    /// Called by the storage in the middle of an edit: only remembers where it was.
    nonisolated func textStorage(
        _ storage: NSTextStorage, didProcessEditing mask: NSTextStorageEditActions, range: NSRange, changeInLength delta: Int
    ) {
        MainActor.assumeIsolated {
            guard !isStyling else { return }
            guard let before = unstyled else { unstyled = range; return }
            let end = before.upperBound > range.location ? max(range.upperBound, before.upperBound + delta) : range.upperBound
            let start = min(before.location, range.location)
            unstyled = NSRange(location: start, length: max(end, start) - start)
        }
    }

    override func didChangeText() {
        super.didChangeText()
        finishChange()
    }

    override func unmarkText() {
        super.unmarkText()
        // Ending a composition is not always reported as a change.
        if unstyled != nil { finishChange() }
    }

    private func finishChange() {
        // Below the last line it is not text that changed.
        if look.pattern != nil { needsDisplay = true }
        if !hasMarkedText(), let range = unstyled {
            unstyled = nil
            // One more character: after a new line break, the paragraph behind it is new too.
            restyle(NSRange(location: range.location, length: range.length + 1))
            if paragraphs.length == 0 { setTypingStyle(typingStyle) }
        }
        onChange?()
        if !hasMarkedText(), let whenComposed {
            self.whenComposed = nil
            whenComposed()
        }
    }

    /// Everything that changes the text asks here. AppKit does not promise that for a text that is not editable, and a locked
    /// note must stay as it is.
    override func shouldChangeText(inRanges ranges: [NSValue], replacementStrings: [String]?) -> Bool {
        isEditable && super.shouldChangeText(inRanges: ranges, replacementStrings: replacementStrings)
    }

    /// Accepts what an input method has on the line, before a command changes the text.
    func commitComposition() {
        guard hasMarkedText() else { return }
        inputContext?.discardMarkedText()
        unmarkText()
    }

    // MARK: - Lines on the paper (F-40)

    override func draw(_ dirtyRect: NSRect) {
        if let pattern = look.pattern, look.veil == nil, !look.isPrinted { drawPattern(pattern, in: dirtyRect) }
        super.draw(dirtyRect)
    }

    /// Under each line of text, and on to the end of the note. Asks the layout and never changes it.
    private func drawPattern(_ pattern: PaperPattern, in dirty: NSRect) {
        guard let container = textContainer else { return }
        let height = look.lineHeight, origin = textContainerOrigin
        // Where a pen would put the letters: just under them, through the tails of g and y.
        let foot = min(height, look.baseline + (look.fontSize * 0.2).rounded())
        look.patternInk.setFill()
        func rule(_ y: CGFloat) { if y > dirty.minY - 1, y < dirty.maxY + 1 { NSRect(x: 0, y: y.rounded(), width: bounds.width, height: 1).fill(using: .sourceOver) } }

        let shown = dirty.offsetBy(dx: -origin.x, dy: -origin.y).insetBy(dx: 0, dy: -height)
        let glyphs = markers.glyphRange(forBoundingRect: shown, in: container)
        markers.enumerateLineFragments(forGlyphRange: glyphs) { line, _, _, _, _ in rule(origin.y + line.maxY - height + foot) }
        // Below the last line, which may be an empty one. Only when that is in sight: else a long note would be laid out whole.
        if glyphs.length == 0 || NSMaxRange(markers.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)) >= (string as NSString).length {
            markers.ensureLayout(for: container)
            var y = origin.y + (markers.extraLineFragmentRect.height > 0 ? markers.extraLineFragmentRect.minY : markers.usedRect(for: container).maxY)
            while y < min(bounds.maxY, dirty.maxY + height) {
                rule(y + foot)
                y += height
            }
        }
        guard pattern == .squares else { return }
        var x = origin.x.truncatingRemainder(dividingBy: height)
        while x < bounds.width {
            NSRect(x: x.rounded(), y: dirty.minY, width: 1, height: dirty.height).fill(using: .sourceOver)
            x += height
        }
    }

    // MARK: - Lists

    /// Applies the change as one step for undo. A click does not scroll: the cursor may be far from what the user sees.
    @discardableResult
    func apply(_ edit: TextEdit?, scrolls: Bool = true) -> Bool {
        guard let edit, isEditable else { return false }
        if !edit.replacements.isEmpty {
            breakUndoCoalescing()
            let ranges = edit.replacements.map { NSValue(range: $0.range) }
            guard shouldChangeText(inRanges: ranges, replacementStrings: edit.replacements.map(\.string)) else { return false }
            paragraphs.beginEditing()
            for replacement in edit.replacements.reversed() {
                paragraphs.replaceCharacters(in: replacement.range, with: replacement.string)
            }
            paragraphs.endEditing()
            didChangeText()
            breakUndoCoalescing()
        }
        setSelectedRange(edit.selection)
        if scrolls { scrollRangeToVisible(edit.selection) }
        return true
    }

    override func insertNewline(_ sender: Any?) {
        let style = typingStyle
        let isCalculated = !hasMarkedText() && apply(Calculation.result(
            in: string, selection: selectedRange(), grouping: locale.groupingSeparator ?? ",", decimal: locale.decimalSeparator ?? "."))
        if isCalculated { setTypingStyle(style) }
        // What is typed next is a step of its own, or its undo would take the result too.
        defer { if isCalculated { breakUndoCoalescing() } }
        guard !hasMarkedText(), apply(TableEditing.newline(in: string, selection: selectedRange())
            ?? ListEditing.newline(in: string, selection: selectedRange())) else {
            return super.insertNewline(sender)
        }
        setTypingStyle(style)
    }

    override func insertTab(_ sender: Any?) {
        guard !hasMarkedText(), apply(TableEditing.move(in: string, selection: selectedRange(), by: 1)
            ?? ListEditing.indent(in: string, selection: selectedRange(), by: 1)) else {
            return super.insertTab(sender)
        }
    }

    override func insertBacktab(_ sender: Any?) {
        // Without a level to take away there is nothing to do; the system would move the focus out of the text.
        guard !hasMarkedText() else { return super.insertBacktab(sender) }
        apply(TableEditing.move(in: string, selection: selectedRange(), by: -1)
            ?? ListEditing.indent(in: string, selection: selectedRange(), by: -1))
    }

    /// When the key was pressed; `nil` for one that is held down, or no key. Tests have no events and set their own.
    var keyTime: () -> TimeInterval? = {
        NSApp.currentEvent.flatMap { $0.type == .keyDown && !$0.isARepeat ? $0.timestamp : nil }
    }
    private var lastBackspace: TimeInterval?

    override func deleteBackward(_ sender: Any?) {
        let time = keyTime()
        defer { lastBackspace = time }
        guard !hasMarkedText(), let edit = ListEditing.backspace(in: string, selection: selectedRange()) else {
            return super.deleteBackward(sender)
        }
        // OpenKey and EVKey take letters back with Backspaces a few milliseconds apart. One too many must not take the
        // marker too. No person presses a key twice in 30 ms, and theirs would only have to be pressed once more.
        if let time, let lastBackspace, lastBackspace < time, time - lastBackspace < 0.03 { return }
        apply(edit)
    }

    override func insertText(_ string: Any, replacementRange: NSRange) {
        let selection = selectedRange()
        if string as? String == " ", !hasMarkedText(), replacementRange.location == NSNotFound, selection.length == 0,
           apply(ListEditing.autoformat(in: self.string, insertingSpaceAt: selection.location)) { return }
        leaveLink()
        super.insertText(string, replacementRange: replacementRange)
    }

    override func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        leaveLink()
        super.setMarkedText(string, selectedRange: selectedRange, replacementRange: replacementRange)
    }

    func toggleList(_ kind: LineKind) {
        commitComposition()
        apply(ListEditing.toggleList(kind, in: string, selection: selectedRange()))
    }

    func toggleDone() {
        commitComposition()
        apply(ListEditing.toggleCheckbox(in: string, at: selectedRange().location, selection: selectedRange()))
    }

    var currentLine: Line { ListEditing.line(in: string, at: selectedRange().location) }

    // MARK: - Checkboxes

    /// The character index of the checkbox at a point of this view.
    func checkbox(at point: NSPoint) -> Int? {
        guard paragraphs.length > 0, let container = textContainer else { return nil }
        let place = NSPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
        let glyph = markers.glyphIndex(for: place, in: container)
        let line = (paragraphs.string as NSString).paragraphRange(for: NSRange(location: markers.characterIndexForGlyph(at: glyph), length: 0))
        var found: Int?
        paragraphs.enumerateAttribute(.listMarker, in: line) { value, range, stop in
            guard let marker = (value as? Int).flatMap(ListMarker.init), marker == .todo || marker == .done else { return }
            // A finger's breadth around it still counts.
            if markers.markerRect(at: range.location).insetBy(dx: -4, dy: 0).contains(place) { found = range.location }
            stop.pointee = true
        }
        return found
    }

    override func mouseDown(with event: NSEvent) {
        if let index = checkbox(at: convert(event.locationInWindow, from: nil)) {
            commitComposition()
            apply(ListEditing.toggleCheckbox(in: string, at: index, selection: selectedRange()), scrolls: false)
        } else {
            super.mouseDown(with: event)
        }
    }

    private func picture(at point: NSPoint) -> ImageAttachment? {
        guard let layoutManager, let textContainer, let textStorage, textStorage.length > 0 else { return nil }
        let place = NSPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
        let glyph = NSRange(location: layoutManager.glyphIndex(for: place, in: textContainer), length: 1)
        guard layoutManager.boundingRect(forGlyphRange: glyph, in: textContainer).contains(place) else { return nil }
        return textStorage.attribute(.attachment, at: layoutManager.characterIndexForGlyph(at: glyph.location), effectiveRange: nil) as? ImageAttachment
    }

    /// Without what a note cannot keep (fonts, vertical text) or must not do (rewrite what was typed, F-20).
    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event)
        if let menu, let picture = picture(at: convert(event.locationInWindow, from: nil)) {
            let item = NSMenuItem(title: L("Copy Text from Picture"), action: #selector(NoteWindow.copyPictureText), keyEquivalent: "")
            item.target = window
            item.representedObject = picture.name
            menu.insertItem(item, at: 0)
            menu.insertItem(.separator(), at: 1)
        }
        for item in menu?.items ?? [] {
            if let submenu = item.submenu {
                for unwanted in submenu.items where unwanted.action.map(Self.unwantedCommands.contains) == true {
                    submenu.removeItem(unwanted)
                }
                if submenu.items.contains(where: { $0.action.map(Self.unwantedMenus.contains) == true }) { menu?.removeItem(item) }
            }
        }
        return menu
    }

    /// A submenu with one of these goes as a whole: Substitutions, Layout Orientation, Font.
    private static let unwantedMenus: Set<Selector> = [
        #selector(orderFrontSubstitutionsPanel(_:)), #selector(changeLayoutOrientation(_:)),
        #selector(NSFontManager.orderFrontFontPanel(_:)), #selector(NSFontManager.addFontTrait(_:)),
    ]
    /// The spelling panel hides while another app is active, which is nearly always.
    private static let unwantedCommands: Set<Selector> = [
        #selector(NSText.showGuessPanel(_:)), #selector(toggleAutomaticSpellingCorrection(_:)),
    ]

    override func setAccessibilityFocused(_ focused: Bool) {
        if focused { onKeyboardRequest?() }
        super.setAccessibilityFocused(focused)
    }
    override func accessibilityPerformPress() -> Bool {
        onKeyboardRequest?()
        return true
    }

    override func mouseMoved(with event: NSEvent) {
        if isEditable, checkbox(at: convert(event.locationInWindow, from: nil)) != nil { NSCursor.pointingHand.set() } else { super.mouseMoved(with: event) }
    }

    override func cursorUpdate(with event: NSEvent) {
        if isEditable, checkbox(at: convert(event.locationInWindow, from: nil)) != nil { NSCursor.pointingHand.set() } else { super.cursorUpdate(with: event) }
    }

    override func clicked(onLink link: Any, at index: Int) {
        if let id = ((link as? URL)?.relativeString ?? link as? String).flatMap(Markdown.noteID) {
            onOpenNote?(id)
            return
        }
        if let name = ((link as? URL)?.relativeString ?? link as? String).flatMap(Markdown.attachmentName) {
            onOpenFile?(name)
            return
        }
        guard let url = link as? URL ?? (link as? String).flatMap({ URL(string: $0) }), LinkPolicy.isSafe(url) else { return NSSound.beep() }
        NSWorkspace.shared.open(url)
    }

    // MARK: - Styles

    /// The style of the next typed character.
    var typingStyle: InlineStyle { InlineStyle(rawValue: typingAttributes[.inlineStyle] as? Int ?? 0) }

    private func setTypingStyle(_ style: InlineStyle) { typingAttributes = styler.attributes(style) }

    /// The parts of the selection that can have a style: no markers, no line breaks.
    private var selectedWords: [NSRange] {
        selectedRanges.map(\.rangeValue).filter { $0.length > 0 }.flatMap { selection in
            ListEditing.lines(in: string, covering: selection).compactMap { line in
                let words = NSRange(location: line.range.location + line.prefixLength, length: line.range.length - line.prefixLength)
                return words.intersection(selection).flatMap { $0.length > 0 ? $0 : nil }
            }
        }
    }

    /// The styles that all of the selection has, or the one of the next character.
    var currentStyle: InlineStyle {
        let words = selectedWords
        guard !words.isEmpty else { return typingStyle }
        var common = InlineStyle(rawValue: ~0)
        for range in words {
            paragraphs.enumerateAttribute(.inlineStyle, in: range) { value, _, _ in
                common.formIntersection(InlineStyle(rawValue: value as? Int ?? 0))
            }
        }
        return common
    }

    func toggle(_ style: InlineStyle) {
        commitComposition()
        let isOn = currentStyle.contains(style)
        guard selectedRange().length > 0 else {
            return setTypingStyle(isOn ? typingStyle.subtracting(style) : typingStyle.union(style))
        }
        changeAttributes(in: selectedWords) { range in
            paragraphs.enumerateAttribute(.inlineStyle, in: range) { value, part, _ in
                let old = InlineStyle(rawValue: value as? Int ?? 0)
                paragraphs.addAttribute(.inlineStyle, value: (isOn ? old.subtracting(style) : old.union(style)).rawValue, range: part)
            }
        }
    }

    private func changeAttributes(in ranges: [NSRange], _ change: (NSRange) -> Void) {
        guard !ranges.isEmpty, shouldChangeText(inRanges: ranges.map { NSValue(range: $0) }, replacementStrings: nil) else { return }
        paragraphs.beginEditing()
        ranges.forEach(change)
        paragraphs.endEditing()
        didChangeText()
    }

    /// Text typed at the end of a link is not part of it.
    private func leaveLink() {
        guard let link = typingAttributes[.namedLink] as? String else { return }
        let end = selectedRange().upperBound
        let next = end < paragraphs.length ? paragraphs.attribute(.namedLink, at: end, effectiveRange: nil) as? String : nil
        if next != link { setTypingStyle(typingStyle) }
    }

    // MARK: - Pasteboard

    override var writablePasteboardTypes: [NSPasteboard.PasteboardType] { [.rtf, .string] }

    override func writeSelection(to pasteboard: NSPasteboard, types: [NSPasteboard.PasteboardType]) -> Bool {
        let parts = selectedRanges.map(\.rangeValue).filter { $0.length > 0 }.map { paragraphs.attributedSubstring(from: $0) }
        guard !parts.isEmpty else { return false }
        let selection = NSMutableAttributedString()
        for part in parts {
            if selection.length > 0 { selection.append(NSAttributedString(string: "\n")) }
            selection.append(part)
        }
        let text = RichTextBridge.exported(selection)
        let all = NSRange(location: 0, length: text.length)
        let images = RichTextBridge.richText(from: selection).spans.filter { $0.image != nil }
        pasteboard.clearContents()
        if !images.isEmpty, let data = text.rtfd(from: all) { pasteboard.setData(data, forType: .rtfd) }
        if let data = text.rtf(from: all) { pasteboard.setData(data, forType: .rtf) }
        if images.count == 1, selection.length == 1,
           let file = (selection.attribute(.attachment, at: 0, effectiveRange: nil) as? ImageAttachment)?.url,
           let data = try? Data(contentsOf: file) { // Without the file the copy still has the text.
            pasteboard.setData(data, forType: .png)
        }
        // Our own form too, or cutting a file and pasting it elsewhere would leave only its name.
        let own = RichTextBridge.richText(from: selection)
        if own.spans.contains(where: { $0.link.map { Markdown.attachmentName(ofLink: $0) != nil || Markdown.noteID(ofLink: $0) != nil } == true }) {
            pasteboard.setString(Markdown.write(own), forType: Self.ownType)
        }
        let plain = text.string.replacingOccurrences(of: "\u{FFFC}", with: "")
        if !plain.isEmpty { pasteboard.setString(plain, forType: .string) }
        return true
    }

    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] { PasteReader.types }
    override var acceptableDragTypes: [NSPasteboard.PasteboardType] { PasteReader.types }

    override func readSelection(from pasteboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        guard isEditable else { return false }
        commitComposition()
        if let link = linkForSelection(from: pasteboard) {
            changeAttributes(in: selectedWords) { paragraphs.addAttribute(.namedLink, value: link, range: $0) }
            return true
        }
        if let own = pasteboard.string(forType: Self.ownType).map(Markdown.read),
           // Written by a copy of the app with another folder, it names files that are not here.
           own.attachments.allSatisfy({ FileManager.default.fileExists(atPath: imageURL($0).path) }) {
            insert(own)
            return true
        }
        guard let text = reader.read(pasteboard) else { return false }
        insert(text)
        return true
    }

    /// A web address on the pasteboard, when pasting it makes the selected words a link.
    private func linkForSelection(from pasteboard: NSPasteboard) -> String? {
        guard selectedRange().length > 0, let link = pasteboard.string(forType: .string).flatMap(WebAddress.only) else { return nil }
        let selection = (string as NSString).substring(with: selectedRange())
        return WebAddress.only(in: selection) == nil && !selection.contains("\n") ? link : nil
    }

    static let ownType = NSPasteboard.PasteboardType("io.github.trongvanphan.sticky-note.markdown")

    /// From the open panel.
    func insert(files: [URL]) {
        guard isEditable, let text = reader.read(files: files) else { return NSSound.beep() }
        commitComposition()
        insert(text)
    }

    /// Makes the selected words a link, or puts `title` there as one.
    func insertLink(_ address: String, title: String) {
        guard isEditable else { return NSSound.beep() }
        commitComposition()
        let words = selectedWords
        guard words.isEmpty else { return changeAttributes(in: words) { paragraphs.addAttribute(.namedLink, value: address, range: $0) } }
        insert(RichText(title, spans: [.init(range: NSRange(location: 0, length: (title as NSString).length), link: address)]))
    }

    /// Two columns, on lines of their own, with the first title selected.
    func insertTable() {
        guard isEditable else { return }
        commitComposition()
        setSelectedRange(NSRange(location: selectedRange().upperBound, length: 0))
        let line = currentLine, text = string as NSString
        if line.range.length > 0 { setSelectedRange(NSRange(location: line.range.upperBound, length: 0)) }
        let start = selectedRange().location + (line.range.length > 0 ? 1 : 0)
        let isLast = line.range.upperBound == text.length
        let title = L("Column %ld")
        insert(RichText((line.range.length > 0 ? "\n" : "")
            + TableEditing.table([[String(format: title, 1), String(format: title, 2)], ["", ""]]) + (isLast ? "\n" : "")))
        setSelectedRange(NSRange(location: start + 2, length: (String(format: title, 1) as NSString).length))
        scrollRangeToVisible(selectedRange())
    }

    override func paste(_ sender: Any?) {
        if !pasteWithoutLook(from: .general) { super.paste(sender) }
    }

    /// Command-V with the setting on. `false` when there is more than text, which is then pasted as always.
    func pasteWithoutLook(from pasteboard: NSPasteboard) -> Bool {
        guard pastesPlain(), pasteboard.string(forType: Self.ownType) == nil, PasteReader.isOnlyText(pasteboard) else { return false }
        // Before the selection is looked at.
        commitComposition()
        guard linkForSelection(from: pasteboard) == nil else { return false }
        pastePlainText(from: pasteboard)
        return true
    }

    override func pasteAsPlainText(_ sender: Any?) { pastePlainText(from: .general) }

    /// The characters and nothing else: no style, link or list of the other app (F-24). They get the style at the cursor.
    func pastePlainText(from pasteboard: NSPasteboard) {
        guard isEditable, var text = pasteboard.string(forType: .string) else { return }
        for lineBreak in ["\r\n", "\r", "\u{2028}", "\u{2029}"] { text = text.replacingOccurrences(of: lineBreak, with: "\n") }
        // Would count as an image, and there is none.
        text = text.replacingOccurrences(of: "\u{FFFC}", with: "")
        guard !text.isEmpty else { return }
        commitComposition()
        leaveLink()
        breakUndoCoalescing()
        // As typed, but not through our own `insertText`, which makes lists.
        super.insertText(text, replacementRange: selectedRange())
        breakUndoCoalescing()
    }

    /// Puts text in place of the selection, as one step for undo.
    func insert(_ text: RichText) {
        guard !text.string.isEmpty else { return }
        var range = selectedRange()
        let new = RichTextBridge.attributed(text, imageURL: imageURL)
        let line = currentLine
        let words = line.range.location + line.prefixLength
        let first = ListEditing.line(in: text.string, at: 0)
        if first.kind != .plain, line.kind != .plain, range.location == words {
            // Into an empty item: the pasted marker replaces the one that is there.
            range = NSRange(location: line.range.location, length: range.upperBound - line.range.location)
        } else if first.kind != .plain, range.location > line.range.location {
            new.deleteCharacters(in: NSRange(location: 0, length: first.prefixLength))
        }
        if text.string == "\u{FFFC}" {
            // An image gets a line of its own.
            if range.location > words { new.insert(NSAttributedString(string: "\n"), at: 0) }
            let next = range.upperBound < paragraphs.length ? (string as NSString).character(at: range.upperBound) : 0
            if next != 10 { new.append(NSAttributedString(string: "\n")) }
        }
        breakUndoCoalescing()
        guard shouldChangeText(in: range, replacementString: new.string) else { return }
        paragraphs.replaceCharacters(in: range, with: new)
        didChangeText()
        let end = NSRange(location: range.location + new.length, length: 0)
        setSelectedRange(end)
        scrollRangeToVisible(end)
        breakUndoCoalescing()
    }

    // MARK: - Keys

    /// The menu had the keys first. When it leaves them, the command is disabled just now, and they must not do what macOS does with
    /// them in a text: Control-K deletes the rest of the line.
    override func keyDown(with event: NSEvent) {
        if isCommand(event) { NSSound.beep() } else { super.keyDown(with: event) }
    }

    override func cancelOperation(_ sender: Any?) { onEscape?() }

    override func deleteToBeginningOfLine(_ sender: Any?) {
        if selectedRange() == NSRange(location: 0, length: 0) { onDeleteNote?() } else { super.deleteToBeginningOfLine(sender) }
    }
}
