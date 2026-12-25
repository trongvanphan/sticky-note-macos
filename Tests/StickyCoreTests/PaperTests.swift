import Testing
@testable import StickyCore

@Test func inkIsReadableOnEveryPaper() {
    for paper in Paper.allCases {
        for dark in [false, true] {
            let tone = paper.tone(dark: dark)
            #expect(tone.ink.contrast(with: tone.background) >= 7, "\(paper) dark: \(dark)")
            #expect(tone.secondaryInk.contrast(with: tone.background) >= 4.5, "\(paper) dark: \(dark)")
            #expect(tone.ink.contrast(with: tone.highlight) >= 4.5, "\(paper) dark: \(dark)")
        }
    }
    #expect(Paper.printed.ink.contrast(with: Paper.printed.background) >= 7)
    #expect(Paper.printed.secondaryInk.contrast(with: Paper.printed.background) >= 4.5)
    #expect(Paper.printed.ink.contrast(with: Paper.printed.highlight) >= 4.5)
}
