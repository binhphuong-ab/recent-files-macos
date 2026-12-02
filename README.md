# Recent Files (macOS)

Trình quản lý tài liệu cho Mac, xếp mọi file **Markdown, PDF, Word, Excel, PowerPoint, HTML, EPUB, ZIP**
theo **dòng thời gian, mới nhất trước** — không tự quét ổ đĩa mà hỏi thẳng **chỉ mục Spotlight** đã có sẵn.

## Tính năng

- **Dòng thời gian** chia nhóm Hôm nay · Hôm qua · từng ngày trong tuần qua · từng tháng, theo một
  trong ba mốc (nút trên thanh công cụ):
  - **Sửa** — lần cuối nội dung file thay đổi;
  - **Đến máy** — lúc file đến thư mục hiện tại (tải về, nhận qua Zalo, chép vào);
  - **Tạo** — lúc file được tạo trên ổ đĩa.

  Đây là ba mốc Spotlight có cho mọi file. "Lần cuối mở" cố ý không dùng: macOS chỉ ghi cho ~6% tài liệu.
- **Biểu đồ hoạt động 30 ngày** ở đầu danh sách — bấm vào một cột để xem riêng ngày đó. Trục dọc theo
  căn bậc hai nên một ngày đột biến không đè bẹp các ngày ít file; rê chuột lên cột để xem số file của
  ngày đó, dòng tiêu đề tóm tắt tổng số, số ngày có file và ngày nhiều nhất.
- **Thẻ Finder**: lọc theo thẻ màu / thẻ tự đặt.
- **Tìm trong nội dung** (nút kính lúp có chữ): tìm cả chữ bên trong PDF, Word, Excel, Markdown —
  có dấu hay không dấu đều được.
- **Xem trước Quick Look** ở cột phải (cùng bộ máy với phím Space của Finder), kèm thông tin Spotlight
  mà Finder ít bày ra: **tải về từ trang nào**, số trang, tác giả, tiêu đề tài liệu.
- **Space** (hoặc ⌘Y) mở bảng Xem nhanh lớn như Finder; bảng đi theo dòng đang chọn, Space lần nữa
  để đóng. Gõ dấu cách trong ô tìm vẫn bình thường.
- **⇧⌘P** (menu Xem, hoặc nút bên phải thanh công cụ) ẩn / hiện cột xem trước, để danh sách giãn
  hết chiều ngang. App nhớ lựa chọn này cho lần mở sau.
- Nhấp đúp / ⌘O mở bằng app mặc định · chuột phải → *Mở bằng…* · ⌘R hiện trong Finder ·
  ⌥⌘C sao chép đường dẫn · **kéo file ra** để đính kèm vào mail, Zalo, trình duyệt.
- Tự cập nhật khi file được tạo / sửa / xoá; mở app là có danh sách ngay nhờ bộ nhớ đệm
  (`~/Library/Caches/com.binhphuong-ab.recentfiles.mac/`).

## Vì sao dùng Spotlight

Thứ "chạy liên tục" phía sau Finder thực ra là Spotlight (`mds`, `mds_stores`, `mdworker`): mỗi khi
một file được ghi, nó đọc tên, ngày, và cả chữ bên trong file vào một chỉ mục. Finder chỉ là một
khách hàng của chỉ mục đó. App này cũng vậy — dùng `NSMetadataQuery` (tương đương lệnh `mdfind`),
nên không tốn thêm CPU/ổ đĩa để quét, và tìm được nội dung file mà không cần tự mở từng file.

**Dropbox / Google Drive / OneDrive (trong `~/Library/CloudStorage`)** chỉ hiện khi app có **Full Disk Access** (System Settings → Privacy & Security → Full Disk Access) — thiếu quyền này, Spotlight không trả về file nào trong đó. App hỏi Spotlight toàn máy rồi tự lọc, vì hỏi theo "thư mục người dùng" thì Spotlight trả thiếu file Dropbox.

Phạm vi: thư mục người dùng (gồm iCloud Drive, Google Drive / OneDrive / Dropbox trong
`~/Library/CloudStorage`) và ổ ngoài trong `/Volumes`. Bỏ qua file ẩn, phần còn lại của `~/Library`,
bên trong gói `.app`, và các thư mục build của code (`node_modules`, `build`, `dist`, `out`, `target`,
`venv`, …) — sửa danh sách này trong **Cài đặt (⌘,)**.

**Thư mục loại trừ:** trong Cài đặt, dán đường dẫn một thư mục (`~/esp`, `/Users/…/Local Sites`, kéo từ
Terminal hay `file://…` đều được) rồi Enter — mọi file bên trong bị ẩn ngay; bấm ⊖ để bỏ loại trừ.

Ảnh cố ý không có: trong các thư mục code có hàng trăm nghìn icon, làm truy vấn chậm đi ~7 lần.

## Build

Không cần Xcode, chỉ cần Command Line Tools:

```bash
./build.sh              # build + cài vào /Applications
./build.sh --no-install # chỉ build build.noindex/Recent Files.app
```

Ký bằng chứng chỉ tự tạo "MiniDict Local Signing" nếu có (để macOS nhớ quyền Desktop/Documents/Downloads
qua các lần build), không có thì ký ad-hoc. Lưu ý: máy chỉ có Command Line Tools nên **không dùng
được `@State`** (macro SwiftUI) — trạng thái của view nằm trong `ObservableObject`.

## Cấu trúc

| File | Vai trò |
|---|---|
| `SpotlightQuery.swift` | Bọc `NSMetadataQuery`, chạy trên hàng đợi nền, dựng câu truy vấn kiểu `mdfind` |
| `Store.swift` | Trạng thái app: lọc, nhóm theo thời gian, biểu đồ, thẻ, thư mục, cache |
| `FileEntry.swift` | Mô hình file, quy tắc bỏ qua đường dẫn, định dạng ngày/dung lượng |
| `FileKind.swift` | Nhóm định dạng (đuôi file) và mốc thời gian |
| `ContentView.swift` | Khung cửa sổ, dòng thời gian (danh sách file), menu chuột phải |
| `Sidebar.swift` | Thanh bên: icon + số + thanh tỉ lệ, ô chọn trượt, hover, kéo thả đổi thứ tự, thẻ Finder |
| `DocIcons.swift` | Icon tự vẽ cho Markdown (M↓) và PDF (nhãn đỏ) — icon hệ thống của hai loại này chỉ là tờ giấy trắng |
| `ActivityChart.swift` | Biểu đồ hoạt động: rê chuột, bấm lọc ngày, dòng tóm tắt |
| `DetailView.swift` | Ô xem trước Quick Look + thông tin Spotlight (MDItem) |
| `SettingsView.swift` | Cài đặt: thư mục loại trừ (dán đường dẫn), tên thư mục bỏ qua, ổ ngoài |
