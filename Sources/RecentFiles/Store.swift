import AppKit
import SwiftUI

struct DayCount: Identifiable {
    let day: Date
    let count: Int
    var id: Date { day }
}

struct Facet: Identifiable {
    let key: String       // thẻ, hoặc đường dẫn thư mục
    let label: String
    let count: Int
    var id: String { key }
}

@MainActor
final class Store: ObservableObject {
    // Đầu vào từ giao diện
    @Published var kind: FileKind = .all { didSet { refilter() } }
    @Published var field: DateField = .modified { didSet { resort() } }
    @Published var searchText = "" { didSet { refilter(); scheduleContentSearch() } }
    @Published var searchContent = false { didSet { scheduleContentSearch() } }
    @Published var day: Date? { didSet { refilter() } }
    @Published var tag: String? { didSet { refilter() } }
    @Published var folder: String? { didSet { refilter() } }
    @Published var selection: String? { didSet { selectedInfo = selection.map(SpotlightInfo.init(path:)) ?? SpotlightInfo() } }
    @Published private(set) var selectedInfo = SpotlightInfo()

    // Đầu ra
    @Published private(set) var sections: [FileSection] = []
    @Published private(set) var counts: [FileKind: Int] = [:]
    @Published private(set) var activity: [DayCount] = []
    @Published private(set) var tags: [Facet] = []
    @Published private(set) var folders: [Facet] = []
    @Published private(set) var visibleCount = 0
    @Published private(set) var truncated = false
    @Published private(set) var isGathering = true
    @Published private(set) var isSearchingContent = false

    /// SwiftUI List chậm dần khi quá nhiều dòng; dòng thời gian thì vài nghìn file mới nhất là đủ,
    /// muốn file cũ hơn thì gõ tìm hoặc bấm vào một ngày trên biểu đồ.
    let displayLimit = 3000
    let activityDays = 60

    private var entries: [FileEntry] = []          // toàn bộ, đã xếp theo `field`
    private var byPath: [String: FileEntry] = [:]
    private var contentHits: Set<String>?
    private var mainQuery: SpotlightQuery?
    private var contentQuery: SpotlightQuery?
    private var contentWork: DispatchWorkItem?

    @AppStorage("excludeRules") var excludeRules = PathFilter.defaultRules
    @AppStorage("includeVolumes") var includeVolumes = true

    init() {
        loadCache()
        isGathering = true
        // Spotlight lặng lẽ giấu kết quả trong Desktop/Documents/Downloads nếu app chưa được
        // macOS cho phép vào các thư mục đó — và không tự hiện hộp thoại xin quyền. Chạm thử vào
        // từng thư mục để hộp thoại hiện ra (chỉ lần đầu), xong mới truy vấn.
        DispatchQueue.global(qos: .userInitiated).async {
            Self.requestProtectedFolderAccess()
            DispatchQueue.main.async { self.restart() }
        }
    }

    nonisolated static func requestProtectedFolderAccess() {
        let fm = FileManager.default
        for dir in [FileManager.SearchPathDirectory.downloadsDirectory, .documentDirectory, .desktopDirectory] {
            if let url = fm.urls(for: dir, in: .userDomainMask).first {
                _ = try? fm.contentsOfDirectory(atPath: url.path)
            }
        }
    }

    var selectedEntry: FileEntry? { selection.flatMap { byPath[$0] } }
    func entry(_ path: String) -> FileEntry? { byPath[path] }
    var hasFilters: Bool { day != nil || tag != nil || folder != nil }

    func clearFilters() { day = nil; tag = nil; folder = nil }

    private var pathFilter: PathFilter { PathFilter(rules: excludeRules, includeVolumes: includeVolumes) }

    /// Gọi lại khi đổi quy tắc bỏ qua.
    func restart() {
        mainQuery?.stop()
        isGathering = true
        let q = SpotlightQuery(predicate: SpotlightQuery.documentsPredicate(), filter: pathFilter, includeVolumes: includeVolumes) { [weak self] items, finished in
            self?.receive(items, finished: finished)
        }
        mainQuery = q
        q.start()
        scheduleContentSearch()
    }

    private func receive(_ items: [FileEntry], finished: Bool) {
        entries = items
        byPath = Dictionary(items.map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a })
        if finished {
            isGathering = false
            saveCache(items)
        }
        resort()
    }

    // MARK: - Cache: mở app là có danh sách ngay, Spotlight cập nhật ngầm sau

    private static var cacheURL: URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("com.binhphuong-ab.recentfiles.mac", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("entries-v1.json")
    }

    private func loadCache() {
        guard let data = try? Data(contentsOf: Self.cacheURL),
              let items = try? JSONDecoder().decode([FileEntry].self, from: data) else { return }
        entries = items
        byPath = Dictionary(items.map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a })
        resort()
    }

    private func saveCache(_ items: [FileEntry]) {
        let url = Self.cacheURL
        DispatchQueue.global(qos: .utility).async {
            if let data = try? JSONEncoder().encode(items) { try? data.write(to: url, options: .atomic) }
        }
    }

    private func resort() {
        let f = field
        entries.sort { ($0.date(f) ?? .distantPast) > ($1.date(f) ?? .distantPast) }
        refilter()
    }

    private func refilter() {
        let f = field
        let cal = Calendar.current
        let base = f == .opened ? entries.filter { $0.opened != nil } : entries

        // 1. Đếm theo định dạng (sidebar)
        var c: [FileKind: Int] = [:]
        for e in base { c[e.kind, default: 0] += 1 }
        c[.all] = base.reduce(0) { $0 + ($1.kind.countsInAll ? 1 : 0) }
        counts = c

        // 2. Lọc theo định dạng + tìm kiếm
        let k = kind
        var list = base.filter { k == .all ? $0.kind.countsInAll : $0.kind == k }
        let term = searchText.trimmingCharacters(in: .whitespaces)
        if !term.isEmpty {
            let words = term.split(whereSeparator: \.isWhitespace).map(String.init)
            let hits = searchContent ? contentHits : nil
            list = list.filter { e in
                if let hits, hits.contains(e.path) { return true }
                return words.allSatisfy { e.name.localizedStandardContains($0) || e.folderDisplay.localizedStandardContains($0) }
            }
        }

        // 3. Các "mặt cắt" tính trên danh sách này, trước khi áp bộ lọc ngày/thẻ/thư mục,
        //    để biểu đồ và sidebar luôn cho thấy bức tranh chung.
        let today = cal.startOfDay(for: Date())
        let firstDay = cal.date(byAdding: .day, value: -(activityDays - 1), to: today)!
        var perDay: [Date: Int] = [:]
        var perTag: [String: Int] = [:]
        var perFolder: [String: (label: String, count: Int)] = [:]
        let recentCutoff = cal.date(byAdding: .day, value: -30, to: today)!
        for e in list {
            let d = e.date(f)
            if let d, d >= firstDay { perDay[cal.startOfDay(for: d), default: 0] += 1 }
            for t in e.tags { perTag[t, default: 0] += 1 }
            if let d, d >= recentCutoff {
                let dir = (e.path as NSString).deletingLastPathComponent
                perFolder[dir, default: (Self.shortFolder(e.folderDisplay), 0)].count += 1
            }
        }
        activity = (0..<activityDays).map { i in
            let d = cal.date(byAdding: .day, value: i, to: firstDay)!
            return DayCount(day: d, count: perDay[d] ?? 0)
        }
        tags = perTag.map { Facet(key: $0.key, label: $0.key, count: $0.value) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.label < $1.label }
        folders = perFolder.map { Facet(key: $0.key, label: $0.value.label, count: $0.value.count) }
            .sorted { $0.count > $1.count }
            .prefix(8).map { $0 }

        // 4. Bộ lọc ngày / thẻ / thư mục
        if let day {
            let next = cal.date(byAdding: .day, value: 1, to: day)!
            list = list.filter { guard let d = $0.date(f) else { return false }; return d >= day && d < next }
        }
        if let tag { list = list.filter { $0.tags.contains(tag) } }
        if let folder { list = list.filter { ($0.path as NSString).deletingLastPathComponent == folder } }

        visibleCount = list.count
        truncated = list.count > displayLimit
        if truncated { list = Array(list.prefix(displayLimit)) }
        sections = Fmt.sections(list, field: f)
    }

    /// "~/Code/MDReader/Web" → "MDReader/Web": hai cấp cuối là đủ nhận ra.
    static func shortFolder(_ display: String) -> String {
        let parts = display.split(separator: "/")
        return parts.count <= 2 ? display : parts.suffix(2).joined(separator: "/")
    }

    // MARK: - Tìm trong nội dung (Spotlight full-text)

    private func scheduleContentSearch() {
        contentWork?.cancel()
        let term = searchText.trimmingCharacters(in: .whitespaces)
        guard searchContent, let predicate = SpotlightQuery.contentPredicate(term) else {
            contentQuery?.stop(); contentQuery = nil
            isSearchingContent = false
            if contentHits != nil { contentHits = nil; refilter() }
            return
        }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.contentQuery?.stop()
            self.isSearchingContent = true
            let q = SpotlightQuery(predicate: predicate, filter: self.pathFilter, includeVolumes: self.includeVolumes) { [weak self] items, finished in
                guard let self else { return }
                self.contentHits = Set(items.map(\.path))
                if finished { self.isSearchingContent = false }
                self.refilter()
            }
            self.contentQuery = q
            q.start()
        }
        contentWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }

    // MARK: - Hành động

    func open(_ e: FileEntry) { NSWorkspace.shared.open(e.url) }

    func open(_ e: FileEntry, with app: URL) {
        NSWorkspace.shared.open([e.url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }

    func reveal(_ e: FileEntry) { NSWorkspace.shared.activateFileViewerSelecting([e.url]) }

    func copyPath(_ e: FileEntry) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(e.path, forType: .string)
    }

    func apps(for e: FileEntry) -> [URL] {
        let all = NSWorkspace.shared.urlsForApplications(toOpen: e.url)
        var seen = Set<String>()
        return all.filter { seen.insert($0.lastPathComponent).inserted }
    }
}
