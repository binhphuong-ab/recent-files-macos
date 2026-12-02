import Foundation

/// Bọc NSMetadataQuery — hỏi thẳng chỉ mục Spotlight (tiến trình mds/mdworker, chính là thứ
/// "chạy liên tục" phía sau Finder). Không tự quét ổ đĩa: kết quả có ngay và tự cập nhật khi
/// file được tạo / sửa / xoá.
///
/// Truy vấn chạy trên một OperationQueue riêng nên việc đọc hàng chục nghìn kết quả không
/// làm đứng giao diện; kết quả trả về main thread qua `onResults`.
final class SpotlightQuery: NSObject {
    private let query = NSMetadataQuery()
    private let queue = OperationQueue()
    private let filter: PathFilter
    private let onResults: ([FileEntry], _ finished: Bool) -> Void
    private var finished = false

    init(predicate: NSPredicate, filter: PathFilter,
         onResults: @escaping ([FileEntry], Bool) -> Void) {
        self.filter = filter
        self.onResults = onResults
        super.init()
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .userInitiated
        query.operationQueue = queue
        query.predicate = predicate
        // Hỏi toàn máy rồi tự lọc bằng PathFilter (thư mục người dùng, /Volumes nếu bật, loại trừ…).
        // Không dùng phạm vi "thư mục người dùng": với Dropbox dạng File Provider
        // (~/Library/CloudStorage) Spotlight trả về thiếu và không ổn định — có lần sót trọn một
        // thư mục 73 file — dù vẫn lập chỉ mục đủ. Lưu ý: file trong CloudStorage chỉ được trả về
        // khi app có Full Disk Access (System Settings → Privacy & Security).
        query.searchScopes = [NSMetadataQueryLocalComputerScope]
        query.notificationBatchingInterval = 0.5
        // Lấy sẵn các thuộc tính này cùng lúc với kết quả. Không có dòng này, mỗi lần
        // NSMetadataItem.value(forAttribute:) là một lần gọi XPC sang mds — 23k file × 7 thuộc
        // tính mất ~45 giây; có nó thì đọc thẳng từ bộ nhớ.
        query.valueListAttributes = Self.attributes
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(didFinish(_:)),
                       name: .NSMetadataQueryDidFinishGathering, object: query)
        nc.addObserver(self, selector: #selector(didUpdate(_:)),
                       name: .NSMetadataQueryDidUpdate, object: query)
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    func start() { queue.addOperation { [query] in query.start() } }
    func stop()  { queue.addOperation { [query] in query.stop() } }

    @objc private func didFinish(_ n: Notification) { finished = true; collect() }
    @objc private func didUpdate(_ n: Notification) { if finished { collect() } }

    private static let dateAddedKey = "kMDItemDateAdded"
    private static let tagsKey = "kMDItemUserTags"
    private static let attributes = [
        NSMetadataItemFSNameKey, NSMetadataItemFSSizeKey,
        NSMetadataItemFSContentChangeDateKey, NSMetadataItemFSCreationDateKey,
        dateAddedKey, tagsKey,
    ]

    private func collect() {
        query.disableUpdates()
        defer { query.enableUpdates() }
        let n = query.resultCount
        var out: [FileEntry] = []
        out.reserveCapacity(n)
        for i in 0..<n {
            func v(_ key: String) -> Any? { query.value(ofAttribute: key, forResultAt: i) }
            // kMDItemPath không nằm trong chỉ mục nên không lấy sẵn được, nhưng NSMetadataItem
            // tự biết đường dẫn của nó — đọc thẳng, không tốn XPC.
            guard let item = query.result(at: i) as? NSMetadataItem,
                  let path = item.value(forAttribute: NSMetadataItemPathKey) as? String,
                  filter.accepts(path) else { continue }
            let name = (v(NSMetadataItemFSNameKey) as? String) ?? (path as NSString).lastPathComponent
            let ext = (name as NSString).pathExtension.lowercased()
            guard let kind = FileKind.of(extension: ext) else { continue }
            out.append(FileEntry(
                path: path,
                name: name,
                ext: ext,
                kind: kind,
                folderDisplay: filter.folderDisplay(path),
                size: (v(NSMetadataItemFSSizeKey) as? NSNumber)?.int64Value ?? 0,
                modified: v(NSMetadataItemFSContentChangeDateKey) as? Date,
                added: v(Self.dateAddedKey) as? Date,
                created: v(NSMetadataItemFSCreationDateKey) as? Date,
                tags: (v(Self.tagsKey) as? [String]) ?? []))
        }
        let done = finished
        DispatchQueue.main.async { [onResults] in onResults(out, done) }
    }

    // MARK: - Predicate

    /// Chuỗi truy vấn kiểu `mdfind`: (kMDItemFSName == "*.md"c || …)
    static func extensionClause(_ exts: [String]) -> String {
        "(" + exts.map { "kMDItemFSName == \"*.\($0)\"c" }.joined(separator: " || ") + ")"
    }

    static func documentsPredicate() -> NSPredicate {
        NSPredicate(fromMetadataQueryString: extensionClause(FileKind.allExtensions))!
    }

    /// Tìm trong nội dung file (PDF, Word, Excel, Markdown… mà Spotlight đã đọc chữ).
    static func contentPredicate(_ term: String) -> NSPredicate? {
        let words = term.split(whereSeparator: \.isWhitespace).map(escape).filter { !$0.isEmpty }
        guard !words.isEmpty else { return nil }
        let text = words.map { "kMDItemTextContent == \"\($0)*\"cdw" }.joined(separator: " && ")
        return NSPredicate(fromMetadataQueryString: "(\(text)) && " + extensionClause(FileKind.allExtensions))
    }

    private static func escape(_ s: Substring) -> String {
        var out = ""
        for ch in s {
            switch ch {
            case "\"", "\\", "*": out.append("\\"); out.append(ch)
            default: out.append(ch)
            }
        }
        return out
    }
}
