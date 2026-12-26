#!/usr/bin/env python3
"""Draws context/00-product/diagrams/*.svg and the English ones in en/ beside them.
Run: python3 .claude/skills/update-guide/diagrams.py <folder with diagkit.py>

Each picture is described once, with Vietnamese labels; english.py has the English of every label. Every statement in a
picture comes from the sources named at its bottom: change both together. Each file stands alone: no script, no font, no
colour theme to load.
"""
import html
import pathlib
import re
import sys

sys.path.insert(0, sys.argv[1])
import diagkit  # noqa: E402
from diagkit import CSS  # noqa: E402

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from english import ENGLISH, SAME  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[3]
OUT = ROOT / 'context/00-product/diagrams'
W = 1000
VIETNAMESE = re.compile('[à-ãè-êìíò-õùúýăđĩũơưạ-ỹ]', re.I)

language = 'vi'
used, missing = set(), set()


def say(value):
    """A label in the language that is being drawn, also inside lists and legends."""
    if isinstance(value, dict):
        return {key: say(text) for key, text in value.items()}
    if isinstance(value, (list, tuple)):
        return type(value)(say(item) for item in value)
    if language == 'vi' or not isinstance(value, str):
        return value
    if value in ENGLISH:
        used.add(value)
    elif VIETNAMESE.search(value):
        missing.add(value)
    return ENGLISH.get(value, value)


def translated(kind):
    """The class of the kit, with every label passed through say()."""
    class Picture(kind):
        def __init__(self, *args, **options):
            super().__init__(*say(args), lang=language, **say(options))

    def method(name):
        original = getattr(kind, name)
        return lambda self, *args, **options: original(self, *say(args), **say(options))
    # Only for the calls below. A kit class that calls its own node() with a finished label finds nothing to translate.
    for name in ('zone', 'node', 'text', 'edge', 'frame', 'msg', 'ret', 'self_', 'outcome'):
        if hasattr(kind, name):
            setattr(Picture, name, method(name))
    return Picture


Arch, Sequence, Swimlane = map(translated, (diagkit.Arch, diagkit.Sequence, diagkit.Swimlane))


def overview():
    d = Arch(W, 440, 'Sticky Note hoạt động thế nào', 'Ba cách gọi app, ghi chú trên màn hình, Thư viện và thư mục trên máy.',
             legend={'user': 'Bạn', 'core': 'Phần của app', 'data': 'Tệp trên máy bạn', 'ext': 'Ở ngoài cửa sổ của app',
                     'warn': 'Lời nhắc', 'e:': 'Bạn làm', 'e:acc': 'Tự động lưu', 'e:dash': 'Tự động hoặc tùy chọn',
                     'shape:pill': '', 'shape:cylinder': ''})
    d.zone(180, 20, 240, 400, 'Gọi app từ bất cứ đâu')
    d.zone(465, 20, 265, 400, 'Sticky Note', tone='core')
    d.zone(765, 20, 220, 400, 'Trên máy Mac của bạn', tone='data')
    d.node('you', 15, 180, 130, 64, 'Bạn', 'đang làm việc khác', 'user', role='person')
    d.node('keys', 198, 60, 204, 92, 'Ba phím tắt', '⌃⌥N ghi chú mới\n⌃⌥S xem nhanh\n⌃⌥L Thư viện', 'ext')
    d.node('bar', 198, 172, 204, 80, 'Biểu tượng thanh menu', 'lệnh của app, danh sách\nghi chú đang mở', 'ext')
    d.node('svc', 198, 310, 204, 80, 'Menu Dịch vụ', 'bôi đen chữ ở app khác,\ntạo thành ghi chú', 'ext')
    d.node('note', 485, 100, 210, 88, 'Ghi chú', 'chữ, danh sách việc, bảng,\nảnh, PDF, ghi âm; 3 lớp', 'core')
    d.node('lib', 485, 244, 210, 72, 'Thư viện', 'tìm kiếm, ghi chú đã đóng,\nđã xóa trong 30 ngày', 'core')
    d.node('rem', 485, 342, 210, 62, 'Lời nhắc', 'đến giờ, ghi chú tự nổi lên', 'warn')
    d.node('disk', 785, 92, 180, 104, 'Thư mục ghi chú', 'mỗi ghi chú một tệp,\nlưu trong 1 giây', 'data', role='store')
    d.node('open', 785, 244, 180, 72, 'Ứng dụng khác', 'mở và đọc được\ncác tệp này', 'ext')
    d.text(785, 352, 'Không tài khoản.')
    d.text(785, 372, 'App không tự gửi gì đi.')
    d.edge('you', 't', 'keys', 'l', via=[(80, 106)])
    d.edge('you', 'r', 'bar', 'l', oa=0, ob=0)
    d.edge('you', 'b', 'svc', 'l', via=[(80, 350)])
    d.edge('keys', 'r', 'note', 'l', oa=16, ob=-22)
    d.edge('bar', 'r', 'note', 'l', oa=0, ob=0, via=[(432, 212), (432, 144)])
    d.edge('svc', 'r', 'note', 'l', oa=0, ob=22, via=[(448, 350), (448, 166)])
    d.edge('note', 'r', 'disk', 'l', 'tự lưu', 'acc', oa=0, ob=0, lpos=(747, 133))
    d.edge('note', 'b', 'lib', 't', 'đóng / mở lại', lpos=(638, 220), arrow='both')
    d.edge('disk', 'b', 'open', 't', kind='dash')
    d.edge('rem', 'r', 'note', 'r', kind='dash', via=[(712, 373), (712, 172)], ob=28)
    return d, 'Một ghi chú đi từ ý nghĩ của bạn tới một tệp trên máy.', \
        'context/02-requirements/features.md (F-01, F-13 đến F-15, F-21, F-25, F-31 đến F-33), non-functional.md (N-10, N-20)'


def layers():
    d = Arch(W, 470, 'Ba lớp của ghi chú', 'Thứ tự từ trên xuống dưới và lúc nào một ghi chú được nhấc lên.',
             legend={'core': 'Ghi chú ở chỗ nghỉ', 'warn': 'Ghi chú đang được nhấc lên', 'ext': 'Không phải ghi chú',
                     'e:acc': 'Nhấc lên', 'e:dash': 'Trở về chỗ cũ'})
    d.zone(15, 20, 970, 130, 'TRÊN CÙNG: phía trên mọi cửa sổ', tone='q')
    d.zone(15, 172, 970, 106, 'GIỮA: lẫn với các cửa sổ ứng dụng')
    d.zone(15, 300, 970, 92, 'DƯỚI: ngay trên biểu tượng của màn hình nền', tone='core')
    d.node('float', 40, 54, 260, 80, 'Lớp "Nổi trên cùng"', '⌘⌥3 · luôn ở đây, cả khi\napp khác toàn màn hình', 'core')
    d.node('up', 400, 54, 480, 80, 'Đang được nhấc lên', 'khi xem nhanh ⌃⌥S, khi đến giờ nhắc;\nlớp dưới còn được nhấc lên khi bạn viết', 'warn')
    d.node('win', 40, 206, 260, 58, 'Cửa sổ ứng dụng', 'trình duyệt, văn bản…', 'ext')
    d.node('norm', 400, 206, 210, 58, 'Lớp "Bình thường"', '⌘⌥2 · như cửa sổ thường', 'core')
    d.node('desk', 640, 330, 240, 52, 'Lớp "Trên màn hình nền"', '⌘⌥1 · mặc định', 'core')
    d.node('icons', 40, 408, 840, 44, 'Biểu tượng và hình nền của macOS', '', 'ext')
    d.edge('norm', 't', 'up', 'b', kind='acc', oa=-35, ob=-170)
    d.edge('up', 'b', 'norm', 't', kind='dash', oa=-100, ob=35)
    d.edge('desk', 't', 'up', 'b', 'nhấc lên', 'acc', oa=-60, ob=60, lpos=(665, 240))
    d.edge('up', 'b', 'desk', 't', 'trở về', 'dash', oa=180, ob=60, lpos=(848, 240))
    return d, 'Mỗi ghi chú có một chỗ nghỉ riêng. Khi cần nhìn, nó được nhấc lên rồi trở về.', \
        'context/01-architecture-decision/0003-window-layers.md, Sources/StickyApp/NoteWindow.swift'


def lifecycle():
    d = Arch(W, 370, 'Vòng đời của một ghi chú', 'Đang mở, đã đóng, đã xóa gần đây, mất hẳn.',
             legend={'core': 'Đang mở', 'data': 'Đang được giữ, lấy lại được', 'err': 'Không lấy lại được trong app',
                     'e:': 'Bạn làm', 'e:dash': 'Khi ghi chú chưa từng có gì', 'e:err': 'Mất hẳn', 'e:acc': 'Lấy lại',
                     'ext': '', 'shape:pill': ''})
    d.node('new', 20, 48, 120, 52, 'Tạo mới', '⌃⌥N', 'ext', role='person')
    d.node('open', 220, 30, 220, 88, 'Đang mở', 'có cửa sổ trên màn hình,\nchữ tự lưu khi gõ', 'core')
    d.node('closed', 730, 30, 240, 88, 'Đã đóng', 'không còn trên màn hình,\nvẫn ở trong Thư viện', 'data')
    d.node('del', 730, 240, 240, 88, 'Đã xóa gần đây', 'trong Thư viện,\ngiữ 30 ngày', 'data')
    d.node('gone', 220, 240, 220, 88, 'Mất hẳn', 'xóa tệp và các\nphiên bản trước', 'err')
    d.edge('new', 'r', 'open', 'l')
    d.edge('open', 'r', 'closed', 'l', 'Đóng  ⌘W', oa=-24, ob=-24, lpos=(585, 42))
    d.edge('closed', 'l', 'open', 'r', 'Mở từ Thư viện', 'acc', oa=8, ob=8, lpos=(585, 74))
    d.edge('open', 'r', 'del', 'l', 'Xóa  ⌘⌫', via=[(500, 106), (500, 262)], oa=32, ob=-22, lpos=(590, 253))
    d.edge('del', 't', 'open', 'b', 'Khôi phục', 'acc', via=[(800, 176), (380, 176)], oa=-50, ob=50, lpos=(640, 167))
    d.edge('closed', 'b', 'del', 't', 'Xóa', oa=60, ob=60, lpos=(932, 184))
    d.edge('del', 'l', 'gone', 'r', '"Xóa ngay", hoặc sau 30 ngày', 'err', oa=16, ob=16, lpos=(585, 322))
    d.edge('open', 'b', 'gone', 't', 'đóng hoặc xóa', 'dash', oa=-50, ob=-50, lpos=(222, 184))
    return d, 'Đóng không phải là xóa, và xóa vẫn lấy lại được trong 30 ngày.', \
        'features.md (F-08), ADR 0007, Sources/StickyCore/NoteStore.swift (close, delete, restore, removeExpired)'


def reminder():
    d = Arch(W, 560, 'Đường đi của một lời nhắc', 'Từ câu bạn viết tới lúc bạn trả lời lời nhắc.',
             legend={'user': 'Bạn làm', 'core': 'App làm', 'ext': 'macOS làm', 'warn': 'Rẽ nhánh', 'ok': 'Kết thúc',
                     'e:': 'Cách khác', 'e:acc': 'Đường thường gặp', 'e:dash': 'Nhắc thêm lần nữa'})
    d.node('write', 20, 40, 220, 72, 'Bạn viết một dòng', '"nhắc tôi 9h tối mai\nuống thuốc"', 'user')
    d.node('ok', 300, 26, 190, 100, 'Hiểu trọn', 'cả câu?', 'warn', shape='diamond')
    d.node('chip', 560, 40, 190, 72, 'Hiện nút đề xuất', 'ngày giờ đầy đủ,\nchưa đặt gì', 'core')
    d.node('set', 800, 40, 180, 72, 'Bạn nhấp để đặt', 'giờ hiện trên\nđầu ghi chú', 'user')
    d.node('form', 285, 166, 220, 62, 'Bạn nhấn ⌘⇧R', 'gõ câu khác hoặc\nchọn giờ có sẵn', 'user')
    d.node('run', 795, 182, 190, 100, 'Đến giờ:', 'app đang chạy?', 'warn', shape='diamond')
    d.node('lift', 560, 320, 190, 86, 'Ghi chú nổi lên', 'trên mọi cửa sổ,\nkhông giật bàn phím', 'core')
    d.node('sys', 795, 320, 190, 86, 'Thông báo macOS', 'nếu bạn đã cho phép;\nnhấp vào để mở app', 'ext')
    d.node('ans', 285, 320, 210, 86, 'Bạn trả lời', 'Xong, hoặc\nNhắc lại', 'user')
    d.node('snz', 20, 320, 180, 86, 'Chờ thêm', '10 phút, 1 tiếng,\nhoặc 9:00 sáng mai', 'core')
    d.node('rep', 295, 452, 190, 100, 'Lời nhắc', 'có lặp lại?', 'warn', shape='diamond')
    d.node('end', 20, 470, 180, 64, 'Hết nhắc', 'ghi chú vẫn còn', 'ok')
    d.node('nxt', 575, 470, 240, 64, 'Đặt lần kế tiếp', 'hàng ngày, tuần, tháng, rằm…', 'core')
    d.edge('write', 'r', 'ok', 'l', kind='acc')
    d.edge('ok', 'r', 'chip', 'l', 'có', 'acc', lpos=(525, 68))
    d.edge('ok', 'b', 'form', 't', 'không', lpos=(425, 158))
    d.edge('chip', 'r', 'set', 'l', kind='acc')
    d.edge('form', 'r', 'set', 'b', 'chọn giờ, đặt', via=[(770, 197), (770, 140), (850, 140)], ob=-40, lpos=(640, 188))
    d.edge('set', 'b', 'run', 't', kind='acc', oa=0, ob=0)
    d.edge('run', 'l', 'lift', 't', 'có', 'acc', via=[(700, 232)], oa=0, ob=45, lpos=(718, 296))
    d.edge('run', 'b', 'sys', 't', 'không', lpos=(918, 306))
    d.edge('sys', 'l', 'lift', 'r')
    d.edge('lift', 'l', 'ans', 'r', kind='acc')
    d.edge('ans', 'l', 'snz', 'r', 'Nhắc lại', 'dash', lpos=(242, 352))
    d.edge('snz', 't', 'lift', 't', 'hết giờ chờ, nhắc lần nữa', 'dash', via=[(110, 282), (610, 282)], oa=0, ob=-45, lpos=(200, 273))
    d.edge('ans', 'b', 'rep', 't', 'Xong', 'acc', lpos=(418, 434))
    d.edge('rep', 'l', 'end', 'r', 'không', 'acc', lpos=(248, 493))
    d.edge('rep', 'r', 'nxt', 'l', 'có', 'dash', lpos=(530, 493))
    return d, 'App không bao giờ đặt lời nhắc khi bạn chưa thấy ngày giờ đầy đủ.', \
        'ADR 0006, context/04-data/reminder-phrases.md, Sources/StickyApp/NoteReminders.swift, ReminderCenter.swift'


def architecture():
    d = Arch(W, 770, 'Kiến trúc của app', 'Các module Swift, phần chính bên trong và chiều gọi giữa chúng.',
             legend={'core': 'StickyApp: cửa sổ, menu (AppKit)', 'ok': 'StickyCore: quy tắc và lưu trữ, không AppKit',
                     'q': 'StickyCommand: chương trình riêng trong gói app',
                     'ext': 'macOS', 'data': 'Tệp trên máy', 'user': 'Chỉ để phát triển, không đi kèm app',
                     'e:': 'Gọi', 'e:acc': 'Đường của chữ bạn gõ', 'e:dash': 'Báo lại khi có thay đổi', 'shape:cylinder': ''})
    d.zone(15, 15, 690, 330, 'StickyApp', tone='core')
    d.zone(15, 370, 690, 385, 'StickyCore', tone='data')
    d.zone(735, 95, 250, 260, 'macOS')
    d.node('app', 35, 46, 190, 72, 'AppDelegate', 'mở app, nối các phần,\nthoát an toàn', 'core')
    d.node('lib', 250, 46, 190, 72, 'Cửa sổ khác', 'Library, Settings,\nImporter', 'core')
    d.node('in', 465, 46, 220, 72, 'Lối vào', 'MenuBar, HotKeyCenter,\nSelectionService, AgentDesk', 'core')
    d.node('nc', 145, 160, 230, 72, 'NotesController', 'giữ mọi cửa sổ ghi chú,\nxem nhanh, ẩn, sắp xếp', 'core')
    d.node('rc', 455, 160, 230, 72, 'ReminderCenter', 'một đồng hồ duy nhất, cho\nlời nhắc gần nhất', 'core')
    d.node('nw', 145, 262, 230, 68, 'NoteWindow, NoteTextView', 'một cửa sổ, một ô soạn chữ;\nghi âm: VoiceNotes', 'core')
    d.node('store', 145, 405, 230, 72, 'NoteStore', 'nơi duy nhất sửa\nvà lưu ghi chú', 'ok')
    d.node('files', 145, 525, 230, 76, 'NoteFiles, Revisions', 'hàng đợi nền, ghi nguyên tử,\ngiữ bản trước', 'ok')
    d.node('rules', 455, 405, 230, 72, 'Quy tắc thuần', 'Markdown, ListEditing, Calculation,\nTableEditing, Placement, Paper', 'ok')
    d.node('par', 455, 495, 230, 72, 'Hiểu giờ nhắc', 'ReminderParser,\nLunarCalendar (âm lịch)', 'ok')
    d.node('agent', 455, 608, 230, 56, 'Agent', 'yêu cầu, socket, máy chủ MCP', 'ok')
    d.node('sync', 145, 680, 230, 60, 'Đồng bộ', 'so hai thư mục, chép qua lại', 'ok')
    d.node('cmd', 755, 15, 210, 62, 'StickyCommand', 'lệnh sticky, sticky mcp;\nhỏi app qua một socket', 'q')
    d.node('ak', 755, 124, 210, 62, 'Phím tắt toàn cục', 'Carbon hot key, không cần\nquyền Trợ năng', 'ext')
    d.node('un', 755, 204, 210, 56, 'Thông báo', 'dự phòng khi app đang tắt', 'ext')
    d.node('ws', 755, 278, 210, 62, 'Cửa sổ và màn hình', 'NSPanel, mức cửa sổ, Space;\nmicrô, bảng chia sẻ', 'ext')
    d.node('dev', 755, 400, 210, 72, 'StickyRender, Tests', 'vẽ ảnh mẫu, test tự động', 'user')
    d.node('disk', 755, 530, 210, 84, 'Thư mục ghi chú', '.md  .json  ảnh  PDF  ghi âm', 'data', role='store')
    d.node('cloud', 755, 668, 210, 84, 'Thư mục đồng bộ', 'bạn chọn, mặc định tắt', 'data', role='store')
    d.edge('app', 'b', 'nc', 't', oa=60, ob=-70)
    d.edge('lib', 'b', 'nc', 't', oa=-35, ob=50)
    d.edge('cmd', 'l', 'in', 'r', via=[(720, 46), (720, 66)], oa=0, ob=-16)
    d.edge('in', 'r', 'ak', 'l', via=[(720, 98), (720, 155)], oa=16, ob=0)
    d.edge('rc', 'b', 'par', 'r', via=[(670, 246), (696, 246), (696, 531)], oa=100, ob=0)
    d.edge('in', 'b', 'nc', 'r', via=[(575, 139), (415, 139), (415, 182)], oa=0, ob=-14)
    d.edge('rc', 'l', 'nc', 'r', 'đến giờ', oa=14, ob=14, lpos=(415, 228))
    d.edge('rc', 'r', 'un', 'l', via=[(720, 196), (720, 232)], oa=0, ob=0)
    d.edge('nc', 'b', 'nw', 't')
    d.edge('nw', 'r', 'ws', 'l', via=[(720, 296), (720, 309)], oa=0, ob=0)
    d.edge('nw', 'b', 'store', 't', 'setBody, update', 'acc', lpos=(320, 362))
    d.edge('store', 'l', 'nc', 'l', 'observe', 'dash', via=[(118, 427), (118, 196)], oa=-14, ob=0, lpos=(75, 361))
    d.edge('sync', 'l', 'store', 'l', 'bản mới', via=[(90, 710), (90, 459)], oa=0, ob=18, lpos=(60, 640), arrow='both')
    d.edge('store', 'b', 'files', 't', 'việc cần ghi', 'acc', lpos=(305, 505))
    d.edge('files', 'r', 'disk', 'l', '', 'acc', via=[(415, 588), (720, 588), (720, 572)], oa=25, ob=0)
    d.edge('sync', 'r', 'cloud', 'l', oa=0, ob=0, arrow='both')
    d.edge('store', 'r', 'rules', 'l')
    return d, 'Quy tắc nào nói được mà không cần cửa sổ thì nằm ở StickyCore và có test.', \
        'Package.swift, AGENTS.md, ADR 0001, 0002, 0004, 0010, 0012, Sources/StickyApp/AppMain.swift, AgentDesk.swift'


def saving():
    s = Sequence(W, 'Từ phím bạn gõ tới tệp trên máy', 'Gõ bình thường, thoát app và khi ổ đĩa không ghi được.', [
        ('you', 'Bạn', 'user'), ('win', 'NoteWindow', 'core'), ('store', 'NoteStore (bộ nhớ)', 'ok'),
        ('files', 'NoteFiles (nền)', 'ok'), ('disk', 'Ổ đĩa', 'data')],
        legend={'user': 'Bạn', 'core': 'Cửa sổ', 'ok': 'StickyCore', 'data': 'Tệp', 'e:': 'Gọi',
                'e:dash': 'Trả lời', 'e:acc': 'Ghi tệp', 'e:err': 'Lỗi'})
    s.frame('A', 'GÕ BÌNH THƯỜNG', 'core', 'chữ nằm trên ổ đĩa trong vòng 1 giây')
    s.msg('you', 'win', 'gõ một chữ')
    s.msg('win', 'store', 'setBody')
    s.self_('store', 'hẹn 0,4 giây, tính từ thay đổi đầu tiên')
    s.msg('store', 'files', 'những gì đã đổi')
    s.msg('files', 'disk', 'bản trước (khi cần)', 'acc')
    s.msg('files', 'disk', '.md rồi .json', 'acc')
    s.ret('files', 'store', 'đã ghi xong')
    s.frame('B', 'THOÁT, MÁY NGỦ, ĐĂNG XUẤT', 'ok', 'không chờ 0,4 giây')
    s.msg('store', 'files', 'flush: ghi và đợi')
    s.msg('files', 'disk', 'mọi thứ còn lại', 'acc')
    s.ret('files', 'store', 'đã ghi xong')
    s.frame('C', 'Ổ ĐĨA KHÔNG GHI ĐƯỢC', 'err', 'đầy, mất quyền…')
    s.msg('files', 'store', 'không ghi được', 'err')
    s.self_('store', 'giữ chữ trong bộ nhớ, thử lại ở lần thay đổi sau')
    s.msg('store', 'you', 'báo cho bạn một lần', 'err')
    s.msg('you', 'store', 'thoát lúc này: app hỏi trước')
    s.outcome('Thử lại · Lưu bản sao · Vẫn thoát · Hủy', 'core')
    return s, 'Không có nút Lưu. App tự ghi, và không im lặng khi ghi hỏng.', \
        'Sources/StickyCore/NoteStore.swift, NoteFiles.swift, ADR 0002, 0007, non-functional.md (N-10 đến N-12)'


def files():
    d = Arch(W, 555, 'Dữ liệu nằm ở đâu', 'Một ghi chú trên màn hình và các tệp của nó.',
             legend={'core': 'Trên màn hình', 'data': 'Tệp mở được bằng ứng dụng khác', 'ext': 'Tệp riêng của app',
                     'e:': 'Được lưu thành', 'e:dash': 'Bản cũ, hoặc bản sao', 'shape:cylinder': ''})
    d.zone(330, 15, 655, 525, '~/Library/Application Support/StickyNote', tone='data')
    d.node('note', 20, 60, 240, 150, 'Ghi chú "Đi chợ"',
           '☑ Cà phê\n☐ Rau muống\n(một tấm ảnh)\ngiấy vàng, lớp dưới\nnhắc thứ Bảy 9:00', 'core')
    d.text(20, 250, '<mã> là mã của ghi chú;')
    d.text(20, 268, 'mỗi ảnh, tệp có mã riêng.')
    d.node('md', 400, 60, 270, 100, 'notes/<mã>.md', 'Đi chợ\n- [x] Cà phê\n- [ ] Rau muống\n![](../attachments/…png)', 'data')
    d.node('js', 700, 60, 265, 100, 'notes/<mã>.json', 'giấy, kẻ dòng, lớp, chỗ, cỡ chữ,\nmở hay đóng, ngày xóa, lời nhắc,\nkhóa, ảnh nền, app đi cùng', 'ext')
    d.node('img', 400, 200, 270, 74, 'attachments/<mã>.png .pdf .m4a', 'ảnh, ảnh nền, PDF, bản ghi âm', 'data')
    d.node('rev', 400, 314, 270, 92, 'revisions/<mã>/<giờ>.md', 'các phiên bản trước:\ntối đa 20 bản mỗi ghi chú,\nbản mới nhất luôn được giữ', 'data')
    d.node('sync', 400, 446, 270, 76, 'sync.json', 'hai thư mục giống nhau lần cuối\nra sao; chỉ có khi bật đồng bộ', 'ext')
    d.node('lock', 700, 314, 265, 92, 'lock', 'chỉ một bản app được mở\nthư mục này cùng lúc', 'ext')
    d.node('ctl', 700, 446, 265, 76, 'control', 'cổng của lệnh sticky; chỉ có\nkhi bạn cho phép trong Cài đặt', 'ext')
    d.node('cloud', 20, 436, 240, 96, 'Thư mục đồng bộ', '<nơi bạn chọn>/Sticky Notes\nbản sao của notes, attachments', 'data', role='store')
    d.text(700, 192, 'Mất tệp .json: ghi chú vẫn hiện,')
    d.text(700, 210, 'màu và vị trí trở về mặc định.')
    d.edge('note', 'r', 'md', 'l', 'chữ', oa=-45, ob=-20, lpos=(300, 80))
    d.edge('note', 'r', 'img', 'l', 'ảnh', oa=40, ob=0, via=[(300, 175), (300, 237)], lpos=(276, 228))
    d.edge('note', 't', 'js', 't', 'màu, chỗ đặt, lời nhắc', via=[(140, 48), (832, 48)], oa=0, ob=0, lpos=(236, 38))
    d.edge('md', 'l', 'rev', 'l', 'trước khi ghi đè', 'dash', via=[(372, 140), (372, 360)], oa=30, ob=0, lpos=(432, 296))
    d.edge('cloud', 'r', 'sync', 'l', 'so sánh', 'dash', oa=0, ob=0, lpos=(295, 470), arrow='both')
    return d, 'Chữ của bạn là tệp Markdown thường. Gỡ app rồi vẫn đọc được.', \
        'context/04-data/note-format.md, ADR 0002, 0007 đến 0012, Sources/StickyCore/NoteFiles.swift'


def clock():
    s = Sequence(W, 'Ai nhắc bạn: app hay macOS', 'Khi app đang chạy và khi app đã tắt.', [
        ('rc', 'ReminderCenter', 'core'), ('tm', 'Đồng hồ (một cái)', 'core'), ('os', 'Thông báo macOS', 'ext'),
        ('note', 'Ghi chú', 'core'), ('you', 'Bạn', 'user')],
        legend={'core': 'Trong app', 'ext': 'macOS', 'user': 'Bạn', 'e:': 'Gọi', 'e:acc': 'Bạn được nhắc', 'e:dash': 'Trả lời'})
    s.frame('A', 'APP ĐANG CHẠY', 'core', 'cách thường gặp')
    s.msg('rc', 'os', 'hẹn dự phòng: đúng giờ + 5 giây')
    s.msg('rc', 'tm', 'hẹn giờ gần nhất')
    s.ret('tm', 'rc', 'đến giờ')
    s.msg('rc', 'os', 'rút lại thông báo dự phòng')
    s.msg('rc', 'note', 'nổi lên trên mọi cửa sổ')
    s.msg('note', 'you', 'Xong hay Nhắc lại?', 'acc')
    s.ret('you', 'note', 'Xong')
    s.outcome('chỉ ghi chú lên tiếng')
    s.frame('B', 'APP ĐÃ TẮT', 'ext', 'cần bạn đã cho phép thông báo')
    s.msg('os', 'you', 'thông báo, tên là dòng đầu ghi chú', 'acc')
    s.msg('you', 'rc', 'mở app')
    s.msg('rc', 'note', 'nổi lên, ghi "Trễ" nếu quá 1 phút')
    s.outcome('một thông báo cho lần gần nhất')
    return s, 'App hẹn cả hai, rồi rút lại cái không cần, để bạn không bị nhắc hai lần.', \
        'ADR 0006, ReminderCenter.swift, ReminderAnnouncer.swift. Nhánh B chưa ai thấy chạy thật (PROGRESS.md)'


def build():
    d = Arch(W, 440, 'Từ mã nguồn tới ứng dụng', 'Các script đóng gói, cài và kiểm tra.',
             legend={'ext': 'Đầu vào', 'core': 'Script', 'ok': 'Kết quả', 'warn': 'Kiểm tra', 'e:acc': 'Đóng gói và cài',
                     'e:': 'Kiểm tra', 'e:dash': 'Mỗi pull request, và main'})
    d.zone(45, 15, 940, 140, 'Đóng gói và cài', tone='core')
    d.zone(45, 185, 940, 120, 'Kiểm tra trên máy bạn')
    d.zone(45, 330, 940, 95, 'GitHub Actions')
    d.node('src', 65, 50, 176, 88, 'Mã nguồn', 'Sources, Resources,\nVERSION', 'ext')
    d.node('bld', 295, 50, 210, 88, 'build-app.sh', 'dịch mã, đóng gói,\nký ad hoc', 'core')
    d.node('dist', 560, 50, 186, 88, 'dist/Sticky Note.app', '--universal: chạy\ncả trên Mac Intel', 'ok')
    d.node('inst', 800, 50, 170, 88, 'install.sh', 'chờ bản cũ thoát,\nthay, rồi mở', 'core')
    d.node('test', 65, 218, 176, 72, 'test.sh', 'mọi test tự động', 'warn')
    d.node('rend', 295, 218, 210, 72, 'render.sh', 'vẽ ghi chú mẫu ra ảnh', 'warn')
    d.node('meas', 560, 218, 186, 72, 'measure.sh', 'tốc độ, bộ nhớ, CPU,\ndung lượng', 'warn')
    d.node('ui', 800, 218, 170, 72, 'ui-test.sh', 'chuột và bàn phím\nthật', 'warn')
    d.node('ci', 295, 360, 210, 52, 'CI', 'test.sh, build --universal', 'warn')
    d.node('zip', 560, 360, 185, 52, 'Sticky-Note.zip', 'chưa công chứng', 'ok')
    d.edge('src', 'r', 'bld', 'l', kind='acc')
    d.edge('bld', 'r', 'dist', 'l', kind='acc')
    d.edge('dist', 'r', 'inst', 'l', kind='acc')
    d.edge('src', 'b', 'test', 't', oa=52, ob=52)
    d.edge('src', 'b', 'rend', 't', via=[(225, 170), (400, 170)], oa=72, ob=0)
    d.edge('dist', 'b', 'meas', 't', oa=0, ob=0)
    d.edge('dist', 'b', 'ui', 't', via=[(700, 170), (885, 170)], oa=47, ob=0)
    d.edge('src', 'l', 'ci', 'l', 'pull request, main', 'dash', via=[(25, 94), (25, 386)], lpos=(180, 377))
    d.edge('ci', 'r', 'zip', 'l', kind='dash')
    return d, 'Chỉ cần scripts/install.sh để có app. scripts/check.sh chạy test, đóng gói và đo trong một lần.', \
        'scripts/, .github/workflows, ADR 0005, context/05-guidelines/verification.md'


def factory():
    lanes = ['Chủ dự án', 'Phiên chính', 'planner', 'advisor', 'implementer, ui-designer', 'reviewer, verifier']
    steps = [('ask', 0, 0, 'Gõ lệnh', '/factory-full 12', 'user'),
             ('pre', 1, 0, 'Đọc issue', 'mở nhánh riêng', 'core'),
             ('plan', 2, 1, 'Đặc tả, kế hoạch', 'sửa context/', 'core'),
             ('a1', 3, 1, 'Duyệt kế hoạch', 'trước khi viết mã', 'warn'),
             ('impl', 4, 2, 'Làm từng việc', 'test trước', 'core'),
             ('chk', 1, 2, 'Đọc diff, commit', 'tự chạy lại test', 'core'),
             ('rev', 5, 3, 'Soát và kiểm', 'tối đa 2 vòng soát', 'warn'),
             ('ci', 1, 3, 'Mở pull request', 'chờ CI xanh', 'core'),
             ('a2', 3, 4, 'Duyệt kết quả', 'phải là "ship"', 'warn'),
             ('land', 1, 4, 'Vào main', 'đóng issue', 'ok'),
             ('rep', 0, 4, 'Đọc báo cáo', 'rồi tự cài app', 'user')]
    flows = [('ask', 'pre', ''), ('pre', 'plan', ''), ('plan', 'a1', ''), ('a1', 'impl', 'duyệt', 'acc'), ('impl', 'chk', ''),
             ('chk', 'rev', ''), ('rev', 'ci', ''), ('ci', 'a2', ''), ('a2', 'land', 'ship', 'acc'), ('land', 'rep', '')]
    d = Swimlane(W, 'Factory: từ issue tới main', 'Ai làm gì trong một lần chạy /factory-full.', lanes, steps, flows,
                 legend={'user': 'Bạn', 'core': 'Làm', 'warn': 'Cổng kiểm soát', 'ok': 'Kết quả', 'e:': 'Bàn giao',
                         'e:acc': 'Được duyệt', 'lane': 'Vai trò'}, label_w=130, lane_h=92, node_w=140, node_h=54)
    return d, 'Bạn gõ một lệnh rồi làm việc khác; advisor duyệt thay bạn hai lần. Việc nhỏ dùng /factory-lite.', \
        'docs/factory/README.md, .claude/agents/, .claude/commands/'


def assistants():
    d = Arch(W, 440, 'Trợ lý viết ghi chú giúp bạn thế nào', 'Từ câu bạn nói với Claude Code, hay lệnh bạn gõ, tới tệp trên máy.',
             legend={'user': 'Bạn', 'ext': 'Chương trình khác', 'q': 'Lệnh sticky, đi kèm app', 'core': 'Trong app',
                     'warn': 'Kiểm tra quyền', 'ok': 'Nơi duy nhất sửa ghi chú', 'data': 'Tệp trên máy', 'err': 'Không cho phép',
                     'e:': 'Hỏi', 'e:acc': 'Được phép', 'e:err': 'Không được phép', 'e:dash': 'Chữ rời khỏi máy',
                     'shape:pill': '', 'shape:cylinder': ''})
    d.zone(600, 15, 385, 410, 'Sticky Note đang chạy', tone='core')
    d.node('cloud', 170, 25, 190, 66, 'Công ty của trợ lý', 'nhận những gì\ntrợ lý đọc được', 'ext')
    d.node('you', 15, 218, 110, 60, 'Bạn', '', 'user', role='person')
    d.node('cc', 170, 142, 190, 76, 'Claude Code', 'hoặc trợ lý khác\nbiết dùng MCP', 'ext')
    d.node('term', 170, 278, 190, 76, 'Terminal', 'hoặc ứng dụng Phím tắt', 'ext')
    d.node('sticky', 420, 210, 110, 76, 'sticky', 'gửi yêu cầu,\nin câu trả lời', 'q')
    d.node('perm', 620, 193, 150, 110, 'Cài đặt', 'cho phép?', 'warn', shape='diamond')
    d.node('no', 620, 350, 150, 60, 'Từ chối', 'nói rõ lý do', 'err')
    d.node('desk', 810, 50, 155, 72, 'AgentDesk', 'tìm ghi chú, kiểm\ntra khóa, trả lời', 'core')
    d.node('store', 810, 210, 155, 76, 'NoteStore', 'sửa và lưu,\ngiữ bản trước', 'ok')
    d.node('disk', 810, 330, 155, 82, 'Tệp', 'notes, revisions', 'data', role='store')
    d.edge('you', 't', 'cc', 'l', 'nói', via=[(70, 180)], oa=0, ob=0, lpos=(110, 171))
    d.edge('you', 'b', 'term', 'l', 'gõ lệnh', via=[(70, 316)], oa=0, ob=0, lpos=(112, 335))
    d.edge('cc', 't', 'cloud', 'b', kind='dash')
    d.edge('cc', 'r', 'sticky', 'l', 'MCP', via=[(390, 180), (390, 236)], oa=0, ob=-12, lpos=(410, 198))
    d.edge('term', 'r', 'sticky', 'l', via=[(390, 316), (390, 260)], oa=0, ob=12)
    d.edge('sticky', 'r', 'perm', 'l', 'control', oa=0, ob=0, lpos=(566, 239))
    d.edge('perm', 't', 'desk', 'l', 'có', 'acc', via=[(695, 86)], oa=0, ob=0, lpos=(740, 77))
    d.edge('perm', 'b', 'no', 't', 'không', 'err', lpos=(728, 328))
    d.edge('desk', 'b', 'store', 't', kind='acc')
    d.edge('store', 'b', 'disk', 't', kind='acc')
    d.text(400, 330, 'control là một socket trong')
    d.text(400, 348, 'thư mục ghi chú. Khi bạn tắt,')
    d.text(400, 366, 'socket này không tồn tại.')
    return d, 'Lệnh sticky không tự sửa tệp nào. Nó hỏi app đang chạy, và app kiểm tra quyền trước khi làm.', \
        'ADR 0010, Sources/StickyApp/AgentDesk.swift, Sources/StickyCore/Agent, features.md (F-35 đến F-37)'


PICTURES = {'01-overview': overview, '02-layers': layers, '03-note-lifecycle': lifecycle, '04-reminder-flow': reminder,
            '05-architecture': architecture, '06-saving': saving, '07-files-on-disk': files, '08-reminder-clock': clock,
            '09-build-and-install': build, '10-factory': factory, '11-assistants': assistants}

LIGHT = dict(re.findall(r'--([\w-]+):([^;}]+)', CSS.split('@media', 1)[0]))
FONT = "-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif"


def rules(svg):
    """The part of the kit's style sheet this picture uses, under a class of its own, so that two pictures and a page can
    share a document."""
    used = set(re.findall(r'[\w-]+', ' '.join(re.findall(r'class="([^"]*)"', svg))))
    sheet = re.sub(r'@media[^{]*\{(?:[^{}]*\{[^{}]*\})*[^{}]*\}', '', CSS)
    kept = []
    for selectors, body in re.findall(r'([^{}]+)\{([^{}]*)\}', sheet):
        names = [s.strip() for s in selectors.split(',')]
        names = [s for s in names if s.startswith('.') and set(re.findall(r'\.([\w-]+)', s)) <= used]
        if names:
            kept.append(','.join('.dk ' + s for s in names) + '{' + body + '}')
    return ''.join(kept)


def lines(file):
    return {html.unescape(line) for line in re.findall(r'<text[^>]*>([^<]*)</text>', file.read_text(encoding='utf-8'))}


def finish(folder, name, picture, subtitle, sources):
    svg = picture.svg(wrap=False)
    key = 'd' + name[:2]
    svg = svg.replace(picture.pid, key)
    body = svg[svg.index('</desc>') + len('</desc>'):svg.rindex('</svg>')]
    top = 70
    total = round(picture.total_h) + top + 34
    esc = html.escape
    source = 'Nguồn' if language == 'vi' else 'Source'
    text = (f'<svg xmlns="http://www.w3.org/2000/svg" class="dk" id="{key}" viewBox="0 0 {W} {total}" role="img" '
            f'aria-labelledby="{key}-title {key}-desc" font-family="{FONT}">'
            f'<title id="{key}-title">{esc(picture.title)}</title><desc id="{key}-desc">{esc(picture.desc)}</desc>'
            f'<style>{rules(svg)}</style><rect width="{W}" height="{total}" fill="#ffffff"/>'
            f'<text x="16" y="32" font-size="22" font-weight="700" fill="#22211f">{esc(picture.title)}</text>'
            f'<text x="16" y="55" font-size="13.5" fill="#6b6862">{esc(subtitle)}</text>'
            f'<g transform="translate(0 {top})">{body}</g>'
            f'<text x="16" y="{total - 12}" font-size="10.5" fill="#8a857c">{source}: {esc(sources)}</text></svg>\n')
    # The colours themselves, because a variable means nothing to a program that is not a browser.
    text = re.sub(r'var\(--([\w-]+)(?:,[^)]*)?\)', lambda m: LIGHT[m.group(1)], text)
    # One element per line, so that a change can be read in a diff.
    text = re.sub(r'(?<=>)(?=<(?:g|rect|path|circle|line|style|desc|text x="16")\b)', '\n', text)
    (folder / f'{name}.svg').write_text(text, encoding='utf-8')


if __name__ == '__main__':
    bad = 0
    for language, folder in (('vi', OUT), ('en', OUT / 'en')):
        folder.mkdir(parents=True, exist_ok=True)
        for name, make in PICTURES.items():
            picture, subtitle, sources = make()
            for problem in picture.lint() if hasattr(picture, 'lint') else []:
                bad += 1
                print(f'{language} {name}: {problem}')
            finish(folder, name, picture, say(subtitle), say(sources))
    # "Xong" has no accent to be recognised by, but it stands in both pictures.
    for name in PICTURES:
        missing |= (lines(OUT / f'{name}.svg') & lines(OUT / 'en' / f'{name}.svg')) - SAME
    for label in sorted(missing):
        print(f'no English for: {label!r}')
    for label in sorted(set(ENGLISH) - used):
        print(f'English nobody uses: {label!r}')
    bad += len(missing) + len(set(ENGLISH) - used)
    print(f'{len(PICTURES)} pictures in 2 languages, {bad} problems')
    sys.exit(1 if bad else 0)
