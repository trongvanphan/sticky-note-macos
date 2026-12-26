# Hướng dẫn sử dụng Sticky Note

Ghi chú dán ngay trên màn hình máy Mac. Miễn phí, nhẹ, không cần tài khoản, không gửi gì lên mạng.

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
- Dán hoặc kéo ảnh vào ghi chú. Dán chữ không kèm định dạng: `⌘⇧⌥V`.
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
| rằm này | ngày 15 âm lịch, 9:00 |
| mùng 5 Tết | mùng 5 tháng Giêng âm lịch |

Đến giờ, ghi chú nổi lên trước mọi cửa sổ. Chọn **Xong** hoặc **Nhắc lại**. Lần đầu, macOS hỏi quyền gửi thông báo: hãy
cho phép, để vẫn được nhắc khi ứng dụng đang tắt. Hãy luôn nhìn lại giờ mà ghi chú hiện ra, vì có câu hiểu được hai cách.

## Sắp đặt

- Kéo ghi chú bằng phần trên cùng. Cạnh tự hít vào ghi chú khác; giữ `⌘` để tắt.
- Nhấp đúp phần trên cùng để thu gọn thành một dòng (`⌘⇧M`).
- `⌘1` đến `⌘8` đổi màu giấy. `⌘+` và `⌘-` đổi cỡ chữ.
- Dùng ảnh của bạn làm nền: nút bảng màu, **Chọn ảnh nền…**. Ảnh tự nhạt đi vừa đủ để chữ luôn dễ đọc.
- `⌘⌥L` khóa ghi chú: không sửa, không kéo, không xóa nhầm được. Nhấp vào ổ khóa để mở. Đây không phải mật khẩu.
- Trong Thư viện, nút lọc trên thanh công cụ sắp xếp theo ngày hoặc tiêu đề, và lọc theo màu giấy.
- Mỗi ghi chú có một lớp: `⌘⌥1` nằm trên màn hình nền, `⌘⌥2` lẫn với các cửa sổ, `⌘⌥3` luôn nổi trên cùng.
- Biểu tượng trên thanh menu có Sắp xếp gọn, Xếp chồng, và Đưa ghi chú về màn hình này.

## Không sợ mất

- Ghi chú tự lưu khi bạn gõ. `⌘W` chỉ đóng: ghi chú vẫn ở trong Thư viện.
- Ghi chú đã xóa được giữ 30 ngày trong Đã xóa gần đây.
- Mỗi ghi chú giữ vài phiên bản trước: menu `···`, Các phiên bản trước.
- Mọi thứ là tệp Markdown trong `~/Library/Application Support/StickyNote`. Để sao lưu: thanh menu, Thêm, Xuất tất cả
  ghi chú. Các tệp này không được mã hóa, nên đừng ghi mật khẩu vào đây.

## Chuyển từ Stickies của Apple

Trên thanh menu, chọn biểu tượng Sticky Note, Thêm, Nhập…. Cửa sổ mở sẵn ở thư mục Stickies giữ ghi chú, chỉ cần nhấp
Nhập, không phải chọn gì. Ghi chú hiện trong Thư viện, còn trong Stickies vẫn nguyên. Nếu macOS hỏi có cho Sticky Note đọc
dữ liệu của ứng dụng khác không, hãy cho phép.

## Khi có trục trặc

| Hiện tượng | Cách xử lý |
|---|---|
| Phím tắt không chạy | Có thể ứng dụng khác đang dùng phím đó. Đổi trong Cài đặt |
| "Trong mờ" không thấy khác gì | macOS đang bật Giảm độ trong suốt, trong Cài đặt hệ thống, Trợ năng, Màn hình |
| Lần đầu in, macOS hỏi về "mạng nội bộ" | Đó là cửa sổ In của macOS đi tìm máy in. Cho phép nếu bạn dùng máy in qua mạng; không thì từ chối, mọi thứ khác vẫn chạy |
| Không có thông báo nhắc việc | Cài đặt hệ thống, Thông báo, Sticky Note, cho phép. Khi ứng dụng đang chạy, chính ghi chú nổi lên thay cho thông báo |

Báo lỗi hoặc góp ý: <https://github.com/trongvanphan/sticky-note-macos/issues>. Đừng dán ghi chú riêng tư vào đó.
