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

@Test func inkIsReadableOnAnyPicture() {
    let (black, white) = (RGB(0x000000), RGB(0xFFFFFF))
    for paper in Paper.allCases {
        for (tone, least) in [(paper.tone(dark: false), 0.7), (paper.tone(dark: true), 0.5)] {
            for contrast in [4.5, 7] {
                let veil = tone.veil(darkest: black, lightest: white, contrast: contrast)
                #expect(veil < 1, "\(paper): the picture can still be seen")
                for gray in stride(from: 0.0, through: 1, by: 0.05) {
                    let part = tone.background.over(RGB(red: gray, green: gray, blue: gray), alpha: veil)
                    #expect(part.contrast(with: tone.ink) >= contrast, "\(paper) \(gray)")
                }
            }
            #expect(tone.veil(darkest: tone.background, lightest: tone.background) == least)
        }
    }
}
