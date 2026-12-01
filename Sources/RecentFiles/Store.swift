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
    /// Thứ tự các nhóm ở thanh bên — người dùng kéo thả để sắp xếp, nhớ qua các lần mở app.
    @Published var kindOrder: [FileKind] = Store.loadKindOrder() {
        didSet { UserDefaults.standard.set(kindOrder.map(\.rawValue), forKey: "kindOrder") }
    }
    @Published var field: DateField = DateField(rawValue: UserDefaults.standard.string(forKey: "timeline") ?? "") ?? .modified {
        didSet { UserDefaults.standard.set(field.rawValue, forKey: "timeline"); resort() }
    }
    @Published var searchText = "" { didSet { refilter(); scheduleContentSearch() } }
    @Published var searchContent = false { didSet { scheduleContentSearch() } }
    @Published var day: Date? { didSet { refilter() } }
    @Published var tag: String? { didSet { refilter() } }
    @Published var selection: String? {
        didSet {
            selectedInfo = selection.map(SpotlightInfo.init(path:)) ?? SpotlightInfo()
            // Bảng Xem nhanh đang mở thì đi theo dòng đang chọn, giống Finder.
            if quickLookURL != nil { quickLookURL = selectedEntry?.url }
        }
    }
    /// Cột xem trước bên phải đang hiện hay ẩn (nhớ qua các lần mở app).
    @Published var showDetail = UserDefaults.standard.object(forKey: "showDetail") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showDetail, forKey: "showDetail") }
    }
    /// Khác nil thì bảng Xem nhanh (Quick Look) đang hiện file này.
    @Published var quickLookURL: URL?
    @Published private(set) var selectedInfo = SpotlightInfo()

    // Đầu ra
    @Published private(set) var sections: [FileSection] = []
    @Published private(set) var counts: [FileKind: Int] = [:]
    @Published private(set) var activity: [DayCount] = []
    @Published private(set) var tags: [Facet] = []
    @Published private(set) var visibleCount = 0
    @Published private(set) var truncated = false
    @Published private(set) var isGathering = true
    @Published private(set) var isSearchingContent = false
    @Published private(set) var copiedPath: String?   // để nút sao chép hiện ✓ một lúc

    /// SwiftUI List chậm dần khi quá nhiều dòng; dòng thời gian thì vài nghìn file mới nhất là đủ,
    /// muốn file cũ hơn thì gõ tìm hoặc bấm vào một ngày trên biểu đồ.
    let displayLimit = 3000
    let activityDays = 30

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
        installSpaceKey()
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

    func moveKinds(from source: IndexSet, to destination: Int) {
        kindOrder.move(fromOffsets: source, toOffset: destination)
    }

    /// Thứ tự đã lưu; nhóm mới thêm (hoặc thiếu) nối vào cuối, nhóm đã bỏ thì lược đi.
    private static func loadKindOrder() -> [FileKind] {
        let saved = (UserDefaults.standard.stringArray(forKey: "kindOrder") ?? []).compactMap(FileKind.init(rawValue:))
        var seen = Set<FileKind>()
        let order = saved.filter { seen.insert($0).inserted }
        return order + FileKind.allCases.filter { !seen.contains($0) }
    }

    var selectedEntry: FileEntry? { selection.flatMap { byPath[$0] } }
    func entry(_ path: String) -> FileEntry? { byPath[path] }

    /// Space / ⌘Y: bật tắt bảng Xem nhanh cho file đang chọn.
    func toggleQuickLook() {
        quickLookURL = quickLookURL == nil ? selectedEntry?.url : nil
    }

    /// Space bật tắt Xem nhanh khi bàn phím đang ở danh sách file hoặc ở chính bảng Xem nhanh.
    /// Ở chỗ khác (ô tìm, nút bấm…) Space giữ tác dụng thường. Dùng NSEvent thay cho
    /// `.onKeyPress` vì cái đó không bắt được khi bảng Xem nhanh đang nổi lên trước.
    private var spaceMonitor: Any?
    func installSpaceKey() {
        guard spaceMonitor == nil else { return }
        spaceMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.keyCode == 49,   // phím Space
                  event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty
            else { return event }
            let onList = event.window?.firstResponder is NSTableView
            let onPanel = self.quickLookURL != nil && event.window is NSPanel
            guard onList || onPanel, self.selection != nil || self.quickLookURL != nil else { return event }
            self.toggleQuickLook()
            return nil
        }
    }

    /// Đổi khi bộ lọc (định dạng, ngày, thẻ, dòng thời gian) đổi — danh sách dùng làm `.id` để
    /// thay cả khối bằng hiệu ứng mờ chéo, thay vì diễn hoạt thêm/bớt từng dòng (tới 3.000
    /// dòng → giật).
    var listKey: String {
        "\(kind.rawValue)|\(day?.timeIntervalSince1970 ?? 0)|\(tag ?? "")|\(field.rawValue)"
    }

    var hasFilters: Bool { day != nil || tag != nil }

    func clearFilters() { day = nil; tag = nil }

    private var pathFilter: PathFilter {
        PathFilter(rules: excludeRules + "\n" + excludedFolders.joined(separator: "\n"), includeVolumes: includeVolumes)
    }

    // MARK: - Thư mục loại trừ (dán đường dẫn trong Cài đặt)

    /// Đường dẫn tuyệt đối, không có "/" cuối. Mọi file nằm trong các thư mục này bị ẩn.
    @Published private(set) var excludedFolders: [String] = UserDefaults.standard.stringArray(forKey: "excludedFolders") ?? [] {
        didSet { UserDefaults.standard.set(excludedFolders, forKey: "excludedFolders") }
    }

    /// Thêm một thư mục từ chuỗi người dùng dán vào. Trả về lỗi để hiện, nil nếu thành công.
    func addExcludedFolder(_ raw: String) -> String? {
        let path = Self.normalizeFolder(raw)
        guard path.hasPrefix("/") else { return "Đường dẫn phải bắt đầu bằng / hoặc ~" }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir) else { return "Không tìm thấy thư mục này" }
        guard isDir.boolValue else { return "Đây là file, không phải thư mục" }
        guard path != NSHomeDirectory(), path != "/" else { return "Không thể loại trừ cả thư mục người dùng" }
        guard !excludedFolders.contains(where: { path == $0 || path.hasPrefix($0 + "/") }) else {
            return "Thư mục này đã nằm trong danh sách loại trừ"
        }
        // Thêm thư mục cha thì bỏ các thư mục con đã có — thừa.
        excludedFolders = (excludedFolders.filter { !$0.hasPrefix(path + "/") } + [path]).sorted()
        // Ẩn ngay trên danh sách hiện có, rồi hỏi lại Spotlight với bộ lọc mới.
        let filter = pathFilter
        receive(entries.filter { filter.accepts($0.path) }, finished: false)
        restart()
        return nil
    }

    func removeExcludedFolder(_ path: String) {
        excludedFolders.removeAll { $0 == path }
        restart()
    }

    /// Chấp nhận mọi kiểu dán: "~/esp", "/Users/x/esp/", "'/a b'", "/a\ b" (kéo từ Terminal),
    /// "file:///Users/x/esp".
    static func normalizeFolder(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.count >= 2, let f = s.first, let l = s.last, (f == "\"" && l == "\"") || (f == "'" && l == "'") {
            s = String(s.dropFirst().dropLast())
        }
        if s.hasPrefix("file://"), let u = URL(string: s) { s = u.path }
        s = s.replacingOccurrences(of: "\\ ", with: " ")
        s = (s as NSString).expandingTildeInPath
        return (s as NSString).standardizingPath
    }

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
        let base = entries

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

        // 3. Các "mặt cắt" tính trên danh sách này, trước khi áp bộ lọc ngày/thẻ,
        //    để biểu đồ và danh sách thẻ luôn cho thấy bức tranh chung.
        let today = cal.startOfDay(for: Date())
        let firstDay = cal.date(byAdding: .day, value: -(activityDays - 1), to: today)!
        var perDay: [Date: Int] = [:]
        var perTag: [String: Int] = [:]
        for e in list {
            let d = e.date(f)
            if let d, d >= firstDay { perDay[cal.startOfDay(for: d), default: 0] += 1 }
            for t in e.tags { perTag[t, default: 0] += 1 }
        }
        activity = (0..<activityDays).map { i in
            let d = cal.date(byAdding: .day, value: i, to: firstDay)!
            return DayCount(day: d, count: perDay[d] ?? 0)
        }
        tags = perTag.map { Facet(key: $0.key, label: $0.key, count: $0.value) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.label < $1.label }

        // 4. Bộ lọc ngày / thẻ
        if let day {
            let next = cal.date(byAdding: .day, value: 1, to: day)!
            list = list.filter { guard let d = $0.date(f) else { return false }; return d >= day && d < next }
        }
        if let tag { list = list.filter { $0.tags.contains(tag) } }

        visibleCount = list.count
        truncated = list.count > displayLimit
        if truncated { list = Array(list.prefix(displayLimit)) }
        sections = Fmt.sections(list, field: f)
        // Chọn một ngày không có file: vẫn giữ thanh tiêu đề nhóm của ngày đó (với số 0), chỉ
        // không có dòng nào — giao diện đứng yên, không đổi sang màn hình "không có file".
        if sections.isEmpty, let day, tag == nil, term.isEmpty {
            sections = [FileSection(id: Fmt.sectionKey(day), items: [])]
        }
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
        copiedPath = e.path
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            if self?.copiedPath == e.path { self?.copiedPath = nil }
        }
    }

    func apps(for e: FileEntry) -> [URL] {
        let all = NSWorkspace.shared.urlsForApplications(toOpen: e.url)
        var seen = Set<String>()
        return all.filter { seen.insert($0.lastPathComponent).inserted }
    }
}
