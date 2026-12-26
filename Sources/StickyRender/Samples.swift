import CoreGraphics
import Foundation
import StickyApp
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
    var pattern: PaperPattern?
    var app: String?

    var note: Note {
        Note(paper: paper, layer: layer, frame: CGRect(origin: .zero, size: size), isCollapsed: isCollapsed,
             isTranslucent: isTranslucent, fontSize: fontSize, pattern: pattern, app: app)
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

extension Sample {
    /// The two Vietnamese notes of the first picture, for readers of English.
    static let week = Sample(paper: .mint, text: """
        **This week**
        - [x] Renew the passport
        - [x] Book the train to Rome
        - [ ] Pay the electricity bill
        - [ ] Dentist for Emma
          - [ ] Thursday, ==15:30==

        Bring the *insurance card*
        """)
    static let recipe = Sample(paper: .peach, text: """
        **Tomato soup for 4**
        - 1 kg ripe tomatoes
        - Garlic, olive oil
          - roast them *slowly*
        - Basil, a pinch of sugar
        - Bread for the table

        In the oven ==at least 45 min==.
        """)

    /// Tables, files and a recording (F-31 to F-33), also in a note that is too narrow for its table.
    @MainActor static func tables(in scene: Scene) {
        let id = "8C0B6B0E-4B0B-4C39-9C5E-0F6A3B1D2E4F"
        scene.draw(Sample(paper: .mint, text: """
            **Đi chợ**
            | Món | Tiền |
            | --- | --- |
            | Rau muống | 15.000 |
            | Thịt ba chỉ | 90.000 |
            | ==Ớt== | 5.000 |

            Còn lại 40.000
            """), at: CGPoint(x: 40, y: 36))
        let files = Sample(paper: .peach, text: """
            **Họp dự án**
            [Hợp đồng thuê nhà.pdf](../attachments/\(id).pdf)
            [Ghi âm 26 thg 12, 2026 lúc 10:32](../attachments/\(id).m4a)

            - [ ] Đọc lại trang 3
            - [x] [Trang web](https://example.com)
            """)
        NotePictures.recording(files.note, body: files.body, dark: scene.isDark).map { scene.draw($0, at: CGPoint(x: 324, y: 36)) }
        scene.draw(Sample(paper: .sky, text: """
            | Ngày | Việc | Ai |
            | --- | --- | --- |
            | T2 | Họp | Linh |
            | T3 | Gửi báo giá | |
            |  |  |  |
            """, fontSize: 13), at: CGPoint(x: 608, y: 36))
        scene.draw(Sample(paper: .graphite, text: """
            | Tên | Địa chỉ | Điện thoại |
            | --- | --- | --- |
            | Phòng khám | 12 Lê Lợi, Huế | 0234 555 0199 |
            """), at: CGPoint(x: 892, y: 36))
    }

    /// Lines on the paper (F-40), and a note that shows with an app (F-38).
    @MainActor static func patterns(in scene: Scene) {
        for (index, paper) in [Paper.yellow, .mint, .sand, .graphite].enumerated() {
            var sample = Sample.paper(paper)
            sample.pattern = index % 2 == 0 ? .ruled : .squares
            if index == 1 { sample.app = "com.apple.Safari" }
            if index == 3 { sample.fontSize = 18 }
            scene.draw(sample, at: CGPoint(x: 40 + CGFloat(index) * 284, y: 36), showsControls: index == 1)
        }
    }
}
