import CoreServices
import Quartz
import SwiftUI

struct DetailView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        if let e = store.selectedEntry {
            VStack(spacing: 0) {
                Header(entry: e)
                Divider()
                // .id: mỗi file một ô xem trước mới — không thì ô cũ còn hiện tài liệu trước
                // trong lúc Quick Look đang tải tài liệu mới.
                QuickLookView(url: e.url).id(e.path)
            }
        } else {
            ContentUnavailableView {
                Label("Chọn một file để xem trước", systemImage: "doc.text.magnifyingglass")
            } description: {
                Text("Nhấp đúp hoặc ⌘O để mở bằng ứng dụng mặc định · ⌘R hiện trong Finder · kéo file ra để đính kèm.")
            }
        }
    }
}

private struct Header: View {
    @EnvironmentObject var store: Store
    let entry: FileEntry
    private var info: SpotlightInfo { store.selectedInfo }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Image(nsImage: IconCache.icon(entry.ext))
                    .resizable().interpolation(.high).frame(width: 40, height: 40)
                    .draggable(entry.url)
                VStack(alignment: .leading, spacing: 2) {
                    Text(info.title ?? entry.name)
                        .font(.headline).lineLimit(2).textSelection(.enabled)
                    if info.title != nil {
                        Text(entry.name).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Text(entry.folderDisplay)
                        .font(.caption).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.head)
                        .help(entry.path)
                }
                Spacer()
                Button("Mở") { store.open(entry) }
                    .buttonStyle(.borderedProminent)
                Menu {
                    FileMenu(entry: entry)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            // Thông tin lấy từ chỉ mục Spotlight — những thứ Finder ít khi bày ra.
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 3) {
                row("Sửa", Fmt.longDate(entry.modified))
                row("Đến máy", Fmt.longDate(entry.added))
                row("Tạo", Fmt.longDate(entry.created))
                row("Dung lượng", Fmt.size(entry.size) + (info.pages.map { " · \($0) trang" } ?? ""))
                if !info.authors.isEmpty { row("Tác giả", info.authors.joined(separator: ", ")) }
                if let src = info.whereFrom {
                    GridRow {
                        Text("Tải từ").foregroundStyle(.secondary)
                        if let url = URL(string: src), url.scheme?.hasPrefix("http") == true {
                            Link(src, destination: url).lineLimit(1).truncationMode(.middle)
                        } else {
                            Text(src).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                        }
                    }
                }
                if !entry.tags.isEmpty { row("Thẻ", entry.tags.joined(separator: ", ")) }
            }
            .font(.caption)
        }
        .padding(12)
    }

    private func row(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary)
            Text(value).textSelection(.enabled).lineLimit(1)
        }
    }
}

/// Đọc vài thuộc tính chi tiết của một file từ chỉ mục Spotlight (MDItem).
struct SpotlightInfo {
    var title: String?
    var authors: [String] = []
    var pages: Int?
    var whereFrom: String?

    init() {}

    init(path: String) {
        guard let item = MDItemCreate(kCFAllocatorDefault, path as CFString) else { return }
        func attr(_ key: CFString) -> Any? { MDItemCopyAttribute(item, key) }
        if let t = attr(kMDItemTitle) as? String {
            let trimmed = t.trimmingCharacters(in: .whitespacesAndNewlines)
            let base = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
            if !trimmed.isEmpty, trimmed != base { title = trimmed }
        }
        authors = (attr(kMDItemAuthors) as? [String]) ?? []
        pages = (attr(kMDItemNumberOfPages) as? NSNumber)?.intValue
        // kMDItemWhereFroms: [URL tải về, trang giới thiệu] — hoặc người gửi / tiêu đề thư.
        if let froms = attr(kMDItemWhereFroms) as? [String] {
            whereFrom = froms.first { !$0.isEmpty }
        }
    }
}

/// Ô xem trước Quick Look — cùng bộ máy với phím Space của Finder: PDF, Word, Excel,
/// PowerPoint, Pages, ảnh, văn bản…
struct QuickLookView: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> QLPreviewView {
        let view = QLPreviewView(frame: .zero, style: .normal)!
        view.autostarts = true
        view.previewItem = url as NSURL
        return view
    }

    func updateNSView(_ view: QLPreviewView, context: Context) {
        if (view.previewItem as? NSURL) as URL? != url {
            view.previewItem = url as NSURL
        }
    }

    /// KHÔNG gọi `close()` ở đây: lúc SwiftUI gỡ view thì QLPreviewView thường đã tự ngừng
    /// (rời cửa sổ, hoặc chưa kịp hiện vì đổi file quá nhanh / ẩn cột xem trước). `close()` gọi
    /// `deactivate`, mà `deactivate` assert view phải đang chạy → app bị abort. Chỉ cần nhả
    /// file ra; phần còn lại QLPreviewView tự dọn khi bị huỷ (shouldCloseWithWindow mặc định bật).
    static func dismantleNSView(_ view: QLPreviewView, coordinator: ()) {
        view.previewItem = nil
    }
}
