# Hướng dẫn sử dụng Sticky Note

Ghi chú dán ngay trên màn hình máy Mac. Miễn phí, nhẹ, không cần tài khoản, và app không tự gửi gì lên mạng.

Bản đầy đủ có hình vẽ và phần cho lập trình viên: <https://trongvanphan.github.io/sticky-note-macos/>

![Ghi chú trên màn hình](images/hero.png)

## Cài đặt

Cần macOS 14 trở lên. Mở ứng dụng **Terminal** rồi chạy:

```bash
xcode-select --install    # chỉ cần một lần, nếu máy chưa có
git clone https://github.com/trongvanphan/sticky-note-macos.git
cd sticky-note-macos
scripts/install.sh
```

Ứng dụng nằm trong thư mục Ứng dụng (Applications), biểu tượng ở thanh menu phía trên bên phải màn hình.

**Nếu bạn nhận bản đã tải sẵn từ người khác**, macOS sẽ chặn ở lần mở đầu, vì ứng dụng chưa được Apple công chứng (việc
này cần tài khoản nhà phát triển trả phí). Hãy mở thử một lần, rồi vào Cài đặt hệ thống, Quyền riêng tư & Bảo mật, chọn
Vẫn mở. Chỉ làm vậy với bản lấy từ nguồn bạn tin.

## Ba phím cần nhớ

| Phím | Việc |
|---|---|
| `⌃⌥N` (Control-Option-N) | Tạo ghi chú mới, dù đang ở ứng dụng nào |
| `⌃⌥S` | Xem nhanh: đưa mọi ghi chú lên trước, nhấn lần nữa để trả về |
| `⌃⌥L` | Mở Thư viện: tất cả ghi chú, tìm kiếm, ghi chú đã xóa |

Đổi được cả ba trong Cài đặt.

## Viết

- `[] ` (hai ngoặc vuông rồi dấu cách) bắt đầu danh sách việc cần làm. Nhấp vào ô để đánh dấu, hoặc nhấn `⌘↩`.
- `- ` bắt đầu danh sách dấu đầu dòng. `Tab` thụt vào, `⇧Tab` lùi ra, Return hai lần để kết thúc.
- `⌘B` đậm, `⌘I` nghiêng, `⌘U` gạch chân, `⌘⇧X` gạch ngang, `⌘⇧H` tô sáng.
- Dán hoặc kéo ảnh vào ghi chú. Dán chữ không kèm định dạng: `⌘⇧⌥V`. Muốn `⌘V` luôn dán như vậy, bật **Dán chữ, bỏ định dạng
  gốc** trong Cài đặt.
- Tính ngay trong ghi chú: viết `35.000 x 3 =` rồi nhấn Return, ghi chú điền `105.000`. Viết `Tổng =` dưới một danh sách tiền để cộng các dòng ở trên.
- Chữ trong ảnh cũng tìm được trong Thư viện. Nhấp chuột phải vào ảnh, **Chép chữ trong ảnh** để lấy chữ ra.
- Menu `···`, **Liên kết tới ghi chú**: nối sang một ghi chú khác, nhấp vào là mở.
- Bảng: menu `···`, **Chèn bảng**. `Tab` sang ô kế, Return thêm hàng, Return ở hàng trống cuối để thoát bảng.
- Kéo tệp PDF vào ghi chú, hoặc menu `···`, **Đính kèm PDF…**. Nhấp vào tên tệp để mở.
- Menu `···`, **Ghi âm**: nói xong nhấn **Dừng**. Nhấp vào bản ghi để nghe lại. Lần đầu macOS sẽ hỏi quyền dùng micrô.
- Menu `···`, **Chia sẻ…** để gửi ghi chú qua AirDrop, Mail, Tin nhắn, dạng chữ hoặc PDF.
- Bôi đen chữ ở ứng dụng khác, chuột phải, Dịch vụ, để biến nó thành ghi chú.

Ứng dụng không tự sửa chữ bạn gõ, nên hợp với Telex và VNI. Nếu dùng VNI mà khó gõ dấu `[`, hãy gõ `- ` rồi nhấn `⌘⇧L`.

## Nhắc việc bằng tiếng Việt

![Các kiểu nhắc việc](images/reminders.png)

Viết một dòng có chữ "nhắc" và thời gian. Ghi chú hiện giờ nó hiểu được; nhấp vào đó để đặt. Hoặc nhấn `⌘⇧R`.

| Bạn viết | Ứng dụng hiểu |
|---|---|
| nhắc tôi 9h tối mai | ngày mai, 21:00 |
| 15p nữa | 15 phút nữa |
| chiều T7 | thứ Bảy, 15:00 |
| mỗi sáng thứ 2 | mỗi thứ Hai, 9:00 |
| mỗi thứ 2, 4, 6 | thứ Hai, thứ Tư và thứ Sáu hàng tuần, 9:00 |
| rằm này | ngày 15 âm lịch, 9:00 |
| mùng 5 Tết | mùng 5 tháng Giêng âm lịch |
| cách ngày 8h sáng | hai ngày một lần, 8:00 |
| giỗ ông 10/3 âm, nhắc trước 3 ngày | mùng 10 tháng 3 âm lịch, và báo trước 3 ngày |

Đến giờ, ghi chú nổi lên trước mọi cửa sổ. Chọn **Xong** hoặc **Nhắc lại**. Lần đầu, macOS hỏi quyền gửi thông báo: hãy
cho phép, để vẫn được nhắc khi ứng dụng đang tắt. Hãy luôn nhìn lại giờ mà ghi chú hiện ra, vì có câu hiểu được hai cách.

Khi có báo trước, ghi chú nổi lên hai lần: trước đó, và đúng giờ. Nhấn Xong ở lần đầu thì lần đúng giờ vẫn còn.

Muốn xem mọi lời nhắc theo thứ tự ngày, kèm ngày âm: mở Thư viện (`⌃⌥L`), chọn **Sắp tới**.

## Sắp đặt

- Kéo ghi chú bằng phần trên cùng. Cạnh tự hít vào ghi chú khác; giữ `⌘` để tắt.
- Nhấp đúp phần trên cùng để thu gọn thành một dòng (`⌘⇧M`).
- `⌘1` đến `⌘8` đổi màu giấy. `⌘+` và `⌘-` đổi cỡ chữ.
- Dùng ảnh của bạn làm nền: nút bảng màu, **Chọn ảnh nền…**. Ảnh tự nhạt đi vừa đủ để chữ luôn dễ đọc.
- Giấy có dòng kẻ: nút bảng màu, **Kẻ dòng** hoặc **Kẻ ô**.
- Ghi chú chỉ hiện khi bạn dùng một ứng dụng nào đó: nút các lớp, **Chỉ hiện cùng**. Chọn **Luôn hiện** để trở lại như thường.
- `⌘⌥L` khóa ghi chú: không sửa, không kéo, không xóa nhầm được. Nhấp vào ổ khóa để mở. Đây không phải mật khẩu.
- Trong Thư viện, nút lọc trên thanh công cụ sắp xếp theo ngày hoặc tiêu đề, và lọc theo màu giấy.
- Chọn nhiều ghi chú trong Thư viện, nhấp chuột phải, **Xuất thành PDF…** để gom vào một tệp.
- Mỗi ghi chú có một lớp: `⌘⌥1` nằm trên màn hình nền, `⌘⌥2` lẫn với các cửa sổ, `⌘⌥3` luôn nổi trên cùng.
- Biểu tượng trên thanh menu có Sắp xếp gọn, Xếp chồng, và Đưa ghi chú về màn hình này.

## Không sợ mất

- Ghi chú tự lưu khi bạn gõ. `⌘W` chỉ đóng: ghi chú vẫn ở trong Thư viện.
- Vừa lỡ xóa? Nhấp Hoàn tác trên dải nhỏ ở chỗ ghi chú đó, hoặc nhấn `⌘Z` trong Thư viện.
- Ghi chú đã xóa được giữ 30 ngày trong Đã xóa gần đây.
- Mỗi ngày app tự chép mọi ghi chú sang thư mục bên cạnh và giữ 14 bản gần nhất. Lấy lại ghi chú đã mất: thanh menu, Thêm,
  Lấy lại ghi chú…. Nên chọn thêm một thư mục thứ hai ở ổ đĩa khác trong Cài đặt.
- Mỗi ghi chú giữ vài phiên bản trước: menu `···`, Các phiên bản trước.
- Mọi thứ là tệp Markdown trong `~/Library/Application Support/StickyNote`. Để sao lưu: thanh menu, Thêm, Xuất tất cả
  ghi chú. Các tệp này không được mã hóa, nên đừng ghi mật khẩu vào đây.

## Dùng chung trên hai máy Mac

Trong Cài đặt, chọn một thư mục nằm trong iCloud Drive hoặc Dropbox, rồi chọn đúng thư mục đó trên máy kia. App chép ghi chú
qua lại bằng tệp trong thư mục này. Nếu bạn sửa cùng một ghi chú trên cả hai máy, bạn sẽ có hai ghi chú, không mất bản nào.
App không mã hóa các tệp đó.

**Chưa xác minh:** chưa ai thử với hai máy Mac thật qua iCloud. Hãy xuất ghi chú ra nơi khác trước khi bật.

Hãy cập nhật cả hai máy cùng lúc. Bản 1.6 trở về trước mở được ghi chú của bản 1.7, nhưng sẽ bỏ phần "cách ngày" và "báo trước" của
lời nhắc. Từ bản 1.7, ứng dụng giữ lại những gì nó chưa hiểu.

## Trợ lý và dòng lệnh

Claude Code và các trợ lý tương tự có thể viết ghi chú giúp bạn. Tính năng này tắt sẵn. Để bật:

1. Cài đặt, **Trợ lý**: chọn **Chỉ được thêm ghi chú** hoặc **Được thêm, đọc và sửa ghi chú**.
2. **Cài cho…**, **Sao chép lệnh cho Claude Code**, dán vào Terminal rồi nhấn Return.
3. Mở lại Claude Code và nói: "tạo một ghi chú, nhắc tôi 9h sáng mai nộp báo cáo".

Muốn tự gõ lệnh, chọn **Sao chép lệnh cho Terminal** và chạy một lần:

```bash
sticky add "nhắc tôi 9h tối mai gọi cho mẹ"
sticky list
sticky --help
```

Trợ lý không xóa hẳn được ghi chú và không sửa được ghi chú đang khóa. Khi nó thay chữ của bạn, bản cũ nằm trong Các phiên bản
trước. **Những gì trợ lý đọc sẽ được gửi tới công ty vận hành nó.** Không muốn vậy thì chọn Chỉ được thêm ghi chú.

## Chuyển từ Stickies của Apple

Trên thanh menu, chọn biểu tượng Sticky Note, Thêm, Nhập…. Cửa sổ mở sẵn ở thư mục Stickies giữ ghi chú, chỉ cần nhấp
Nhập, không phải chọn gì. Ghi chú hiện trong Thư viện, còn trong Stickies vẫn nguyên. Nếu macOS hỏi có cho Sticky Note đọc
dữ liệu của ứng dụng khác không, hãy cho phép.

## Khi có trục trặc

| Hiện tượng | Cách xử lý |
|---|---|
| Phím tắt không chạy | Có thể ứng dụng khác đang dùng phím đó. Đổi trong Cài đặt. Phím dùng trong ghi chú cũng đổi ở đó: "Phím tắt trong ghi chú…" |
| "Trong mờ" không thấy khác gì | macOS đang bật Giảm độ trong suốt, trong Cài đặt hệ thống, Trợ năng, Màn hình |
| Lần đầu in, macOS hỏi về "mạng nội bộ" | Đó là cửa sổ In của macOS đi tìm máy in. Cho phép nếu bạn dùng máy in qua mạng; không thì từ chối, mọi thứ khác vẫn chạy |
| Gặp lỗi khác, hoặc muốn góp ý | Thanh menu, Thêm, **Báo lỗi…**. Trang mở ra trong trình duyệt và cần tài khoản GitHub. Viết tiếng Việt cũng được |
| Không có thông báo nhắc việc | Cài đặt hệ thống, Thông báo, Sticky Note, cho phép. Khi ứng dụng đang chạy, chính ghi chú nổi lên thay cho thông báo |
| `sticky` báo "Sticky Note does not answer" | Mở app, rồi chọn mức cho phép trong Cài đặt, Trợ lý |

Báo lỗi hoặc góp ý: "Báo lỗi…" trong menu của app, dưới mục Thêm, hoặc <https://github.com/trongvanphan/sticky-note-macos/issues>. Đừng dán ghi chú riêng tư vào đó.
