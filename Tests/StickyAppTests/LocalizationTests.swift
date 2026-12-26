import Foundation
import Testing
@testable import StickyApp

private let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

/// Every `L("…")` in Sources, with the file it is in.
private func keysInCode() throws -> [String: String] {
    var keys: [String: String] = [:]
    let files = try #require(FileManager.default.enumerator(at: root.appendingPathComponent("Sources"), includingPropertiesForKeys: nil))
    for case let file as URL in files where file.pathExtension == "swift" {
        let code = try String(contentsOf: file, encoding: .utf8)
        for match in code.matches(of: /\bL\("((?:[^"\\]|\\.)*)"\)/) {
            let key = String(match.1).replacingOccurrences(of: "\\\"", with: "\"").replacingOccurrences(of: "\\n", with: "\n")
            keys[key] = file.lastPathComponent
        }
    }
    return keys
}

private func strings(_ language: String) throws -> [String: String] {
    let file = root.appendingPathComponent("Resources/\(language).lproj/Localizable.strings")
    return try #require(PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: nil) as? [String: String])
}

/// The system reads the title of the service from files of its own (F-25).
@Test func theServiceHasATitleInEveryLanguageAndAMethod() throws {
    let info = try #require(PropertyListSerialization.propertyList(
        from: Data(contentsOf: root.appendingPathComponent("Resources/Info.plist")), format: nil) as? [String: Any])
    let service = try #require((info["NSServices"] as? [[String: Any]])?.first)
    let title = try #require((service["NSMenuItem"] as? [String: String])?["default"])
    #expect(title == "New Sticky Note")
    for language in try #require(info["CFBundleLocalizations"] as? [String]) {
        let file = root.appendingPathComponent("Resources/\(language).lproj/ServicesMenu.strings")
        let strings = try #require(PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: nil) as? [String: String])
        #expect(strings[title]?.isEmpty == false, "\(language)")
    }
    let message = try #require(service["NSMessage"] as? String)
    #expect(SelectionService.instancesRespond(to: Selector("\(message):userData:error:")))
}

/// F-19: a Mac set to a language we do not have shows English, not Vietnamese.
@Test(arguments: [("fr-FR", "en"), ("ja-JP", "en"), ("en-GB", "en"), ("vi-VN", "vi")])
func anyOtherLanguageGetsEnglish(system: String, expected: String) throws {
    let info = try #require(PropertyListSerialization.propertyList(
        from: Data(contentsOf: root.appendingPathComponent("Resources/Info.plist")), format: nil) as? [String: Any])
    #expect(info["CFBundleDevelopmentRegion"] as? String == "en")
    let ours = try #require(info["CFBundleLocalizations"] as? [String])
    #expect(Bundle.preferredLocalizations(from: ours, forPreferences: [system]).first == expected)
}

private func specifiers(_ text: String) -> [String] { text.matches(of: /%(?:\d+\$)?(?:@|l*d|%)/).map { String($0.0) }.sorted() }

@Test func everyTextHasAVietnameseLine() throws {
    let vietnamese = try strings("vi")
    for (key, file) in try keysInCode().sorted(by: { $0.key < $1.key }) {
        #expect(vietnamese[key]?.isEmpty == false, "\(file): “\(key)” has no line in vi.lproj")
    }
}

@Test func noTranslationIsLeftOver() throws {
    let keys = try keysInCode()
    for language in ["en", "vi"] {
        for key in try strings(language).keys.sorted() { #expect(keys[key] != nil, "\(language).lproj: nothing uses “\(key)”") }
    }
}

@Test func translationsTakeTheSameValuesAsTheirKeys() throws {
    for language in ["en", "vi"] {
        for (key, text) in try strings(language) { #expect(specifiers(key) == specifiers(text), "\(language).lproj: “\(key)”") }
    }
}

@Test func englishHoldsOnlyWhatDiffersFromItsKey() throws {
    for (key, text) in try strings("en") { #expect(key != text, "en.lproj: “\(key)”") }
}

/// A text built from pieces would escape the other tests.
@Test func everyTextIsWrittenOut() throws {
    let files = try #require(FileManager.default.enumerator(at: root.appendingPathComponent("Sources/StickyApp"), includingPropertiesForKeys: nil))
    for case let file as URL in files where file.pathExtension == "swift" {
        for line in try String(contentsOf: file, encoding: .utf8).split(separator: "\n") where !line.contains("func L(") {
            for match in line.matches(of: /\bL\((?!")/) { Issue.record("\(file.lastPathComponent): \(line[match.range.lowerBound...])") }
        }
    }
}
