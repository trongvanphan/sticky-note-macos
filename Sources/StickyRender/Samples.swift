import CoreGraphics
import Foundation
import StickyCore

/// One note to draw. The text is written as it would be in its file.
struct Sample {
    var paper: Paper
    var text: String
    var size = CGSize(width: 260, height: 240)
    var layer = Layer.desktop
    var fontSize: CGFloat = 14
    var design = "system"
    var isCollapsed = false
    var isTranslucent = false

    var note: Note {
        Note(paper: paper, layer: layer, frame: CGRect(origin: .zero, size: size), isCollapsed: isCollapsed,
             isTranslucent: isTranslucent, fontSize: fontSize)
    }
    var body: RichText { Markdown.read(text) }

    static func paper(_ paper: Paper) -> Sample {
        switch paper {
        case .yellow: Sample(paper: paper, text: """
            **Saturday**
            - [x] Water the plants
            - [x] Call grandma
            - [ ] Bread, eggs, coriander
            - [ ] Pick up the bike
              - [ ] ==new brake pads==

            Train leaves at 16:40
            """)
        case .peach: Sample(paper: paper, text: """
            **Bún chả cho 4 người**
            - 600 g thịt ba chỉ
            - Nước mắm, đường, giấm
              - pha *thật loãng*
            - Rau thơm, tía tô
            - 1 kg bún tươi

            Ướp thịt ==ít nhất 2 tiếng==.
            """)
        case .pink: Sample(paper: paper, text: """
            **Linh’s birthday**
            Saturday 14th, 7 pm

            - [x] Book the table
            - [ ] Card, everyone signs
            - [ ] Flowers: *peonies*, not roses

            Ideas: [the ceramics shop](https://example.com)
            """)
        case .lilac: Sample(paper: paper, text: """
            **Talk outline**
            - Why small tools last
              - one job
              - no waiting
            - The demo, ==2 minutes==
            - Questions

            Slides: www.example.com/talk
            """)
        case .sky: Sample(paper: paper, text: """
            **Stand-up**
            - [x] Fix the export
            - [x] Review Minh’s branch
            - [ ] Reply to the design team
            - [ ] Release notes

            Blocked: ~~staging~~ the certificate
            """)
        case .mint: Sample(paper: paper, text: """
            **Việc tuần này**
            - [x] Gia hạn hộ chiếu
            - [x] Đặt vé tàu đi Huế
            - [ ] Nộp tiền điện
            - [ ] Khám răng cho bé
              - [ ] thứ Năm, ==15:30==

            Nhớ mang *sổ khám bệnh*
            """)
        case .sand: Sample(paper: paper, text: """
            “We are what we repeatedly do.”

            Read this again in March. *Then* decide about the flat.

            - light in the morning
            - 20 minutes to the office
            - the ==quiet== street
            """)
        case .graphite: Sample(paper: paper, text: """
            **Deploy**
            - tag, then wait for CI
            - migrate before the switch
              - takes about 40 s
            - watch errors for ==10 min==

            Rollback: <u>keep the old set</u>
            """)
        }
    }
}
