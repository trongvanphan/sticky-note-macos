import AppKit
import StickyCore
import Testing
import UniformTypeIdentifiers
@testable import StickyApp

@MainActor @Suite struct ImporterTests {
    private func importer(_ body: @MainActor (Importer, NoteStore, _ folder: URL) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("StickyImport-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try withStore { store in
            try withPreferences { preferences in
                preferences.newNotePaper = .mint
                try body(Importer(store: store, preferences: preferences), store, folder)
            }
        }
    }
    private func picture() throws -> Data {
        let image = NSImage(size: NSSize(width: 4, height: 4), flipped: false) { NSColor.red.setFill(); $0.fill(); return true }
        return try #require(image.tiffRepresentation)
    }

    /// The types of real files, as the panel compares them: a type made from the extension "rtfd" matches no RTFD file.
    @Test func thePanelLetsEveryKindOfFileAndFolderBeChosen() throws {
        try importer { _, _, folder in
            for name in Importer.extensions.map({ "note." + $0 }) + ["Stickies"] {
                let file = folder.appendingPathComponent(name)
                if name.hasSuffix(".rtfd") || name == "Stickies" {
                    try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
                } else {
                    try Data("x".utf8).write(to: file)
                }
                let type = try #require(file.resourceValues(forKeys: [.contentTypeKey]).contentType)
                #expect(Importer.contentTypes.contains { type.conforms(to: $0) }, "\(name) is \(type.identifier)")
            }
        }
    }

    @Test func aFolderOfFilesBecomesClosedNotes() throws {
        try importer { importer, store, folder in
            try Data("Mua đồ ăn 🥚\r\ndòng hai\r\n".utf8).write(to: folder.appendingPathComponent("a.txt"))
            try Data("**đậm**\n- [x] xong\n".utf8).write(to: folder.appendingPathComponent("b.md"))
            try Data("\n\n".utf8).write(to: folder.appendingPathComponent("empty.txt"))
            try Data("x".utf8).write(to: folder.appendingPathComponent("c.pages"))
            let result = importer.importFiles([folder])
            #expect(result.failed.isEmpty)
            #expect(result.imported.map { store.body(of: $0).string } == ["Mua đồ ăn 🥚\ndòng hai", "đậm\n☑ xong"])
            #expect(store.notes.allSatisfy { !$0.isOpen && $0.paper == .mint })
        }
    }

    @Test func aNoteIsAsOldAsItsFile() throws {
        try importer { importer, store, folder in
            let file = folder.appendingPathComponent("a.txt")
            try Data("x".utf8).write(to: file)
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_000_000)], ofItemAtPath: file.path)
            let id = try #require(importer.importFiles([file]).imported.first)
            #expect(store[id]?.modified == Date(timeIntervalSince1970: 1_000_000))
        }
    }

    @Test func aFileThatCannotBeReadDoesNotStopTheOthers() throws {
        try importer { importer, _, folder in
            let missing = folder.appendingPathComponent("missing.txt"), good = folder.appendingPathComponent("good.txt")
            try Data("good".utf8).write(to: good)
            let result = importer.importFiles([missing, good])
            #expect(result.failed == [missing] && result.imported.count == 1)
        }
    }

    @Test func aDamagedUTF8FileIsReportedNotGarbled() throws {
        try importer { importer, _, folder in
            let whole = Data("Tiếng Việt có dấu".utf8)
            var broken = whole
            broken[broken.count / 2] = 0xFF
            let files = [
                "broken.txt": broken, "broken.md": broken,
                "cut.txt": Data("Tiếng Việt".utf8).dropLast(2), "cut early.txt": Data("Tiế".utf8).dropLast(1),
            ]
            for (name, data) in files { try data.write(to: folder.appendingPathComponent(name)) }
            let result = importer.importFiles([folder])
            #expect(result.imported.isEmpty)
            #expect(Set(result.failed.map(\.lastPathComponent)) == Set(files.keys))
        }
    }

    @Test func otherEncodingsAreStillRead() throws {
        try importer { importer, store, folder in
            @MainActor func read(_ text: String, as encoding: String.Encoding) throws -> String? {
                let file = folder.appendingPathComponent(UUID().uuidString + ".txt")
                try #require(text.data(using: encoding)).write(to: file)
                return importer.importFiles([file]).imported.first.map { store.body(of: $0).string }
            }
            let french = "Le café est « prêt » à côté"
            let utf16 = try read("Tiếng Việt", as: .utf16), latin = try read(french, as: .isoLatin1), short = try read("voilà", as: .isoLatin1)
            #expect(utf16 == "Tiếng Việt")
            #expect(latin == french)
            // Which code page the system takes these for is its own affair; they only must not count as damaged UTF-8.
            #expect(short != nil)
            let vietnamese = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.windowsVietnamese.rawValue)))
            let old = try read("Ti\u{EA}\u{301}ng Vi\u{EA}\u{323}t, \u{111}\u{1B0}\u{1A1}\u{300}ng", as: vietnamese)
            #expect(old != nil)
        }
    }

    @Test func richTextFromStickiesKeepsStylesListsAndImages() throws {
        try importer { importer, store, folder in
            func list(_ formats: NSTextList.MarkerFormat...) -> NSParagraphStyle {
                let style = NSMutableParagraphStyle()
                style.textLists = formats.map { NSTextList(markerFormat: $0, options: 0) }
                return style
            }
            let text = NSMutableAttributedString(string: "Việc ", attributes: [.font: NSFont.systemFont(ofSize: 18)])
            text.append(NSAttributedString(string: "gấp", attributes: [.font: NSFont.boldSystemFont(ofSize: 18)]))
            text.append(NSAttributedString(string: " cũ", attributes: [.strikethroughStyle: 1, .underlineStyle: 1]))
            text.append(NSAttributedString(string: " trang", attributes: [.link: URL(string: "https://example.com/a")!, .underlineStyle: 1]))
            text.append(NSAttributedString(string: "\n"))
            text.append(NSAttributedString(string: "\t•\tmột\n", attributes: [.paragraphStyle: list(.disc)]))
            text.append(NSAttributedString(string: "\t⁃\thai 🥚\n", attributes: [.paragraphStyle: list(.disc, .hyphen)]))
            let attachment = NSTextAttachment(fileWrapper: FileWrapper(regularFileWithContents: try picture()))
            attachment.fileWrapper?.preferredFilename = "p.tiff"
            text.append(NSAttributedString(attachment: attachment))
            let file = folder.appendingPathComponent("note.rtfd")
            try #require(text.rtfdFileWrapper(from: NSRange(location: 0, length: text.length), documentAttributes: [:]))
                .write(to: file, originalContentsURL: nil)

            let result = importer.importFiles([folder])
            let body = store.body(of: try #require(result.imported.first))
            #expect(result.imported.count == 1 && result.failed.isEmpty)
            #expect(body.string == "Việc gấp cũ trang\n• một\n\t• hai 🥚\n\u{FFFC}")
            #expect(body.spans.dropLast() == [
                .init(range: NSRange(location: 5, length: 3), style: .bold),
                .init(range: NSRange(location: 8, length: 3), style: [.strikethrough, .underline]),
                .init(range: NSRange(location: 11, length: 6), link: "https://example.com/a"),
            ])
            let name = try #require(body.spans.last?.image)
            #expect(NSImage(contentsOf: store.imageURL(name))?.isValid == true)
        }
    }

    /// Its text comes in all the same. Without a word, somebody would throw the original away.
    @Test func picturesThatCannotBeStoredAreToldOnce() throws {
        try importer { importer, store, folder in
            for name in ["a.rtfd", "b.rtfd"] {
                let text = NSMutableAttributedString(string: "Việc ")
                let attachment = NSTextAttachment(fileWrapper: FileWrapper(regularFileWithContents: try picture()))
                attachment.fileWrapper?.preferredFilename = "p.tiff"
                text.append(NSAttributedString(attachment: attachment))
                try #require(text.rtfdFileWrapper(from: NSRange(location: 0, length: text.length), documentAttributes: [:]))
                    .write(to: folder.appendingPathComponent(name), originalContentsURL: nil)
            }
            let attachments = store.imageURL("x").deletingLastPathComponent()
            try? FileManager.default.removeItem(at: attachments)
            try Data().write(to: attachments)
            var told: [any Error] = []
            store.onError = { told.append($0) }

            let result = importer.importFiles([folder])
            #expect(result.failed.isEmpty)
            #expect(result.imported.map { store.body(of: $0).string.trimmingCharacters(in: .whitespaces) } == ["Việc", "Việc"])
            #expect(told.filter { $0 is NoteStore.AttachmentError }.count == 1 && told.count == 1)
        }
    }

    @Test func aStyleOverTheFinalLineBreakIsNotLost() throws {
        try importer { importer, _, _ in
            let text = NSAttributedString(string: "đậm\n\n", attributes: [
                .font: NSFont.boldSystemFont(ofSize: 18), .link: URL(string: "https://example.com/a")!,
            ])
            #expect(importer.richText(text) == RichText("đậm", spans: [
                .init(range: NSRange(location: 0, length: 3), style: .bold, link: "https://example.com/a"),
            ]))
        }
    }

    @Test func zeroCharactersAreLeftOut() throws {
        try importer { importer, store, folder in
            for name in ["a.txt", "b.md"] { try Data("m\0ột **hai\0**".utf8).write(to: folder.appendingPathComponent(name)) }
            let result = importer.importFiles([folder])
            #expect(result.imported.map { store.body(of: $0).string } == ["một **hai**", "một hai"])
        }
    }

    @Test func markersInTheTextAreNotDoubled() throws {
        try importer { importer, _, _ in
            @MainActor func expect(_ text: NSAttributedString, _ expected: String) {
                let result = importer.richText(text).string
                #expect(result == expected)
            }
            let style = NSMutableParagraphStyle()
            style.textLists = [NSTextList(markerFormat: .disc, options: 0)]
            expect(NSAttributedString(string: "\t•\tmột\n\t•\thai", attributes: [.paragraphStyle: style]), "• một\n• hai")
            expect(NSAttributedString(string: "một\nhai", attributes: [.paragraphStyle: style]), "• một\n• hai")
            style.textLists = [NSTextList(markerFormat: .init("{decimal}."), options: 0)]
            expect(NSAttributedString(string: "một\nhai", attributes: [.paragraphStyle: style]), "1. một\n2. hai")
        }
    }

    @Test func whatIsExportedCanBeImported() throws {
        try importer { importer, store, folder in
            let name = try store.addImage(#require(NSBitmapImageRep(data: picture())?.representation(using: .png, properties: [:])))
            let body = RichText("Ảnh \u{FFFC} đẹp", spans: [.init(range: NSRange(location: 4, length: 1), image: name),
                                                            .init(range: NSRange(location: 6, length: 3), style: .bold)])
            store.create(Note(), body: body)
            let count = try store.export(to: folder)
            #expect(count == 1)
            let id = try #require(importer.importFiles([folder]).imported.first)
            let copy = store.body(of: id)
            #expect(copy.string == body.string && copy.spans.last == body.spans.last)
            let copied = try #require(copy.spans.first?.image)
            #expect(copied != name && FileManager.default.fileExists(atPath: store.imageURL(copied).path))
        }
    }

    /// Ours are named by an id. One that somebody put into a note by hand can have any name, and is then written as `](<…>)`.
    @Test func anImageWithASpaceInItsNameComesBackToo() throws {
        try importer { importer, store, folder in
            let png = try #require(NSBitmapImageRep(data: picture())?.representation(using: .png, properties: [:]))
            for name in ["my photo (1).png", "photo.png"] {
                try png.write(to: store.imageURL(name))
                store.create(Note(), body: RichText("Ảnh \u{FFFC}", spans: [.init(range: NSRange(location: 4, length: 1), image: name)]))
            }
            #expect(try store.export(to: folder) == 2)
            let imported = importer.importFiles([folder]).imported
            #expect(imported.count == 2)
            for id in imported {
                let copy = store.body(of: id)
                #expect(copy.string == "Ảnh \u{FFFC}")
                let name = try #require(copy.spans.first?.image)
                #expect(try Data(contentsOf: store.imageURL(name)) == png)
            }
        }
    }

    /// Someone who writes about Markdown types such an address as text. It is no image and must stay as it was typed.
    @Test func textThatLooksLikeTheAddressOfAnImageIsNotChanged() throws {
        try importer { importer, store, folder in
            let text = #"""
                Cú pháp 🥚 ![](<attachments/ảnh 1.png>) và [a](attachments/x.png)
                ![](<../attachments/ảnh 1.png>) và [a](../attachments/x.png)
                \](attachments/x.png) và \\](../attachments/x.png)
                """#
            store.create(Note(), body: RichText(text))
            #expect(try store.export(to: folder) == 1)
            let id = try #require(importer.importFiles([folder]).imported.first)
            #expect(store.body(of: id) == RichText(text))
        }
    }

    /// The folder may hold a picture of somebody else, or an earlier state of a PDF that was marked up since.
    @Test func anExportDoesNotShowAnotherFileOfTheSameName() throws {
        try importer { importer, store, folder in
            let pdf = "0F0E0D0C-0B0A-4908-8706-050403020100.pdf"
            let images = folder.appendingPathComponent("attachments")
            try FileManager.default.createDirectory(at: images, withIntermediateDirectories: true)
            for name in ["ảnh 1.png", pdf] {
                try Data("theirs".utf8).write(to: images.appendingPathComponent(name))
                try Data("ours".utf8).write(to: store.imageURL(name))
            }
            let body = RichText("Ảnh \u{FFFC} tệp", spans: [
                .init(range: NSRange(location: 4, length: 1), image: "ảnh 1.png"),
                .init(range: NSRange(location: 6, length: 3), link: "../attachments/" + pdf),
            ])
            for _ in 1...2 { store.create(Note(), body: body) }
            #expect(try store.export(to: folder) == 2)

            for name in ["ảnh 1.png", pdf] {
                #expect(try Data(contentsOf: images.appendingPathComponent(name)) == Data("theirs".utf8))
            }
            // Two notes with the same image share one copy, as they do in the app.
            #expect(try FileManager.default.contentsOfDirectory(atPath: images.path).count == 4)
            let imported = importer.importFiles([folder]).imported
            #expect(imported.count == 2)
            for id in imported {
                let copy = store.body(of: id)
                #expect(copy.string == "Ảnh \u{FFFC} tệp")
                #expect(copy.attachments.count == 2)
                for name in copy.attachments { #expect(try Data(contentsOf: store.imageURL(name)) == Data("ours".utf8)) }
            }
        }
    }

    /// The backslash is written as two, and the bracket behind them still ends the words of the link.
    @Test func aFileWhoseTitleEndsInABackslashComesBack() throws {
        try importer { importer, store, folder in
            let pdf = "0F0E0D0C-0B0A-4908-8706-050403020100.pdf"
            try Data("pdf".utf8).write(to: store.imageURL(pdf))
            store.create(Note(), body: RichText("tệp\\", spans: [.init(range: NSRange(location: 0, length: 4), link: "../attachments/" + pdf)]))
            #expect(try store.export(to: folder) == 1)
            #expect(try String(contentsOf: folder.appendingPathComponent("tệp.md"), encoding: .utf8) == #"[tệp\\](attachments/\#(pdf))"#)
            let copy = store.body(of: try #require(importer.importFiles([folder]).imported.first))
            #expect(copy.string == "tệp\\")
            let name = try #require(copy.attachments.first)
            #expect(try Data(contentsOf: store.imageURL(name)) == Data("pdf".utf8))
        }
    }

    @Test func aSecondExportUsesTheImagesThatAreThere() throws {
        try importer { _, store, folder in
            try Data("ảnh".utf8).write(to: store.imageURL("ảnh 1.png"))
            store.create(Note(), body: RichText("\u{FFFC}", spans: [.init(range: NSRange(location: 0, length: 1), image: "ảnh 1.png")]))
            for _ in 1...2 { #expect(try store.export(to: folder) == 1) }
            #expect(try FileManager.default.contentsOfDirectory(atPath: folder.appendingPathComponent("attachments").path).count == 1)
        }
    }

    @Test func anImageThatIsMissingIsLeftOut() throws {
        try importer { importer, store, folder in
            let file = folder.appendingPathComponent("a.md")
            try Data("một ![](../attachments/none.png) hai **ba**".utf8).write(to: file)
            let body = store.body(of: try #require(importer.importFiles([file]).imported.first))
            #expect(body == RichText("một  hai ba", spans: [.init(range: NSRange(location: 9, length: 2), style: .bold)]))
        }
    }
}
